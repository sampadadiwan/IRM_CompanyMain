# frozen_string_literal: true

# The briefing card on the Jarvis panel (add-jarvis-wow card ③, D62, D63): what CapHive noticed since this user last heard a briefing,
# only what they may open. Nothing is spoken here: the card is silent until Brief me.
#
#   GET  /jarvis_briefing           show     H405, E411-E416, X404  (card HTML, or 204 when there is nothing)
#   POST /jarvis_briefing/dismiss   dismiss  H407, X403             (marks the card heard; 204)
class JarvisBriefingsController < ApplicationController
  rescue_from Pundit::NotAuthorizedError do |exception|
    render json: { error: exception.policy.try(:refusal) || "Access Denied" }, status: :forbidden
  end
  rescue_from ActiveRecord::RecordNotFound do
    render json: { error: "Not found" }, status: :not_found
  end

  def show
    authorize JarvisSession, :new?
    @briefing = JarvisBriefingInbox.for(current_user)
    return head :no_content if @briefing[:items].empty?

    render partial: "jarvis/briefing_card", locals: { briefing: @briefing }, formats: [:html]
  end

  # X403 — the session must be the user's own (another's reads as not found). With no session at all (the card was shown before Jarvis
  # started) the marker rides on an ended placeholder sitting. `through` outside [marker, now] is refused, so it cannot hide later events.
  def dismiss
    authorize JarvisSession, :new?
    session = params[:session_id].present? ? policy_scope(JarvisSession).find(params[:session_id]) : latest_or_placeholder
    JarvisBriefingInbox.mark_heard(session, parse_through)
    head :no_content
  rescue ArgumentError
    render json: { error: "That time is not valid for this briefing." }, status: :unprocessable_content
  end

  private

  def parse_through
    Time.zone.iso8601(params[:through].to_s)
  rescue ArgumentError
    nil
  end

  def latest_or_placeholder
    policy_scope(JarvisSession).order(:id).last || placeholder_session
  end

  def placeholder_session
    allowance = JarvisLimits.for(current_user.entity)
    JarvisSession.create!(entity: current_user.entity, user: current_user, status: "ended", ended_at: Time.current, expires_at: Time.current,
                          live_model: "briefing-marker", lookup_limit: allowance.lookups_per_session, minute_limit: allowance.lookups_per_minute)
  end
end
