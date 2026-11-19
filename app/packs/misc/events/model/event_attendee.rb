# A user invited to an Event. Each new attendee (other than the event's creator) gets an invitation
# email; all attendees get the event's reminder (Event#reminder_minutes).
class EventAttendee < ApplicationRecord
  belongs_to :event
  belongs_to :user

  validates :user_id, uniqueness: { scope: :event_id }

  after_create_commit :send_invitation, unless: -> { user_id == event.user_id }

  private

  def send_invitation
    event.notify(:invitation, [user])
  end
end
