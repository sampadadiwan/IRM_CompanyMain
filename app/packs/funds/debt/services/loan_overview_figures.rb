# ⑥ Every figure on the Overview, from one set of loans: the six cards, the list, the monthly chart and the split by
# days late. Totals are in the fund's currency; a loan whose currency has no rate is left out and named (missing).
# A ratio is nil when there is nothing to divide by, and the page shows n/a.
# Worked examples H35, H36, H38, E31, E32, E36 — openspec/changes/debt-fund-management/business-rules.md#3-monitoring-screens--phase-2
class LoanOverviewFigures
  Bucket = Struct.new(:key, :label, :cents, :loans, keyword_init: true)
  Month = Struct.new(:starts_on, :expected, :received, keyword_init: true)
  NextDue = Struct.new(:date, :cents, :loans, keyword_init: true)
  # [key, label, days late from, to]
  BUCKETS = [["none", "Not late", 0, 0], ["1_30", "1–30 days", 1, 30], ["31_60", "31–60 days", 31, 60], ["61_90", "61–90 days", 61, 90],
             ["over_90", "Over 90 days", 91, nil]].freeze
  MONTHS_BACK = 5
  MONTHS_AHEAD = 6

  attr_reader :fund, :on, :no_rate_loans

  delegate :loans, :late, :in_grace, to: :list

  def initialize(fund, user:, on: Time.zone.today)
    @fund = fund
    @user = user
    @on = on
    @no_rate_loans = []
  end

  # The rows and their count
  def attention = list.call

  def outstanding = @outstanding ||= sum_loans(loans, &:outstanding_cents)

  # Same rows as Dues › Overdue
  def overdue = @overdue ||= sum_loans(late_loans) { |loan| late[loan.id].cents }

  def quarter = on.all_quarter

  # What fell due in this calendar quarter, and how much of it has come in
  def quarter_due = @quarter_due ||= sum_dues(quarter, 2)
  def quarter_received = @quarter_received ||= sum_dues(quarter, 3)
  def received_pct = pct(quarter_received, quarter_due)

  # Principal of loans whose oldest unpaid payment is more than 90 days late
  def at_risk = buckets.last.cents
  def at_risk_pct = pct(at_risk, outstanding)

  # Interest a year at today's rates ÷ what those loans are worth now
  def running_yield_pct
    # Worked out first: it finds the loans to leave out of the value too
    interest = yearly_interest
    pct(interest, yield_value)
  end

  def yearly_interest
    @yearly_interest ||= sum_loans(lent) { |loan| yearly_cents(loan) || 0 }
  end

  # Holdings are already in the fund's currency
  def yield_value
    @yield_value ||= begin
      values = AggregatePortfolioInvestment.where(id: lent.map(&:aggregate_portfolio_investment_id)).pluck(:id, :fmv_cents).to_h
      counted = lent - no_rate_loans
      counted.reject { |loan| missing.include?(loan.currency) }.sum(0.to_d) { |loan| values[loan.aggregate_portfolio_investment_id].to_d }
    end
  end

  def accrued = @accrued ||= sum_loans(loans, &:accrued_interest_cents)

  # Each loan once, by its oldest unpaid payment, so the buckets add up to Outstanding
  def buckets
    @buckets ||= BUCKETS.map do |key, label, from, to|
      inside = lent.select { |loan| (late[loan.id]&.days || 0).between?(from, to || Float::INFINITY) }
      Bucket.new(key:, label:, cents: sum_loans(inside, &:outstanding_cents), loans: inside)
    end
  end

  # E36: every loan to a borrower counts together. [name, cents], or nil when nothing is owed
  def largest_borrower
    lent.group_by(&:portfolio_company_id).map { |_, theirs| [theirs.first.borrower_name, sum_loans(theirs, &:outstanding_cents)] }
        .select { |_, cents| cents.positive? }.min_by { |name, cents| [-cents, name] }
  end

  def largest_borrower_pct = pct(largest_borrower.last, outstanding)

  # Twelve months around today, each payment in the month it is due
  def months
    @months ||= (-MONTHS_BACK..MONTHS_AHEAD).map do |n|
      month = (on.beginning_of_month >> n).all_month
      Month.new(starts_on: month.first, expected: sum_dues(month, 2), received: sum_dues(month, 3))
    end
  end

  # E31: what to expect next, when nothing needs attention
  def next_due
    coming = loans.select { |loan| loan.next_due_on && loan.next_due_on >= on && loan.next_due_cents.positive? }
    date = coming.map(&:next_due_on).min or return
    same_day = coming.select { |loan| loan.next_due_on == date }
    NextDue.new(date:, cents: sum_loans(same_day, &:next_due_cents), loans: same_day)
  end

  # When the oldest stored balance was worked out
  def as_of = lent.filter_map(&:position_at).min

  # Currencies without an accepted rate, whose loans every total leaves out
  def missing
    loans.map(&:currency).uniq.each { |currency| currencies.convert(1, currency) }
    currencies.missing
  end

  # Loans with an amount still owed: ratios and buckets are about these
  def lent = @lent ||= loans.select { |loan| loan.outstanding_cents.positive? }

  private

  def list = @list ||= LoanAttentionList.new(fund, @user, on)

  def currencies = list.currencies

  def late_loans = loans.select { |loan| late.key?(loan.id) }

  # Per currency first, so dollars are never added to rupees
  def sum_loans(some)
    currencies.total(some.group_by(&:currency).transform_values { |same| same.sum(0.to_d) { |loan| yield(loan).to_d } })
  end

  def sum_dues(dates, column)
    currencies.total(due_totals.select { |row| dates.cover?(row[1]) }.group_by(&:first).transform_values { |rows| rows.sum(0.to_d) { |r| r[column].to_d } })
  end

  # [currency, due date, owed, received]: one grouped query for the chart and the quarter
  def due_totals
    @due_totals ||= begin
      from = [on.beginning_of_month << MONTHS_BACK, quarter.first].min
      to = [(on.beginning_of_month >> MONTHS_AHEAD).end_of_month, quarter.last].max
      LoanDue.live.joins(:loan).where(loan_id: LoanAttentionList.lent(Loan.where(id: loans.map(&:id))).select(:id), due_on: from..to)
             .group("loans.currency", "loan_dues.due_on").pluck("loans.currency", "loan_dues.due_on", Arel.sql("SUM(#{LoanAttentionList::OWED})"), Arel.sql("SUM(loan_dues.settled_cents)"))
    end
  end

  # nil, and the loan is named, while its rate isn't known
  def yearly_cents(loan)
    rate = rate_today(loan)
    return loan.outstanding_cents * rate / 100 if rate

    @no_rate_loans << loan
    nil
  end

  # Interest a year in percent, added interest (PIK) included
  def rate_today(loan)
    version = list.terms_of(loan) or return
    return rate_of_list(loan, version) if version.uploaded?

    interest = version.terms["interest"].to_h
    pik = LoanTerms.number(interest["pik_rate_pct"]) || 0
    if interest["type"] == "floating"
      # The builder decides the reset, floor and cap, as it does for the payments
      line = LoanScheduleBuilder.call(terms: version.terms, rates: { interest["benchmark"] => series(interest["benchmark"]) }, today: on).find { |l| l.period_from <= on && l.period_to > on }
      return line&.rate_pct && (line.rate_pct + pik)
    end
    step = Array(interest["steps"]).rfind { |s| LoanTerms.date(s["from"]) <= on }
    LoanTerms.number(step ? step["rate_pct"] : interest["rate_pct"])&.+(pik)
  end

  # A payment list has no rate: this period's interest, as a yearly rate on the amount lent
  def rate_of_list(loan, version)
    row = Array(version.terms["lines"]).find { |l| LoanTerms.date(l["period_from"]) <= on && LoanTerms.date(l["due_on"]) > on } or return
    days = (LoanTerms.date(row["due_on"]) - LoanTerms.date(row["period_from"])).to_i
    LoanTerms.cents(row["interest"]).to_d * 365 / days / loan.outstanding_cents * 100
  end

  def series(benchmark) = (@series ||= {})[benchmark] ||= BenchmarkRate.series(fund.entity_id, benchmark)

  def pct(part, whole) = whole.positive? ? (part * 100 / whole) : nil
end
