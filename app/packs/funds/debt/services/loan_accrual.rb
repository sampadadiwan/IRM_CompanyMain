# ④ Interest earned by a date but not yet due, in the loan's currency. Payments already due are owed, not accrued.
# Reads the dues, so an uploaded list, a step-up or a part-period all work the same way.
# Earned by days of the period (H31). "Equal instalments" also lands exactly on each whole month, so each month of a
# quarter earns the same (H30).
#
# Two readings of "by a date":
#   the loan page, any morning — the days that have passed. Today isn't over, so it doesn't count yet
#   the end of a month (whole_day) — that day counts too, so a month earns all of its own days and none of the next (Q1)
# A draw, an early repayment, a restructure or a new rate part-way through a period changes what is earned from that day on.
# The payment says which part of it runs from when (LoanScheduleBuilder#earned_parts), so days already counted never change.
#
# The day is only ever moved between two months: once a payment is due, all of it is owed and none of it is accrued.
#
# `as_of` is what counts as income: nothing while the loan is in non-accrual, and only the days since it returned after
# that (H55, E49). `earned` is what the borrower owes for the days passed, whatever the fund counts.
# Worked examples H30, H31 — openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
# H55, E49, H60 — business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanAccrual
  def self.as_of(loan, date, dues: loan.loan_dues.select { |d| d.kind == "scheduled" && !d.state.in?(%w[replaced cancelled written_off]) }, whole_day: false)
    all = earned(loan, date, dues:, whole_day:)
    from, to = loan.non_accrual_periods.select { |start, _| start <= date }.max_by(&:first)
    return all if from.nil?
    return 0.to_d if to.nil? || date < to

    # Earned before the return: counted only when it is received
    [all - earned(loan, to, dues: dues.select { |d| d.due_on > date }), 0.to_d].max
  end

  def self.earned(loan, date, dues:, whole_day: false)
    first_lent = loan.loan_draws.map(&:drawn_on).min
    # Interest is earned on the days before this one
    upto = whole_day ? date + 1 : date
    return 0.to_d if first_lent.nil? || upto <= first_lent

    monthly = loan.active_version&.terms&.dig("interest", "method") == "equal"
    dues.sum(0.to_d) do |due|
      # Owed from its due date, so a payment due on the day itself is no longer accrued, and one due tomorrow still is
      next 0.to_d unless due.due_on > date

      parts_of(due).sum(0.to_d) do |from, cents|
        # Nothing is earned before the money was lent
        start = [from, first_lent].max
        next 0.to_d unless start < upto

        # Earned by the agreed date. When a weekend moves the payment on, all of it stays accrued until it is due
        earned = if due.original_on <= upto then 1
                 else (month_ends(start, date, due.original_on) if whole_day && monthly) || part(start, upto, due.original_on, monthly)
                 end
        cents * earned
      end.round
    end
  end

  # [[date, cents], …]: what is earned evenly from each date to the end of the period. One part, unless something changed inside it
  def self.parts_of(due)
    parts = due.earned_from if due.respond_to?(:earned_from)
    return [[due.period_from, due.interest_cents + due.pik_cents]] if parts.blank?

    parts.map { |on, interest, pik| [Date.parse(on), interest.to_d + pik.to_d] }
  end

  # The part of start → finish that has passed by `date`
  def self.part(start, date, finish, monthly)
    by_days = (date - start).to_i.to_d / (finish - start).to_i
    whole = months(start, finish) if monthly
    return by_days if whole.nil? || whole.zero?

    done = (0..whole).to_a.rindex { |n| start >> n <= date }
    return done.to_d / whole if start >> done == date

    # Kept between the two month marks, so the figure never falls from one day to the next
    by_days.clamp(done.to_d / whole, (done + 1).to_d / whole)
  end

  # A period from one month end to another, such as 31/12 → 31/03 or 30/06 → 30/09: its months are whole at each month
  # end, so nothing is taken from the month after (H30). nil for any other period
  def self.month_ends(start, date, finish)
    return unless [start, date, finish].all? { |d| d == d.end_of_month }

    month_count(start, date).to_d / month_count(start, finish)
  end

  # Whole months between two dates, or nil
  def self.months(from, to)
    n = month_count(from, to)
    n if from >> n == to
  end

  def self.month_count(from, to) = ((to.year - from.year) * 12) + to.month - from.month
  private_class_method :parts_of, :part, :month_ends, :months, :month_count
end
