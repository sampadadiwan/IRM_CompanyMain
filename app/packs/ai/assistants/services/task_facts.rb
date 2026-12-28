# frozen_string_literal: true

# What a page of tasks needs beside its own rows, each read once for the whole page: the people, the records they are about, and which have a
# response written on them (never what it says).
class TaskFacts
  NOT_RECORDED = "not recorded"

  # TaskPolicy: staff who are not company admins see their own tasks and those on deals. "Kabir has 2 open" would else be said as if it were all
  OWN_ONLY = "Only the tasks this user may see are read: those assigned to them, and those on deals. Colleagues may have others."

  # @return [String, nil] said beside tasks, a count of them, or none
  def self.limited_to(user) = (OWN_ONLY unless user.support? || user.has_cached_role?(:company_admin) || user.curr_role_investor?)

  # "Does Kabir know?" is asked of the same tasks: never signed in, no email sent and an unread alert is an answer, and none of it is on a task
  # @param tasks [ActiveRecord::Relation] tasks of the one person asked about
  # @return [String, nil] for the firm's own staff only; whether they ever signed in, never when
  def self.does_the_person_know(user, tasks)
    return if user.curr_role_investor?

    person = one_person(user, tasks)
    return unless person

    late = tasks.unscope(:order).delayed.pluck(:id)
    told = Noticed::Notification.joins(:event).where(recipient_type: "User", recipient_id: person.id, noticed_events: { record_type: "Task", record_id: late })
                                .pluck("noticed_events.record_id", :read_at, :email_sent)
    unread = told.select { |_, read_at, _| read_at.nil? }.map(&:first).uniq.size
    alerts = late.any? ? " Of #{late.size} overdue: an alert in CapHive for #{told.map(&:first).uniq.size} (#{unread} unread), an email for #{told.select(&:last).map(&:first).uniq.size}." : ""
    "#{person.full_name} #{person.sign_in_count.to_i.zero? ? 'has never signed in to CapHive' : 'has signed in to CapHive'}.#{alerts}"
  end

  # Nil when the name fits two people, or somebody outside the firm
  def self.one_person(user, tasks)
    ids = tasks.unscope(:order).distinct.limit(2).pluck(:assigned_to_id).compact
    User.find_by(id: ids.first, entity_id: user.entity_id) if ids.one?
  end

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
