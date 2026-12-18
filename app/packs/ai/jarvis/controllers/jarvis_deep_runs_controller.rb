# frozen_string_literal: true

# The deep dive's own record for its owner (add-jarvis-slow-brain ④). Phase 3 holds Cancel; the Ready answers list, the card and
# "delivered" arrive in phase 5. Runs load through the policy scope: someone else's run is not found.
class JarvisDeepRunsController < ApplicationController
  rescue_from Pundit::NotAuthorizedError do
    render json: { error: "Access Denied" }, status: :forbidden
  end
  rescue_from ActiveRecord::RecordNotFound do
    render json: { error: "Not found" }, status: :not_found
  end

  # The Cancel button: the job sees the flag between steps and stops; a run no job has claimed yet ends at once
  def cancel
    run = policy_scope(JarvisDeepRun).find(params[:id])
    authorize run
    outcome = JarvisDeepDive.cancel(user: current_user, run: run)
    run.reload
    render json: { kind: outcome.kind, message: outcome.message, card_html: JarvisDeepBroadcast.html_for(run) }
  end
end
