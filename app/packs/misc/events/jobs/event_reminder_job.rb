# Emails an event's creator and attendees `reminder_minutes` before it starts. Scheduled by
# Event#schedule_reminder with the start time and reminder setting it was queued for; if the event
# was rescheduled or the reminder changed since, a newer job owns the reminder and this one exits.
class EventReminderJob < ApplicationJob
  queue_as :default

  def perform(event_id, scheduled_start, scheduled_minutes)
    event = Event.find_by(id: event_id)
    return unless event
    return unless event.reminder_minutes == scheduled_minutes && event.start_time.to_i == scheduled_start
    return if event.reminder_sent_at.present? || event.end_time <= Time.zone.now

    # Claim the reminder first, so a retried job never emails twice
    claimed = Event.where(id: event.id, reminder_sent_at: nil).update_all(reminder_sent_at: Time.zone.now)
    return if claimed.zero?

    event.notify(:reminder)
  end
end
