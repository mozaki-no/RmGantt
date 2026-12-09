require 'set'
require_relative 'spent_hours_batch'

module RedmineCanvasGantt
  class IssueSelector
    attr_reader :spent_hours_by_issue_id

    def initialize(issue_scope:, issue_includes:, current_user:, data_payload_budget: nil,
                   lookup_association_preloader: nil)
      @issue_scope = issue_scope
      @issue_includes = issue_includes
      @current_user = current_user
      @data_payload_budget = data_payload_budget
      @lookup_association_preloader = lookup_association_preloader
    end

    # assignee_filtered: whether any filter narrows by assignee. Saved queries
    # can do that through filters such as member_of_group (assignee's group)
    # that never reach selected_assignee_ids. Defaults to the explicit list.
    def call(query_issue_scope:, project_ids:, redmine_project_ids:, state:, scope_only: false, none_filters: [],
             assignee_filtered: nil)
      assignee_filtered = state[:selected_assignee_ids].present? if assignee_filtered.nil?
      scope = issues_scope_for(
        query_issue_scope: query_issue_scope,
        project_ids: project_ids,
        redmine_project_ids: redmine_project_ids,
        state: state,
        none_filters: none_filters,
        assignee_filtered: assignee_filtered
      )
      return scope.except(:includes, :preload, :order) if scope_only

      issues = if @data_payload_budget
                 @data_payload_budget.load_records(
                   scope,
                   resource: 'issues',
                   limit: @data_payload_budget.issue_limit
                 )
               else
                 scope.to_a
               end
      @lookup_association_preloader&.call(issues, lookup_includes)
      sort_issues!(issues, state[:sort_config])
      issues
    end

    private

    def issues_scope_for(query_issue_scope:, project_ids:, redmine_project_ids:, state:, none_filters:,
                         assignee_filtered:)
      scope = @issue_scope.where(project_id: project_ids)
      scope = scope.where(project_id: redmine_project_ids) unless redmine_project_ids.nil?
      scope = scope.where(id: []) if none_filters.any?
      scope = scope.where(id: query_issue_scope) if query_issue_scope
      scope = scope.where(status_id: state[:selected_status_ids]) if state[:selected_status_ids].present?
      scope = apply_version_filter(scope, state[:selected_version_ids]) if state[:selected_version_ids].present?
      scope = apply_assignee_filter(scope, state[:selected_assignee_ids]) if state[:selected_assignee_ids].present?
      scope = scope.where(tracker_id: state[:selected_tracker_ids]) if state[:selected_tracker_ids].present?
      if state[:include_parent_issues] && assignee_filtered && none_filters.empty?
        scope = with_parent_issues(scope, project_ids: project_ids, redmine_project_ids: redmine_project_ids)
      end
      # Every filter above is a plain issues column and sorting happens in Ruby,
      # so no SQL predicate references these associations - they are read only
      # while serializing. `includes` was free to answer that with a joined
      # eager load, and on the bounded scope Rails chose one: a DISTINCT id
      # query plus a very wide LEFT OUTER JOIN. `preload` asks for the separate
      # queries explicitly. It trades three queries for eleven, but both counts
      # are constant in the issue count, and at 10,000 issues it cut the median
      # load from 6.115s to 2.034s and allocations by 59.6%. See
      # docs/performance/2026-09-11-issue-load-strategy.md.
      # With a lookup_association_preloader, plain belongs_to lookups are
      # assigned after loading instead, which is cheaper still.
      scope.preload(*preload_includes)
    end

    # Adds the visible parent chain of every matched issue, whoever it is
    # assigned to, so an assignee filter can still show where a task sits.
    # The parents bypass the view filters but stay inside the project boundary.
    def with_parent_issues(filtered_scope, project_ids:, redmine_project_ids:)
      base = @issue_scope.where(project_id: project_ids)
      base = base.where(project_id: redmine_project_ids) unless redmine_project_ids.nil?

      parent_ids = Set.new
      frontier = filtered_scope.where.not(parent_id: nil).distinct.pluck(:parent_id)
      until frontier.empty?
        frontier = frontier.reject { |id| parent_ids.include?(id) }
        break if frontier.empty?

        parent_ids.merge(frontier)
        frontier = Issue.where(id: frontier).where.not(parent_id: nil).distinct.pluck(:parent_id)
      end
      return filtered_scope if parent_ids.empty?

      base.where(id: filtered_scope.select(:id)).or(base.where(id: parent_ids.to_a))
    end

    def lookup_includes
      return [] unless @lookup_association_preloader

      @lookup_association_preloader.partition(Issue, @issue_includes).first
    end

    def preload_includes
      return @issue_includes unless @lookup_association_preloader

      @lookup_association_preloader.partition(Issue, @issue_includes).last
    end

    def apply_assignee_filter(scope, selected_assignee_ids)
      include_none = selected_assignee_ids.include?(nil)
      numeric_ids = selected_assignee_ids.compact
      return scope.where(assigned_to_id: nil) if include_none && numeric_ids.empty?
      return scope.where(assigned_to_id: numeric_ids) unless include_none

      scope.where(assigned_to_id: numeric_ids).or(scope.where(assigned_to_id: nil))
    end

    def apply_version_filter(scope, selected_version_ids)
      include_none = selected_version_ids.include?('_none')
      numeric_ids = selected_version_ids.filter_map { |id| Integer(id, exception: false) }

      return scope.where(fixed_version_id: nil) if include_none && numeric_ids.empty?
      return scope.where(fixed_version_id: numeric_ids) unless include_none

      scope.where(fixed_version_id: numeric_ids).or(scope.where(fixed_version_id: nil))
    end

    def sort_issues!(issues, sort_config)
      return if sort_config.blank?

      spent_hours = if sort_config[:key] == 'spentHours'
                      @spent_hours_by_issue_id = SpentHoursBatch.for(issues, current_user: @current_user)
                    end
      # Each comparison used to read two ids and two hash entries through the
      # records; at 20,000 issues that is about 600,000 attribute reads.  The
      # sort key and id are read once per issue instead, and the comparison
      # runs on plain values with the same ordering rules.
      descending = sort_config[:direction] == 'desc'
      keyed = issues.map do |issue|
        id = issue.id
        [spent_hours ? spent_hours.fetch(id, 0.0) : issue_sort_value(issue, sort_config[:key]), id, issue]
      end
      keyed.sort! do |left, right|
        left_value = left[0]
        right_value = right[0]
        comparison = if left_value.nil? || right_value.nil?
                       (left_value.nil? ? 1 : 0) <=> (right_value.nil? ? 1 : 0)
                     else
                       left_value <=> right_value
                     end
        comparison = -comparison if descending && !left_value.nil? && !right_value.nil?
        comparison.zero? ? left[1] <=> right[1] : comparison
      end
      keyed.each_with_index { |entry, index| issues[index] = entry[2] }
      issues
    end

    def issue_sort_value(issue, key)
      case key
      when 'id' then issue.id
      when 'subject' then issue.subject.to_s.downcase
      when 'projectName' then issue.project&.name&.downcase
      when 'trackerName' then issue.tracker&.name&.downcase
      when 'statusId' then issue.status_id
      when 'priorityId' then issue.priority_id
      when 'assignedToName' then issue.assigned_to&.name&.downcase
      when 'authorName' then issue.author&.name&.downcase
      when 'startDate' then issue.start_date
      when 'dueDate' then issue.due_date
      when 'estimatedHours' then issue.estimated_hours
      when 'ratioDone' then issue.done_ratio
      when 'fixedVersionName' then issue.fixed_version&.name&.downcase
      when 'categoryName' then issue.category&.name&.downcase
      when 'createdOn' then issue.created_on
      when 'updatedOn' then issue.updated_on
      else issue.id
      end
    end
  end
end
