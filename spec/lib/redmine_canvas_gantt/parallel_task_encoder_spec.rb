require_relative '../../spec_helper'
require_relative '../../../lib/redmine_canvas_gantt/parallel_task_encoder'

RSpec.describe RedmineCanvasGantt::ParallelTaskEncoder do
  before { skip 'fork is not available' unless described_class.supported? }

  it 'joins the slices of every worker in order with their offsets' do
    items = (1..10).to_a
    encoder = described_class.new(items, workers: 3).start do |slice, offset|
      JSON.generate(slice.each_with_index.map { |item, index| { 'item' => item, 'order' => offset + index } })
    end

    result = JSON.parse(encoder.finish)

    expect(result.map { |entry| entry['item'] }).to eq(items)
    expect(result.map { |entry| entry['order'] }).to eq((0...10).to_a)
  end

  it 'keeps multibyte text intact across the pipe' do
    encoder = described_class.new(%w[工程 試験], workers: 2).start { |slice, _offset| JSON.generate(slice) }

    expect(JSON.parse(encoder.finish)).to eq(%w[工程 試験])
  end

  it 'returns nil when a worker raises' do
    encoder = described_class.new([1, 2], workers: 2).start do |slice, _offset|
      raise 'boom' if slice == [2]

      JSON.generate(slice)
    end

    expect(encoder.finish).to be_nil
  end

  it 'returns nil when a worker writes something other than a JSON array' do
    encoder = described_class.new([1, 2], workers: 2).start { |_slice, _offset| '{"a":1}' }

    expect(encoder.finish).to be_nil
  end

  it 'gives up and stops the workers when the deadline passes' do
    encoder = described_class.new([1, 2], workers: 2, timeout: 0.3).start do |slice, _offset|
      sleep 30
      JSON.generate(slice)
    end
    pids = encoder.instance_variable_get(:@children).map(&:pid)

    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    expect(encoder.finish).to be_nil
    expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 5
    pids.each { |pid| expect { Process.kill(0, pid) }.to raise_error(Errno::ESRCH) }
  end

  it 'applies only to enabled workers and large enough lists' do
    expect(described_class.applicable?(workers: 0, count: 50_000)).to be(false)
    expect(described_class.applicable?(workers: 2, count: described_class::MIN_ISSUES - 1)).to be(false)
    expect(described_class.applicable?(workers: 2, count: described_class::MIN_ISSUES)).to be(true)
  end
end
