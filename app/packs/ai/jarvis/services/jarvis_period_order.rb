# frozen_string_literal: true

# One ordering for the values a comparison or chart runs across (design D11): time order when every value is a date or month,
# natural order otherwise. KPI `as_of` comes back from the tool as the locale's own date text ("31/03/2026"), so sorting it as
# text would put 30/06 before 31/03; "Call 10" sorted as text would come before "Call 3".
#
# The pivot columns and the chart's x-axis both call this, so they always agree.
#
# @see openspec/changes/add-jarvis-console/design.md (D11), lld.md (Algorithms "Period parse")
module JarvisPeriodOrder
  module_function

  # @param values [Array<String>] distinct across / x values
  # @return [Array(Array<String>, Symbol)] the values in order, and :time or :natural
  def sort(values)
    list = values.map(&:to_s).uniq
    dates = list.index_with { |value| parse(value) }
    return [list.sort_by { |value| [dates.fetch(value), value] }, :time] if list.any? && dates.values.all?

    [list.sort_by { |value| natural_key(value) }, :natural]
  end

  # @return [Date, nil] the date a value stands for: ISO, the locale's default date format, "Mar 2026" or "March 2026"
  def parse(value)
    text = value.to_s.strip
    [-> { Date.iso8601(text) }, -> { Date.strptime(text, I18n.t("date.formats.default")) },
     -> { Date.strptime(text, "%b %Y") }, -> { Date.strptime(text, "%B %Y") }].each do |attempt|
      return attempt.call
    rescue ArgumentError, TypeError
      next
    end
    nil
  end

  # "Call 10" -> ["call ", 10]: digit runs compare as numbers, the rest case-insensitively. A text part and a number part never
  # meet in one position because the runs alternate, but a value starting with a digit gets a leading "" so keys line up.
  def natural_key(value)
    parts = value.to_s.downcase.scan(/\d+|\D+/)
    parts.unshift("") if parts.first&.match?(/\A\d/)
    parts.map.with_index { |part, index| index.odd? ? part.to_i : part }
  end
end
