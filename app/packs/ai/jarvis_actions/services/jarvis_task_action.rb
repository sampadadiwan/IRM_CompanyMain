# frozen_string_literal: true

# What the actions on an existing task share: finding it in the user's own scope, and its name on the card
class JarvisTaskAction < JarvisAction
  TASK = Field.new(name: "task_id", type: "id", label: "Task", about: "the task's id from list_tasks", required: true)

  def subject = "Task:#{inputs['task_id']}"

  private

  def task = defined?(@task) ? @task : (@task = Pundit.policy_scope!(user, Task).find_by(id: inputs["task_id"]))

  def task_problem
    return "That task was not found, or you can't open it." unless task

    "You can't change that task." unless policy_allows?(task, :update?)
  end

  def name = "\"#{task.display_details.squish.truncate(80)}\""
end
