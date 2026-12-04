# frozen_string_literal: true

module RedmineCanvasGantt
  # Redmine's plugin configuration action replaces the plugin's whole Setting
  # value with the submitted form.  Canvas Gantt keeps per-project features
  # and saved baselines in that same value, so its configuration page saves
  # only the keys it edits.  Other plugins and the GET page are unchanged, and
  # SettingsController's require_admin filter has already run.
  module SettingsControllerPatch
    PLUGIN_ID = 'redmine_canvas_gantt'

    def plugin
      return super unless request.post? && params[:id].to_s == PLUGIN_ID

      submitted = params[:settings].respond_to?(:permit) ? params[:settings].permit(*ServerSettings::EDITABLE_KEYS).to_h : {}
      ServerSettings.save(submitted)
      flash[:notice] = l(:notice_successful_update)
      redirect_to plugin_settings_path(Redmine::Plugin.find(PLUGIN_ID))
    end
  end
end
