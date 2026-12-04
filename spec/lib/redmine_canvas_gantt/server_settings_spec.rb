require_relative '../../spec_helper'
require_relative '../../../lib/redmine_canvas_gantt/server_settings'
require_relative '../../../lib/redmine_canvas_gantt/data_payload_budget'

RSpec.describe RedmineCanvasGantt::ServerSettings do
  it 'reads the issue limit and caps it at the absolute maximum' do
    expect(described_class.max_issues({})).to be_nil
    expect(described_class.max_issues('data_max_issues' => '')).to be_nil
    expect(described_class.max_issues('data_max_issues' => '0')).to be_nil
    expect(described_class.max_issues('data_max_issues' => '25000')).to eq(25_000)
    expect(described_class.max_issues('data_max_issues' => '999999')).to eq(described_class::ABSOLUTE_MAX_ISSUES)
  end

  it 'keeps parallel loading off unless a worker count is set' do
    expect(described_class.parallel_workers({})).to eq(0)
    expect(described_class.parallel_workers('parallel_workers' => 'x')).to eq(0)
    expect(described_class.parallel_workers('parallel_workers' => '2')).to eq(2)
    expect(described_class.parallel_workers('parallel_workers' => '99')).to eq(described_class::MAX_PARALLEL_WORKERS)
  end

  it 'lets the configured issue limit raise the budget and scale bytes and relations with it' do
    budget = RedmineCanvasGantt::DataPayloadBudget.new(environment: {}, max_issues: 30_000)

    expect(budget.issue_limit).to eq(30_000)
    expect(budget.relation_limit).to eq(150_000)
    expect(budget.byte_limit).to eq(30_000 * 2048)
  end

  it 'still lets the environment lower a configured limit' do
    budget = RedmineCanvasGantt::DataPayloadBudget.new(
      environment: { 'REDMINE_CANVAS_GANTT_MAX_DATA_ISSUES' => '500' },
      max_issues: 30_000
    )

    expect(budget.issue_limit).to eq(500)
  end

  it 'keeps the built-in maxima without a configured limit' do
    budget = RedmineCanvasGantt::DataPayloadBudget.new(environment: {})

    expect(budget.issue_limit).to eq(RedmineCanvasGantt::DataPayloadBudget::HARD_MAX_ISSUES)
    expect(budget.byte_limit).to eq(RedmineCanvasGantt::DataPayloadBudget::HARD_MAX_BYTES)
    expect(budget.relation_limit).to eq(RedmineCanvasGantt::DataPayloadBudget::HARD_MAX_RELATIONS)
  end
end
