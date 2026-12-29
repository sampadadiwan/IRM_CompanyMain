# frozen_string_literal: true

# Has our value moved with the business? The price of each holding against its company's revenue and EBITDA (compare_value_with_trading).
#
# Why it exists (Dec 21, 2026): "is Kirana's mark justified by its growth", "what revenue multiple are we holding it at" and "which marks have not
# moved though the company has" each needed a valuation, two years of KPIs and a division, which no lookup joined.
#
# One row per company, over the year to its latest reported quarter:
#   price_change_over_year_percent     the price now against the price in force a year before. Per unit, so buying more does not look like growth
#   revenue_change_percent   the last twelve months against the twelve before
#   revenue_multiple         the company's recorded valuation divided by the last twelve months' revenue, now and a year before
#   reading                  one plain sentence that puts the two together. It says what moved, never whether the price is right
#
# "Since March" is another question (Dec 21, 2026: it was answered over a year). With `since`, the price now is set against the price in force on
# that day, and the latest period's revenue and EBITDA against the same kind of period ended by then.
class PortfolioValueTrading < PortfolioCompanyReading
  # A day or two into April still means the quarter to March
  DAYS_INTO_NEXT = 5

  # @param since [String, nil] a whole date
  def initialize(since: nil, **)
    super(**)
    @since = since.presence
  end

  # Price and revenue within this many points of each other have moved together
  APART = 10

  private

  def rows
    return rows_since if @since

    @trading = kpi_rows(add_up: "last_12_months", compare_with: "year_ago")
    @now = @figures.prices_with_previous(@today).transform_values(&:first)
    priced = @companies.keys.select { |id| held(id).any? }
    @largest = priced.index_with { |id| held(id).max_by { |one| @figures.at(@today)[one.id].fmv } }
    # Every company has a day of its own to look back to
    @then = @figures.prices_on(priced.to_h { |id| [@largest[id].id, year_before(id)] })

    built = priced.map { |id| row(id) }
    raise Refused, "Nothing is held in these companies today." if built.empty?

    built.sort_by { |row| [row[:value_ahead_by_points] ? 0 : 1, -row[:value_ahead_by_points].to_f, row[:price_change_over_year_percent] ? 0 : 1, row[:portfolio_company]] }
  end

  def rows_since
    from = PortfolioCompanyReading.whole_date(@since)
    raise Refused, "since must be a day before today." unless from < @today

    # The quarter that had ended by then: "since 15 May" is set against the figures to March
    @trading = kpi_rows
    @earlier = kpi_rows(as_of: ((from + DAYS_INTO_NEXT).beginning_of_quarter - 1).iso8601)
    @now = @figures.prices_with_previous(@today).transform_values(&:first)
    priced = @companies.keys.select { |id| held(id).any? }
    @largest = priced.index_with { |id| held(id).max_by { |one| @figures.at(@today)[one.id].fmv } }
    @then = @figures.prices_on(priced.to_h { |id| [@largest[id].id, from] })
    raise Refused, "Nothing is held in these companies today." if priced.empty?

    priced.map { |id| row_since(id, from) }.sort_by { |row| [row[:value_ahead_by_points] ? 0 : 1, -row[:value_ahead_by_points].to_f, row[:portfolio_company]] }
  rescue Date::Error
    raise Refused, "since must be a date as YYYY-MM-DD."
  end

  def row_since(id, from)
    holding = @largest[id]
    now = @now[holding.id]
    before = @then[holding.id]
    revenue, revenue_then, revenue_change = moved_since(id, "Revenue")
    ebitda, ebitda_then, ebitda_change = moved_since(id, "EBITDA")
    price_change = percent_change(before.cents, now.cents) if now && before
    { portfolio_company: @companies[id], portfolio_company_id: id, since: from.iso8601, price_change_since_percent: price_change, revenue_change_since_percent: revenue_change,
      ebitda_change_since_percent: ebitda_change, value_ahead_by_points: (price_change && revenue_change ? (price_change - revenue_change).round(1) : nil),
      price_then: (major(before.cents) if before), price_then_date: before&.date&.iso8601, price_now: (major(now.cents) if now), price_date: now&.date&.iso8601, price_source: now&.source,
      instrument_currency: @figures.instrument_currency(holding), revenue_then: revenue_then[:value], revenue_now: revenue[:value], revenue_unit: revenue[:unit],
      ebitda_then: ebitda_then[:value], ebitda_now: ebitda[:value], period: revenue[:period], figures_then: revenue_then[:as_of_date], figures_to: revenue[:as_of_date],
      reading: reading(price_change, { change: revenue_change }, now, before, "No price on that day"), note: note_since(id, revenue, revenue_then, revenue_change), view_link: "/investors/#{id}" }
  end

  # Its latest figure, the one then, and the change between them when they are of one kind and one came after the other
  # @return [Array(Hash, Hash, Float)]
  def moved_since(id, name)
    now, before = [@trading, @earlier].map { |rows| rows[[id, name]].to_h }
    alike = now.values_at(:period, :unit, :denomination, :currency) == before.values_at(:period, :unit, :denomination, :currency) && [now, before].none? { |row| row[:unit_doubtful] }
    change = percent_change(before[:value], now[:value]) if alike && now[:value] && before[:value] && now[:as_of_date] > before[:as_of_date]
    [now, before, change]
  end

  def note_since(id, revenue, revenue_then, change)
    words = [revenue[:note]]
    words << "One #{revenue[:period].to_s.downcase} against another: part of the change can be the season." if change
    words << (revenue_then[:value] ? "No newer Revenue than the one then to set it against." : "No Revenue on record for then.") if change.nil? && revenue[:value]
    words << no_revenue if revenue.empty?
    words << "Held through several instruments: this is the largest." if held(id).map(&:instrument_id).uniq.many?
    words.compact.join(" ").presence
  end

  # The day the earlier price is read: a year before the newest thing known, the price or the figures. Read a year before the figures only,
  # Sahaay's September 2026 price was set against March 2025's: 18 months of price beside 12 of revenue turned the reading round (Dec 21, 2026)
  def year_before(id) = ([reported_on(id), @now[@largest[id].id]&.date&.to_date].compact.max || @today) << 12

  def reported_on(id) = @trading[[id, "Revenue"]]&.dig(:as_of_date)&.then { |date| Date.iso8601(date) }

  def row(id)
    holding = @largest[id]
    now = @now[holding.id]
    before = @then[holding.id]
    revenue = @trading[[id, "Revenue"]] || {}
    ebitda = @trading[[id, "EBITDA"]] || {}
    price_change = percent_change(before.cents, now.cents) if now && before
    { portfolio_company: @companies[id], portfolio_company_id: id, price_change_over_year_percent: price_change, revenue_change_percent: revenue[:change],
      value_ahead_by_points: (price_change && revenue[:change] ? (price_change - revenue[:change].to_f).round(1) : nil),
      ebitda_last_12_months: ebitda[:value], ebitda_year_before: ebitda[:compared_value], revenue_last_12_months: revenue[:value], revenue_year_before: revenue[:compared_value],
      revenue_unit: revenue[:unit], figures_to: revenue[:as_of_date], instrument_currency: @figures.instrument_currency(holding), price_now: (major(now.cents) if now), price_date: now&.date&.iso8601,
      price_source: now&.source, price_year_before: (major(before.cents) if before), price_year_before_date: before&.date&.iso8601,
      company_valuation: (major(now.company_cents) if now&.company_cents.to_d.positive?), revenue_multiple: multiple(now, revenue, :value, holding),
      revenue_multiple_year_before: multiple(before, revenue, :compared_value, holding), reading: reading(price_change, revenue, now, before),
      note: note(id, holding, now, before, revenue), view_link: "/investors/#{id}" }
  end

  # The company's valuation over its yearly revenue, both as full amounts. The valuation is in the instrument's currency
  def multiple(price, revenue, column, holding)
    return if price.nil? || !price.company_cents.to_d.positive? || revenue[:unit_doubtful] || !revenue[column].to_d.positive?
    return if other_currency?(revenue, holding)

    full = revenue[column].to_d * KpiWorkbookReader::DENOMINATION_MULTIPLIERS.fetch(revenue[:denomination].to_s, 1)
    (price.company_cents.to_d / 100 / full).round(2).to_f
  end

  def other_currency?(revenue, holding) = revenue[:currency].present? && revenue[:currency] != @figures.instrument_currency(holding)

  def reading(price_change, revenue, now, before, none = "No price a year before")
    change = revenue[:change]
    return "#{none} to compare with." if price_change.nil?
    # No valuation since: the price did not follow the business either way
    return "The price has not been changed since #{day(now.date)}#{"; revenue moved #{change}%" if change}." if now.id == before.id
    return "No revenue for both dates to set it against." if change.nil?

    gap = price_change - change.to_f
    return "Price and revenue moved about the same." if gap.abs <= APART

    gap.positive? ? "The price rose faster than revenue." : "Revenue did better than the price."
  end

  # Twelve months could not be added up. "On record" would be wrong of a company with three quarters
  def no_revenue
    return "You do not have access to KPIs, so there is no revenue to set it against." unless kpis_open?

    kpi_there?("Revenue") ? "There is not a full year of Revenue on record." : "No KPI called Revenue is reported here."
  end

  def note(id, holding, now, before, revenue)
    words = []
    words << revenue[:note]
    words << no_revenue if revenue.empty?
    words << "No price is recorded." if now.nil?
    words << "Valued at what was paid: no valuation has been recorded since." if now&.source == "cost"
    words << "No price a year before." if now && before.nil?
    words << "No valuation of the whole company is recorded, so there is no multiple." if now && !now.company_cents.to_d.positive?
    words << "The revenue is not in the currency of the valuation, so there is no multiple." if other_currency?(revenue, holding)
    # Dividing needs one currency on both sides. None is recorded on most KPIs: the assumption is said, not hidden
    words << "The revenue has no currency recorded: the multiple takes it to be #{@figures.instrument_currency(holding)}." if revenue[:value] && revenue[:currency].blank? && multiple(now, revenue, :value, holding)
    words << "Held through several instruments: this is the largest." if held(id).map(&:instrument_id).uniq.many?
    words.compact.join(" ").presence
  end
end
