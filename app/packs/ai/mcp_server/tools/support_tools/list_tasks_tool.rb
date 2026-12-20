# frozen_string_literal: true

# MCP tool: tasks the user may see, optionally about one record (add-support-assistant-coverage, card ④; H9,
# E13, E14, X18). Rows come from TaskPolicy's scope, which keeps "assigned to me" within the user's firm (E21).
class ListTasksTool < ApplicationMcpTool
  extend McpListToolSupport
  extend McpFixedListSupport

  ontology "list_tasks"

  def self.call(server_context:, record_type: nil, record_id: nil, query: {}, sort: nil, limit: nil, aggregate: nil,
                aggregate_field: nil, group_by_field: nil)
    # One without the other was ignored, and every task came back as if it were that record's
    return error("record_type and record_id go together: give both or neither.") if record_type.present? != record_id.present?

    # H9 — tasks about one record: the record must be one the user may open
    if record_type.present?
      record, message = McpRecordLookup.find(server_context[:user], record_type, record_id)
      return error(message) unless record
    end

    tasks = lambda do |user|
      scope = Pundit.policy_scope(user, Task)
      record ? scope.where(owner: record) : scope
    end
    today = Time.zone.today
    # E14 — at most 100 rows
    list_response(server_context:, model: Task, query:, sort:, limit: capped_limit(limit), aggregate:, aggregate_field:,
                  group_by_field:, base: tasks, includes: %i[assigned_to owner rich_text_details]) do |task|
      # E13 — a task about nothing shows no "about"
      { id: task.id, details: cut_text(task.display_details, 300), status: task.status, completed: task.completed,
        due_date: task.due_date, overdue: !task.completed && task.due_date.present? && task.due_date < today,
        category: task.category, assigned_to: task.assigned_to&.full_name,
        about: task.owner ? "#{task.owner_type} #{task.owner}" : nil, view_link: "/tasks/#{task.id}" }
    end
  end
end
