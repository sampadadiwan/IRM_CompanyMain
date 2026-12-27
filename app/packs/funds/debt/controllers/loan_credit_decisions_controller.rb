# ⑤ The one popup for every credit decision: ask for it (new, create), then review it and approve, reject, dismiss, take
# back or undo. Loads into loan_credit_decision_frame from the loan page or the Credit screen. Access is
# LoanCreditDecisionPolicy; whether the decision is still open is LoanCreditDecider, which answers in words.
# Worked examples H48, H49, H54–H57, E49, X35, X36 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanCreditDecisionsController < ApplicationController
  include LoanContext

  PERMITTED = %i[effective_on until_on amount recovery_pct reason loan_covenant_test_id].freeze
  # What happened, in the green bar
  NOTICES = { "approve" => "approved", "reject" => "rejected", "dismiss" => "dismissed", "withdraw" => "withdrawn", "undo" => "undone" }.freeze

  before_action :load_loan, only: %i[new create]
  before_action :load_restructure, only: %i[new create]
  before_action :load_decision, only: %i[review approve reject dismiss withdraw undo]
  after_action :verify_authorized

  # Asked again with the figures typed so far, it shows what they would do. Saves nothing
  def new
    @decision = preview
    @waiting = waiting
  end

  def create
    result = if @again&.requested? then LoanCreditDecider.resend(@again, user: current_user, attrs:)
             else LoanCreditDecider.request(@loan, kind: @kind, user: current_user, attrs:, decision: @suggestion)
             end
    if result.ok?
      now = result.decision.approved?
      return redirect_to(return_path, notice: now ? "The loan #{helpers.strip_tags(helpers.loan_status_phrase(@loan.reload)).sub(/\Ais/, 'is now')}." : "#{result.decision.label} sent for approval.")
    end

    # Drawn from what is saved now and what was typed, never from the refused row
    refuse("loan_credit_decision_form", "form", { loan: @loan, decision: preview, suggestion: @suggestion, return_to: @return_to, again: @again, errors: result.errors }, result)
  end

  def review; end

  def approve = act
  def reject = act
  def dismiss = act
  def withdraw = act
  def undo = act

  private

  def load_loan
    @loan = policy_scope(Loan).find(params[:loan_id])
    @fund = @loan.fund
    @kind = params[:kind].presence_in(LoanCreditDecision::KINDS) || raise(ActiveRecord::RecordNotFound)
    @return_to = params[:return_to].presence_in(%w[credit])
    authorize LoanCreditDecision.new(loan: @loan, entity_id: @loan.entity_id, kind: @kind), :create?
    # Only this loan's own, and only of this kind
    @suggestion = @loan.loan_credit_decisions.find_by(id: params[:decision_id], kind: @kind, status: "suggested") if params[:decision_id].present?
  end

  # Restructure starts by asking what was agreed. "terms" is the fourth answer, and has its own popup
  def load_restructure
    return unless @kind == "restructure"

    # Only one's own request, and only one that is over or still waiting: its answers fill the popup in
    @again = @loan.loan_credit_decisions.find_by(id: params[:again_id], kind: @kind, requested_by_id: current_user.id, status: %w[requested rejected withdrawn]) if params[:again_id].present?
    @choice = params[:choice].presence_in([*LoanCreditDecision::CHOICES.keys, "terms"]) || @again&.choice
  end

  def load_decision
    @decision = policy_scope(LoanCreditDecision).find(params[:id])
    @loan = @decision.loan
    @fund = @loan.fund
    @return_to = params[:return_to].presence_in(%w[credit])
    authorize @decision, action_name == "review" ? :show? : :"#{action_name}?"
  end

  def act
    result = LoanCreditDecider.public_send(action_name, @decision, user: current_user, note: params[:decision_note])
    return redirect_to(return_path, notice: "#{result.decision.label} #{NOTICES.fetch(action_name)}.") if result.ok?

    # E-A: an approval tried on old figures. Told after the refused approval has let go of its locks
    LoanRestructureSnapshot.tell(@loan) if action_name == "approve" && @decision.restructure?
    # As it is now: someone else may have decided it
    @decision = LoanCreditDecision.find(@decision.id)
    refuse("loan_credit_review", "review", { loan: @loan, decision: @decision, return_to: @return_to, note: params[:decision_note], errors: result.errors }, result)
  end

  def preview
    decision = LoanCreditDecider.preview(@loan, kind: @kind, attrs:, decision: @suggestion).decision
    # X-Q: another fund is named only to someone who can see it, so the popup must know who is looking
    decision.requested_by ||= current_user if decision.restructure? && decision.new_record?
    decision
  end

  # A request of this kind that is still open. For a waiver, of the same result
  def waiting
    return if @again&.requested?

    LoanCreditDecision.find_by(open_key: LoanCreditDecision.key_for(@loan.id, @kind, @decision.loan_covenant_test_id), status: "requested")
  end

  # Form text → what LoanCreditDecider takes; only what was sent, so a suggestion keeps the rest
  def attrs
    sent = params.fetch(:loan_credit_decision, {}).permit(PERMITTED).to_h.symbolize_keys
    # The waiver link names the result in its address
    sent[:loan_covenant_test_id] ||= params[:loan_covenant_test_id] if params[:loan_covenant_test_id].present?
    amount = sent.delete(:amount) if (typed = sent.key?(:amount))
    values = sent.to_h { |field, text| [field, convert(field, text)] }
    # Empty is not zero: a loan can be worth nothing, but someone has to say so
    values[:amount_cents] = LoanTerms.number(amount)&.*(100)&.round if typed
    @kind == "restructure" ? restructure_attrs.merge(values) : values
  end

  # Its own fields, by name: figures and snapshots are never read from a request
  def restructure_attrs
    sent = params.fetch(:loan_credit_decision, {}).permit(*LoanRestructureInputs::FIELDS, due_ids: []).to_h
    LoanRestructureInputs.call(@loan, sent, again: @again, choice: @choice)
  end

  def convert(field, text)
    case field
    when :effective_on, :until_on then LoanTerms.date(text)
    when :recovery_pct then LoanTerms.number(text)
    when :loan_covenant_test_id
      # A result of this loan, or none
      LoanCovenantTest.joins(:loan_covenant).where(loan_covenants: { loan_id: @loan.id }).find_by(id: text)&.id
    else text.to_s.strip
    end
  end

  # The screen the popup was opened from
  def return_path = @return_to == "credit" ? fund_loan_credit_path(@fund) : loan_path(@loan, tab: "credit-tab")

  # The popup drawn again with the reasons
  def refuse(id, partial, locals, result)
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.replace(id, partial: "loan_credit_decisions/#{partial}", locals:), status: :unprocessable_content }
      format.html { redirect_to return_path, alert: result.error }
    end
  end
end
