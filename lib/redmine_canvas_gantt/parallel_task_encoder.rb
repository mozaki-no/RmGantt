# frozen_string_literal: true

module RedmineCanvasGantt
  # Builds and encodes the task list of a large data payload in forked child
  # processes, so a Redmine that serves requests from one Ruby process can use
  # more than one CPU core for them.  Each child serializes one contiguous
  # slice of the already loaded, already sorted issues and writes its JSON
  # array back through a pipe; the parent keeps building the rest of the
  # payload meanwhile and then joins the slices in order.
  #
  # Every failure - fork unavailable, a child raising or exiting non-zero, a
  # slice that is not a JSON array, the deadline passing - makes #finish
  # return nil and the caller builds the tasks in-process as before, so the
  # worst case is the serial time plus the wasted attempt.
  #
  # Children never write to the database.  Rails discards the inherited
  # connection pools after a fork (ActiveSupport::ForkTracker), so a lazy read
  # in a child opens its own connection instead of sharing the parent's
  # socket.  Children leave through Process.exit! so no at_exit hook of the
  # web server runs in them.
  class ParallelTaskEncoder
    MIN_ISSUES = 2_000
    DEFAULT_TIMEOUT = 60
    READ_CHUNK = 1 << 20

    Child = Struct.new(:pid, :reader, :buffer, keyword_init: true)

    def self.supported?
      Process.respond_to?(:fork) && !Gem.win_platform? && RUBY_ENGINE == 'ruby'
    end

    def self.applicable?(workers:, count:)
      workers.to_i >= 1 && count >= MIN_ISSUES && supported?
    end

    def initialize(items, workers:, timeout: DEFAULT_TIMEOUT, clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) })
      @items = items
      @workers = [workers.to_i, 1].max
      @timeout = timeout
      @clock = clock
      @children = []
    end

    # Yields (slice, offset) in each child; the block returns the slice's JSON
    # array as a String.  Returns self, or nil when the children could not all
    # be started.
    def start(&encoder)
      per_child = (@items.size / @workers.to_f).ceil
      @items.each_slice(per_child).with_index do |slice, index|
        @children << spawn(slice, index * per_child, &encoder)
      end
      self
    rescue StandardError
      abort!
      nil
    end

    # Returns the joined JSON array of every slice, or nil on any failure.
    def finish
      return nil if @children.empty?

      read_all!
      statuses = @children.map { |child| Process.wait2(child.pid).last }
      @children.each { |child| child.pid = nil }
      return nil unless statuses.all?(&:success?)

      join(@children.map(&:buffer))
    rescue StandardError
      nil
    ensure
      abort!
    end

    private

    def spawn(slice, offset)
      reader, writer = IO.pipe
      reader.binmode
      writer.binmode
      pid = Process.fork do
        reader.close
        status = 1
        begin
          # The child is short-lived and its allocations are bounded by its
          # slice; collecting the inherited heap would only cost time.
          GC.disable
          json = yield(slice, offset)
          writer.write(json)
          writer.close
          status = 0
        rescue Exception # rubocop:disable Lint/RescueException
          status = 1
        end
        Process.exit!(status)
      end
      writer.close
      Child.new(pid: pid, reader: reader, buffer: String.new(capacity: READ_CHUNK, encoding: Encoding::BINARY))
    end

    def read_all!
      deadline = @clock.call + @timeout
      open = @children.dup
      until open.empty?
        remaining = deadline - @clock.call
        raise Timeout::Error, 'parallel task encoding timed out' if remaining <= 0

        ready, = IO.select(open.map(&:reader), nil, nil, remaining)
        raise Timeout::Error, 'parallel task encoding timed out' if ready.nil?

        ready.each do |io|
          child = open.find { |candidate| candidate.reader.equal?(io) }
          chunk = io.read_nonblock(READ_CHUNK, exception: false)
          next if chunk == :wait_readable

          if chunk.nil?
            io.close
            open.delete(child)
          else
            child.buffer << chunk
          end
        end
      end
    end

    def join(parts)
      bodies = parts.map do |part|
        json = part.force_encoding(Encoding::UTF_8)
        return nil unless json.valid_encoding? && json.start_with?('[') && json.end_with?(']')

        json[1...-1]
      end
      "[#{bodies.reject(&:empty?).join(',')}]"
    end

    def abort!
      @children.each do |child|
        child.reader.close unless child.reader.closed?
        next if child.pid.nil?

        begin
          Process.kill(:KILL, child.pid)
        rescue Errno::ESRCH
          nil
        end
        begin
          Process.wait(child.pid)
        rescue Errno::ECHILD
          nil
        end
        child.pid = nil
      end
    end
  end
end
