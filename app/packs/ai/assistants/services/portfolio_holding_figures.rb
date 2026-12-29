# frozen_string_literal: true

# What each holding cost and is worth on a date, worked out from its own purchases and sales (compare_portfolio_holdings).
#
# Why not AggregatePortfolioInvestment (Dec 21, 2026):
#   - its price effect columns are never filled, so all of Aster's gain read as currency
#   - its #as_of takes converted cost out before the conversion has happened
#   - #as_of on an investment can store a derived exchange rate, and a lookup must not write
#
# Today's figures are the stored ones, the same as on screen. A past date is worked out with the same rules: units left after the sales and
# conversions up to that day, the latest price this fund accepts on or before it (PriceResolver's order), and that day's exchange rate.
# Everything is in cents of the FUND's currency unless the name says instrument.
class PortfolioHoldingFigures
  # More purchases and sales than this is not a question a spoken answer can hold: the caller asks for one fund or company
  MAX_LOTS = 20_000
  # On one day manual beats market, and market beats the price of a purchase
  SOURCE_ORDER = %w[manual market cost].freeze

  class TooMany < StandardError; end

  COLUMNS = %i[id aggregate_portfolio_investment_id fund_id portfolio_company_id portfolio_company_name investment_instrument_id investment_date
               conversion_date quantity amount_cents base_amount_cents net_quantity transfer_quantity cost_of_remaining_cents cost_of_sold_cents
               gain_cents fmv_cents instrument_currency_fmv_cents valuation_id].freeze

  # One purchase or sale
  Lot = Struct.new(*COLUMNS, keyword_init: true) do
    def buy? = quantity.positive?
    def converted? = conversion_date.present?
    # What one unit cost, in the fund's currency and in the instrument's
    def unit_cost = amount_cents.to_d / quantity.abs
    def unit_base_cost = base_amount_cents.to_d / quantity.abs
    # In the holding on this day: bought by then and, when it came from a conversion, converted by then
    def on?(date) = investment_date <= date && (conversion_date.nil? || conversion_date <= date)
  end

  # Which fund, company and instrument a holding is
  Holding = Struct.new(:id, :fund_id, :company_id, :company, :instrument_id, keyword_init: true)

  # The amounts that can be added up, holding to holding, within one currency
  AMOUNTS = %i[invested cost fmv proceeds cost_of_sold realized price_effect converted_in].freeze
  # unpriced: units are held and no price was applied to them (none is on record, or the stored value was never brought up to date). Their
  # value counts as nothing, which is not the same as being worth nothing
  Position = Struct.new(*AMOUNTS, :units, :instrument_cost, :instrument_fmv, :first_on, :last_sold_on, :unpriced, keyword_init: true)

  Price = Struct.new(:id, :date, :cents, :source, :company_cents, keyword_init: true)

  # lots: every purchase and sale read, for the lookups about single deals (PortfolioPriceCheck)
  attr_reader :funds, :instruments, :lots

  # @param user [User]
  # @param fund_ids [Array<Integer>] only these funds; empty for every fund the user can see
  def initialize(user:, fund_ids: [])
    @user = user
    @fund_ids = fund_ids
    load_lots
  end

  # @return [Hash{Integer => Holding}]
  def holdings
    @holdings ||= @lots.group_by(&:aggregate_portfolio_investment_id).to_h do |id, lots|
      first = lots.first
      [id, Holding.new(id:, fund_id: first.fund_id, company_id: first.portfolio_company_id, company: first.portfolio_company_name, instrument_id: first.investment_instrument_id)]
    end
  end

  # @return [Hash{Integer => Position}] each holding that existed on the date
  def at(date)
    @at ||= {}
    @at[date] ||= begin
      held = @lots.select { |lot| lot.on?(date) }
      units = date == Time.zone.today ? {} : units_on(date)
      values = held.select(&:buy?).to_h { |lot| [lot.id, value_of(lot, date, units[lot.id])] }
      held.group_by(&:aggregate_portfolio_investment_id).transform_values { |lots| position(lots, values) }
    end
  end

  # What moved a holding between two dates: bought, sold, and cost that came in or went out on a conversion
  # @return [Hash{Integer => Hash}] holding id => { purchases:, proceeds:, converted_in:, converted_out: }
  def flows(from, to)
    window = (from + 1)..to
    flows = Hash.new { |hash, id| hash[id] = { purchases: 0.to_d, proceeds: 0.to_d, converted_in: 0.to_d, converted_out: 0.to_d } }
    @lots.each do |lot|
      kind = if lot.buy?
               lot.converted? ? :converted_in : :purchases
             else
               :proceeds
             end
      # A converted lot keeps the date of the first purchase: what counts is the day it was converted
      flows[lot.aggregate_portfolio_investment_id][kind] += lot.amount_cents.to_d.abs if window.cover?(lot.conversion_date || lot.investment_date)
    end
    lots = @lots.index_by(&:id)
    StockConversion.where(from_portfolio_investment_id: visible.select(:id), conversion_date: window).pluck(:from_portfolio_investment_id, :from_quantity).each do |id, quantity|
      flows[lots[id].aggregate_portfolio_investment_id][:converted_out] += quantity * lots[id].unit_cost if lots[id]
    end
    flows
  end

  # The price each holding is valued at on a date, and the valuation before it. A purchase price stands in only when there was no earlier
  # valuation: CareFirst's note converted at a 20% discount, and against that price its mark was "up 51.9%" instead of 21.5%
  # @return [Hash{Integer => Array(Price, Price)}]
  def prices_with_previous(date)
    current = holdings.transform_values { |holding| price_for(holding.fund_id, holding.instrument_id, holding.company_id, date) }
    earlier = prices_before(current)
    holdings.to_h { |id, holding| [id, [current[id], (previous_price(holding, earlier[[holding.instrument_id, current[id].date]]) if current[id])]] }
  end

  # Was the holding valued in these days, by a valuation its fund accepts? A purchase made since does not undo it, though its price is newer
  # @param days [Range<Date>]
  def valued_in?(holding, days)
    @valued_in ||= {}
    @valued_in[days] ||= valuations.where(valuation_date: days).where.not(source: "cost").distinct.pluck(:investment_instrument_id, :owner_id, :source).group_by { |row| row.first(2) }
    @valued_in[days].fetch([holding.instrument_id, holding.company_id], []).any? { |row| policy(holding.fund_id).price_sources.include?(row.last) }
  end

  # The price each holding was valued at on a day of its own: two reads for all of them, not two for each day
  # @param days [Hash{Integer => Date}] holding id => the day
  # @return [Hash{Integer => Price}]
  def prices_on(days)
    wanted = days.map { |id, day| [holdings[id].instrument_id, day] }.uniq
    found = {}
    until wanted.empty?
      # One day for each instrument in a read; a second only when two holdings of one instrument ask for different days
      round = wanted.uniq(&:first)
      wanted -= round
      prices = latest_prices(round.map { |instrument, day| valuations.where(investment_instrument_id: instrument, valuation_date: ..day) }.reduce(:or))
      round.each { |pair| found[pair] = prices }
    end
    days.to_h do |id, day|
      holding = holdings[id]
      [id, newest(found[[holding.instrument_id, day]].fetch([holding.instrument_id, holding.company_id], []), policy(holding.fund_id).price_sources)]
    end
  end

  # Dividends, interest and other income received up to a date. Only what is tagged Actual: the rest is expected. A payment entered with a
  # future date has not been received, though the holding's stored total counts it
  # @return [Hash{Integer => BigDecimal}] holding id => cents, empty for a user who may not see portfolio income
  def income(date)
    @income ||= {}
    @income[date] ||= if Pundit.policy(@user, PortfolioCashflow).index?
                        allowed = Pundit.policy_scope(@user, PortfolioCashflow).unscope(:order).select(:id)
                        PortfolioCashflow.actual.where(id: allowed, aggregate_portfolio_investment_id: holdings.keys, payment_date: ..date)
                                         .group(:aggregate_portfolio_investment_id).sum(:amount_cents).transform_values(&:to_d)
                      else
                        {}
                      end
  end

  # Holdings with income up to a date that this user may not see. An empty answer would read as "no income", or "everything is lost"
  # @return [Array<Integer>] holding ids
  def hidden_income(date)
    @hidden_income ||= {}
    @hidden_income[date] ||= begin
      seen = Pundit.policy(@user, PortfolioCashflow).index? ? Pundit.policy_scope(@user, PortfolioCashflow).unscope(:order).select(:id) : PortfolioCashflow.none.select(:id)
      PortfolioCashflow.actual.where(aggregate_portfolio_investment_id: holdings.keys, payment_date: ..date).where.not(id: seen).distinct.pluck(:aggregate_portfolio_investment_id)
    end
  end

  # What is held today, purchase by purchase and oldest first: the order a sale takes them in
  # from: the day a converted lot came to be, before which it cannot be sold
  # @return [Array<Hash>] { on:, from:, units:, cost:, fmv: }
  def lots_held(holding_id)
    @lots_held ||= @lots.select { |lot| lot.buy? && lot.net_quantity.to_d.positive? && lot.on?(Time.zone.today) }.sort_by { |lot| [lot.investment_date, lot.id] }.group_by(&:aggregate_portfolio_investment_id)
    @lots_held.fetch(holding_id, []).map { |lot| { on: lot.investment_date, from: lot.conversion_date, units: lot.net_quantity.to_d, cost: lot.net_quantity.to_d * lot.unit_cost, fmv: lot.fmv_cents.to_d } }
  end

  def currency(holding) = @funds[holding.fund_id].currency
  def instrument_currency(holding) = @instruments[holding.instrument_id]&.currency.presence || currency(holding)
  def foreign?(holding) = instrument_currency(holding) != currency(holding)

  # The sales' gain that came from the price, for holdings in another currency: local gain at the rate of the sale (PortfolioComputations'
  # rule). Read only when it is asked for.
  # @return [Hash{Integer => BigDecimal}] holding id => cents
  def realized_price_effects(date)
    sales = @lots.reject(&:buy?).select { |lot| lot.on?(date) }
    foreign, own = sales.partition { |lot| foreign?(holdings[lot.aggregate_portfolio_investment_id]) }
    local_costs = Hash.new(0.to_d)
    lots = @lots.index_by(&:id)
    PortfolioAttribution.where(sold_pi_id: foreign.map(&:id)).pluck(:sold_pi_id, :bought_pi_id, :quantity).each do |sold, bought, quantity|
      local_costs[sold] += quantity.abs * lots[bought].unit_base_cost if lots[bought]
    end
    effects = Hash.new(0.to_d)
    own.each { |lot| effects[lot.aggregate_portfolio_investment_id] += lot.gain_cents.to_d }
    foreign.each do |lot|
      rate = lot.base_amount_cents.to_d.zero? ? 0 : lot.amount_cents.to_d.abs / lot.base_amount_cents.to_d.abs
      effects[lot.aggregate_portfolio_investment_id] += (lot.base_amount_cents.to_d.abs - local_costs[lot.id]) * rate
    end
    effects
  end

  private

  # The purchases and sales this user may see. A sub-select, not a join: a user with two access rights on a fund is not counted twice.
  # The model's own default scopes leave out snapshots and proforma rows
  def visible
    scope = PortfolioInvestment.where(id: Pundit.policy_scope(@user, PortfolioInvestment).unscope(:order).select(:id))
    @fund_ids.any? ? scope.where(fund_id: @fund_ids) : scope
  end

  def load_lots
    rows = visible.order(:id).limit(MAX_LOTS + 1).pluck(*COLUMNS)
    raise TooMany if rows.size > MAX_LOTS

    @lots = rows.map { |row| Lot.new(**COLUMNS.zip(row).to_h) }.reject { |lot| lot.quantity.to_d.zero? }
    @funds = Fund.where(id: @lots.map(&:fund_id).uniq).includes(:entity).index_by(&:id)
    @instruments = InvestmentInstrument.where(id: @lots.map(&:investment_instrument_id).uniq).index_by(&:id)
  end

  # Purchase id => units left on a past date
  def units_on(date)
    # joins(:sold_pi) leaves proforma sales out, as net_quantity_on does; attributions are stored negative
    sold = PortfolioAttribution.where(bought_pi_id: visible.select(:id), investment_date: ..date).joins(:sold_pi).group(:bought_pi_id).sum(:quantity)
    converted = StockConversion.where(from_portfolio_investment_id: visible.select(:id), conversion_date: ..date).group(:from_portfolio_investment_id).sum(:from_quantity)
    @lots.select(&:buy?).to_h do |lot|
      out = converted.fetch(lot.id, 0)
      [lot.id, { left: lot.quantity + sold.fetch(lot.id, 0) - out, converted: out }]
    end
  end

  # What one purchase still holds: units, cost and value, in both currencies
  def value_of(lot, date, units)
    holding = holdings[lot.aggregate_portfolio_investment_id]
    # No past units: today, which is stored
    left = units ? units[:left] : lot.net_quantity.to_d
    converted = units ? units[:converted] : lot.transfer_quantity.to_d
    fmv, instrument_fmv = units ? worth(holding, left, date) : [lot.fmv_cents.to_d, lot.instrument_currency_fmv_cents.to_d]
    # Today's value is stored with the valuation it came from; on a past day the price is looked for
    unpriced = left.positive? && (units ? price_for(holding.fund_id, holding.instrument_id, holding.company_id, date).nil? : (lot.valuation_id.nil? && fmv.zero?))
    { units: left, invested: (lot.quantity - converted) * lot.unit_cost, cost: left * lot.unit_cost, fmv:, instrument_cost: left * lot.unit_base_cost, instrument_fmv:, unpriced: }
  end

  # @return [Array(BigDecimal, BigDecimal)] units at the day's price, in the fund's currency and in the instrument's
  def worth(holding, units, date)
    price = price_for(holding.fund_id, holding.instrument_id, holding.company_id, date)
    return [0.to_d, 0.to_d] if price.nil? || units.zero?

    local = units * price.cents
    [local * rate(holding, date), local]
  end

  def rate(holding, date)
    return 1 unless foreign?(holding)

    fund = @funds[holding.fund_id]
    # store: false - a lookup never writes, not even a rate it worked out from two others
    FxRateResolver.with_cache do
      @rates ||= {}
      @rates[[holding.fund_id, instrument_currency(holding), date]] ||=
        FxRateResolver.resolve(entity_id: fund.entity_id, from: instrument_currency(holding), to: fund.currency, as_of: date, policy: policy(holding.fund_id), store: false).rate
    end
  end

  def policy(fund_id) = (@policies ||= {})[fund_id] ||= SourcePolicy.for(@funds[fund_id])

  # One holding from its purchases and sales
  def position(lots, values)
    buys, sells = lots.partition(&:buy?)
    held = buys.map { |lot| values[lot.id] }
    sums = %i[units invested cost fmv instrument_cost instrument_fmv].index_with { |key| held.sum(0.to_d) { |value| value[key] } }
    Position.new(**sums, proceeds: sells.sum(0.to_d) { |lot| lot.amount_cents.to_d.abs }, cost_of_sold: sells.sum(0.to_d) { |lot| lot.cost_of_sold_cents.to_d.abs },
                         realized: sells.sum(0.to_d) { |lot| lot.gain_cents.to_d }, price_effect: held.sum(0.to_d) { |value| price_effect(value) },
                         converted_in: buys.select(&:converted?).sum(0.to_d) { |lot| lot.amount_cents.to_d },
                         first_on: buys.map(&:investment_date).min, last_sold_on: sells.map(&:investment_date).max, unpriced: held.any? { |value| value[:unpriced] })
  end

  # The gain in the instrument's own currency, at the rate of the value; the rest of the gain is the currency's. With no local value left the
  # whole gain counts as price (PortfolioComputations#price_effect_cents)
  def price_effect(value)
    gain = value[:fmv] - value[:cost]
    return gain if value[:instrument_fmv].zero?

    (value[:instrument_fmv] - value[:instrument_cost]) * (value[:fmv] / value[:instrument_fmv])
  end

  # The latest price a fund accepts on or before a day
  def price_for(fund_id, instrument_id, company_id, date)
    @prices ||= {}
    @prices[date] ||= latest_prices(valuations.where(investment_instrument_id: @instruments.keys, valuation_date: ..date))
    newest(@prices[date].fetch([instrument_id, company_id], []), policy(fund_id).price_sources)
  end

  def newest(prices, sources)
    prices.select { |price| sources.include?(price.source) }.max_by { |price| [price.date, -SOURCE_ORDER.index(price.source).to_i] }
  end

  # @param earlier [Hash, nil] [instrument, company] => prices
  def previous_price(holding, earlier)
    prices = earlier.to_h.fetch([holding.instrument_id, holding.company_id], [])
    sources = policy(holding.fund_id).price_sources
    newest(prices, sources - ["cost"]) || newest(prices, sources)
  end

  # [instrument, price date] => the prices before that date. One pair of reads for all of them; a second only when two funds value one
  # instrument at prices of different days
  def prices_before(current)
    wanted = holdings.filter_map { |id, holding| [holding.instrument_id, current[id].date] if current[id] }.uniq
    found = {}
    until wanted.empty?
      round = wanted.uniq(&:first)
      wanted -= round
      prices = latest_prices(round.map { |instrument, day| valuations.where(investment_instrument_id: instrument, valuation_date: ...day) }.reduce(:or))
      round.each { |instrument, day| found[[instrument, day]] = prices }
    end
    found
  end

  # On one day manual beats market beats cost (PriceResolver::SOURCE_RANK_SQL)

  def valuations = Valuation.where(owner_type: "Investor", owner_id: @lots.map(&:portfolio_company_id).uniq)

  # [instrument, company] => the latest price of each source among these valuations: two reads however many holdings there are, where
  # PriceResolver asks once for each
  def latest_prices(scope)
    latest = scope.group(:investment_instrument_id, :owner_id, :source).maximum(:valuation_date)
    return {} if latest.empty?

    # Every row of one of those dates, then only the exact pairs
    rows = scope.where(valuation_date: latest.values.uniq).pluck(:investment_instrument_id, :owner_id, :source, :valuation_date, :id, :per_share_value_cents, :valuation_cents)
    kept = rows.select { |instrument, owner, source, day, *| latest[[instrument, owner, source]] == day }
    kept.group_by { |row| row.first(2) }.transform_values do |same|
      same.map { |_instrument, _owner, source, day, id, cents, company_cents| Price.new(id:, date: day, cents:, source:, company_cents:) }
    end
  end
end
