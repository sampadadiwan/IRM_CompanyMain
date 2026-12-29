# frozen_string_literal: true

# The Dig deeper / Not now buttons of the deep dive card (add-jarvis-slow-brain, owner decision 2026-12-18). Own offers only: another
# user's offer, or another firm's, reads as not found. Clicking Dig deeper starts the run (limits are checked again under the user's lock).
class JarvisDeepOffersController < ApplicationController
  rescue_from Pundit::NotAuthorizedError do |exception|
    render json: { error: exception.policy.try(:refusal) || "Access Denied" }, status: :forbidden
  end
  rescue_from ActiveRecord::RecordNotFound do
    render json: { error: "Not found" }, status: :not_found
  end

  def approve
    offer = own_offer
    outcome = JarvisDeepDive.approve(offer)
    render json: answer(outcome, outcome.kind == :started ? outcome.record : offer.reload)
  end

  def decline
    offer = own_offer
    outcome = JarvisDeepDive.decline(offer)
    render json: answer(outcome, offer.reload)
  end

  private

  # The signed-in user's own offer, in their own session while the gate is still open
  def own_offer
    offer = JarvisDeepOffer.where(user_id: current_user.id, entity_id: current_user.entity_id).find(params[:id])
    authorize offer.jarvis_session, :route?, policy_class: JarvisSessionPolicy
    offer
  end

  def answer(outcome, record)
    { kind: outcome.kind, message: outcome.message, card_html: JarvisDeepBroadcast.html_for(record), run_id: (record.id if record.is_a?(JarvisDeepRun)) }.compact
  end
end
