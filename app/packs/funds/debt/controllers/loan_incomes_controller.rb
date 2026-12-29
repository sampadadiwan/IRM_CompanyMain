# ⑥ The Income tab of a loan: income earned by month and how the balances moved. Reads only; renders the lazy frame
# the loan page asks for. Worked examples H30, H31 —
# openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
class LoanIncomesController < ApplicationController
  include LoanContext

  before_action :set_loan
  after_action :verify_authorized

  def show
    # Only the units offered; money helpers read them from params
    params[:units] = params[:units].to_s.presence_in(LoanIncomeHelper::UNITS.keys)
    @statement = LoanIncomeStatement.call(@loan, from: month_param(:from), to: month_param(:to), step: LoanIncomeHelper::UNITS.fetch(params[:units], 1))
    loan_breadcrumbs("#{@loan.borrower_name}: #{@loan.name}")
  end

  private

  # As LoanContext, with the fund and its setting read in the same query: LoanPolicy asks for both (query budget)
  def set_loan
    @loan = policy_scope(Loan).eager_load(fund: :evergreen_fund_setting).find(params[:loan_id])
    @fund = @loan.fund
    authorize @loan
  end

  # "2027-01" from the list of months; anything else means the default period
  def month_param(key)
    value = params[key].to_s
    Date.strptime(value, "%Y-%m") if value.match?(/\A\d{4}-(0[1-9]|1[0-2])\z/)
  end
end
