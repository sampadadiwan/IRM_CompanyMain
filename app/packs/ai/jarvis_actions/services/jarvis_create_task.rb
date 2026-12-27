# frozen_string_literal: true

# A new task, as the New Task form saves one
class JarvisCreateTask < JarvisAction
  KEY = "create_task"
  LABEL = "Create a task"
  ABOUT = "a to-do for the user or a colleague."
  FIELDS = [
    Field.new(name: "details", type: "text", label: "What to do", about: "what is to be done, in the user's words", required: true),
    Field.new(name: "assigned_to", type: "person", label: "Assigned to", about: "the colleague's name as the user said it, or me"),
    Field.new(name: "due_date", type: "date", label: "Due date", about: "YYYY-MM-DD"),
    Field.new(name: "category", type: "list", label: "Category", about: "one of #{Task::CATEGORIES.join(', ')}", in: Task::CATEGORIES),
    Field.new(name: "record_type", type: "list", label: "Kind of record", about: "with record_id, the record it is about", in: QuickCaptureOwner::ATTACHABLE_TYPES),
    Field.new(name: "record_id", type: "id", label: "Record", about: "that record's id from a lookup")
  ].freeze

  def problem
    return "Say both record_type and record_id, or neither." if inputs["record_type"].present? != inputs["record_id"].present?
    return about_problem if about_problem
    return "You can't create tasks#{" for #{about_record}" if about_record}." unless policy_allows?(task, :create?)

    errors_of(task)
  end

  def preview
    who = person(inputs["assigned_to"])
    parts = ["\"#{inputs['details']}\"", ("due #{day(inputs['due_date'])}" if inputs["due_date"]), ("about #{about_record}" if about_record)]
    { "icon" => "checkbox", "tone" => "blue", "title" => who && who.id != user.id ? "Give #{who.full_name} a task" : "Create a task",
      "desc" => "#{parts.compact.join(', ')}. #{told(who)}",
      "sources" => [source("Text", HEARD), (source(who.full_name, LOOKED_UP) if who), (source(day(inputs["due_date"]), HEARD) if inputs["due_date"])].compact }
  end

  def apply = save!(task)

  private

  # As TasksController#create: with no record it is a personal task, owned by its author
  def task
    @task ||= Task.new(entity_id: user.entity_id, for_entity_id: user.entity_id, user:, owner: about_record || user, details: html(inputs["details"]),
                       assigned_to_id: inputs["assigned_to"], due_date: inputs["due_date"], category: inputs["category"])
  end

  # Task#send_notification tells its author and the person it is given to
  def told(who) = who && who.id != user.id ? "You and #{who.first_name} get the usual task alert." : "You get the usual task alert."
end
