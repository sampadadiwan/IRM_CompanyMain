# frozen_string_literal: true

# The browser's report of one turn: what Jarvis heard and said, and how long it took (POST /jarvis_sessions/:id/turns).
# The text is client-reported and may be forged (design R6): it is stored for review and never decides which lookups
# are linked to the turn; those are the server's own rows for the same session and turn number (D6, E10). A report sent
# twice is stored once (E13). Accepted for an open session, and for one that ended within the last minute (the last turn
# is reported as the sitting closes).
#
# @see openspec/changes/add-jarvis-voice-spike/design.md (card ⑦ Turn record and score report)
class JarvisTurnsController < ApplicationController
  GRACE = 1.minute

  rescue_from Pundit::NotAuthorizedError do |exception|
    render json: { error: exception.policy.try(:refusal) || "Access Denied" }, status: :forbidden
  end
  rescue_from ActiveRecord::RecordNotFound do
    render json: { error: "Not found" }, status: :not_found
  end

  def create
    session = policy_scope(JarvisSession).find(params[:jarvis_session_id])
    authorize session, :create?
    return render(json: { error: JarvisSessionsController::SESSION_ENDED }, status: :gone) unless reportable?(session)

    # E13 — a retried report: still one row
    return head(:ok) if JarvisTurn.exists?(jarvis_session_id: session.id, turn_seq: turn_params[:turn_seq])

    turn = JarvisTurn.new(turn_params.merge(jarvis_session: session, entity_id: session.entity_id, user_id: session.user_id))
    return render(json: { error: turn.errors.full_messages.to_sentence }, status: :unprocessable_content) unless turn.valid?

    turn.figure_check = JarvisFigureCheck.call(turn)
    turn.save!
    render json: { id: turn.id, figure_check: turn.figure_check }, status: :created
  rescue ActiveRecord::RecordNotUnique
    # Two reports of one turn raced: the first stored it
    head :ok
  end

  private

  # @return [Boolean] open, or ended / expired no more than a minute ago
  def reportable?(session)
    session.open? || [session.ended_at, session.expires_at].compact.max > GRACE.ago
  end

  # entity_id, user_id, figure_check and the browser's own list of lookups are not permitted, so they are ignored
  def turn_params
    @turn_params ||= params.permit(:turn_seq, :heard_text, :spoken_text, :first_word_ms, :total_ms)
  end
end
