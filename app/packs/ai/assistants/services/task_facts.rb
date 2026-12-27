# frozen_string_literal: true

# What a page of tasks needs beside its own rows, each read once for the whole page: the people, the records they are about, and which have a
# response written on them (never what it says).
class TaskFacts
  NOT_RECORDED = "not recorded"

  # TaskPolicy: staff who are not company admins see their own tasks and those on deals. "Kabir has 2 open" would else be said as if it were all
  OWN_ONLY = "Only the tasks this user may see are read: those assigned to them, and those on deals. Colleagues may have others."

  # @return [String, nil] said beside tasks, a count of them, or none
  def self.limited_to(user) = (OWN_ONLY unless user.support? || user.has_cached_role?(:company_admin) || user.curr_role_investor?)

  attr_reader :names

  # @param tasks [Array<Task>]
  def initialize(tasks, user)
    @tasks = tasks
    # Who set a task is the firm's own business: an investor looking at a query of their own is not told
    @staff = !user.curr_role_investor?
    @names = RecordNames.new(tasks)
  end

  # @return [String, nil] a name only
  def person(id) = people[id]

  # A task CapHive made by itself (a side letter promise) has nobody
  def created_by(task) = (person(task.user_id) || NOT_RECORDED if @staff)

  def response?(task) = (responses.include?(task.id) || task[:response].present? if @staff)

  private

  def people
    @people ||= User.where(id: @tasks.flat_map { |task| [task.assigned_to_id, task.user_id] }.compact.uniq).pluck(:id, :first_name, :last_name).to_h { |id, *names| [id, names.join(" ").squish] }
  end

  def responses
    @responses ||= ActionText::RichText.where(record_type: "Task", name: "response", record_id: @tasks.map(&:id)).where.not(body: [nil, ""]).pluck(:record_id).to_set
  end
end
