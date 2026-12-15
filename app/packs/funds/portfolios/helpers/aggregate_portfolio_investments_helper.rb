module AggregatePortfolioInvestmentsHelper
  def investment_fmv_by_company(fund, **options)
    portfolio_investments = fund.portfolio_investments.includes(:portfolio_company).group(:investor_name).sum(:fmv_cents)
    grouped = portfolio_investments.map { |name, fmv_cents| [name, fmv_cents / 100.0] }
    chart_data = group_chart_data_for_pie(grouped, limit: 10)

    options[:id] ||= "investment_fmv_by_company_chart_#{fund.id}"
    pie_chart_with_options(chart_data, **options)
  end

  def investment_fmv_by_companies(fund, portfolio_company_ids, **options)
    portfolio_investments = fund.portfolio_investments.includes(:portfolio_company).where(portfolio_company_id: portfolio_company_ids).group(:portfolio_company_name).sum(:fmv_cents)
    grouped = portfolio_investments.map { |name, fmv_cents| [name, fmv_cents / 100.0] }
    chart_data = group_chart_data_for_pie(grouped, limit: 10)

    options[:id] ||= "investment_fmv_by_companies_chart_#{fund.id}"
    pie_chart_with_options(chart_data, **options)
  end

  # Generate a pie chart for portfolio investments grouped by sector
  # Filters out zero values and applies smart grouping:
  # - If ≤ limit non-zero sectors: shows all
  # - If > limit non-zero sectors: shows (limit-1) + "Others"
  #
  # @param entity [Entity] The entity to fetch investments for
  # @param fund_ids [Array<Integer>] Fund IDs to filter by
  # @param portfolio_company_ids [Array<Integer>] Portfolio company IDs to filter by
  # @param sectors_to_include [Array<String>, String] Sectors to include (comma-separated or array)
  # @param attr [String] Attribute to sum ('fmv' or 'bought_amount')
  # @param limit [Integer] Maximum number of slices to show (default: 10)
  # @return [String] HTML for pie chart
  def investment_chart_by_sectors(entity, fund_ids, portfolio_company_ids, sectors_to_include, attr, limit: 10, **options)
    grouped = investment_grouped_data_by_sectors(entity, fund_ids, portfolio_company_ids, sectors_to_include, attr)
    chart_data = group_chart_data_for_pie(grouped, limit: limit)

    options[:id] ||= "investment_chart_by_sectors_chart_#{entity.id}"
    pie_chart_with_options(chart_data, **options)
  end

  # Generate a pie chart for portfolio investments grouped by company
  # Filters out zero values and applies smart grouping:
  # - If ≤ limit non-zero companies: shows all
  # - If > limit non-zero companies: shows (limit-1) + "Others"
  #
  # @param entity [Entity] The entity to fetch investments for
  # @param fund_ids [Array<Integer>] Fund IDs to filter by
  # @param attr [String] Attribute to sum ('fmv' or 'bought_amount')
  # @param portfolio_company_ids [Array<Integer>] Portfolio company IDs to filter by
  # @param limit [Integer] Maximum number of slices to show (default: 10)
  # @return [String] HTML for pie chart
  def investment_chart_by_companies(entity, fund_ids, attr, portfolio_company_ids = [], limit: 10, **options)
    grouped = investment_grouped_data_by_companies(entity, fund_ids, attr, portfolio_company_ids)
    chart_data = group_chart_data_for_pie(grouped, limit: limit)

    options[:id] ||= "investment_chart_by_companies_chart_#{entity.id}"
    pie_chart_with_options(chart_data, **options)
  end

  def investment_bought_by_company(fund, **options)
    portfolio_investments = fund.portfolio_investments.buys.where(quantity: 0..).includes(:portfolio_company).group(:investor_name).sum(:amount_cents)
    grouped = portfolio_investments.map { |name, amount_cents| [name, amount_cents / 100.0] }
    chart_data = group_chart_data_for_pie(grouped, limit: 10)

    options[:id] ||= "investment_bought_by_company_chart_#{fund.id}"
    pie_chart_with_options(chart_data, **options)
  end

  def investment_sold_by_company(fund, **options)
    portfolio_investments = fund.portfolio_investments.sells.includes(:portfolio_company).group(:investor_name).sum(:amount_cents)
    grouped = portfolio_investments.map { |name, amount_cents| [name, amount_cents / 100.0] }
    chart_data = group_chart_data_for_pie(grouped, limit: 10)

    options[:id] ||= "investment_sold_by_company_chart_#{fund.id}"
    pie_chart_with_options(chart_data, **options)
  end

  def investment_holding_cost_by_company(fund, **options)
    portfolio_investments = fund.portfolio_investments.buys.includes(:fund).group_by(&:portfolio_company_name)

    grouped = portfolio_investments.transform_values do |pis|
      pis.sum { |pi| pi.net_quantity * pi.cost.to_d }
    end

    # transform_values returns a hash keyed by company name -> value
    chart_ready = grouped.map { |name, value| [name, value.to_f] }
    chart_data = group_chart_data_for_pie(chart_ready, limit: 10)

    options[:id] ||= "investment_holding_cost_by_company_chart_#{fund.id}"
    pie_chart_with_options(chart_data, **options)
  end

  def bought_sold_fmv(fund, **options)
    aggregate_portfolio_investments = fund.aggregate_portfolio_investments
    grouped = aggregate_portfolio_investments
              .map { |k| [k.portfolio_company_name, k.fmv.to_d, k.bought_amount.to_d, k.sold_amount.to_d] }

    options[:id] ||= "bought_sold_fmv_chart_#{fund.id}"
    options[:library] ||= {}
    options[:library].deep_merge!({
                                    plotOptions: {
                                      column: {
                                        pointWidth: 40,
                                        dataLabels: {
                                          enabled: false,
                                          format: "{point.y:,.2f}"
                                        }
                                      }
                                    },
                                    **chart_theme_color
                                  })

    column_chart [
      { name: "Bought", data: grouped.map { |k| [k[0], k[2]] } },
      { name: "Sold", data: grouped.map { |k| [k[0], k[3]] } },
      { name: "FMV", data: grouped.map { |k| [k[0], k[1]] } }
    ], **options
  end

  def buy_sell_timeline(fund, **options)
    buy_data = fund.portfolio_investments.buys.group_by { |pi| pi.investment_date.year }.map { |k, arr| [k, arr.inject(0) { |sum, element| sum + element.amount.to_d }] }

    sell_data = fund.portfolio_investments.sells.group_by { |pi| pi.investment_date.year }.map { |k, arr| [k, arr.inject(0) { |sum, element| sum + element.amount.to_d }] }

    options[:id] ||= "buy_sell_timeline_chart_#{fund.id}"
    options[:library] ||= {}
    options[:library].deep_merge!({
                                    plotOptions: {
                                      column: {
                                        pointWidth: 40,
                                        dataLabels: {
                                          enabled: false,
                                          format: "{point.y:,.2f}"
                                        }
                                      }
                                    },
                                    **chart_theme_color
                                  })

    column_chart [{ name: "Buys", data: buy_data }, { name: "Sells", data: sell_data }], **options
  end

  # Return grouped data for sectors as array of [sector_name, value_in_dollars]
  # Fetches buy transactions only and groups by sector(s).
  # Supports filtering by funds, companies, and specific sectors.
  # Note: A company can have multiple sectors (comma-separated), so totals may exceed 100%.
  #
  # @param entity [Entity] The entity to fetch investments for
  # @param fund_ids [Array<Integer>] Fund IDs to filter by
  # @param portfolio_company_ids [Array<Integer>] Portfolio company IDs to filter by
  # @param sectors_to_include [Array<String>, String] Sectors to include (comma-separated or array), empty means all
  # @param attr [String] Attribute to sum ('fmv' or 'bought_amount')
  # @return [Array<Array>] Array of [sector_name, value_in_dollars] pairs
  def investment_grouped_data_by_sectors(entity, fund_ids, portfolio_company_ids, sectors_to_include, attr)
    use_fmv  = attr.to_s.downcase == "fmv"
    use_sold = attr.to_s.downcase == "sold_amount"
    attr_field = use_fmv ? "fmv_cents" : "amount_cents"

    # buys hold fmv_cents and bought amount_cents; sells hold sold amount_cents
    base_scope = use_sold ? entity.portfolio_investments.sells : entity.portfolio_investments.buys
    # :valuation is only meaningful for FMV (it carries the valuation date used for the exchange rate)
    includes_list = use_fmv ? %i[portfolio_company fund valuation] : %i[portfolio_company fund]
    portfolio_investments = filter_investments(base_scope.includes(*includes_list), fund_ids, portfolio_company_ids)

    sectors_arr = sectors_to_include.is_a?(Array) ? sectors_to_include : Array(sectors_to_include.to_s.split(','))
    allowed = sectors_arr.map { |s| s.to_s.strip.downcase }.reject(&:empty?)

    sector_data = Hash.new(0)
    entity_currency = entity.currency
    # Cache rates by [fund_currency, entity_currency, date] — one DB hit per unique combination
    rates_cache = {}
    today = Time.zone.today

    portfolio_investments.each do |investment|
      pc = investment.portfolio_company
      next unless pc && pc.sector.present?

      # FMV is valued as of the latest valuation date, so the exchange rate must reflect that date.
      # Bought/sold amount_cents are point-in-time transactions; use investment_date for their rate.
      # Falls back to rate=1 when no exchange rate row exists (same-currency funds always return 1).
      fund_currency = investment.fund.currency
      exchange_rate_date = use_fmv ? (investment.valuation&.valuation_date || today) : investment.investment_date
      rate = rates_cache[[fund_currency, entity_currency, exchange_rate_date]] ||= ExchangeRate.get_rate(fund_currency, entity_currency, exchange_rate_date, entity.id) || 1
      converted_cents = investment.send(attr_field).to_i * rate

      pc.sector.to_s.split(',').map(&:strip).reject(&:empty?).each do |sector|
        next if allowed.any? && allowed.exclude?(sector.downcase)

        sector_data[sector] += converted_cents
      end
    end

    sector_data.map { |sector, cents| [sector, cents / 100.0] }
  end

  def filter_investments(investments, fund_ids = [], portfolio_company_ids = [])
    investments = investments.where(fund_id: fund_ids) if fund_ids.present?
    investments = investments.where(portfolio_company_id: portfolio_company_ids) if portfolio_company_ids.present?
    investments
  end

  # Return grouped data for companies as array of [company_name, value_in_entity_currency]
  # Groups by portfolio company name and converts each investment's value to entity.currency
  # before accumulation.
  #
  # Uses a Ruby loop rather than SQL GROUP BY SUM because fmv_cents / amount_cents are stored in
  # each fund's own currency — a SQL sum would mix currencies.
  #
  # Scope selection:
  #   fmv / bought_amount → buys (quantity > 0); exchange rate as of valuation_date or investment_date
  #   sold_amount         → sells (quantity < 0); exchange rate as of investment_date
  #
  # @param entity [Entity] The entity to fetch investments for
  # @param fund_ids [Array<Integer>] Fund IDs to filter by
  # @param attr [String] Attribute to sum ('fmv', 'bought_amount', or 'sold_amount')
  # @param portfolio_company_ids [Array<Integer>] Portfolio company IDs to filter by
  # @return [Array<Array>] Array of [company_name, value_in_entity_currency] pairs
  def investment_grouped_data_by_companies(entity, fund_ids, attr, portfolio_company_ids = [])
    use_fmv  = attr.to_s.downcase == "fmv"
    use_sold = attr.to_s.downcase == "sold_amount"
    attr_field = use_fmv ? "fmv_cents" : "amount_cents"

    # buys hold fmv_cents and bought amount_cents; sells hold sold amount_cents
    base_scope = use_sold ? entity.portfolio_investments.sells : entity.portfolio_investments.buys
    # :valuation is only meaningful for FMV (it carries the valuation date used for the exchange rate)
    includes_list = use_fmv ? %i[fund valuation] : [:fund]
    portfolio_investments = base_scope.includes(*includes_list)
    portfolio_investments = portfolio_investments.where(fund_id: fund_ids) if fund_ids.present?
    portfolio_investments = portfolio_investments.where(portfolio_company_id: portfolio_company_ids) if portfolio_company_ids.present?

    entity_currency = entity.currency
    # Cache rates by [fund_currency, entity_currency, date] — one DB hit per unique combination
    rates_cache = {}
    today = Time.zone.today

    grouped = Hash.new(0)
    portfolio_investments.each do |investment|
      # FMV is valued as of the latest valuation date, so the exchange rate must reflect that date.
      # Bought/sold amount_cents are point-in-time transactions; use investment_date for their rate.
      # Falls back to rate=1 when no exchange rate row exists (same-currency funds always return 1).
      fund_currency = investment.fund.currency
      exchange_rate_date = use_fmv ? (investment.valuation&.valuation_date || today) : investment.investment_date
      rate = rates_cache[[fund_currency, entity_currency, exchange_rate_date]] ||= ExchangeRate.get_rate(fund_currency, entity_currency, exchange_rate_date, entity.id) || 1
      grouped[investment.portfolio_company_name] += investment.send(attr_field).to_i * rate
    end

    grouped.map { |name, amount_cents| [name, amount_cents / 100.0] }
  end

  # Process grouped data for table display with smart non-zero filtering
  # Returns: { top: [[name, value], ...], others: [[name, value], ...], total: float }
  # When there are more than `limit` items, shows (limit-1) items + "Others" row to match chart behavior
  def process_table_data(grouped_data, limit: 10)
    sorted = grouped_data.sort_by { |_, v| -v }

    # Filter out zero values
    non_zero = sorted.reject { |_, value| value.to_f.zero? }

    total = non_zero.sum { |_, v| v.to_f }

    # If we have limit or fewer non-zero items, show them all without "Others"
    if non_zero.size <= limit
      { top: non_zero, others: [], total: total }
    else
      # We have more than limit non-zero items, so show (limit-1) + "Others" row to match chart
      { top: non_zero.first(limit - 1), others: non_zero.drop(limit - 1), total: total }
    end
  end

  # The cards a stats widget shows, in order, as [{subtitle:, label:}]. Saved fields match ignoring case and
  # surrounding spaces (E1); unknown names and repeats are dropped (E3). Blank fields, or fields matching no card, give the
  # defaults (X1). Field names relabel the cards by position; a card without a name keeps its own (E2).
  # openspec/changes/fix-portfolio-dashboard-widgets-2/design.md#-card-picker
  def stats_cards(fields, field_names, available:, defaults: available)
    matched = Array(fields).filter_map { |field| available.find { |name| name.casecmp?(field.to_s.strip) } }.uniq
    matched = defaults if matched.empty?
    names = Array(field_names)
    matched.each_with_index.map { |subtitle, index| { subtitle:, label: names[index].presence || subtitle } }
  end

  # Per-card column class and style for a row of stat cards. With per_row set, cards are chunked into rows of
  # per_row and each row's cards share its width, so a short last row fills the line (H7). Bootstrap's col-md-N
  # classes only express exact divisors of 12, so a per_row like 5 or 7 uses a precise percentage through the
  # stat-card-col class's --stat-card-width custom property. Without per_row every card gets default_class.
  def stats_card_layout(count, per_row, default_class: "")
    return [Array.new(count, default_class), Array.new(count, "")] unless per_row.present? && per_row.to_i.positive?

    per_row = [per_row.to_i, 12].min
    styles = (0...count).each_slice(per_row).flat_map do |row|
      Array.new(row.length, "--stat-card-width: #{(100.0 / row.length).round(4)}%;")
    end
    [Array.new(count, "stat-card-col"), styles]
  end

  # B4 review round 2, items 1 and 2: "1 USD = ₹83.33" (rate to six places, at least two)
  def fair_value_rate_text(from, to, rate)
    text = rate.to_d.round(6).to_s("F")
    text += "0" if text.match?(/\.\d\z/)
    "1 #{from} = #{Money::Currency.new(to).symbol}#{text}"
  end

  # One rate row as "1 USD = ₹82.70 (Manual, 15/12/2026)"
  def fair_value_rate_row_text(row)
    "#{fair_value_rate_text(row.from, row.to, row.rate)} (#{row.source.to_s.capitalize}, #{l(row.as_of.to_date)})"
  end

  # The rate line of the Recompute fair value popup: the rate the recompute will use today, resolved exactly as the
  # recompute resolves it (fund's own rate, Manual over Market, derived when the fund accepts them). It runs on a
  # GET, so the lookup is store: false and never writes. A derived rate says which rates it was worked out from.
  # When the stored working used a different rate, that is shown as "last worked out".
  # stored_rates: [[rate_row_id, rate]] from the held buys; stored_row: the row when there is exactly one.
  def fair_value_popup_rate_line(price:, fund:, today:, stored_rates:, stored_row:)
    policy = SourcePolicy.for(fund)
    resolution = FxRateResolver.lookup(entity_id: price.entity_id, from: price.currency, to: fund.currency,
                                       as_of: today, policy:, store: false)
    unless resolution
      return policy.derived? ? " The rate is worked out from the accepted rates when it runs." : " No accepted rate was found."
    end

    text = if resolution.source == "derived"
             from = resolution.legs.map { |leg| fair_value_rate_row_text(leg) }.join(" and ")
             " Rate: #{fair_value_rate_text(price.currency, fund.currency, resolution.rate)} (Derived, worked out from #{from})."
           else
             " Rate: #{fair_value_rate_row_text(resolution.row)}."
           end
    # Item 2: the stored working used another rate (or several): say so
    last = stored_rates.size == 1 ? stored_rates.first.last : nil
    if stored_rates.size > 1
      text += " Last worked out with different rates for different buys."
    elsif last && last.to_d.round(6) != resolution.rate.to_d.round(6)
      text += " Last worked out: #{stored_row ? fair_value_rate_row_text(stored_row) : fair_value_rate_text(price.currency, fund.currency, last)}."
    end
    text
  end

  private

  # Smart grouping: show up to `limit` non-zero items
  # If there are more than `limit` non-zero items, show (limit-1) items plus 'Others'
  # If there are exactly `limit` or fewer non-zero items, show them all without 'Others'
  def group_chart_data_for_pie(data, limit: 10)
    sorted = Array(data).map { |name, value| [name, value.to_f] }
                        .sort_by { |_, value| -value }

    return sorted if sorted.blank?

    # Filter out zero values
    non_zero = sorted.reject { |_, value| value.zero? }

    # If we have limit or fewer non-zero items, return them all
    return non_zero if non_zero.size <= limit

    # We have more than limit non-zero items, so show (limit-1) + 'Others'
    top = non_zero.first(limit - 1)
    other_sum = non_zero.drop(limit - 1).sum { |_, value| value }

    top + [["Others", other_sum]]
  end
end
