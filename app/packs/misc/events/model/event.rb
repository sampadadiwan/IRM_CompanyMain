# A calendar entry attached to any record (a Deal, Fund, Investor... or the Entity itself, for the
# entity-wide calendar). Rendered by EventCalendar in month / week / day views.
#
# The form edits start/end as separate date + clock fields (the date half uses the locale-aware
# LocaleDateFormBuilder#date_field); before_validation assembles them into start_time / end_time.
# An all-day event spans start_date 00:00 .. end_date 23:59:59.
class Event < ApplicationRecord
  belongs_to :owner, polymorphic: true
  belongs_to :user
  belongs_to :entity
  # Follow-up tasks for this event (opt-in on create via create_follow_up_task)
  has_many :tasks, as: :owner, dependent: :destroy
  has_many :event_attendees, dependent: :destroy
  has_many :attendees, through: :event_attendees, source: :user

  # Minutes before the start at which attendees are emailed; nil = no reminder
  REMINDER_MINUTES = [0, 15, 30, 60, 120, 1440].freeze
  # Quick end-time buttons on the form, in minutes after the start
  DURATION_PRESETS = [30, 60, 120].freeze
  # Where an event was created from (events.source) - which entry points people actually use
  SOURCES = %w[calendar fund_page fund_actions breadcrumb capital_call capital_distribution
               side_letter_obligation compliance_duty compliance_register_item slack quick_capture].freeze

  # Form-only: tick to create a task due on the event's end date
  attribute :create_follow_up_task, :boolean, default: false
  attr_writer :start_date, :start_clock, :end_date, :end_clock

  validates :title, presence: true, length: { maximum: 100 }
  validates :start_time, :end_time, presence: true
  validates :reminder_minutes, inclusion: { in: REMINDER_MINUTES }, allow_nil: true
  validates :source, inclusion: { in: SOURCES }, allow_nil: true
  validate :end_not_before_start

  before_validation :assemble_times
  # A rescheduled event (or a changed reminder) gets a fresh reminder
  before_save :clear_reminder_sent, if: -> { will_save_change_to_start_time? || will_save_change_to_reminder_minutes? }
  after_create_commit :create_task, if: :create_follow_up_task
  after_update_commit :sync_tasks, if: -> { saved_change_to_title? || saved_change_to_end_time? }
  after_commit :schedule_reminder, on: %i[create update]

  # Still running or yet to start - an event in progress stays on the dashboard until it ends
  scope :upcoming_events, -> { where(end_time: Time.zone.now..) }
  # Events that overlap [from, to): starting before `to` and ending at/after `from`. Uses the
  # [entity_id, start_time] / [owner, start_time] indexes, unlike DATE(start_time) comparisons.
  scope :overlapping, ->(from, to) { where(start_time: ...to, end_time: from..) }
  # Events the user created or was invited to
  scope :involving, lambda { |user|
    where(user_id: user.id).or(where(id: EventAttendee.where(user_id: user.id).select(:event_id)))
  }

  def self.ransackable_attributes(_auth_object = nil)
    %w[all_day end_time owner_type start_time title user_id]
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[attendees owner tasks user]
  end

  def to_s
    "#{title} (#{I18n.l(start_time, format: all_day ? :long : :abbr_date_time)})"
  end

  # Form readers fall back to the stored times, so edit forms come pre-filled
  def start_date
    parse_form_date(@start_date) || start_time&.to_date
  end

  def end_date
    parse_form_date(@end_date) || end_time&.to_date
  end

  def start_clock
    @start_clock.presence || start_time&.strftime("%H:%M")
  end

  def end_clock
    @end_clock.presence || end_time&.strftime("%H:%M")
  end

  def duration_minutes
    return 0 unless start_time && end_time

    ((end_time - start_time) / 60).round
  end

  def multi_day?
    start_time.to_date != end_time.to_date
  end

  def occurs_on?(day)
    day.between?(start_time.to_date, end_time.to_date)
  end

  # Moves the event so it starts on `date` (and at `hour`, when given), keeping its duration.
  # Without an hour - a drop on a month cell - the time of day is kept.
  def move_to(date, hour: nil)
    duration = end_time - start_time
    new_start = if all_day || hour.nil?
                  start_time.change(year: date.year, month: date.month, day: date.day)
                else
                  start_time.change(year: date.year, month: date.month, day: date.day, hour:, min: 0)
                end
    self.start_time = new_start
    self.end_time = new_start + duration
    save
  end

  def reminder_at
    start_time - reminder_minutes.minutes if reminder_minutes && start_time
  end

  # The creator plus everyone invited
  def notification_recipients
    ([user] + attendees.to_a).compact.uniq
  end

  def notify(kind, recipients = notification_recipients)
    recipients.each do |recipient|
      EventNotifier.with(record: self, entity_id:, kind: kind.to_s).deliver_later(recipient)
    end
  end

  def create_task
    Task.create!(details: title, entity_id:, for_entity_id: entity_id, owner: self, due_date: end_time.to_date, user_id:)
  end

  private

  def parse_form_date(value)
    return nil if value.blank?
    return value.to_date if value.respond_to?(:to_date) && !value.is_a?(String)

    # The date field submits ISO (its hidden input); fall back to the locale's display format
    begin
      Date.iso8601(value.to_s)
    rescue Date::Error
      Date.local_parse(value.to_s)
    end
  rescue StandardError
    nil
  end

  def assemble_times
    return if @start_date.nil? && @end_date.nil? && @start_clock.nil? && @end_clock.nil?

    sd = start_date
    ed = end_date || sd
    if all_day
      self.start_time = sd&.in_time_zone&.beginning_of_day
      self.end_time = ed&.in_time_zone&.end_of_day
    else
      self.start_time = combine(sd, start_clock)
      self.end_time = combine(ed, end_clock)
    end
    # Consumed: later saves (move_to, a second update) must not re-apply these form values
    @start_date = @end_date = @start_clock = @end_clock = nil
  end

  def combine(date, clock)
    return nil unless date

    Time.zone.parse("#{date.iso8601} #{clock.presence || '00:00'}")
  end

  def end_not_before_start
    return unless start_time && end_time && end_time < start_time

    errors.add(:end_time, :must_not_be_before_start, message: I18n.t("events.errors.end_before_start"))
  end

  def clear_reminder_sent
    self.reminder_sent_at = nil
  end

  # Tasks made from the event follow its title and end date - unless someone already rewrote the task
  def sync_tasks
    old_title = saved_change_to_title? ? title_before_last_save : title
    tasks.where(completed: false).find_each do |task|
      attrs = { due_date: end_time.to_date }
      attrs[:details] = title if task.details.to_plain_text.strip == old_title.to_s.strip
      # A silent follow-along, not news - don't email the task's owner about it
      task.send_notification_flag = false
      task.update(attrs)
    end
  end

  # One job per (start_time, reminder_minutes) pair; EventReminderJob drops itself if either has
  # changed since, so a rescheduled event never sends the stale reminder.
  def schedule_reminder
    return unless reminder_minutes
    return unless previously_new_record? || saved_change_to_start_time? || saved_change_to_reminder_minutes?
    return if end_time <= Time.zone.now

    run_at = [reminder_at, Time.zone.now].max
    EventReminderJob.set(wait_until: run_at).perform_later(id, start_time.to_i, reminder_minutes)
  end
end
