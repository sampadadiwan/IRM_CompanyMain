# ⑤ Add a covenant to a loan, edit it, and stop testing it. The form loads into loan_covenant_frame (loan_covenants/_modal)
# from the loan page or the Credit screen; saving draws that screen again.
# Worked examples H47–H53, E43 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanCovenantsController < ApplicationController
  include LoanContext
  include LoanCovenantContext

  PERMITTED = [*LoanCovenantEditor::FIELDS, { limit_steps: %i[from limit warning] }].freeze

  after_action :verify_authorized

  def new
    load_loan
    @covenant = new_covenant
    fill_in_proposed if params[:report_id].present?
    @sent = LoanCovenantEditor.form_values(@covenant)
  end

  def create
    load_loan
    @covenant = new_covenant
    save("Covenant added.")
  end

  def edit
    load_covenant(:update?)
    @sent = LoanCovenantEditor.form_values(@covenant)
  end

  def update
    load_covenant(:update?)
    save("Covenant changed.")
  end

  # No more tests; the results stay
  def end
    load_covenant(:update?)
    result = LoanCovenantEditor.finish(@covenant, user: current_user, reason: params[:ended_reason])
    return redirect_to(covenant_return_path, notice: "Covenant stopped. Its results are kept.") if result.ok?

    refuse("end_form_#{@covenant.id}", "loan_covenants/end_form", { covenant: @covenant, errors: result.errors, reason: params[:ended_reason] }, result)
  end

  private

  def load_loan
    @loan = policy_scope(Loan).find(params[:loan_id])
    @fund = @loan.fund
    authorize @loan, :update?
  end

  # H-GC: a proposal of the Loan Covenants agent, for a person to check and save. It is read from this loan's own report
  def fill_in_proposed
    @proposal = LoanAgentResult.proposal(params[:report_id], params[:proposal], owner: @loan, user: current_user)
    return unless @proposal && @proposal["offer"].in?(%w[covenant clause])

    @covenant.assign_attributes(name: @proposal["name"], plain_words: @proposal["plain_words"], kind: @proposal["kind"], next_test_on: @proposal["test_on"])
    @covenant.frequency = @proposal["frequency"] if @proposal["frequency"]
    @covenant.assign_attributes(compare: @proposal["compare"], unit: @proposal["unit"], limit_value: @proposal["limit"]) if @proposal["kind"] == "figure"
  end

  def new_covenant = LoanCovenant.new(loan: @loan, entity_id: @loan.entity_id, kind: "figure", compare: "at_most", unit: "x", frequency: "quarterly")

  def save(notice)
    sent = params.require(:loan_covenant).permit(PERMITTED).to_h.symbolize_keys
    result = LoanCovenantEditor.save(@covenant, sent, user: current_user)
    return redirect_to(covenant_return_path, notice:) if result.ok?

    # What was typed, over what is saved: fields that can't change weren't sent
    saved = @covenant.persisted? ? LoanCovenantEditor.form_values(LoanCovenant.find(@covenant.id)) : {}
    refuse("loan_covenant_form", "loan_covenants/form", { loan: @loan, covenant: @covenant, sent: saved.merge(limit_steps: [], **sent), errors: result.errors }, result)
  end
end
