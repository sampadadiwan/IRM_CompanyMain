# ⑤ Record the result of a covenant test, or correct one. The popup says what the result will be as it is filled in, and
# offers the borrower's approved KPI when there is one for that date. Nothing counts until a person saves it.
# Worked examples H47, H48, H50–H53, E43–E46, X34 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanCovenantTestsController < ApplicationController
  include LoanContext
  include LoanCovenantContext

  PERMITTED = %i[test_on answer value fix_by note document_id kpi_report_id replaces].freeze

  before_action { load_covenant(:record?) }
  after_action :verify_authorized

  def new
    # H-GD: a result the Loan Covenants agent read in one of this loan's documents
    @proposal = LoanAgentResult.proposal(params[:report_id], params[:proposal], owner: @loan, user: current_user) if params[:report_id].present?
    @proposal = nil unless @proposal && @proposal["offer"] == "result" && @proposal["covenant_id"] == @covenant.id
    # The date the button was for, or the first one waiting for a result
    @on = LoanTerms.date(@proposal&.dig("test_on") || params[:test_on]) || LoanCovenantRecorder.open_dates(@covenant).first || @covenant.next_test_on
    load_form
    @sent = prefilled
    # Over whatever is recorded, whose form then asks why it changes (X-GF)
    @sent = @sent.merge(value: LoanCovenantEditor.form_text(LoanTerms.number(@proposal["value"])), document_id: @proposal["document_id"], answer: "figure") if @proposal
  end

  # With `preview`, says what these answers would record and saves nothing (loan_terms_controller.js sends the form)
  def create
    @sent = params.require(:loan_covenant_test).permit(PERMITTED).to_h.symbolize_keys
    if params[:preview].present?
      outcome = LoanCovenantRecorder.preview(@covenant, @sent, user: current_user)
      return render partial: "loan_covenant_tests/preview", locals: { loan: @loan, covenant: @covenant, outcome: }
    end

    result = LoanCovenantRecorder.call(@covenant, @sent, user: current_user)
    return redirect_to(covenant_return_path, notice: "Result recorded: #{helpers.loan_covenant_result(@covenant, result.test).downcase_first}.") if result.ok?

    @on = LoanTerms.date(@sent[:test_on])
    load_form
    refuse("loan_covenant_test_form", "loan_covenant_tests/form", { loan: @loan, covenant: @covenant, sent: @sent, on: @on, replaced: @replaced, figure: @figure, documents: @documents, errors: result.errors }, result)
  end

  private

  def load_form
    @replaced = @covenant.loan_covenant_tests.includes(:user).find_by(test_on: @on, current: true) if @on
    # H51: only for this date, and only for someone who can see KPIs
    @figure = LoanKpiFigure.for(@covenant, test_on: @on, user: current_user) if @covenant.kind == "figure"
    @documents = LoanCovenantRecorder.evidence(@loan, current_user)
  end

  def prefilled
    base = { test_on: @on&.iso8601, replaces: @replaced&.id, fix_by: fix_by, answer: (@covenant.kind == "figure" ? "figure" : nil) }
    return base.merge(value: LoanCovenantEditor.form_text(@figure&.value)) if @replaced.nil? || @replaced.result.in?(LoanCovenantRecorder::GAPS)

    # A correction starts from what is recorded, so only the mistake is changed. The note must be new
    base.merge(value: LoanCovenantEditor.form_text(@replaced.value), document_id: @replaced.document_id,
               answer: helpers.loan_covenant_answer(@covenant, @replaced))
  end

  # S5: the days the agreement gives, counted from today, when the lender learns of the breach
  def fix_by
    return @replaced.fix_by.iso8601 if @replaced&.fix_by

    (Time.zone.today + @covenant.cure_days).iso8601 if @covenant.cure_days
  end
end
