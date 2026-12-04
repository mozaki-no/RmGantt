require_relative '../../spec_helper'
require_relative '../../../lib/redmine_canvas_gantt/data_payload_budget'

RSpec.describe RedmineCanvasGantt::DataPayloadBudget do
  it 'allows operators to lower limits but never raise the finite hard maxima' do
    budget = described_class.new(
      environment: {
        'REDMINE_CANVAS_GANTT_MAX_DATA_ISSUES' => '250',
        'REDMINE_CANVAS_GANTT_MAX_DATA_RELATIONS' => '999999',
        'REDMINE_CANVAS_GANTT_MAX_DATA_COLLECTION_ITEMS' => '125',
        'REDMINE_CANVAS_GANTT_MAX_DATA_BYTES' => '1024'
      }
    )

    expect(budget.issue_limit).to eq(250)
    expect(budget.relation_limit).to eq(described_class::HARD_MAX_RELATIONS)
    expect(budget.collection_limit).to eq(125)
    expect(budget.byte_limit).to eq(1024)
  end

  it 'probes one record beyond the limit and raises instead of truncating' do
    scope = double('bounded scope')
    limited_scope = double('limited scope')
    allow(scope).to receive(:limit).with(4).and_return(limited_scope)
    allow(limited_scope).to receive(:to_a).and_return(%i[a b c d])
    budget = described_class.new(environment: {})

    expect do
      budget.load_records(scope, resource: 'issues', limit: 3)
    end.to raise_error(described_class::Exceeded) { |error|
      expect(error.resource).to eq('issues')
      expect(error.limit).to eq(3)
      expect(error.actual).to eq(4)
    }
  end

  it 'allows exactly the hard issue maximum' do
    records = Array.new(described_class::HARD_MAX_ISSUES, :issue)
    scope = double('issue scope')
    limited_scope = double('limited issue scope')
    allow(scope).to receive(:limit)
      .with(described_class::HARD_MAX_ISSUES + 1)
      .and_return(limited_scope)
    allow(limited_scope).to receive(:to_a).and_return(records)
    budget = described_class.new(environment: {})

    expect(
      budget.load_records(
        scope,
        resource: 'issues',
        limit: described_class::HARD_MAX_ISSUES
      )
    ).to equal(records)
  end

  it 'returns encoded JSON within the byte budget and rejects larger payloads' do
    budget = described_class.new(
      environment: { 'REDMINE_CANVAS_GANTT_MAX_DATA_BYTES' => '12' }
    )

    expect(budget.encode_json(ok: true)).to eq('{"ok":true}')
    expect { budget.encode_json(message: 'too large') }
      .to raise_error(described_class::Exceeded) { |error|
        expect(error.resource).to eq('json_bytes')
        expect(error.limit).to eq(12)
      }
  end
  describe '#encode_json' do
    let(:budget) { described_class.new(environment: {}) }
    let(:time) { Time.utc(2026, 12, 4, 9, 14, 2, 664_000).in_time_zone('Tokyo') }

    def task(overrides = {})
      {
        id: 1, subject: "<b>A & B</b> \u2028 \u2029", start_date: Date.new(2026, 5, 18), due_date: nil,
        estimated_hours: 8.0, spent_hours: BigDecimal('1.5'), created_on: time, editable: true,
        custom_field_values: { '3' => 'x' }, status: :open
      }.merge(overrides)
    end

    it 'encodes the task list exactly as ActiveSupport does' do
      payload = { tasks: [task, task(id: 2, start_date: nil)], versions: [{ id: 1, effective_date: Date.new(2027, 1, 1) }], project: { name: 'P<1>' } }
      expected = ActiveSupport::JSON.encode(payload)

      expect(budget.encode_json(payload)).to eq(expected)
    end

    it 'encodes a payload that holds only tasks' do
      payload = { tasks: [task] }
      expected = ActiveSupport::JSON.encode(payload)

      expect(budget.encode_json(payload)).to eq(expected)
    end

    it 'falls back to ActiveSupport for values the JSON gem cannot encode' do
      payload = { tasks: [task(estimated_hours: Float::NAN)], project: { id: 1 } }
      expected = ActiveSupport::JSON.encode(payload)

      expect(budget.encode_json(payload)).to eq(expected)
      expect(JSON.parse(budget.encode_json(payload)).dig('tasks', 0, 'estimated_hours')).to be_nil
    end

    it 'leaves payloads without a leading task list to ActiveSupport' do
      payload = { baseline: { captured_at: time }, tasks: [task] }

      expect(budget.encode_json(payload)).to eq(ActiveSupport::JSON.encode(payload))
    end
  end
end
