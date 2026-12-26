# ④ Interest earned by a date but not yet due, in the loan's currency. Payments already due are owed, not accrued.
# Reads the dues, so an uploaded list, a step-up or a part-period all work the same way.
# Earned by days of the period (H31). "Equal instalments" also lands exactly on each whole month, so each month of a
# quarter earns the same (H30).
# Worked examples H30, H31 — openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
class LoanAccrual
  def self.as_of(loan, date, dues: loan.loan_dues.select { |d| d.kind == "scheduled" && !d.state.in?(%w[replaced cancelled]) })
    first_lent = loan.loan_draws.map(&:drawn_on).min
    return 0.to_d if first_lent.nil? || date <= first_lent

    monthly = loan.active_version&.terms&.dig("interest", "method") == "equal"
    dues.sum(0.to_d) do |due|
      # Nothing is earned before the money was lent
      start = [due.period_from, first_lent].max
      next 0.to_d unless start < date && due.due_on > date

      # Earned by the agreed date. When a weekend moves the payment on, all of it stays accrued until it is due
      earned = due.original_on <= date ? 1 : part(start, date, due.original_on, monthly)
      ((due.interest_cents + due.pik_cents) * earned).round
    end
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

  # Whole months between two dates, or nil
  def self.months(from, to)
    n = ((to.year - from.year) * 12) + to.month - from.month
    n if from >> n == to
  end
  private_class_method :part, :months
end
