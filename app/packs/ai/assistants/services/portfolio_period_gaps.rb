# frozen_string_literal: true

# Which period ends lie between two reports that should have had a report of their own. Shared by the KPI series (compare_portfolio_kpis) and
# the list of what a company sent (company_submissions), so that both call the same quarter missing.
module PortfolioPeriodGaps
  # KpiReport#period, in small letters => months from one report to the next. Year-to-date reports have no fixed step
  MONTHS = { "month" => 1, "quarter" => 3, "half year" => 6, "year" => 12 }.freeze
  # A report dated a few days off its period end is still that period's: ten days for each month of the period
  SLACK_DAYS = 10

  module_function

  # @param earlier [Date] the period end of one report
  # @param later [Date] the period end of the next one
  # @param period [String] what the reports cover, e.g. "quarter"
  # @return [Array<Date>] the period ends with no report, oldest first
  def between(earlier, later, period)
    step = MONTHS[period.to_s.downcase]
    return [] unless step

    month_end = earlier == earlier.end_of_month
    missing = []
    # Counted from the first date each time: 31 December plus three months, twice, must not drift to the 30th
    (1..).each do |n|
      date = earlier >> (step * n)
      date = date.end_of_month if month_end
      return missing if date >= later - (step * SLACK_DAYS)

      missing << date
    end
  end
end
