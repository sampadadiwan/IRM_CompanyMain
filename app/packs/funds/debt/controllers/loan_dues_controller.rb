# ⑥ Every payment borrowers owe the fund, opening on what is overdue. The cards and totals are of the rows listed, on
# all pages. Loans nothing was lent on are left out: their payments are only a plan.
# Worked examples H37, H38, E33, E34 — openspec/changes/debt-fund-management/business-rules.md#3-monitoring-screens--phase-2
class LoanDuesController < ApplicationController
  include LoanContext

  VIEWS = { "overdue" => "Overdue", "quarter" => "This quarter", "soon" => "Next 30 days", "paid" => "Paid", "all" => "All" }.freeze
  # Pill => its rows
  VIEW_SQL = {
    "overdue" => LoanAttentionList::OVERDUE,
    "quarter" => "loan_dues.due_on BETWEEN :quarter_from AND :quarter_to",
    "soon" => "loan_dues.state IN ('open', 'part', 'waiting_for_rate') AND loan_dues.due_on BETWEEN :on AND :soon",
    # Not what was forgiven or added to the loan whole: nobody paid it
    "paid" => "loan_dues.state = 'paid' AND (loan_dues.non_cash_cents = 0 OR loan_dues.settled_cents > loan_dues.non_cash_cents)",
    "all" => "loan_dues.state IS NOT NULL"
  }.freeze
  SOON_DAYS = 30
  PER_PAGE = 25

  before_action :set_fund
  after_action :verify_authorized

  def index
    authorize new_loan, :index?
    @on = Time.zone.today
    @view = params[:view].presence_in(VIEWS.keys) || "overdue"
    # A payment given up in a write-off is owed by nobody (H57)
    base = filtered(LoanDue.live.where.not(state: "written_off").joins(:loan).where(loan_id: lent.select(:id)))
    scope = in_view(base, @view)
    # What was paid reads newest first, what is owed oldest first
    rows = scope.order(due_on: @view == "paid" ? :desc : :asc, id: :asc).includes(:loan)
    respond_to do |format|
      format.html do
        @counts = count_views(base)
        load_totals(scope)
        @pagy, @dues = pagy(rows, limit: PER_PAGE, count: @counts[@view])
        @borrowers = lent.reorder(:borrower_name).distinct.pluck(:borrower_name, :portfolio_company_id)
        loan_breadcrumbs("Dues")
      end
      format.xlsx do
        @dues = rows
        response.headers["Content-Disposition"] = "attachment; filename=loan_dues_#{@on.iso8601}.xlsx"
      end
    end
  end

  private

  def lent = LoanAttentionList.lent(policy_scope(Loan).where(fund_id: @fund.id))

  # Borrower and due dates, whatever the view
  def filtered(dues)
    @borrower_id = params[:borrower_id].presence
    @from = LoanTerms.date(params[:from])
    @to = LoanTerms.date(params[:to])
    dues = dues.where(loans: { portfolio_company_id: @borrower_id }) if @borrower_id
    dues = dues.where(loan_dues: { due_on: @from.. }) if @from
    dues = dues.where(loan_dues: { due_on: ..@to }) if @to
    dues
  end

  def in_view(dues, view) = dues.where(view_sql(view))

  def view_sql(view)
    quarter = @on.all_quarter
    LoanDue.sanitize_sql([VIEW_SQL.fetch(view), { on: @on, soon: @on + SOON_DAYS, quarter_from: quarter.first, quarter_to: quarter.last }])
  end

  # The five counts in one query
  def count_views(dues)
    counts = dues.pick(*VIEWS.keys.map { |view| Arel.sql("SUM(CASE WHEN #{view_sql(view)} THEN 1 ELSE 0 END)") })
    VIEWS.keys.zip(counts.map(&:to_i)).to_h
  end

  # Per currency, then one total in the fund's currency, so dollars are never added to rupees
  def load_totals(scope)
    @by_currency = scope.group("loans.currency").pluck("loans.currency", Arel.sql("SUM(#{LoanAttentionList::OWED})"), Arel.sql("SUM(loan_dues.settled_cents - loan_dues.non_cash_cents)"), Arel.sql("SUM(loan_dues.settled_cents)"))
                        .to_h { |currency, owed, received, settled| [currency, { owed: owed.to_d, received: received.to_d, unpaid: owed.to_d - settled.to_d }] }
    @fund_currency = LoanFundCurrency.new(@fund)
    owed, received, unpaid = %i[owed received unpaid].map { |part| @fund_currency.total(@by_currency.transform_values { |sums| sums[part] }) }
    # A currency with nothing received yet still needs its rate, so ask for each by name
    @by_currency.each_key { |currency| @fund_currency.convert(1, currency) }
    @totals = { owed:, received:, unpaid: }
  end
end
