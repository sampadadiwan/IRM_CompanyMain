# ⑦ The loan report: what was due, received and earned by loan, and by month, quarter or year, with what needs explaining.
# The same sources as the screens, so its totals equal them for the same dates: due and received as on Period close and
# Dues, income as on the Income tab. In the fund's currency at the rates of the report's last day.
# Worked example H71 — openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5
class LoanReport
  BY = { "month" => "Month", "quarter" => "Quarter", "year" => "Year" }.freeze
  # Two years by month, and more by quarter or year
  MAX_MONTHS = 60

  # expected — by the first approved terms; due — by the terms now; principal_due — the part of due that repays the loan;
  # received — of due, by the end of the report
  Line = Struct.new(:label, :loan, :expected, :due, :principal_due, :received, :income, :receivable, :outstanding, keyword_init: true)
  Exception = Struct.new(:loan, :what, :amount, keyword_init: true)

  attr_reader :fund, :from, :to, :by

  def initialize(fund, user:, from:, to:, by:)
    @fund = fund
    today = Time.zone.today
    from, to = [from || today.beginning_of_quarter, to || today].minmax
    # Whole months, as income is worked out by month
    @to = [to, today].min.end_of_month
    @from = [from.beginning_of_month, @to.beginning_of_month << (MAX_MONTHS - 1)].max.clamp(nil, @to.beginning_of_month)
    @by = BY.key?(by) ? by : "month"
    @records = LoanRecords.for(fund, to: @to, scope: LoanPolicy::Scope.new(user, Loan).resolve)
    @currencies = LoanFundCurrency.new(fund, on: @to)
  end

  # One line per loan with anything due, earned or owed
  def loans
    @loans ||= @records.loans.map { |loan| line(loan.name, @from, @to, [loan], loan:) }.reject { |row| [row.due, row.received, row.income, row.receivable, row.outstanding].all?(&:zero?) }
  end

  def periods = @periods ||= ranges.map { |first, last| line(LoanPeriodClose.label(first, last), first, last, @records.loans) }

  # Movements add up; balances are those at the end
  def total = @total ||= line("Total", @from, @to, @records.loans)

  def exceptions
    @exceptions ||= @records.loans.flat_map do |loan|
      result = statement(loan)
      found = []
      found << Exception.new(loan:, what: "Overdue on #{I18n.l([@to, Time.zone.today].min)}", amount: convert(result.total.overdue, loan)) if result.total.overdue.positive?
      result.stops.map(&:first).each { |stop| found << Exception.new(loan:, what: "In default from #{I18n.l(stop)}: interest isn't counted until it is received", amount: nil) }
      found << Exception.new(loan:, what: "Waiting for the rate of #{I18n.l(result.waiting.period_from)}", amount: nil) if result.waiting
      written_off = loan.written_off_cents(on: @to) - loan.written_off_cents(on: @from - 1)
      found << Exception.new(loan:, what: "Principal written off", amount: convert(written_off, loan)) if written_off.positive?
      found << Exception.new(loan:, what: "No #{loan.currency} exchange rate, so this loan is left out", amount: nil) if convert(1, loan, missing: nil).nil?
      found
    end
  end

  private

  def line(label, from, to, loans, loan: nil)
    sums = %i[expected due principal_due received income receivable outstanding].index_with { 0.to_d }
    loans.each { |one| figures(one, from, to).each { |key, cents| sums[key] += convert(cents, one) } }
    Line.new(label:, loan:, **sums)
  end

  def figures(loan, from, to)
    due = @records.dues(loan).select { |d| d.due_on.between?(from, to) && d.state != "written_off" }
    months = statement(loan).months.select { |month| month.from.between?(from, to) }
    { expected: due.sum(0.to_d, &:original_total_cents), due: due.sum(0.to_d, &:total_cents), principal_due: due.sum(0.to_d, &:principal_cents),
      received: due.sum(0.to_d) { |d| @records.paid_by(d, @to) },
      income: months.sum(0.to_d) { |month| month.earned - month.reversed - month.forgiven }, receivable: months.last&.closing || 0.to_d, outstanding: outstanding(loan, to) }
  end

  def statement(loan) = (@statements ||= {})[loan.id] ||= LoanIncomeStatement.call(loan, from: @from, to: @to, records: @records)

  def outstanding(loan, date) = LoanIncomeStatement.principal_at(loan, date, records: @records)

  def convert(cents, loan, missing: 0.to_d) = @currencies.convert(cents, loan.currency) || missing

  # [[first, last], …], the first and last cut to the report's dates
  def ranges
    step = { "month" => :all_month, "quarter" => :all_quarter, "year" => :all_year }.fetch(@by)
    first = @from
    list = []
    while first <= @to
      last = [first.public_send(step).last, @to].min
      list << [first, last]
      first = last + 1
    end
    list
  end
end
