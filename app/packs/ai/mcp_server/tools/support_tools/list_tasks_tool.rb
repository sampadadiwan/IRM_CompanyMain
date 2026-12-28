# frozen_string_literal: true

# MCP tool: tasks the user may see, optionally about one record (add-support-assistant-coverage, card ④; H9,
# E13, E14, X18). Rows come from TaskPolicy's scope, which keeps "assigned to me" within the user's firm (E21).
#
# About a record it includes what is filed under it (RecordFamily), as the deal page's Tasks tab does. Whether a response is written on a task is
# said; the response itself never is.
class ListTasksTool < ApplicationMcpTool
  extend McpListToolSupport
  extend McpFixedListSupport
  extend McpRecordRows

  ontology "list_tasks"

  STATES = { "open" => :incomplete, "overdue" => :delayed, "done" => :completed }.freeze
  # An investor is shown its tasks as before: not who at the firm asked for one, nor which of the firm's deals or funds it is about
  FIRM_ONLY = %i[created_by response_written investor deal fund].freeze
  # How many due dates of late tasks are given with the counts
  MAX_DATES = 25

  def self.call(server_context:, record_type: nil, record_id: nil, include_related: true, words: nil, assigned_to: nil, created_by: nil, mine: false,
                state: nil, counts_only: false, repeating: false, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    user = server_context[:user]
    # What repeats is a setting behind the tasks, and there may be no task of it yet: an answer of its own
    return json(RepeatingTasks.new(user).call) if repeating

    # The client's filters are checked before anything is searched with them
    return error("created_by is for the firm's own team.") if created_by.present? && user.curr_role_investor?

    problem = validation_error(query:, sort:, aggregate:, aggregate_field:, group_by_field:)
    return error(problem) if problem
    return error("`#{state}` is not one of: #{STATES.keys.join(', ')}.") if state.present? && !STATES.key?(state)
    return error("Pass `mine` or `assigned_to`, not both.") if mine && assigned_to.present?

    # H9 — tasks about one record: the record must be one the user may open
    family, message = family_for(user, record_type, record_id, include_related)
    return error(message) if message

    tasks, message = narrowed(user, family, { assigned_to: mine ? "me" : assigned_to, created_by:, state: }, words, query)
    return error(message) if message

    left_out = [TaskFacts.limited_to(user), family&.part_note, (TaskFacts.does_the_person_know(user, tasks) if assigned_to.present? && !mine)]
    return with_note(json(counts(tasks.ransack(ransack_query(query)).result)), *left_out) if counts_only

    # The soonest due first, those without a date last; not for a total, where an order is refused by the database
    tasks = tasks.order(Arel.sql("tasks.due_date IS NULL"), :due_date, :id) if sort.blank? && aggregate.blank?
    facts = nil
    # E14 — at most 100 rows
    response = list_response(server_context:, model: Task, query:, sort:, limit: capped_limit(limit), aggregate:, aggregate_field:, group_by_field:,
                             base: ->(_user) { tasks }, includes: %i[rich_text_details], prepare: ->(rows) { facts = TaskFacts.new(rows, user) }) { |task| row(task, facts).except(*(FIRM_ONLY if user.curr_role_investor?)) }
    with_note(with_none_said(response, (none_words(family) if family)), *left_out)
  end

  # @return [Array(ActiveRecord::Relation, String)]
  def self.narrowed(user, family, people, words, query)
    tasks = Pundit.policy_scope(user, Task)
    tasks = family.filed(tasks) if family
    tasks = tasks.public_send(STATES.fetch(people[:state])) if people[:state].present?
    tasks, message = of_person(user, tasks, people[:assigned_to], :assigned_to_id)
    tasks, message = of_person(user, tasks, people[:created_by], :user_id) unless message
    message ? [nil, message] : holding_words(tasks, words, query)
  end

  def self.row(task, facts)
    { id: task.id, details: cut_text(task.display_details, 300), status: task.status, completed: task.completed, due_date: task.due_date, overdue: task.delayed?, days_late: ((Time.zone.today - task.due_date.to_date).to_i if task.delayed?),
      ticked_done_on: task.completed_on, repeats: (true if task.task_recurrence_rule_id), category: task.category, assigned_to: facts.person(task.assigned_to_id), created_by: facts.created_by(task),
      # E13 — a task about nothing shows no "about"
      response_written: facts.response?(task), **facts.names.for(task), view_link: "/tasks/#{task.id}" }
  end

  # The numbers of the Tasks page's own cards (Task.stat_counts), and when the late ones were due
  def self.counts(tasks)
    totals = Task.stat_counts(tasks)
    late = tasks.delayed.reorder(:due_date).limit(MAX_DATES).pluck(:due_date)
    { open: totals[:incomplete], overdue: totals[:delayed], done: totals[:completed], due_this_week: totals[:due_this_week], overdue_were_due_on: late,
      note: "Open includes the overdue ones." }
  end

  def self.none_words(family)
    "No task that matches is filed on #{family.looked_on}. That is not the same as nothing to do: a task about an investor is often filed on the fund. " \
      "Look again without the record, with its name in `words`."
  end
end
