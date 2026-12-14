# A task on an investor, captured from another system: text, optional due date, assignee (a CapHive
# user of the firm; the sender when none is named). slack-capture *Extending*, built with M1.
# Worked examples H11, E19, E20.
module TaskCapture
  MAX = 10_000

  module_function

  def label = "task"
  def plural = "tasks"
  def owner_types = ["Investor"]

  def validate(attrs)
    text = attrs[:text].to_s.strip
    return "Add some text to save as a task." if text.empty?
    return "Tasks saved from Slack are limited to 10,000 characters." if text.length > MAX

    nil
  end

  def build(user:, owner:, attrs:, system:, context:)
    task = Task.new(entity_id: owner.entity_id, user:, owner:, tags: system.downcase)
    apply(task, attrs, system:, context:)
  end

  def apply(task, attrs, system:, context:)
    task.due_date = attrs[:due]
    task.assigned_to = attrs[:assignee] || task.assigned_to || task.user
    task.details = IntegrationCaptureKinds.html(attrs[:text].to_s.strip, IntegrationCaptureKinds.source_line(system, context, Time.zone.today),
                                                context["permalink"])
    task
  end

  def fingerprint(task)
    Digest::SHA256.hexdigest([task.details.to_plain_text.to_s.strip, task.due_date&.iso8601, task.assigned_to_id].to_json)
  end

  def summary(task, user) = "Task saved · #{task.owner.investor_name} · by #{user.full_name}"

  def saved_message(task)
    due = task.due_date ? ", due #{I18n.l(task.due_date, format: :email, locale: :en)}" : ""
    "Saved to #{task.owner.investor_name} as a task for #{task.assigned_to&.full_name}#{due}."
  end
end
