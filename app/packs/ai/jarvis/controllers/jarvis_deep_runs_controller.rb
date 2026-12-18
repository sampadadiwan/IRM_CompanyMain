# frozen_string_literal: true

# The deep dive's own record for its owner (add-jarvis-slow-brain ④, ⑧): Cancel, the Ready answers list, one answer's card and the
# "delivered" mark. Runs load through the policy scope: someone else's run is not found. index and show only read (GET is read-only).
class JarvisDeepRunsController < ApplicationController
  rescue_from Pundit::NotAuthorizedError do
    render json: { error: "Access Denied" }, status: :forbidden
  end
  rescue_from ActiveRecord::RecordNotFound do
    render json: { error: "Not found" }, status: :not_found
  end

  # Ready answers: the newest 20 within 7 days that the user has not opened (D46). One query for the list; the badge's count is the
  # panel's own.
  def index
    authorize JarvisDeepRun
    runs = policy_scope(JarvisDeepDelivery.ready_list(current_user)).to_a
    render json: { count: runs.size, html: render_to_string(partial: "jarvis/ready_answers", formats: [:html], locals: { runs: runs }) }
  end

  # One finished answer's card, for the Ready answers pane. Opening is not marking: the panel PATCHes delivered once it shows the card.
  def show
    run = policy_scope(JarvisDeepRun).find(params[:id])
    authorize run
    return render(json: { error: "Not finished" }, status: :unprocessable_entity) unless JarvisDeepDelivery.finished?(run)

    render json: { card_html: JarvisDeepDelivery.card_html(run, dom_id: "jarvis_ready_run_#{run.id}", live: false), spoken: JarvisDeepDelivery.script_for(run) }
  end

  # The user has seen the answer: the badge goes down. Idempotent (the first mark stays).
  def delivered
    run = policy_scope(JarvisDeepRun).find(params[:id])
    authorize run
    run.deliver!
    JarvisDeepDelivery.broadcast_ready_count(current_user)
    render json: { count: JarvisDeepRun.ready_count_for(current_user) }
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
