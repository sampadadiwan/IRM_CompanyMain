# frozen_string_literal: true

# Each purchase and sale beside our own valuation at the time, and what we have valued it at since (compare_portfolio_holdings, view price_check).
#
# Why it exists (Dec 27, 2026): "did Fund II pay more than our own mark?" and "what did SwiftRoute go for against our valuation?" need the last
# valuation BEFORE a deal. list_valuations and list_portfolio_investments each hold half of it, and the model picked the wrong one of six prices.
#
#   valued_at_before   the last valuation the fund accepts from before the day of the deal, never the price of another purchase
#   valued_at_after    the first one on or after that day, and valued_at_latest the newest
#   difference_percent the deal's price against the valuation before it: above is dearer for a purchase, and better for a sale
#
# Prices are per unit in the instrument's currency, and the ones on record: a share split restates every price before it, so both sides are on
# the same footing (StockAdjustmentJob). A note turned into shares counts as a deal of its own, on the day it converted.
# It says what the prices were. Whether a deal was dear, cheap or too early is not something the records show, and no row says so.
class PortfolioPriceCheck < PortfolioHoldingComparison
  VIEW = "price_check"
  DEAL = "deal"
  # Our valuations around a deal: the last before it, the first after it, the newest
  AROUND = %w[before after latest].freeze
  # A valuation this much older than the deal is said to be old
  STALE_MONTHS = 6

  # @return [Array<Hash>, Hash] one row for each deal, newest first, or { error: } in words the model can act on
  def call
    return { error: "This comparison is for the firm's own team." } if @user.curr_role_investor?

    read_numbers
    check_unused
    @to = @as_of ? PortfolioCompanyReading.whole_date(@as_of) : Time.zone.today
    @start = PortfolioCompanyReading.whole_date(@from) if @from
    raise Refused, "as_of is in the future: CapHive holds no forecast." if @to > Time.zone.today
    raise Refused, "from must be before as_of." if @start && @start >= @to

    @figures = PriceResolver.with_cache { PortfolioHoldingFigures.new(user: @user, fund_ids: @fund_ids) }
    check_found
    deals = asked_deals
    raise Refused, "Nothing was #{@status == 'sold' ? 'sold' : 'bought or sold'}#{" after #{I18n.l(@start)}" if @start} up to #{I18n.l(@to)}." if deals.empty?

    shown = deals.first(@limit)
    load_prices(shown)
    rows = shown.map { |lot| deal_row(lot) }
    rows.last[:note] = [rows.last[:note], "#{deals.size - shown.size} older deals are not listed: raise limit, or pass fund_ids or from."].compact.join(" ") if deals.size > shown.size
    rows
  rescue Date::Error
    { error: "as_of and from must be dates as YYYY-MM-DD." }
  rescue Refused => e
    { error: e.message }
  rescue PortfolioHoldingFigures::TooMany
    { error: "That is too many purchases and sales to read at once: pass fund_ids for one fund." }
  end

  private

  # What this view does not do is refused, never dropped in silence
  def check_unused
    unused = { "by" => (@by unless @by == "holding"), "sort" => @sort, "price_older_than_months" => @older_than, "a what-if" => what_if? || nil }.compact.keys
    raise Refused, "view price_check is one row for each deal, newest first, and does not take #{unused.to_sentence}." if unused.any?
    raise Refused, "status in view price_check can only be sold, for the sales alone." if @status && @status != "sold"
  end

  # A converted lot keeps the day the note was bought: what was agreed, was agreed on the day it converted
  def day_of(lot) = lot.conversion_date || lot.investment_date

  def asked_deals
    @figures.lots.select do |lot|
      asked_for?(@figures.holdings[lot.aggregate_portfolio_investment_id]) && day_of(lot) <= @to && (@start.nil? || day_of(lot) > @start) && (@status.nil? || !lot.buy?)
    end.sort_by { |lot| [-day_of(lot).jd, -lot.id] }
  end

  # The three valuations around each deal, in one read for each set of price sources the funds accept, then one for the prices themselves
  def load_prices(lots)
    @around = {}
    lots.group_by { |lot| SourcePolicy.for(@figures.funds[lot.fund_id]).price_sources - ["cost"] }.each do |sources, same|
      deals = PortfolioInvestment.unscoped.where(id: same.map(&:id))
      deals.pluck(:id, *AROUND.map { |which| Arel.sql("(#{nearest(which, sources)})") }).each { |id, *found| @around[id] = found }
    end
    @valuations = Valuation.where(id: @around.values.flatten.compact.uniq).pluck(:id, :valuation_date, :per_share_value_cents, :source).to_h { |id, *price| [id, price] }
  end

  # One valuation for each deal, picked by the database: a market feed can hold years of daily prices, which are never loaded here
  def nearest(which, sources)
    day = "COALESCE(portfolio_investments.conversion_date, portfolio_investments.investment_date)"
    side, direction = { "before" => ["valuations.valuation_date < #{day}", "DESC"], "after" => ["valuations.valuation_date >= #{day}", "ASC"], "latest" => ["valuations.valuation_date >= #{day}", "DESC"] }.fetch(which)
    Valuation.where(owner_type: "Investor", source: sources, valuation_date: ..@to)
             .where("valuations.owner_id = portfolio_investments.portfolio_company_id AND valuations.investment_instrument_id = portfolio_investments.investment_instrument_id")
             .where(side).unscope(:order).order(Arel.sql("valuations.valuation_date #{direction}, #{PriceResolver::SOURCE_RANK_SQL}")).limit(1).select(:id).to_sql
  end

  def deal_row(lot)
    holding = @figures.holdings[lot.aggregate_portfolio_investment_id]
    price = lot.unit_base_cost.abs
    before, after, latest = @around.fetch(lot.id, []).map { |id| @valuations[id] }
    { portfolio_company: holding.company, fund: @figures.funds[holding.fund_id].name, instrument: (@figures.instruments[holding.instrument_id]&.name if several_deals_in?(holding)),
      deal: deal_word(lot), deal_date: day_of(lot).iso8601, units: lot.quantity.abs.to_f, instrument_currency: @figures.instrument_currency(holding), deal_price: major(price),
      **price_columns("before", before), difference_percent: (change_percent(before[1], price) if before), **price_columns("after", (after unless after == latest)), **price_columns("latest", latest),
      latest_against_deal_percent: (change_percent(price, latest[1]) if latest), row_type: DEAL, note: deal_note(lot, before, latest), view_link: "/portfolio_investments/#{lot.id}" }
  end

  def price_columns(which, price) = { "valued_at_#{which}": (major(price[1]) if price), "valued_#{which}_on": price&.first&.iso8601 }

  def deal_word(lot)
    return "sale" unless lot.buy?

    lot.converted? ? "conversion" : "purchase"
  end

  # Named only where the company was bought through more than one instrument
  def several_deals_in?(holding)
    @instruments_of ||= @figures.holdings.values.group_by { |other| [other.fund_id, other.company_id] }.transform_values(&:size)
    @instruments_of[[holding.fund_id, holding.company_id]] > 1
  end

  def deal_note(lot, before, latest)
    words = []
    words << "The price a note was turned into shares at, which was agreed with the note: it is not a valuation, and not a fall in value." if lot.converted?
    words << "No valuation was on record before this #{deal_word(lot)}, so there is nothing to set the price against." if before.nil?
    words << "The valuation before it was #{(day_of(lot) - before.first).to_i} days old." if before && before.first < (day_of(lot) << STALE_MONTHS)
    words << "Not valued since." if latest.nil?
    words << split_words(lot)
    words.compact.join(" ").presence
  end

  # A paper of the time gives the price from before the split
  def split_words(lot)
    factor = splits.fetch([lot.portfolio_company_id, lot.investment_instrument_id], []).select { |split| split.on >= day_of(lot) }.map(&:factor).inject(:*)
    return unless factor

    "Shares have since been split 1 to #{number(factor)}: units and prices here are after the split. At the time it was #{number((lot.unit_base_cost.abs * factor / 100).round(2))} a share."
  end
end
