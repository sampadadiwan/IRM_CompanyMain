# frozen_string_literal: true

# The tasks that come round by themselves (list_tasks, repeating): what each is, how often, when next and whose. Read from the repeat settings, not
# from the tasks: RecurringTaskGeneratorJob makes the tasks a few months ahead, so a new one may have none yet.
#
# Who sees which follows TaskPolicy::Scope: a company admin all of the firm's, other staff their own and those on deals, an investor none.
class RepeatingTasks
  MAX = 100
  DEALS = %w[Deal DealInvestor].freeze
  # The period each word stands for, one at a time and several
  EVERY = { "DAILY" => %w[day days], "WEEKLY" => %w[week weeks], "MONTHLY" => %w[month months], "QUARTERLY" => %w[quarter quarters], "YEARLY" => %w[year years] }.freeze
  NOTE = "A task that is not here does not repeat by itself, whatever its words say."

  # What RecordNames needs of a row
  About = Struct.new(:owner_type, :owner_id)

  def initialize(user) = @user = user

  # @return [Hash]
  def call
    return { rows: [], note: "What repeats is for the firm's own team." } if @user.curr_role_investor? || @user.investor_advisor?

    { rows: rules.map { |rule| row(rule) }, note: [(TaskFacts::OWN_ONLY unless whole_firm?), ("Only the first #{MAX} are listed." if @cut), NOTE].compact.join(" ") }
  end

  private

  def whole_firm? = @user.support? || @user.has_cached_role?(:company_admin)

  def rules
    @rules ||= begin
      running = TaskRecurrenceRule.where(entity_id: @user.entity_id).where("end_date IS NULL OR end_date >= ?", Time.zone.today.beginning_of_day).order(:start_date, :id)
      # Whose it is and what it is on are inside the setting, so they are looked at here and not in SQL
      seen = running.limit(MAX * 5).select { |rule| whole_firm? || rule.task_template_payload["assigned_to_id"].to_i == @user.id || DEALS.include?(rule.task_template_payload["owner_type"]) }
      @cut = seen.size > MAX
      seen.first(MAX)
    end
  end

  def row(rule)
    task = rule.task_template_payload
    { details: ApplicationController.helpers.strip_tags(task["details"].to_s).squish.truncate(300, omission: "…").presence || task["title"], kind: kind(task), category: task["category"], repeats: words(rule.rrule), next_due_on: next_due(rule),
      ends_on: rule.end_date&.to_date, assigned_to: people[task["assigned_to_id"].to_i], tasks_made_so_far: made.fetch(rule.id, 0), reminder_days_before: reminder(rule), **names.for(abouts[rule.id]) }.compact
  end

  # A term of a side letter makes tasks when it falls due. The firm did not set up a repeating task itself: say which of the two it is
  def kind(task) = task["owner_type"] == "SideLetterObligation" ? "a side letter term that makes a task each time it falls due" : "a repeating task"

  # "FREQ=QUARTERLY;BYMONTHDAY=15" => "every quarter, on day 15 of the month". The day is said only as it is stored
  def words(rrule)
    parts = rrule.to_s.split(";").to_h { |part| part.include?("=") ? part.split("=", 2) : ["FREQ", part] }
    one, several = EVERY.fetch(parts["FREQ"].to_s.upcase) { return rrule }
    every = parts["INTERVAL"].to_i > 1 ? "every #{parts['INTERVAL'].to_i} #{several}" : "every #{one}"
    parts["BYMONTHDAY"].present? ? "#{every}, on day #{parts['BYMONTHDAY']} of the month" : every
  end

  # The first task still to do; before any is made, the day the series starts. Nil when neither says, never worked out
  def next_due(rule) = open_dates[rule.id]&.to_date || (rule.start_date.to_date if rule.start_date.to_date >= Time.zone.today)

  # Only a side letter promise has one; the record is already loaded for its name
  def reminder(rule) = names.owner_of(abouts[rule.id]).try(:reminder_days_before)

  # Each of these is one query for all the rules
  def open_dates = @open_dates ||= tasks.incomplete.where(due_date: Time.zone.today..).group(:task_recurrence_rule_id).minimum(:due_date)
  def made = @made ||= tasks.group(:task_recurrence_rule_id).count
  def tasks = Task.where(task_recurrence_rule_id: rules.map(&:id)).unscope(:order)

  def people
    @people ||= User.where(id: rules.filter_map { |rule| rule.task_template_payload["assigned_to_id"] }.uniq).pluck(:id, :first_name, :last_name).to_h { |id, *names| [id, names.join(" ").squish] }
  end

  def abouts = @abouts ||= rules.to_h { |rule| [rule.id, About.new(*rule.task_template_payload.values_at("owner_type", "owner_id").map(&:presence))] }
  def names = @names ||= RecordNames.new(abouts.values)
end
