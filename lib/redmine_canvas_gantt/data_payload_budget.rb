module RedmineCanvasGantt
  class DataPayloadBudget
    HARD_MAX_ISSUES = 10_000
    HARD_MAX_RELATIONS = 50_000
    HARD_MAX_COLLECTION_ITEMS = 10_000
    HARD_MAX_BYTES = 25 * 1024 * 1024

    class Exceeded < StandardError
      attr_reader :resource, :limit, :actual

      def initialize(resource:, limit:, actual:)
        @resource = resource
        @limit = limit
        @actual = actual
        super("#{resource} exceeds the Canvas Gantt data limit (#{actual} > #{limit})")
      end
    end

    # A JSON fragment that is already encoded (the task list built by
    # ParallelTaskEncoder).  #encode_json splices it in unchanged.
    EncodedJson = Struct.new(:json)

    attr_reader :issue_limit, :relation_limit, :collection_limit, :byte_limit

    # Bytes and relations allowed per permitted issue when an administrator
    # raises the issue limit above HARD_MAX_ISSUES; a task serializes to
    # roughly 0.75 KB, so 2 KB leaves room for long subjects and custom fields.
    BYTES_PER_ISSUE = 2 * 1024
    RELATIONS_PER_ISSUE = 5

    # max_issues is the administrator's setting (ServerSettings.max_issues).
    # It replaces HARD_MAX_ISSUES and scales the relation and byte maxima with
    # it; the environment variables can still only lower each limit.
    def initialize(environment: ENV, max_issues: nil)
      @environment = environment
      issue_maximum = max_issues&.positive? ? max_issues : HARD_MAX_ISSUES
      @issue_limit = configured_limit('REDMINE_CANVAS_GANTT_MAX_DATA_ISSUES', issue_maximum)
      @relation_limit = configured_limit(
        'REDMINE_CANVAS_GANTT_MAX_DATA_RELATIONS',
        [HARD_MAX_RELATIONS, issue_maximum * RELATIONS_PER_ISSUE].max
      )
      @collection_limit = configured_limit(
        'REDMINE_CANVAS_GANTT_MAX_DATA_COLLECTION_ITEMS',
        HARD_MAX_COLLECTION_ITEMS
      )
      @byte_limit = configured_limit(
        'REDMINE_CANVAS_GANTT_MAX_DATA_BYTES',
        [HARD_MAX_BYTES, issue_maximum * BYTES_PER_ISSUE].max
      )
    end

    def load_records(scope, resource:, limit:)
      records = scope.limit(limit + 1).to_a
      ensure_count!(records, resource: resource, limit: limit)
      records
    end

    def ensure_count!(records, resource:, limit: collection_limit)
      actual = records.size
      raise Exceeded.new(resource: resource, limit: limit, actual: actual) if actual > limit

      records
    end

    def encode_json(payload)
      json = encode_payload(payload)
      bytes = json.bytesize
      raise Exceeded.new(resource: 'json_bytes', limit: byte_limit, actual: bytes) if bytes > byte_limit

      json
    end

    # Encodes one task list to a JSON array exactly as #encode_json would.
    # Like #encode_json, it converts the task hashes in place.
    def encode_task_list(tasks)
      encode_tasks(tasks) || ActiveSupport::JSON.encode(tasks)
    end

    private

    # The data payload is dominated by the task list: tens of thousands of
    # flat hashes whose values are already JSON types except for a few dates
    # and timestamps.  ActiveSupport's encoder rebuilds every hash while
    # converting it, which at 20,000 tasks cost about as much as building the
    # tasks.  The tasks are encoded by the JSON gem directly instead, after
    # their dates and times are given ActiveSupport's own representation
    # (#as_json), and the result is escaped the way ActiveSupport escapes it,
    # so the parsed payload is unchanged.  Anything the fast path cannot vouch
    # for (an unexpected value type, a non-finite float) falls back to
    # ActiveSupport for the whole payload.
    def encode_payload(payload)
      if payload.is_a?(Hash) && payload.keys.first == :tasks && payload[:tasks].is_a?(EncodedJson)
        return splice_tasks(payload[:tasks].json, payload)
      end
      return ActiveSupport::JSON.encode(payload) unless fast_task_payload?(payload)

      tasks_json = encode_tasks(payload[:tasks])
      return ActiveSupport::JSON.encode(payload) if tasks_json.nil?

      splice_tasks(tasks_json, payload)
    end

    def splice_tasks(tasks_json, payload)
      rest = ActiveSupport::JSON.encode(payload.except(:tasks))
      rest == '{}' ? %({"tasks":#{tasks_json}}) : %({"tasks":#{tasks_json},#{rest[1..]})
    end

    def fast_task_payload?(payload)
      payload.is_a?(Hash) &&
        payload.keys.first == :tasks &&
        payload[:tasks].is_a?(Array) &&
        payload[:tasks].all?(Hash)
    end

    # Converts the task hashes in place: they belong to the payload being
    # encoded and are not used after encoding.  The converted values are what
    # ActiveSupport would emit for them, so the fallback encodes them the same.
    def encode_tasks(tasks)
      tasks.each do |task|
        task.each do |key, value|
          case value
          when String, Integer, Float, Hash, Array, nil, true, false
            next
          else
            task[key] = value.as_json
          end
        end
      end

      json = ::JSON.generate(tasks, strict: true)
      escape_like_active_support!(json)
    rescue ::JSON::GeneratorError, ArgumentError
      nil
    end

    def escape_like_active_support!(json)
      encoding = ActiveSupport::JSON::Encoding
      if encoding.escape_html_entities_in_json
        json.gsub!('>', '\u003e')
        json.gsub!('<', '\u003c')
        json.gsub!('&', '\u0026')
      end
      if !encoding.respond_to?(:escape_js_separators_in_json) || encoding.escape_js_separators_in_json
        json.gsub!("\u2028", '\u2028')
        json.gsub!("\u2029", '\u2029')
      end
      json
    end

    def configured_limit(name, hard_maximum)
      value = Integer(@environment[name], exception: false)
      return hard_maximum unless value&.positive?

      [value, hard_maximum].min
    end
  end
end
