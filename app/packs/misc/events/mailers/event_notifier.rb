# Emails about an Event: `kind: "invitation"` when a user is added as an attendee
# (EventAttendee#send_invitation), `kind: "reminder"` from EventReminderJob.
class EventNotifier < BaseNotifier
  required_param :entity_id
  required_param :kind

  def mailer_name(_notification = nil)
    EventsMailer
  end

  def email_method(_notification = nil)
    params[:kind] == "reminder" ? :reminder : :invitation
  end

  def email_data(notification)
    {
      notification_id: notification.id,
      user_id: notification.recipient_id,
      event_id: record&.id,
      entity_id: params[:entity_id] || record&.entity_id
    }
  end

  notification_methods do
    def message
      event = record
      return "Event" unless event

      prefix = params[:kind] == "reminder" ? "Reminder" : "Invitation"
      "#{prefix}: #{event.title}"
    end

    def custom_notification
      nil
    end

    def url
      event_path(id: record.id, sub_domain: record.entity.sub_domain)
    end
  end
end
