# ⑥ Every figure on the Overview, from one set of loans: the six cards, the list, the monthly chart and the split by
# days late. Totals are in the fund's currency; a loan whose currency has no rate is left out and named (missing).
# A ratio is nil when there is nothing to divide by, and the page shows n/a.
# Running yield and At risk 90+ are the standard loan ratios (config/debt_ratios.yml), worked out for today.
# Worked examples H35, H36, H38, E31, E32, E36 — openspec/changes/debt-fund-management/business-rules.md#3-monitoring-screens--phase-2
# H60, H62 — business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanOverviewFigures
  Bucket = Struct.new(:key, :label, :cents, :loans, keyword_init: true)
  Month = Struct.new(:starts_on, :expected, :received, keyword_init: true)
  NextDue = Struct.new(:date, :cents, :loans, keyword_init: true)
  # [key, label, days late from, to]. Day 90 is in the last one, as in At risk 90+
  BUCKETS = [["none", "Not late", 0, 0], ["1_29", "1–29 days", 1, 29], ["30_59", "30–59 days", 30, 59], ["60_89", "60–89 days", 60, 89],
             ["90_on", "90 days or more", 90, nil]].freeze
  MONTHS_BACK = 5
  MONTHS_AHEAD = 6

  attr_reader :fund, :on

  delegate :loans, :late, :in_grace, to: :list

  def initialize(fund, user:, on: Time.zone.today)
    @fund = fund
    @user = user
    @on = on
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

  # The two cards that are also saved ratios. Worked out by the same definitions, for today, so a card and the ratio saved
  # for the same day always agree (H62). nil when it failed, which is reported
  def running_yield = ratio("running_yield")
  def at_risk = ratio("at_risk_90")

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
             .group("loans.currency", "loan_dues.due_on").pluck("loans.currency", "loan_dues.due_on", Arel.sql("SUM(#{LoanAttentionList::OWED})"), Arel.sql("SUM(loan_dues.settled_cents - loan_dues.non_cash_cents)"))
    end
  end

  def ratio(key)
    @ratios ||= DebtRatioCalcs.call(fund, on, only: %w[running_yield at_risk_90], loans:).index_by { |result| result.definition.key }
    @ratios[key]
  end

  def pct(part, whole) = whole.positive? ? (part * 100 / whole) : nil
end
