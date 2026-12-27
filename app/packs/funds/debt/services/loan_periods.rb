# ⑦ Which periods a fund closes: whole months or calendar quarters, one after the other. The first may be any that has
# ended, so a fund can start closing when it likes.
# Worked examples H63, H64, E56 — openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5
module LoanPeriods
  # Offered for a first close
  FIRST_CHOICES = 8

  module_function

  # The month or quarter a day is in
  def containing(date, setting) = setting.close_frequency == "monthly" ? date.all_month : date.all_quarter

  # The one after a close. It starts the next day, also when the fund has changed from months to quarters
  def after(close, setting)
    from = close.period_to + 1
    from..containing(from, setting).last
  end

  # What to close next: after the last close, or the latest period that has ended
  def next(fund, setting: LoanSetting.for(fund), last: LoanPeriodClose.latest(fund.id), on: Time.zone.today)
    return after(last, setting) if last

    current = containing(on, setting)
    current.last <= on ? current : containing(current.first - 1, setting)
  end

  # The period that ends on a day the user asked for, or nil when no period ends then
  def ending(date, setting:, last:)
    period = containing(date, setting)
    # Not the last day of a period, or one that hasn't begun
    return if period.last != date || period.first > Time.zone.today

    last&.period_to&.between?(period.first, period.last - 1) ? after(last, setting) : period
  end

  # Newest first, back to the first money lent
  def first_choices(fund, setting:, on: Time.zone.today)
    lent = LoanDraw.where(loan_id: Loan.where(fund_id: fund.id).select(:id)).minimum(:drawn_on)
    return [] if lent.nil?

    periods = [self.next(fund, setting:, last: nil, on:)]
    periods << containing(periods.last.first - 1, setting) while periods.size < FIRST_CHOICES && periods.last.first > lent
    periods.select { |period| period.last >= lent }
  end
end
