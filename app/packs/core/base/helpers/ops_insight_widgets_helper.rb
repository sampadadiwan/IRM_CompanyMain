# IR Dashboard (stored name "Ops Dashboard") insight widget that reads core data only: Overdue Tasks by Assignee.
# Worked examples H22, E59, E60, X11 — openspec/changes/archive/2026-11-07-dashboard-insight-widgets/business-rules.md#7
# (Stuck Workflows, the other widget here, was removed from the dashboard on 2026-12-09.)
module OpsInsightWidgetsHelper
  UNASSIGNED_LABEL = "Unassigned".freeze
  OTHERS_LABEL = "Others".freeze

  # Open tasks past their due date, as [[label, count, path], ...] largest first, the rest beyond top_n as "Others".
  # path opens the tasks list holding that bar's tasks: one person's overdue tasks; Unassigned and Others open all
  # overdue tasks (the list cannot filter on "no assignee").
  # H22 — Meera 3, Unassigned 2, Ravi 1; E59 — 12 assignees with top_n 10 give 10 bars plus Others;
  # X11 — counted through the task policy scope, so a non-admin employee counts only the tasks he may see.
  def overdue_tasks_by_assignee(top_n)
    # One grouped query: open tasks whose due date is before today (E54 — due today is not overdue)
    counts = overdue_tasks_scope.unscope(:order).group(:assigned_to_id).count
    return [] if counts.empty?

    # Assignee names in one query, never one per bar
    names = User.where(id: counts.keys.compact).pluck(:id, :first_name, :last_name)
                .to_h { |id, first, last| [id, [first, last].compact_blank.join(" ")] }
    # Label each group (tasks with no assignee are "Unassigned", H22) and link it to its own list
    rows = counts.map do |user_id, count|
      label = user_id ? names.fetch(user_id, "User ##{user_id}") : UNASSIGNED_LABEL
      [label, count, user_id ? overdue_tasks_path(assigned_to_id: user_id) : overdue_tasks_path]
    end
    # Largest first, ties by name so the order is stable
    rows.sort_by! { |label, count, _path| [-count, label] }
    # E59 — keep top_n bars and fold the rest into one "Others" bar
    return rows if rows.size <= top_n

    rows.first(top_n) << [OTHERS_LABEL, rows.drop(top_n).sum { |row| row[1] }, overdue_tasks_path]
  end

  # The tasks list showing exactly the tasks the chart counts: open (the list's default) and due before today,
  # optionally for one assignee (TaskList filters assigned_to_id directly)
  def overdue_tasks_path(assigned_to_id: nil)
    query = { q: ransack_query_params("due_date", :lt, Time.zone.today) }
    query[:assigned_to_id] = assigned_to_id if assigned_to_id
    tasks_path(query)
  end

  private

  # Open tasks with a due date before today, through the same policy scope the tasks list uses (X11)
  def overdue_tasks_scope
    policy_scope(Task).where(completed: false).where(due_date: ...Time.zone.today)
  end
end
