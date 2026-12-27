# ⑧ Records what the fund paid its lender on one draw, and reverses a repayment recorded wrongly. Popups on the Borrowing view.
# Worked example H73 — openspec/changes/debt-fund-management/business-rules.md#7-fund-borrowing-and-compliance--phase-6
class FundBorrowingRepaymentsController < ApplicationController
  include LoanContext
  include FundBorrowingContext

  before_action(only: %i[new create]) { load_borrowing(params[:fund_borrowing_id]) }
  before_action :load_repayment, only: %i[reversal reverse]
  after_action :verify_authorized

  # Everything still owed, today: the usual case is one click
  def new
    @repayment = FundBorrowingRepayment.new(paid_on: Time.zone.today, amount_cents: @borrowing.owed_cents, client_token: SecureRandom.uuid)
  end

  def create
    sent = params.require(:fund_borrowing_repayment).permit(:paid_on, :amount, :interest, :client_token)
    attrs = { paid_on: LoanTerms.date(sent[:paid_on]), amount_cents: LoanTerms.cents(sent[:amount]), interest_cents: LoanTerms.cents(sent[:interest]),
              client_token: sent[:client_token].to_s.first(36).presence || SecureRandom.uuid }
    result = FundBorrowingRecorder.repay(@borrowing, attrs, user: current_user)
    return redirect_to(borrowing_path, notice: "Repayment recorded. #{standing}") if result.ok?

    refuse_borrowing("fund_repayment_form", "form", { borrowing: @borrowing.reload, repayment: FundBorrowingRepayment.new(attrs) }, result.errors)
  end

  def reversal; end

  def reverse
    result = FundBorrowingRecorder.reverse_repayment(@repayment, reason: params[:reversal_reason], user: current_user)
    return redirect_to(borrowing_path, notice: "Repayment reversed. #{standing}") if result.ok?

    refuse_borrowing("fund_reversal_form", "reversal_form", { repayment: @repayment, reason: params[:reversal_reason] }, result.errors)
  end

  private

  # Through its draw, which is where access is decided
  def load_repayment
    @repayment = FundBorrowingRepayment.where(fund_borrowing_id: policy_scope(FundBorrowing).select(:id)).find(params[:id])
    load_borrowing(@repayment.fund_borrowing_id)
  end
end
