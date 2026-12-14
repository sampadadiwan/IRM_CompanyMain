# Personal calendar subscription for fund events, so they show up in Outlook / Google / Apple
# Calendar next to everything else the user has.
#
#   GET   /calendar_feed            popup with the user's private URL (+ how to subscribe)
#   PATCH /calendar_feed            reset the URL (revokes every calendar using the old one)
#   GET   /calendar_feed/:token.ics the feed itself - no session (calendar apps can't log in), so
#                                   the unguessable token is the credential
#
# The feed holds events attached to funds and the fund deadlines (capital call due dates,
# distribution dates) the token's user can see, from 60 days back to a year ahead - read through
# that user's own Pundit scopes, exactly as the calendar page would show them.
class EventFeedsController < ApplicationController
  layout -> { turbo_frame_request? ? false : "modernize" }

  skip_before_action :authenticate_user!, only: :feed
  skip_before_action :set_current_entity, only: :feed, raise: false
  skip_after_action :verify_authorized, only: :feed

  PAST = 60.days
  AHEAD = 365.days
  MAX_EVENTS = 1000

  def show
    authorize_calendar_user
    @feed_url = feed_url_for(current_user)
    @reset = params[:reset].present?
  end

  # Redirects back to the popup (inside the popup's frame) so it shows the new URL
  def update
    authorize_calendar_user
    current_user.regenerate_calendar_feed_token
    redirect_to calendar_feed_path(reset: 1), status: :see_other
  end

  def feed
    user = User.find_by(calendar_feed_token: params[:token]) if params[:token].to_s.length >= 24
    return head(:not_found) unless user&.active? && user.active_for_authentication?

    from = Time.zone.now - PAST
    to = Time.zone.now + AHEAD
    events = Pundit.policy_scope!(user, Event).where(entity_id: user.entity_id, owner_type: "Fund")
                   .overlapping(from, to).includes(:owner).order(:start_time).limit(MAX_EVENTS)
    deadlines = FundDeadlines.new(user).between(from.to_date, to.to_date)

    ics = EventIcs.new(events, deadlines:, name: t("events.feed.calendar_name", entity: user.entity.name),
                               url_for: ->(item) { item.is_a?(Event) ? event_url(item) : helpers.fund_deadline_url(item) }).to_s
    send_data ics, type: "text/calendar; charset=utf-8", disposition: "inline", filename: "caphive-fund-events.ics"
  end

  private

  # Anyone who can use the events calendar in their own entity
  def authorize_calendar_user
    authorize Event.new(entity_id: current_user.entity_id), :index?
  end

  # The first view creates the user's token - a write inside a GET, which runs on the read-only
  # connection here, so it is made explicitly on the writer
  def feed_url_for(user)
    token = user.calendar_feed_token.presence ||
            ActiveRecord::Base.connected_to(role: :writing) { user.calendar_feed_token! }
    calendar_feed_ics_url(token:, format: :ics)
  end
end
