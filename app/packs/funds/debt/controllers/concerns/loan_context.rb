# ⑥ What every loan controller shares: the fund or loan through the user's policy scope, and the breadcrumbs
# Funds › Fund › Portfolio › Loans.
module LoanContext
  extend ActiveSupport::Concern

  private

  def set_fund
    @fund = policy_scope(Fund).find(params[:fund_id])
  end

  def set_loan
    @loan = policy_scope(Loan).find(params[:loan_id] || params[:id])
    @fund = @loan.fund
    authorize @loan
  end

  def new_loan(attrs = {}) = Loan.new(attrs.to_h.merge(fund: @fund, entity_id: @fund.entity_id))

  def loans_tab_path = fund_path(@fund, tab: "loans-tab")

  def loan_breadcrumbs(last = nil)
    @bread_crumbs = { Funds: funds_path, @fund.name => fund_path(@fund), Portfolio: fund_path(@fund, tab: "portfolio-investments-tab"),
                      Loans: last ? loans_tab_path : nil }
    @bread_crumbs[last] = nil if last
  end
end
