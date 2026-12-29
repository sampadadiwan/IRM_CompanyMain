# ⑤ The Credit screen of a fund's loans (which loans need watching, their covenants, and what waits for approval), and the
# Credit tab of one loan. Reads only: every change goes through the popups of LoanCreditDecisionsController and the
# covenant controllers. Watchlist and Covenants are drawn by their own partials, one at a time.
# Worked examples H48, H54, H59, X34 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanCreditsController < ApplicationController
  include LoanContext

  VIEWS = { "watchlist" => "Watchlist", "covenants" => "Covenants" }.freeze

  before_action :set_fund, only: :show
  before_action :set_loan, only: :pane
  after_action :verify_authorized

  def show
    authorize new_loan, :index?
    @figures = LoanCreditFigures.new(@fund, user: current_user)
    @view = params[:view].presence_in(VIEWS.keys) || "watchlist"
    loan_breadcrumbs("Credit")
  end

  # set_loan has authorized it
  def pane
    # Newest first, with everyone the table names
    @decisions = @loan.loan_credit_decisions.reorder(id: :desc).preload(:requested_by, :decided_by).to_a
    @decisions.each { |d| d.association(:loan).target = @loan }
    loan_breadcrumbs("#{@loan.borrower_name}: #{@loan.name}")
  end

  private

  # As LoanContext, with the fund and its setting read in the same query (query budget)
  def set_loan
    @loan = policy_scope(Loan).eager_load(fund: :evergreen_fund_setting).find(params[:id])
    @fund = @loan.fund
    authorize @loan, :show?
  end
end
