# ⑤ What the two covenant controllers share: the covenant through the user's policy scope, where to go after saving, and
# the popup's form drawn again when a save is refused.
module LoanCovenantContext
  extend ActiveSupport::Concern

  private

  # The covenant's own loan decides what the user may do (LoanPolicy)
  def load_covenant(rule)
    @covenant = policy_scope(LoanCovenant).find(params[:loan_covenant_id] || params[:id])
    @loan = policy_scope(Loan).find(@covenant.loan_id)
    @fund = @loan.fund
    authorize @loan, rule
  end

  # The screen the popup was opened from
  def covenant_return_path = params[:return_to] == "credit" ? fund_loan_credit_path(@fund) : loan_path(@loan, tab: "credit-tab")

  # The popup's form again, with the reasons
  def refuse(id, partial, locals, result)
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.replace(id, partial:, locals:), status: :unprocessable_content }
      format.html { redirect_to covenant_return_path, alert: result.error }
    end
  end
end
