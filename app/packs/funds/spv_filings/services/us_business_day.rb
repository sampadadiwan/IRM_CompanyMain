# ④ US business days for filing deadlines: a deadline on a weekend or federal holiday moves to the next business day
# (SEC Form D rule). The 11 federal holidays are computed, observed days included; one-off closures are not known here.
# Worked examples E5, E6 — openspec/changes/us-spv-filings/business-rules.md
module UsBusinessDay
  # The SEC's and the signature day's clock
  ZONE = "Eastern Time (US & Canada)".freeze

  module_function

  def roll(date)
    # The holiday list of the next year too: New Year's Day may be observed on Dec 31
    holidays = holidays(date.year) + holidays(date.year + 1)
    date += 1 while date.on_weekend? || holidays.include?(date)
    date
  end

  # The US calendar day of a moment, e.g. a signature at 9pm in New York (already the next day in UTC and in India)
  def day_of(time)
    time.in_time_zone(ZONE).to_date
  end

  def holidays(year)
    fixed = [[1, 1], [6, 19], [7, 4], [11, 11], [12, 25]].map { |month, day| observed(Date.new(year, month, day)) }
    # 1 = Monday, 4 = Thursday
    fixed + [nth(year, 1, 1, 3), nth(year, 2, 1, 3), last_monday(year, 5), nth(year, 9, 1, 1), nth(year, 10, 1, 2), nth(year, 11, 4, 4)]
  end

  # Saturday holidays are observed on Friday, Sunday ones on Monday
  def observed(date)
    return date - 1 if date.saturday?

    date.sunday? ? date + 1 : date
  end

  def nth(year, month, wday, count)
    first = Date.new(year, month, 1)
    first + ((wday - first.wday) % 7) + ((count - 1) * 7)
  end

  def last_monday(year, month)
    last = Date.new(year, month, -1)
    last - ((last.wday - 1) % 7)
  end
end
