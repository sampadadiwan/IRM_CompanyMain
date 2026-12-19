# frozen_string_literal: true

# One tool call relayed by the browser while Jarvis talks (POST /jarvis_sessions/:jarvis_session_id/tool_calls). The browser
# is untrusted: the session must be the signed-in user's own, open, and the gate must still be on; the tool is looked up by
# name in the user's allowed list and run as the user. Refusals (limits, tool not allowed, no access) are 200 answers with
# the words for Gemini to hear; only a missing, ended or expired session is an HTTP error.
#
# @see openspec/changes/add-jarvis-voice-spike/design.md (card ④ Lookup runner)
class JarvisToolCallsController < ApplicationController
  CALL_REF = /\A[\w\-.:]{1,64}\z/

  rescue_from Pundit::NotAuthorizedError do |exception|
    render json: { error: exception.policy.try(:refusal) || "Access Denied" }, status: :forbidden
  end
  rescue_from ActiveRecord::RecordNotFound do
    render json: { error: "Not found" }, status: :not_found
  end

  def create
    # X7, X10 — only the user's own session of their own firm; anything else reads as not found
    session = policy_scope(JarvisSession).find(params[:jarvis_session_id])
    # Asked before the session's state, so a firm that switched Jarvis off mid-sitting gets its refusal, and every path is authorized
    authorize session, :create?
    # E3, X8 — ended or past its 15 minutes: gone
    return render(json: { error: JarvisSessionsController::SESSION_ENDED }, status: :gone) unless session.open?

    return head(:unprocessable_content) unless call_params[:call_ref].to_s.match?(CALL_REF) && call_params[:name].present?

    result = JarvisToolRunner.call(session: session, call_ref: call_params[:call_ref], name: call_params[:name],
                                   args: call_params[:args] || {}, turn_seq: call_params[:turn_seq])
    render json: { for_model: result.for_model, screen_html: result.screen_html, slot: result.slot, replace_chart: result.replace_chart,
                   navigate: result.navigate, navigate_label: result.navigate_label, highlight: result.highlight }.compact, status: :ok
  end

  private

  # entity_id, user_id and anything else the browser adds are not permitted and so ignored (X15); args is the tool's own
  # arguments, checked against its ontology by the tool
  def call_params
    @call_params ||= params.permit(:call_ref, :name, :turn_seq, args: {})
  end
end
