# ⑦ Everything a close or a loan report reads about a fund's loans, each table once whatever the number of loans. The
# figures themselves are LoanIncomeStatement's; this only hands it the rows.
# Worked examples H63, H71 — openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5
class LoanRecords
  Cash = Struct.new(:due, :received, keyword_init: true)

  attr_reader :fund, :loans

  # Loans money had been lent on by `to`
  def self.for(fund, to:, scope: Loan)
    lent = LoanDraw.where(drawn_on: ..to).select(:loan_id)
    new(fund, scope.where(fund_id: fund.id, id: lent).preload(:loan_draws, :loan_credit_decisions).order(:borrower_name, :id).to_a)
  end

  def initialize(fund, loans)
    @fund = fund
    @loans = loans
    loans.each { |loan| loan.association(:fund).target = fund }
    share_versions
  end

  def dues(loan) = all_dues.fetch(loan.id, [])

  def receipts(loan) = all_receipts.fetch(loan.id, [])

  def statement(loan, from:, to:) = LoanIncomeStatement.call(loan, from:, to:, records: self)

  # Accrued interest at the end of a month; none when nothing was lent by then
  def accrued(loan, month_end)
    month = LoanIncomeStatement.call(loan, from: month_end, to: month_end, records: self).months.first
    month && month.to == month_end ? month.accrued : 0.to_d
  end

  # What fell due in these days, and what of it had come in by the last of them. Payments written off are owed by nobody
  def cash(loan, from, to)
    owed = dues(loan).select { |due| due.due_on.between?(from, to) && due.state != "written_off" }
    Cash.new(due: owed.sum(0.to_d, &:total_cents), received: owed.sum(0.to_d) { |due| paid_by(due, to) })
  end

  # Money only: what a restructure forgave or added to the loan was never received, as on the Dues screen
  def paid_by(due, date)
    @paid ||= receipts_flat.reject(&:non_cash?).flat_map { |receipt| receipt.loan_receipt_matches.map { |match| [receipt.received_on, match] } }.group_by { |_, match| match.loan_due_id }
    @paid.fetch(due.id, []).select { |on, _| on <= date }.sum(0.to_d) { |_, match| match.total_cents }
  end

  # What the fund paid for each draw, in the loan's currency: below face value when the loan was bought at a discount
  # @return [Hash{Integer => BigDecimal}] by draw id
  def draw_costs
    @draw_costs ||= begin
      draws = loans.flat_map { |loan| loan.loan_draws.to_a }
      paid = PortfolioInvestment.where(id: draws.filter_map(&:portfolio_investment_id)).unscope(:order).pluck(:id, :ex_expenses_base_amount_cents).to_h
      draws.to_h { |draw| [draw.id, (paid[draw.portfolio_investment_id] || draw.amount_cents).to_d] }
    end
  end

  private

  def all_dues
    @all_dues ||= LoanDue.live.where(loan_id: loans.map(&:id)).order(:due_on, :id).group_by(&:loan_id)
  end

  def receipts_flat
    @receipts_flat ||= LoanReceipt.live.where(loan_id: loans.map(&:id)).preload(:loan_receipt_matches).order(:received_on, :id).to_a
  end

  def all_receipts = @all_receipts ||= receipts_flat.group_by(&:loan_id)

  # Two funds in one loan share its terms, so they are read by instrument
  def share_versions
    versions = LoanTermsVersion.where(investment_instrument_id: loans.map(&:investment_instrument_id)).order(:version_no).group_by(&:investment_instrument_id)
    loans.each { |loan| loan.versions = versions.fetch(loan.investment_instrument_id, []) }
  end
end
