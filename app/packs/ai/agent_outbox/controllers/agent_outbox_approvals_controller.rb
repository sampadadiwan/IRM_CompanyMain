# frozen_string_literal: true

# Approve selected drafts: ask (a PROPOSAL, changes nothing), prove it (a passkey or a code), apply (add-jarvis-outbox card ⑤ ⑥ ⑦).
#
#   POST create       the ticked drafts -> a proposal and the popup that spells out what approving does
#   GET  show         the popup of an existing proposal (opened from a Jarvis card)
#   GET  options      the WebAuthn request options for this proposal's own challenge (JSON)
#   POST send_code    "Use a code instead": starts the person's two-factor challenge
#   POST confirm      the assertion or the code -> ApprovalConfirmation -> AgentOutboxConfirm -> the result
#
# A proposal is fetched through the user's own scope, so another person's approval is "not found" (X217). Every refusal says in
# words that nothing was sent.
#
# @see openspec/changes/add-jarvis-outbox/lld.md (Controllers), business-rules.md H212 H213 E237-E247 X215-X222
class AgentOutboxApprovalsController < ApplicationController
  rescue_from ActiveRecord::RecordNotFound do
    respond_to do |format|
      format.json { render json: { error: "Not found" }, status: :not_found }
      format.any { render plain: "Not found", status: :not_found }
    end
  end

  before_action :set_approval, only: %i[show options send_code confirm]

  # POST /agent_outbox_approvals — H212, E237, E241-E243, X216
  def create
    authorize AgentOutboxApproval, :create?
    send_ids, hold_ids = split_decisions
    result = AgentOutboxProposal.call(user: current_user, send_ids:, hold_ids:, discard_ids: Array(params[:discard_ids]), source: "screen")
    return refuse(result.refusal, status: :unprocessable_content) unless result.ok?

    @approval = result.approval
    render_modal(withdrawn: result.withdrawn)
  end

  # GET /agent_outbox_approvals/:id
  def show
    authorize @approval, :show?
    render_modal
  end

  # GET /agent_outbox_approvals/:id/options — the challenge is the approval's own, recomputed from what it stored
  def options
    authorize @approval, :options?
    return render(json: { error: ApprovalConfirmation::USED }, status: :unprocessable_content) unless @approval.proposed? && !@approval.expired?
    return render(json: { error: ApprovalConfirmation::NOT_FOUND_METHOD }, status: :unprocessable_content) unless current_user.webauthn_credentials.exists?

    render json: PasskeyAssertion.options(user: current_user, challenge_bytes: @approval.challenge_bytes)
  end

  # POST /agent_outbox_approvals/:id/send_code — E244, E245
  def send_code
    authorize @approval, :send_code?
    return refuse_in_modal(ApprovalConfirmation::USED) unless @approval.proposed? && !@approval.expired?

    @code_hint =
      case TwoFactorVerifier.start(current_user)
      when :whatsapp_sent then "We sent a code to #{current_user.masked_phone_with_call_code}. Enter it below."
      when :sms_sent then "We texted a code to #{current_user.masked_phone_with_call_code}. Enter it below."
      when :authenticator then "Enter the code from your authenticator app."
      else return refuse_in_modal(ApprovalConfirmation::NOT_FOUND_METHOD)
      end
    render turbo_stream: turbo_stream.update("outbox_approval_code", partial: "agent_outbox_approvals/code_form", locals: { approval: @approval, hint: @code_hint })
  end

  # POST /agent_outbox_approvals/:id/confirm — H212, H213, E238-E240, E244, E247, X215, X218, X219, X221
  def confirm
    authorize @approval, :confirm?
    verified = ApprovalConfirmation.call(approval: @approval, user: current_user, assertion: params[:assertion].presence, code: params[:code])
    return refuse_in_modal(verified.refusal) unless verified.confirmed?

    result = AgentOutboxConfirm.call(approval: @approval, user: current_user, confirmation: verified, ip: request.remote_ip, user_agent: request.user_agent)
    return refuse_in_modal(result.refusal) unless result.ok?

    render_result(result)
  end

  private

  # The list posts the ticked ids; the popup posts one decision per draft ("send" or "hold") when the person changes their mind
  def split_decisions
    decisions = params[:decision].respond_to?(:to_unsafe_h) ? params[:decision].to_unsafe_h : {}
    return [Array(params[:send_ids].presence || params[:ids]), Array(params[:hold_ids])] if decisions.empty?

    [decisions.select { |_id, d| d == "send" }.keys, decisions.select { |_id, d| d == "hold" }.keys]
  end

  def set_approval
    @approval = policy_scope(AgentOutboxApproval).find(params[:id])
  end

  # The popup: what approving does, in the action-summary layout, and how to confirm
  def render_modal(withdrawn: [])
    messages = AgentOutboxMessage.where(entity_id: current_user.entity_id, id: @approval.all_ids).includes(:investor, :fund).order(:id).to_a
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.update("outbox_approval_host", partial: "agent_outbox_approvals/modal",
                                                                         locals: { approval: @approval, messages:, withdrawn:, ways: ApprovalConfirmation.methods_for(current_user) })
      end
      format.html { redirect_to agent_outbox_messages_path }
    end
  end

  def render_result(result)
    @cards = helpers_cards
    gone = result.sent_ids + result.held_ids + result.discarded_ids
    streams = gone.map { |id| turbo_stream.remove("row_agent_outbox_message_#{id}") }
    streams << turbo_stream.replace("outbox_cards", partial: "agent_outbox_messages/cards", locals: { cards: @cards })
    streams << turbo_stream.update("outbox_approval_body", partial: "agent_outbox_approvals/result", locals: { result: })
    streams << turbo_stream.update("outbox_approval_footer", partial: "agent_outbox_approvals/done_footer")
    render turbo_stream: streams
  end

  # The same counts the list's cards show (AgentOutboxMessagesController#card_counts), recounted after the change
  def helpers_cards
    scope = policy_scope(AgentOutboxMessage)
    live = scope.where(status: AgentOutboxMessage::OPEN, expires_at: Time.current..).group(:status).count
    { pending: live["pending"].to_i, held: live["held"].to_i, sent_today: scope.where(status: "sent", sent_at: AgentOutboxLimits.day_start..).count,
      failed: scope.where(status: "failed").count }
  end

  def refuse(sentence, status: :unprocessable_content)
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.update("user_alert", partial: "layouts/alerts", locals: { alert: sentence }), status: }
      format.html { redirect_to agent_outbox_messages_path, alert: sentence, status: :see_other }
      format.any { render plain: sentence, status: }
    end
  end

  # A refusal during confirmation stays in the popup, in words, and says nothing was sent
  def refuse_in_modal(sentence)
    @approval.reload
    render turbo_stream: turbo_stream.update("outbox_approval_message", partial: "agent_outbox_approvals/refusal",
                                                                        locals: { sentence:, closed: !@approval.proposed? }), status: :unprocessable_content
  end

  def deny_access(exception = nil)
    return super if current_user.entity&.permissions&.enable_agent_outbox? && AiSelfGpUser.allowed?(current_user)

    refuse(AiSelfGpUser.allowed?(current_user) ? AgentOutboxMessagePolicy::NOT_AVAILABLE : AgentOutboxMessagePolicy::AS_ANOTHER_USER, status: :forbidden)
  end
end
