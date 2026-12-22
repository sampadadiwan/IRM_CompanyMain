# frozen_string_literal: true

# Confirming a change to a capital distribution that Jarvis proposed. There is no `create` here: a proposal is only ever written by
# Jarvis's tools (DistributionActionPropose), for the signed-in person.
#
#   GET  show      the popup: what will happen, worked out again now
#   GET  options   the WebAuthn request options over this proposal's own challenge (JSON)
#   POST confirm   the passkey answer -> ApprovalConfirmation -> DistributionActionConfirm -> the outcome
#
# A proposal is found in the person's own scope, so anyone else's is "not found".
class DistributionActionProposalsController < ApplicationController
  rescue_from ActiveRecord::RecordNotFound do
    respond_to do |format|
      format.json { render json: { error: "Not found" }, status: :not_found }
      format.any { render plain: "Not found", status: :not_found }
    end
  end

  # Jarvis was switched off, or the person's role changed, while the card was open: said in the popup. The app-wide answer is a redirect to
  # the dashboard, which the popup's request can't show. (X8)
  rescue_from Pundit::NotAuthorizedError do
    sentence = DistributionActionProposalPolicy::NOT_AVAILABLE
    respond_to do |format|
      format.turbo_stream do
        stream = if action_name == "show"
                   turbo_stream.append_all("body", partial: "distribution_action_proposals/modal", locals: { proposal: @proposal, effects: [], problem: sentence, passkey: false })
                 else
                   turbo_stream.update("distribution_action_message", partial: "distribution_action_proposals/refusal", locals: { sentence: })
                 end
        # The popup opens only from a successful answer; a refused confirmation is an error
        render turbo_stream: stream, status: action_name == "show" ? :ok : :forbidden
      end
      format.json { render json: { error: sentence }, status: :forbidden }
      format.any { redirect_to root_path, alert: sentence }
    end
  end

  before_action :set_proposal

  def show
    respond_to do |format|
      format.turbo_stream do
        # Appended to <body>, like the Outbox popup: the Jarvis panel can be open on any page
        render turbo_stream: turbo_stream.append_all("body", partial: "distribution_action_proposals/modal", locals: modal_locals)
      end
      format.html { redirect_to @proposal.capital_distribution || @proposal.fund }
    end
  end

  def options
    return render(json: { error: DistributionActionProposal.words(ApprovalConfirmation::USED) }, status: :unprocessable_content) unless @proposal.proposed?
    return render(json: { error: DistributionActionProposal.words(ApprovalConfirmation::EXPIRED) }, status: :unprocessable_content) if @proposal.expired?
    return render(json: { error: DistributionActionProposal.words(ApprovalConfirmation::NOT_FOUND_METHOD) }, status: :unprocessable_content) unless current_user.webauthn_credentials.exists?

    render json: PasskeyAssertion.options(user: current_user, challenge_bytes: @proposal.challenge_bytes)
  end

  def confirm
    verified = ApprovalConfirmation.call(approval: @proposal, user: current_user, assertion: params[:assertion].presence)
    return refuse(DistributionActionProposal.words(verified.refusal)) unless verified.confirmed?

    outcome = DistributionActionConfirm.call(proposal: @proposal, user: current_user, confirmation: verified, ip: request.remote_ip, user_agent: request.user_agent)
    return refuse(outcome.sentence) unless outcome.ok?

    # An open Jarvis session is TOLD this sentence by the popup's script. URL-encoded: a name may not be ASCII
    response.set_header("X-Distribution-Outcome", ERB::Util.url_encode(outcome.sentence.truncate(500)))
    render turbo_stream: [
      turbo_stream.update("distribution_action_body", partial: "distribution_action_proposals/result", locals: { outcome: }),
      turbo_stream.update("distribution_action_footer", partial: "distribution_action_proposals/done_footer"),
      # Jarvis's own card becomes the outcome (Turbo ignores a target that is not on the page)
      turbo_stream.replace("jarvis_distribution_action_#{@proposal.id}", partial: "jarvis/distribution_action_done", locals: { proposal: @proposal, outcome: })
    ]
  end

  private

  def set_proposal
    @proposal = policy_scope(DistributionActionProposal).find(params[:id])
    authorize @proposal
  end

  # Worked out again when the popup opens. When it can no longer be done, or the figures moved, the popup says so and offers no button
  def modal_locals
    if @proposal.creates?
      draft = DistributionDraft.new(current_user, @proposal.fund, @proposal.options)
      problem = draft.problem
      effects = problem ? [] : draft.effects
      fingerprint = draft.fingerprint unless problem
    elsif (dist = policy_scope(CapitalDistribution).find_by(id: @proposal.capital_distribution_id)).nil?
      problem = "The distribution is no longer available to you."
    else
      plan = DistributionActionPlan.new(current_user, dist, @proposal.options)
      action = plan.action(@proposal.action_key)
      problem = action.reason
      effects = action.effects
      fingerprint = plan.facts.fingerprint(@proposal.action_key) unless problem
    end
    problem ||= DistributionActionConfirm::CHANGED if fingerprint != @proposal.fingerprint
    problem = DistributionActionProposal.words(ApprovalConfirmation::USED) unless @proposal.proposed?
    problem ||= DistributionActionProposal.words(ApprovalConfirmation::EXPIRED) if @proposal.expired?
    { proposal: @proposal, effects: effects.to_a, problem:, passkey: current_user.webauthn_credentials.exists? }
  end

  # Stays in the popup. A proposal that is closed has nothing left to press, so its button goes
  def refuse(sentence)
    @proposal.reload
    streams = [turbo_stream.update("distribution_action_message", partial: "distribution_action_proposals/refusal", locals: { sentence: })]
    streams << turbo_stream.update("distribution_action_footer", partial: "distribution_action_proposals/done_footer") if !@proposal.proposed? || @proposal.expired?
    render turbo_stream: streams, status: :unprocessable_content
  end
end
