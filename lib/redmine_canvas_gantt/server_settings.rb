# frozen_string_literal: true

module RedmineCanvasGantt
  # Instance-wide Canvas Gantt settings edited on the plugin's configuration
  # page (Administration > Plugins).  They share the plugin's Setting row with
  # the per-project feature switches, so readers only pick their own keys.
  module ServerSettings
    MAX_ISSUES_KEY = 'data_max_issues'
    PARALLEL_WORKERS_KEY = 'parallel_workers'
    ABSOLUTE_MAX_ISSUES = 100_000
    MAX_PARALLEL_WORKERS = 8
    EDITABLE_KEYS = [MAX_ISSUES_KEY, PARALLEL_WORKERS_KEY].freeze
    SETTING_NAME = 'plugin_redmine_canvas_gantt'

    module_function

    def current
      settings = Setting.plugin_redmine_canvas_gantt
      settings.is_a?(Hash) ? settings : {}
    rescue StandardError
      {}
    end

    # Stores only this page's keys, leaving the rest of the plugin setting
    # (per-project features, saved baselines) as it is.  Redmine's own plugin
    # settings action would replace the whole row with the form's fields.
    def save(values)
      submitted = EDITABLE_KEYS.to_h { |key| [key, values[key].to_s.strip] }
      Setting.transaction do
        setting = Setting.lock.find_or_create_by!(name: SETTING_NAME)
        current = setting.value.is_a?(Hash) ? setting.value.dup : {}
        setting.value = current.merge(submitted)
        setting.save!
      end
      Setting.clear_cache if Setting.respond_to?(:clear_cache)
      submitted
    rescue ActiveRecord::RecordNotUnique
      retry
    end

    # nil means "not configured", so callers keep their built-in default.
    def max_issues(settings = current)
      value = Integer(settings[MAX_ISSUES_KEY].to_s, exception: false)
      return nil unless value&.positive?

      [value, ABSOLUTE_MAX_ISSUES].min
    end

    # 0 (the default) keeps the data request in one process.
    def parallel_workers(settings = current)
      value = Integer(settings[PARALLEL_WORKERS_KEY].to_s, exception: false) || 0
      value.clamp(0, MAX_PARALLEL_WORKERS)
    end
  end
end
