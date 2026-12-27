# frozen_string_literal: true

# Changes a task's text, date, person or category. Every change is shown before → after.
class JarvisUpdateTask < JarvisTaskAction
  KEY = "update_task"
  LABEL = "Change a task"
  ABOUT = "changes a task: its text, due date, who does it or its category. Send only what changes."
  FIELDS = [
    TASK,
    Field.new(name: "details", type: "text", label: "What to do", about: "the whole new text"),
    Field.new(name: "assigned_to", type: "person", label: "Assigned to", about: "the colleague's name as the user said it, or me"),
    Field.new(name: "due_date", type: "date", label: "Due date", about: "YYYY-MM-DD"),
    Field.new(name: "category", type: "list", label: "Category", about: "one of #{Task::CATEGORIES.join(', ')}", in: Task::CATEGORIES)
  ].freeze

  def problem
    return task_problem if task_problem
    # A recurring task's change belongs to its whole series, which only the form can say
    return "That task repeats, so change it on its page." if task.task_recurrence_rule_id.present?
    return "Say what to change: the text, the date, the person or the category." if changes.empty?
    return "That is already so. Nothing would change." if changes.all? { |_label, before, after| before == after }

    task.assign_attributes(attributes)
    problem = errors_of(task)
    # The copy in memory must not colour the preview
    remove_instance_variable(:@task)
    problem
  end

  def preview
    { "icon" => "edit", "tone" => "blue", "title" => "Change a task", "desc" => name,
      "changes" => changes.map { |label, before, after| { "label" => label, "before" => before, "after" => after } },
      "sources" => [source("New values", HEARD)] }
  end

  def apply
    task.assign_attributes(attributes)
    save!(task)
  end

  # Only what this step changes: another step may rightly change something else on the same task first
  def figures = changes.to_h { |label, before, _after| [label, before] }

  private

  def attributes
    given = inputs.slice("due_date", "category")
    given["assigned_to_id"] = inputs["assigned_to"] if inputs["assigned_to"]
    given["details"] = html(inputs["details"]) if inputs["details"]
    given
  end

  # @return [Array<Array(String, String, String)>] label, before, after
  def changes
    [
      (["Text", task.display_details.squish, inputs["details"].squish] if inputs["details"]),
      (["Assigned to", task.assigned_to&.full_name || "Nobody", person(inputs["assigned_to"])&.full_name.to_s] if inputs["assigned_to"]),
      (["Due date", task.due_date ? I18n.l(task.due_date) : "None", day(inputs["due_date"])] if inputs["due_date"]),
      (["Category", task.category.presence || "None", inputs["category"]] if inputs["category"])
    ].compact
  end
end
