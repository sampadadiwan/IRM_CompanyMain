# Dates of a recurring schedule (an RRULE such as "FREQ=MONTHLY;INTERVAL=3") that fall in a range.
# Parses rules the same way RecurringTaskGeneratorJob does - including its QUARTERLY special case,
# which IceCube does not understand - so the calendar shows the same dates the tasks are made for.
module RecurrenceDates
  # Hard cap per call: a daily rule over a long range must not build thousands of dates
  MAX = 60

  module_function

  # @param rrule [String] e.g. "FREQ=QUARTERLY", "MONTHLY;INTERVAL=3"
  # @param start [Date] first occurrence (the schedule's anchor)
  # @param from [Date], to [Date] inclusive range wanted
  # @param until_date [Date, nil] last allowed occurrence
  # @return [Array<Date>] (empty if the rule cannot be parsed)
  def between(rrule, start:, from:, to:, until_date: nil)
    return [] if rrule.blank? || start.nil? || to < from

    schedule = IceCube::Schedule.new(start.in_time_zone)
    rule = parse(rrule)
    rule.until(until_date.in_time_zone.end_of_day) if until_date
    schedule.add_recurrence_rule(rule)
    schedule.occurrences_between(from.in_time_zone.beginning_of_day, to.in_time_zone.end_of_day)
            .first(MAX).map(&:to_date)
  rescue StandardError => e
    Rails.logger.warn("[RecurrenceDates] cannot expand #{rrule.inspect}: #{e.message}")
    []
  end

  def parse(rrule)
    str = rrule.include?("FREQ=") ? rrule : "FREQ=#{rrule}"
    if str.include?("FREQ=QUARTERLY")
      interval = str[/INTERVAL=(\d+)/, 1] || 1
      IceCube::Rule.monthly(interval.to_i * 3)
    else
      IceCube::Rule.from_ical(str)
    end
  end
end
