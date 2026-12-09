require_relative '../spec_helper'

RSpec.describe SettingsController, type: :controller do
  fixtures :users
  render_views

  def sign_in(user_id)
    @request.session[:user_id] = user_id
    @request.session[:tk] = User.find(user_id).generate_session_token
  end

  before do
    # CI enables sudo mode, which would answer with the password prompt;
    # the patch runs only after SettingsController's filters let a request in.
    allow(Redmine::SudoMode).to receive(:enabled?).and_return(false)
    sign_in(1) # admin
    Setting.plugin_redmine_canvas_gantt = {
      'row_height' => '36',
      'project_features' => { '1' => { 'time_tracking' => false, 'versions' => true } },
      'baseline_snapshots' => { '1' => { 'tasks' => [{ 'id' => 5, 'start_date' => nil }] } }
    }
  end

  it 'saves only the Canvas Gantt server settings and keeps the rest of the plugin setting' do
    post :plugin, params: {
      id: 'redmine_canvas_gantt',
      settings: { data_max_issues: '25000', parallel_workers: '2', project_features: 'dropped' }
    }

    expect(response).to redirect_to('/settings/plugin/redmine_canvas_gantt')
    stored = Setting.find_by!(name: 'plugin_redmine_canvas_gantt').value
    expect(stored['data_max_issues']).to eq('25000')
    expect(stored['parallel_workers']).to eq('2')
    expect(stored['row_height']).to eq('36')
    expect(stored['project_features']).to eq('1' => { 'time_tracking' => false, 'versions' => true })
    expect(stored['baseline_snapshots']).to eq('1' => { 'tasks' => [{ 'id' => 5, 'start_date' => nil }] })
  end

  it 'renders the configuration page' do
    get :plugin, params: { id: 'redmine_canvas_gantt' }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('settings[data_max_issues]', 'settings[parallel_workers]')
  end

  it 'still requires an administrator' do
    sign_in(2)

    post :plugin, params: { id: 'redmine_canvas_gantt', settings: { parallel_workers: '4' } }

    expect(response).to have_http_status(:forbidden)
    expect(Setting.find_by!(name: 'plugin_redmine_canvas_gantt').value).not_to have_key('parallel_workers')
  end
end
