# frozen_string_literal: true

# Cost, value and multiple on several days in one answer (compare_portfolio_holdings, as_of_dates).
#
# Why it exists (Dec 27, 2026): "how has Fund I's value moved over the last three quarter ends?" took three lookups, and the model then set
# rows of different days side by side itself. Each day here is view returns as it is worked out for that day alone, so a figure in this answer
# is the figure that day gives on its own. Purchases and sales are read once for all the days.
class PortfolioHoldingHistory
  MAX_DATES = 8
  # The columns of view returns that mean something day by day
  COLUMNS = %i[portfolio_company fund instrument sector currency status as_of as_of_date invested cost_of_remaining fmv moic total_gain share_of_value_percent].freeze

  # @param dates [Array<String>] whole dates, none in the future
  # @param given [Hash] every other argument of the lookup
  def initialize(user:, dates:, **given)
    @user = user
    @dates = Array(dates)
    @given = given
  end

  # @return [Array<Hash>, Hash] each line's days oldest first, then the totals day by day, or { error: }
  def call
    return { error: "This comparison is for the firm's own team." } if @user.curr_role_investor?

    problem = problem_with_arguments
    return { error: problem } if problem

    days = @dates.map { |date| PortfolioCompanyReading.whole_date(date) }.uniq.sort
    return { error: "as_of_dates needs 2 to #{MAX_DATES} different days. For one day use as_of." } unless days.size.between?(2, MAX_DATES)
    return { error: "as_of_dates has a day in the future: CapHive holds no forecast." } if days.last > Time.zone.today

    answers = days.map { |day| on(day) }
    refused = answers.find { |answer| answer.is_a?(Hash) }
    refused || set_out(answers.flatten)
  rescue Date::Error
    { error: "as_of_dates must be dates as YYYY-MM-DD." }
  rescue PortfolioHoldingFigures::TooMany
    { error: "That is too many purchases and sales to read at once: pass fund_ids for one fund." }
  end

  private

  # What does not go with several days is refused, never dropped in silence
  def problem_with_arguments
    others = @given.slice(:as_of, :from, :price_older_than_months, :what_if_change_percent, :what_if_multiple).compact_blank.keys
    return "as_of_dates does not go with #{others.join(', ')}." if others.any?

    "as_of_dates is only for view returns. For what was bought, sold and gained between two days use view movement." if @given[:view].present? && @given[:view] != "returns"
  end

  def on(day)
    @figures ||= PriceResolver.with_cache { PortfolioHoldingFigures.new(user: @user, fund_ids: fund_ids) }
    # The limit is applied to the lines, below: the largest three of each day could be five different companies
    PortfolioHoldingComparison.new(user: @user, **@given, view: "returns", as_of: day.iso8601, limit: PortfolioHoldingComparison::EVERY_ROW, figures: @figures).call
  end

  # 425, "425" and 425.0 are one id, as the comparison reads them: one dropped here would load every fund instead. Anything else the
  # comparison refuses, in its own words
  def fund_ids = Array(@given[:fund_ids]).filter_map { |id| PortfolioHoldingComparison.whole(id) }

  def set_out(rows)
    totals, lines = rows.partition { |row| row[:row_type] == PortfolioHoldingComparison::TOTAL }
    # In the order asked for, as it is on the last day; then what was no longer there by then
    order = lines.group_by { |row| row[:as_of_date] }.values.reverse.flatten(1).map { |row| key(row) }.uniq
    kept = largest(lines, order)
    # A total's name counts its rows ("Total of 9"), which changes from day to day: totals go by currency
    left_out = lines.reject { |row| kept.include?(key(row)) }.group_by { |row| row.values_at(:as_of_date, :currency) }.transform_values(&:size)
    [*lines.group_by { |row| key(row) }.values_at(*kept).flat_map { |same| with_changes(same) },
     *totals.group_by { |row| row[:currency] }.values.flat_map { |same| with_changes(same, left_out:) }]
  end

  # The record a line is about, the same on every day. Not its names: Kirana's row reads "Fund I" until Fund II buys in
  def key(row) = [row[:view_link] || row[:sector], row[:currency]]

  # Cut here, for all the days at once: cut day by day, a holding outside one day's first fifty read as sold. Each currency has its own
  # first rows, as in the comparison
  def largest(lines, order)
    limit = @given[:limit].present? ? @given[:limit].to_i.clamp(1, 200) : PortfolioHoldingComparison::DEFAULT_ROWS
    values = lines.group_by { |row| key(row) }.transform_values { |same| same.last[:fmv].to_f }
    order = order.sort_by { |name| -values[name] } if @given[:limit].present?
    order.group_by(&:last).values.flat_map { |same| same.first(limit) }
  end

  def with_changes(same, left_out: {})
    same.each_with_index.map do |row, at|
      # Only against the day asked for just before: a line that was not there on that day has no change since it
      before = same[at - 1] if at.positive? && same[at - 1][:as_of_date] == day_before[row[:as_of_date]]
      change = (row[:fmv] - before[:fmv]).round(2) if before && row[:fmv] && before[:fmv]
      others = left_out[row.values_at(:as_of_date, :currency)]
      note = [("#{others} other #{others == 1 ? 'line is' : 'lines are'} counted here and not listed." if others), kept_note(row)].compact.join(" ").presence
      # Bought and sold are in the change: a purchase of 3 crore is not a gain of 3 crore
      row.slice(*COLUMNS).merge(change_since_date_before: change, row_type: row[:row_type], note:, view_link: row[:view_link])
    end
  end

  # day => the day asked for before it, both as the rows write them
  def day_before = @day_before ||= @dates.map { |date| PortfolioCompanyReading.whole_date(date).iso8601 }.uniq.sort.each_cons(2).to_h(&:reverse)

  # What is said of a missing IRR has no column here to belong to
  def kept_note(row) = row[:note].to_s.gsub(/No IRR (was worked out to this date|has been worked out)\.|An IRR belongs to one fund: ask by holding\.|This IRR is before fees\..*\z/, "").squish.presence
end
