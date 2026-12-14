# Event invitation and reminder emails (sent through EventNotifier). Both attach the event as an
# .ics file so it can be added to Outlook / Google / Apple calendars in one click.
class EventsMailer < ApplicationMailer
  helper ApplicationHelper

  before_action :set_event

  def invitation
    attach_ics
    send_mail(subject: "Invitation: #{@event.title}")
  end

  def reminder
    attach_ics
    send_mail(subject: "Reminder: #{@event.title}")
  end

  private

  def set_event
    @event = Event.find(params[:event_id])
  end

  def attach_ics
    attachments["#{@event.title.parameterize.presence || 'event'}.ics"] = {
      mime_type: "text/calendar", content: EventIcs.new([@event]).to_s
    }
  end
end
