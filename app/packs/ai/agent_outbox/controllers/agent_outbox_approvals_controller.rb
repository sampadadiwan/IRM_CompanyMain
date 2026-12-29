# frozen_string_literal: true

# Approve selected drafts: ask (a PROPOSAL, changes nothing), prove it (a passkey — only a passkey since 2026-12-18), apply (add-jarvis-outbox card ⑤ ⑥ ⑦).
#
#   POST create       the ticked drafts -> a proposal and the popup that spells out what approving does
#   GET  show         the popup of an existing proposal (opened from a Jarvis card)
#   GET  options      the WebAuthn request options for this proposal's own challenge (JSON)
#   POST confirm      the passkey assertion -> ApprovalConfirmation -> AgentOutboxConfirm -> the result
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

  before_action :set_approval, only: %i[show options confirm]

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

  # POST /agent_outbox_approvals/:id/confirm — H212, H213, E238-E240, E247, X215, X218, X219
  def confirm
    authorize @approval, :confirm?
    verified = ApprovalConfirmation.call(approval: @approval, user: current_user, assertion: params[:assertion].presence)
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
    messages = AgentOutboxKinds.with_records(AgentOutboxMessage.where(entity_id: current_user.entity_id, id: @approval.all_ids).includes(:investor, :fund).order(:id).to_a)
    respond_to do |format|
      format.turbo_stream do
        # Appended to <body> on any page (the Outbox list, a draft's page, the Jarvis panel anywhere): no host element is needed. A host
        # div in the Jarvis panel broke the Support Assistant's Escape-then-S reopen (anywhere.feature E53, 2026-12-18); the popup's
        # controller removes an older copy itself.
        render turbo_stream: turbo_stream.append_all("body", partial: "agent_outbox_approvals/modal",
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
    # Jarvis' own Approve card (a no-op anywhere else: Turbo ignores a missing target) turns into the outcome
    streams << turbo_stream.replace("jarvis_outbox_approval_#{@approval.id}", partial: "jarvis/outbox_approval_done", locals: { approval: @approval, sentence: result.sentence })
    # Phase 6 (D39): the browser hands this to an open Jarvis session so it is TOLD what happened. A header, not markup: it must reach the
    # panel's script whichever page the popup was on. URL-encoded (names may not be ASCII); only Jarvis's speech depends on it, never a record.
    response.set_header("X-Outbox-Outcome", ERB::Util.url_encode(outcome_text(result, gone)))
    render turbo_stream: streams
  end

  # What a Jarvis session is told after a confirmation: plain facts and names, no ids, no email content (D39)
  def outcome_text(result, ids)
    names = AgentOutboxMessage.where(entity_id: current_user.entity_id, id: ids).includes(:investor).to_h { |m| [m.id, m.investor.investor_name] }
    list = ->(group) { group.filter_map { |id| names[id] }.to_sentence }
    parts = ["#{result.sent_ids.size} approved and now being sent#{" (#{list.call(result.sent_ids)})" if result.sent_ids.any?}",
             "#{result.held_ids.size} held#{" (#{list.call(result.held_ids)})" if result.held_ids.any?}",
             "#{result.discarded_ids.size} discarded", "#{result.skipped.to_a.size} not sent"]
    text = "Outbox: #{parts.join(', ')}."
    text += " Not sent: #{result.skipped.map { |s| "#{s[:name]} (#{s[:reason]})" }.to_sentence}." if result.skipped.to_a.any?
    "#{text} Say it was approved and queued; it is only sent once the Outbox shows sent.".truncate(1500)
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
