# frozen_string_literal: true

# Marks a task done, as its checkbox does. It is never set back to not done.
class JarvisCompleteTask < JarvisTaskAction
  KEY = "complete_task"
  LABEL = "Mark a task done"
  ABOUT = "marks a task done."
  FIELDS = [TASK].freeze

  def problem
    return task_problem if task_problem

    "That task is already done." if task.completed?
  end

  def preview
    { "icon" => "circle-check", "tone" => "blue", "title" => "Mark a task done", "desc" => name, "sources" => [source("Task", LOOKED_UP)] }
  end

  def apply
    task.completed = true
    save!(task)
  end

  def figures = { "completed" => task&.completed? }
end
