# ⑧ Records a draw the fund made on a facility, and reverses one recorded wrongly. Popups on the Borrowing view.
# Worked examples H72, X43 — openspec/changes/debt-fund-management/business-rules.md#7-fund-borrowing-and-compliance--phase-6
class FundBorrowingsController < ApplicationController
  include LoanContext
  include FundBorrowingContext

  before_action(only: %i[new create]) { load_facility(params[:fund_facility_id]) }
  before_action(only: %i[reversal reverse]) { load_borrowing(params[:id]) }
  after_action :verify_authorized

  def new
    @borrowing = FundBorrowing.new(drawn_on: Time.zone.today, client_token: SecureRandom.uuid)
  end

  def create
    sent = params.require(:fund_borrowing).permit(:drawn_on, :due_on, :amount, :client_token)
    attrs = { drawn_on: LoanTerms.date(sent[:drawn_on]), due_on: LoanTerms.date(sent[:due_on]), amount_cents: LoanTerms.cents(sent[:amount]),
              client_token: sent[:client_token].to_s.first(36).presence || SecureRandom.uuid }
    result = FundBorrowingRecorder.draw(@facility, attrs, user: current_user)
    return redirect_to(borrowing_path, notice: "Draw recorded. #{standing}") if result.ok?

    refuse_borrowing("fund_borrowing_form", "form", { facility: @facility, borrowing: FundBorrowing.new(attrs) }, result.errors)
  end

  def reversal; end

  def reverse
    result = FundBorrowingRecorder.reverse_draw(@borrowing, reason: params[:reversal_reason], user: current_user)
    return redirect_to(borrowing_path, notice: "Draw reversed. #{standing}") if result.ok?

    refuse_borrowing("fund_reversal_form", "reversal_form", { borrowing: @borrowing, reason: params[:reversal_reason] }, result.errors)
  end
end
