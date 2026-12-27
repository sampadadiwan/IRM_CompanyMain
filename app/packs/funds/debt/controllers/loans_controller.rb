# ⑥ Loans of a fund: the Loan book (embedded in the fund's Portfolio tab, or a page of its own), adding a loan (step 1)
# and the loan page. Records load through policy_scope, and LoanPolicy decides every action.
# Worked examples H1, H13–H15, H17, X12, X14–X17 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
class LoansController < ApplicationController
  include LoanContext

  before_action :set_fund, only: %i[index new create]
  before_action :set_loan, only: %i[show destroy]
  after_action :verify_authorized

  # Tab key => the statuses it lists
  VIEWS = { "current" => %w[draft approved active], "waiting" => %w[submitted], "closed" => %w[closed] }.freeze

  def index
    authorize new_loan
    base = policy_scope(Loan).where(fund_id: @fund.id)
    # One grouped count for the three tabs
    by_status = base.unscope(:order).group(:status).count
    @counts = VIEWS.transform_values { |statuses| by_status.values_at(*statuses).compact.sum }
    @view = params[:view].presence_in(VIEWS.keys) || "current"
    @search = params.dig(:search, :value).to_s.strip.first(100)
    scope = base.where(status: VIEWS[@view])
    if @search.present?
      term = "%#{Loan.sanitize_sql_like(@search)}%"
      scope = scope.where("loans.name LIKE :t OR loans.borrower_name LIKE :t", t: term)
    end
    @fund_currency = LoanFundCurrency.new(@fund)
    respond_to do |format|
      format.html do
        @totals = totals(scope)
        @pagy, records = pagy(scope.order(:borrower_name, :id), limit: params[:per_page].to_i.clamp(10, 100), count: @totals[:count])
        load_rows(records)
        loan_breadcrumbs("Loan book")
      end
      format.xlsx do
        load_rows(scope.order(:borrower_name, :id))
        response.headers["Content-Disposition"] = "attachment; filename=loans_#{Time.zone.today.iso8601}.xlsx"
      end
    end
  end

  def show
    @version = @loan.active_version
    @latest = @loan.latest_version
    # Each payment with the receipts that paid it, and every receipt with what it paid, in a fixed number of queries
    @dues = @loan.loan_dues.live.preload(live_matches: :loan_receipt).to_a
    @receipts = @loan.loan_receipts.where(reversal_of_id: nil).preload(:user, loan_receipt_matches: :loan_due, reversal: :user).to_a
    @receipts.each { |r| r.association(:loan).target = @loan }
    @holding = @loan.aggregate_portfolio_investment
    # Named in the Draws table
    ActiveRecord::Associations::Preloader.new(records: @loan.loan_draws.to_a, associations: :user).call
    @late = helpers.loan_late(@loan, @dues)
    # Nothing can be lent until terms are approved
    @undrawn = @version ? @loan.undrawn_cents : 0
    @preparers = LoanTermsVersion.preparer_names(@loan.versions.map(&:id))
    # What each date was first promised, when terms have changed since (H11)
    @changed = @dues.any? { |d| d.original_total_cents != d.total_cents }
    loan_breadcrumbs("#{@loan.borrower_name}: #{@loan.name}")
  end

  def new
    @loan = new_loan
    authorize @loan
    load_borrowers
    loan_breadcrumbs("Add loan")
  end

  # Step 1: the borrower and a name make the loan, its instrument and an empty draft of the terms
  def create
    # Only a currency this firm uses; anything else falls back to the fund's
    @loan = new_loan(loan_params.slice(:name).merge(currency: loan_params[:currency].presence_in(currencies)))
    authorize @loan
    @loan.portfolio_company = borrowers.find_by(id: loan_params[:portfolio_company_id])
    if LoanCreator.call(@loan, user: current_user)
      redirect_to edit_loan_terms_version_path(@loan.latest_version)
    else
      # X12: the investment that is in the way, to link to
      @holding = policy_scope(AggregatePortfolioInvestment).find_by(fund_id: @fund.id, investment_instrument_id: @loan.investment_instrument_id) if @loan.investment_instrument_id
      load_borrowers
      loan_breadcrumbs("Add loan")
      render :new, status: :unprocessable_content
    end
  end

  def destroy
    if @loan.destroy
      redirect_to loans_tab_path, notice: "Loan deleted."
    else
      redirect_to loan_path(@loan), alert: "Money has been lent on this loan, so it can't be deleted."
    end
  end

  private

  def loan_params = params.require(:loan).permit(:name, :portfolio_company_id, :currency)

  # The firm's own portfolio companies
  def borrowers = policy_scope(Investor).portfolio_companies.where(entity_id: @fund.entity_id)

  def load_borrowers
    @borrowers = borrowers.order(:investor_name).pluck(:investor_name, :id)
    @currencies = currencies
  end

  # The fund's currency first, then the others the firm has rates for (as on the instrument form)
  def currencies = @currencies ||= ([@fund.currency] | @fund.entity.currency_list).select { |code| Loan.currency_supported?(code) }

  # The page's loans with their holdings, and the terms each runs on (one query each, whatever the page size)
  def load_rows(records)
    @loans = records.includes(:aggregate_portfolio_investment).to_a
    versions = LoanTermsVersion.where(investment_instrument_id: @loans.map(&:investment_instrument_id)).order(:version_no).to_a
    # The active version, or the latest while none is active
    # Lent so far, per loan: one grouped sum instead of each loan's draws
    @drawn = LoanDraw.where(loan_id: @loans.map(&:id)).group(:loan_id).sum(:amount_cents)
    @terms = versions.group_by(&:investment_instrument_id).transform_values { |all| all.find { |v| v.status == "active" } || all.last }
  end

  # The cards and the Total row, in the fund's currency: every loan listed, across pages. Summed per currency first, so
  # dollars are never added to rupees (H17)
  def totals(scope)
    plain = scope.unscope(:order)
    lending = plain.where(status: %w[approved active])
    # One query: [currency, status, how many, committed, outstanding]
    sums = plain.group(:currency, :status).pluck(:currency, :status, Arel.sql("COUNT(*)"), Arel.sql("SUM(loans.commitment_cents)"), Arel.sql("SUM(loans.outstanding_cents)"))
    by_currency = ->(rows, column) { rows.group_by(&:first).transform_values { |same| same.sum { |r| r[column].to_d } } }
    drawn = LoanDraw.joins(:loan).where(loan_id: lending.select(:id)).group("loans.currency").sum(:amount_cents)
    undrawn = by_currency.call(sums.select { |r| r[1].in?(%w[approved active]) }, 3).to_h { |currency, cents| [currency, cents - drawn.fetch(currency, 0)] }
    # The holding is already in the fund's currency
    value = AggregatePortfolioInvestment.where(id: plain.select(:aggregate_portfolio_investment_id)).sum(:fmv_cents)
    { count: sums.sum { |r| r[2] }, committed: @fund_currency.total(by_currency.call(sums, 3)), outstanding: @fund_currency.total(by_currency.call(sums, 4)), undrawn: @fund_currency.total(undrawn), value: }
  end
end
