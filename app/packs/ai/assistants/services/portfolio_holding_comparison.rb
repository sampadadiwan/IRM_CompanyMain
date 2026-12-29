# frozen_string_literal: true

# The firm's own investments compared, ranked, totalled and explained, with the arithmetic done here so that no model has to do it
# (compare_portfolio_holdings). PortfolioHoldingFigures works out the amounts; this class picks the rows and says what they mean.
#
# Why it exists (Dec 21, 2026): list_portfolio_holdings only lists rows as they stand today. Nothing could answer "which three make up most of
# our value", "how much of Aster's gain is currency", "which marks are over six months old" or "how did fair value move from June to September".
#
# One row per holding (or company, fund or sector), then one Total row for each currency. `view` picks the columns:
#   returns     cost, value, share of value, gains, multiple, IRR, years held (and a what-if)
#   exits       what was sold: proceeds, its cost, gain, multiple
#   marks       the price each holding is valued at, its date, source and age, and the one before
#   gain_split  how much of the gain is price and how much is currency
#   movement    opening value, bought, sold, change in value, closing value and the whole change between two dates
#
# Rules: funds in different currencies are never added together; shares are of everything the funds hold, not of the rows shown; an IRR is the
# stored one and belongs to one holding, company or fund, so a mix has none; cost converted from one instrument to another is counted once.
class PortfolioHoldingComparison
  VIEWS = %w[returns exits marks gain_split movement].freeze
  GROUPS = %w[holding company fund sector].freeze
  STATUSES = %w[held sold below_cost nil_value].freeze
  # Sort word => the row's column, and where a view has its own column for the same idea
  SORTS = { "value" => :fmv, "cost" => :cost_of_remaining, "gain" => :total_gain, "multiple" => :moic, "irr" => :irr_percent, "years_held" => :years_held, "price_age" => :price_age_days,
            "price_change" => :price_change_percent, "value_change" => :value_change }.freeze
  VIEW_SORTS = { "exits" => { "value" => :sale_proceeds, "cost" => :cost_of_sold, "gain" => :realized_gain, "multiple" => :exit_multiple },
                 "gain_split" => { "gain" => :unrealized_gain }, "movement" => { "value" => :closing_value, "gain" => :value_change } }.freeze
  SORT_OPTIONS = SORTS.keys.flat_map { |key| ["#{key}_desc", "#{key}_asc"] }.freeze
  DEFAULT_SORT = { "exits" => :realized_gain, "movement" => :value_change, "marks" => :price_age_days, "gain_split" => :unrealized_gain }.freeze
  # Columns that are money in the row's currency, and in the instrument's: the Jarvis runner writes them as money
  MONEY = %w[unrealized_gain_from_price unrealized_gain_from_currency still_held_cost still_held_value invested cost_of_remaining fmv realized_gain unrealized_gain total_gain sale_proceeds cost_of_sold price_effect currency_effect realized_price_effect
             realized_currency_effect opening_value purchases converted_in converted_out value_change closing_value total_change converted_cost what_if_value what_if_change
             income_received total_gain_with_income planned_purchases planned_sales cost_after value_after change_since_date_before].freeze
  INSTRUMENT_MONEY = %w[value_in_instrument_currency average_cost_per_unit price_per_unit previous_price company_valuation
                        deal_price valued_at_before valued_at_after valued_at_latest].freeze
  TOTAL = "total"
  # Where the total is named: the column the rows are named by
  TOTAL_IN = { "fund" => :fund, "sector" => :sector }.freeze
  DEFAULT_ROWS = 50
  # For another service that cuts the list itself (PortfolioHoldingHistory); never something a caller of the lookup can pass
  EVERY_ROW = :every_row
  MOST_ROWS = PortfolioHoldingFigures::MAX_LOTS
  # Funds named on a row that spans several
  MAX_NAMED = 3
  MAX_NAMED_FUNDS = 6
  IRR_NAMES = { "holding" => %w[AggregatePortfolioInvestment IRR], "company" => %w[Investor IRR], "fund" => ["Fund", "Gross Portfolio IRR"] }.freeze

  # Columns that mean nothing for a holding with no price
  NEEDS_PRICE = %i[unrealized_gain_from_price unrealized_gain_from_currency fmv value_in_instrument_currency share_of_value_percent unrealized_gain total_gain total_gain_with_income moic price_effect currency_effect still_held_value what_if_value what_if_change
                   what_if_multiple what_if_portfolio_change_percent running_share_of_value_percent].freeze

  HIDDEN_INCOME = "Income has been received here that this user's access does not show: say so, and do not say there was none."

  # Words the model can act on, from anywhere below
  class Refused < StandardError; end

  # Several holdings shown as one row, or one on its own. parts: the rows a total adds up
  Group = Struct.new(:key, :holdings, :currency, :position, :parts, keyword_init: true) do
    def one = holdings.one? ? holdings.first : nil
    def fund_ids = holdings.map(&:fund_id).uniq
  end

  # 3, "3" and 3.0 are all three: JSON does not tell them apart. 3.5 and "three" are not whole numbers
  def self.whole(given)
    number = Float(given.to_s, exception: false)
    number.to_i if number&.finite? && number == number.to_i
  end

  def initialize(user:, view: nil, by: nil, fund_ids: nil, portfolio_company_ids: nil, sector: nil, status: nil, as_of: nil, from: nil, sort: nil, limit: nil,
                 price_older_than_months: nil, what_if_change_percent: nil, what_if_multiple: nil, figures: nil)
    @user = user
    # Read once by PortfolioHoldingHistory for the same funds, and used for each of its days
    @figures = figures
    @view = view.presence || "returns"
    @by = by.presence || "holding"
    @given = { fund_ids:, portfolio_company_ids:, limit:, price_older_than_months:, what_if_change_percent:, what_if_multiple: }
    @sector = sector.to_s.squish.presence
    @status = status.presence
    @as_of = as_of.presence
    @from = from.presence
    @sort = sort.presence
  end

  # @return [Array<Hash>, Hash] the rows, or { error: } in words the model can act on
  def call
    # An investor sees its share of today's holdings through list_portfolio_holdings: marks, movements and past dates are the firm's own
    return { error: "This comparison is for the firm's own team." } if @user.curr_role_investor?

    read_numbers
    check_dates
    check_combination
    figures = @figures ||= PriceResolver.with_cache { PortfolioHoldingFigures.new(user: @user, fund_ids: @fund_ids) }
    check_found
    groups = grouped(figures.holdings.values.select { |holding| asked_for?(holding) })
    rows = groups.filter_map { |group| row(group) if shown?(group) }
    rows = ranked(rows)
    totals = rows.group_by { |built| built[:currency] }.values.select { |same| same.size > 1 }.map { |same| total_row(same) }
    # Each currency has its own ranking, so its own first rows: one long list must not push a lone dollar holding out
    shown = rows.group_by { |built| built[:currency] }.values.flat_map { |same| top_of(same) }
    totals.each do |total|
      left_out = rows.count { |built| built[:currency] == total[:currency] } - @limit
      next unless left_out.positive?

      total.merge!(rows_not_listed: left_out, note: [total[:note], "#{left_out} other #{left_out == 1 ? 'row is' : 'rows are'} counted here and not listed."].compact.join(" "))
    end
    # What the rows were built from is not part of the answer
    (shown + totals).each { |built| built.except!(:group) }
  rescue Date::Error
    { error: "as_of and from must be dates as YYYY-MM-DD." }
  rescue Refused, FxRateResolver::MissingRate => e
    { error: e.message }
  rescue PortfolioHoldingFigures::TooMany
    { error: "That is too many purchases and sales to read at once: pass fund_ids for one fund." }
  end

  private

  # ---- What was asked ---------------------------------------------------------------------------------------------------------

  # "halve" read as a number is 0, and "changes by 0 percent" was answered: what is not a number is refused
  def read_numbers
    @fund_ids = ids(:fund_ids)
    @company_ids = ids(:portfolio_company_ids)
    @limit = @given[:limit] == EVERY_ROW ? MOST_ROWS : (whole_number(:limit, 1) || DEFAULT_ROWS).clamp(1, 200)
    @older_than = whole_number(:price_older_than_months, 1)
    @what_if_percent = decimal(:what_if_change_percent)
    @what_if_multiple = decimal(:what_if_multiple)
  end

  def ids(name)
    Array(@given[name]).compact_blank.map { |id| whole(id) || raise(Refused, "#{name} takes ids: #{id.inspect} is not one. Resolve the name first.") }.uniq
  end

  def whole_number(name, least)
    given = @given[name]
    return if given.to_s.blank?

    number = whole(given)
    number && number >= least ? number : raise(Refused, "#{name} must be a whole number from #{least}.")
  end

  def whole(given) = self.class.whole(given)

  def decimal(name)
    given = @given[name]
    return if given.to_s.blank?

    number = Float(given.to_s, exception: false)
    number&.finite? ? number.to_d : raise(Refused, "#{name} must be a number.")
  end

  def check_dates
    today = Time.zone.today
    @to = @as_of ? PortfolioCompanyReading.whole_date(@as_of) : today
    @start = PortfolioCompanyReading.whole_date(@from) if @from
    raise Refused, "as_of is in the future: CapHive holds no forecast. A future sale, price or return may be in a scenario somebody saved: look in list_fund_scenarios before saying it can't be told." if @to > today

    # Today by its date is still today: the stored figures and the latest returns
    @as_of = nil if @to == today
    raise Refused, "movement needs from, the day the opening value is taken (2026-06-30 for a movement from June)." if @view == "movement" && @start.nil?
    raise Refused, "from is only for views movement and exits." if @start && %w[movement exits].exclude?(@view)
    raise Refused, "from must be before as_of." if @start && @start >= @to
  end

  # A combination that would be answered with something else is refused, with what to use
  def check_combination
    raise Refused, "marks are one per holding: leave by out." if @view == "marks" && @by != "holding"
    raise Refused, "price_older_than_months is only for view marks." if @older_than && @view != "marks"
    raise Refused, "A what-if is only for view returns, as of today." if what_if? && (@view != "returns" || @as_of)
    raise Refused, "Use what_if_change_percent or what_if_multiple, not both." if @what_if_percent && @what_if_multiple
    raise Refused, "A value cannot fall by more than 100 percent, and a multiple cannot be negative." if (@what_if_percent && @what_if_percent < -100) || @what_if_multiple&.negative?
  end

  def what_if? = !(@what_if_percent || @what_if_multiple).nil?

  def check_found
    holdings = @figures.holdings.values
    # An id left out in silence would make the total look like all that was asked for
    funds = @fund_ids - holdings.map(&:fund_id)
    raise Refused, "No such fund, or it holds no investments you can see: id #{funds.join(', ')}." if funds.any?

    companies = @company_ids - holdings.map(&:company_id)
    raise Refused, "No investment you can see in this company#{' by that fund' if @fund_ids.any?}: id #{companies.join(', ')}." if companies.any?
    return unless @sector

    sectors = holdings.map { |holding| sector_of(holding) }.uniq
    raise Refused, "Nothing is held in the sector \"#{@sector}\". The sectors are: #{sectors.sort.join(', ')}." if sectors.none? { |name| name.casecmp?(@sector) }
  end

  def asked_for?(holding)
    (@company_ids.empty? || @company_ids.include?(holding.company_id)) && (@sector.nil? || sector_of(holding).casecmp?(@sector))
  end

  # The instrument's own sector, else its company's: CareFirst's bridge note had none and stood apart from CareFirst
  def sector_of(holding)
    @company_sectors ||= Investor.where(id: @figures.holdings.values.map(&:company_id).uniq).pluck(:id, :sector).to_h
    @figures.instruments[holding.instrument_id]&.sector.presence || @company_sectors[holding.company_id].presence || "Not recorded"
  end

  # ---- Rows -------------------------------------------------------------------------------------------------------------------

  # Never across currencies: a company held by a rupee and a dollar fund is two rows
  def grouped(holdings)
    positions = @figures.at(@to)
    held = holdings.select { |holding| positions.key?(holding.id) || (@start && @figures.at(@start).key?(holding.id)) }
    held.group_by { |holding| [group_key(holding), @figures.currency(holding)] }.map do |(key, currency), same|
      Group.new(key:, currency:, holdings: same, position: add_up(same.filter_map { |holding| positions[holding.id] }))
    end
  end

  def group_key(holding)
    case @by
    when "company" then holding.company_id
    when "fund" then holding.fund_id
    when "sector" then sector_of(holding)
    else holding.id
    end
  end

  # Several positions as one. Units of different instruments are not added: they are only read for a single holding
  def add_up(positions)
    PortfolioHoldingFigures::Position.new(
      **PortfolioHoldingFigures::AMOUNTS.index_with { |key| positions.sum(0.to_d) { |position| position[key] } },
      units: positions.sum(0.to_d, &:units), instrument_cost: positions.sum(0.to_d, &:instrument_cost), instrument_fmv: positions.sum(0.to_d, &:instrument_fmv),
      first_on: positions.filter_map(&:first_on).min, last_sold_on: positions.filter_map(&:last_sold_on).max, unpriced: positions.any?(&:unpriced)
    )
  end

  def shown?(group)
    position = group.position
    in_view = case @view
              when "exits" then sold(group).values.any?(&:positive?)
              when "marks" then position.units.positive? && old_enough?(group)
              when "movement" then movement(group).values.any? { |amount| !amount.zero? }
              # Wholly converted into another instrument: its cost and value are on that instrument's row
              # unless it paid income, which would drop out of the total
              else (position.invested.positive? || income(group).positive?) && (!what_if? || position.units.positive?)
              end
    in_view && in_status?(group)
  end

  def in_status?(group)
    position = group.position
    case @status
    when "held" then position.units.positive?
    when "sold" then position.proceeds.positive?
    # No price is not a low price
    when "below_cost" then position.units.positive? && position.fmv < position.cost && !position.unpriced
    when "nil_value" then lost_all?(group)
    else true
    end
  end

  def old_enough?(group)
    return true unless @older_than

    price = prices[group.one.id].first
    price.nil? || price.date < (@to << @older_than)
  end

  def row(group)
    columns = send(:"#{@view}_columns", group)
    named(group).merge(blanked(group, columns)).merge(note: notes(group), view_link: link(group), row_type: @by, group:)
  end

  # Nothing in this row has been valued, so it has no value to show, rather than a value of 0
  def blanked(group, columns)
    return columns if @view == "movement" || !unvalued?(group, @to)

    columns.merge(columns.slice(*NEEDS_PRICE).transform_values { nil })
  end

  # Units are held on the day, and none of them has a price
  def unvalued?(group, day)
    held = group.holdings.filter_map { |holding| @figures.at(day)[holding.id] }.select { |position| position.units.positive? }
    held.any? && held.all?(&:unpriced)
  end

  def named(group)
    one = group.one
    company = %w[holding company].include?(@by) ? group.holdings.first.company : nil
    names = group.fund_ids.map { |id| @figures.funds[id].name }
    # The instrument is named only where the fund has another one in the same company
    instrument = @figures.instruments[one.instrument_id]&.name if one && @by == "holding" && several_instruments?(one)
    { rank: nil, portfolio_company: company, fund: names.size > MAX_NAMED ? "#{names.size} funds" : names.to_sentence, instrument:, sector: (sector_of(group.holdings.first) if @by == "sector"),
      currency: group.currency, status: (status_words(group.position) if company), as_of: I18n.l(@to), as_of_date: @to.iso8601 }
  end

  def several_instruments?(holding)
    # Over a period, one converted away by the closing day counts too: CareFirst's note and shares were two rows with one name
    there = ->(other) { @figures.at(@to)[other.id]&.invested&.positive? || (@view == "movement" && @figures.at(@to).key?(other.id)) }
    @instrument_counts ||= @figures.holdings.values.select(&there).map { |other| [other.fund_id, other.company_id] }.tally
    @instrument_counts.fetch([holding.fund_id, holding.company_id], 0) > 1
  end

  def status_words(position)
    return "not held yet" if position.first_on.nil?

    if position.units.positive?
      return "held, not valued" if position.unpriced && position.fmv.zero?
      return "held, written down to nil" if position.fmv.zero?

      return position.proceeds.positive? ? "partly sold" : "held"
    end
    return "fully sold" if position.proceeds.positive?

    position.invested.positive? ? "written off" : "converted"
  end

  def link(group)
    case @by
    when "holding" then "/aggregate_portfolio_investments/#{group.one.id}"
    when "company" then "/investors/#{group.key}"
    when "fund" then "/funds/#{group.key}"
    end
  end

  # ---- The columns of each view -------------------------------------------------------------------------------------------------

  def returns_columns(group)
    position = group.position
    whole = whole_of(group.currency)
    irr = irr_of(group)
    columns = { invested: major(position.invested), cost_of_remaining: major(position.cost), fmv: major(position.fmv), share_of_cost_percent: percent(position.cost, whole.cost),
                share_of_value_percent: percent(position.fmv, whole.fmv), share_of: share_of(group.currency), sale_proceeds: major(position.proceeds), realized_gain: major(position.realized),
                unrealized_gain: major(position.fmv - position.cost), total_gain: major(position.fmv - position.cost + position.realized), moic: multiple(position),
                **income_columns(group), **converted_columns(group), **currency_columns(group), irr_percent: irr&.first, irr_as_of: irr&.last&.iso8601, first_invested_on: position.first_on&.iso8601, years_held: years_held(position), running_share_of_value_percent: nil }
    what_if? ? columns.slice(:invested, :fmv, :share_of_value_percent, :sale_proceeds, :moic).merge(what_if_columns(group, whole)) : columns
  end

  # What the two shares are a share of. Kirana is 38.1% of all three funds and 43.9% of Fund I: without this, "how much of Fund One is in Kirana"
  # asked without the fund's id gave 38.1% and nothing said it was the wrong whole
  def share_of(currency)
    @share_of ||= {}
    @share_of[currency] ||= begin
      # Only the funds of this currency are in the whole (whole_of)
      funds = @figures.holdings.values.select { |holding| @figures.currency(holding) == currency }.map(&:fund_id).uniq
      funds.one? ? @figures.funds[funds.first].name : "all #{funds.size} funds#{' asked about' if @fund_ids.any?}"
    end
  end

  # Dividends and interest beside the gain, where any were received: the gain and the multiple leave them out, and nothing said so
  def income_columns(group)
    return {} unless @figures.income(@to).values.any?(&:positive?)

    position = group.position
    received = income(group)
    { income_received: major(received), total_gain_with_income: major(position.fmv - position.cost + position.realized + received) }
  end

  # The cost another instrument was converted from, where there is any: what the stored ratios count a second time. "Why does the page say 1.53x?"
  # had the reason in the note, but neither the company nor the amount
  def converted_columns(group)
    return {} unless @figures.at(@to).values.any? { |position| position.converted_in.positive? }

    { converted_cost: (major(group.position.converted_in) if group.position.converted_in.positive?) }
  end

  def income_hidden?(group) = @figures.hidden_income(@to).intersect?(group.holdings.map(&:id))

  def income(group) = group.holdings.sum(0.to_d) { |holding| @figures.income(@to).fetch(holding.id, 0) }

  # "Is the gain on Aster real, or just the dollar?" was asked of this view, which showed neither: the split of what is still held, for an
  # investment in another currency. view gain_split has it for every row
  def currency_columns(group)
    return {} unless @figures.holdings.values.any? { |holding| @figures.foreign?(holding) }

    # Only the investments in another currency: with the rest added in, the total did not match the rows it stands under
    foreign = group.holdings.select { |holding| @figures.foreign?(holding) }.filter_map { |holding| @figures.at(@to)[holding.id] }
    return { unrealized_gain_from_price: nil, unrealized_gain_from_currency: nil } if foreign.empty?

    price = foreign.sum(0.to_d, &:price_effect)
    { unrealized_gain_from_price: major(price), unrealized_gain_from_currency: major(foreign.sum(0.to_d) { |position| position.fmv - position.cost } - price) }
  end

  # The value after a change, or the value at which everything back (sales included) is that many times the money put in
  def what_if_columns(group, whole)
    position = group.position
    # A total adds its rows: worked out from the sums, a holding whose sales already beat the multiple would lower the others
    after = (group.parts || [group]).reject { |part| unvalued?(part, @to) }.sum(0.to_d) { |part| value_after(part.position) }
    { what_if: @what_if_percent ? "value changes by #{number(@what_if_percent)} percent" : "total return of #{number(@what_if_multiple)} times", what_if_value: major(after),
      what_if_change: major(after - position.fmv), what_if_multiple: ratio(after + position.proceeds, position.invested),
      # What it does to everything the funds hold in this currency
      what_if_portfolio_change_percent: percent(after - position.fmv, whole.fmv) }
  end

  def value_after(position)
    return position.fmv * (1 + (@what_if_percent / 100)) if @what_if_percent

    [(position.invested * @what_if_multiple) - position.proceeds, 0.to_d].max
  end

  # Sold up to the day or, given from, after that day up to this one ("sales last financial year")
  def sold(group)
    before = @start ? @figures.at(@start) : {}
    %i[proceeds cost_of_sold realized].index_with { |key| group.position[key] - group.holdings.sum(0.to_d) { |holding| before[holding.id] ? before[holding.id][key] : 0 } }
  end

  def exits_columns(group)
    position = group.position
    sales = sold(group)
    { sold_after: @start&.iso8601, sale_proceeds: major(sales[:proceeds]), cost_of_sold: major(sales[:cost_of_sold]), realized_gain: major(sales[:realized]),
      exit_multiple: ratio(sales[:proceeds], sales[:cost_of_sold]),
      last_sold_on: position.last_sold_on&.iso8601, first_invested_on: position.first_on&.iso8601, still_held_cost: major(position.cost), still_held_value: major(position.fmv) }
  end

  def marks_columns(group)
    holding = group.one
    position = group.position
    price, previous = prices[holding.id]
    cost = position.instrument_cost / position.units
    { units: position.units.to_f, instrument_currency: @figures.instrument_currency(holding), average_cost_per_unit: major(cost), price_per_unit: (major(price.cents) if price),
      price_date: price&.date&.iso8601, price_source: price&.source, price_age_days: ((@to - price.date).to_i if price), out_of_date: out_of_date(price), previous_price: (major(previous.cents) if previous),
      previous_price_date: previous&.date&.iso8601, price_change_percent: (change_percent(previous.cents, price.cents) if price && previous),
      change_since_cost_percent: (change_percent(cost, price.cents) if price), fmv: major(position.fmv),
      # The same value in dollars, for a dollar instrument in a rupee fund
      value_in_instrument_currency: (major(position.instrument_fmv) if @figures.foreign?(holding)),
      company_valuation: (major(price.company_cents) if price&.company_cents.to_d.positive?),
      # What a paper written before a share split calls the same price
      price_before_split: (major(price.cents * split_of(holding, price).factor) if price && split_of(holding, price)) }
  end

  # "Which valuations are out of date?" needs a day to be late against: the last quarter end, as the valuation checklist has it
  def out_of_date(price)
    quarter_end = @to.beginning_of_quarter - 1
    return if price && price.date >= quarter_end

    price ? "yes: older than the last quarter end, #{I18n.l(quarter_end)}" : "yes: never priced"
  end

  def gain_split_columns(group)
    position = group.position
    unrealized = position.fmv - position.cost
    realized_price = group.holdings.sum(0.to_d) { |holding| realized_price_effects[holding.id] }
    { cost_of_remaining: major(position.cost), fmv: major(position.fmv), unrealized_gain: major(unrealized), price_effect: major(position.price_effect),
      currency_effect: major(unrealized - position.price_effect), realized_gain: major(position.realized), realized_price_effect: major(realized_price),
      realized_currency_effect: major(position.realized - realized_price) }
  end

  def movement_columns(group)
    moved = movement(group)
    # What was there to grow. Cost converted inside the row comes in and goes out, and is there once
    base = moved[:opening_value] + moved[:purchases] + moved[:converted_in] - moved[:converted_out]
    columns = { from: @start.iso8601, **moved.transform_values { |amount| major(amount) }, value_change_percent: percent(moved[:value_change], base) }
    # The rise or fall as a person means it. Without it the change in value was said to be the whole rise (17.0 of 20.0 crore, Dec 21, 2026)
    columns[:total_change] = major(moved[:closing_value] - moved[:opening_value])
    # With no value at one end there is no change to speak of: "no price" had read as a fall to nothing
    columns[:opening_value] = nil if unvalued?(group, @start)
    columns[:closing_value] = nil if unvalued?(group, @to)
    return columns if columns[:opening_value] && columns[:closing_value]

    columns.merge(value_change: nil, value_change_percent: nil, total_change: nil)
  end

  # opening + bought + converted in - sold - converted out + change in value = closing
  def movement(group)
    @movement ||= {}
    @movement[group.key.to_s + group.currency] ||= begin
      @flows ||= @figures.flows(@start, @to)
      # A holding with no price at either end is left out of the sums it would distort; on its own it still has a row
      valued = group.holdings.reject { |holding| [@start, @to].any? { |day| @figures.at(day)[holding.id]&.unpriced } }
      valued = group.holdings if valued.empty? && group.parts.nil?
      opening = valued.sum(0.to_d) { |holding| @figures.at(@start)[holding.id]&.fmv || 0 }
      flows = %i[purchases proceeds converted_in converted_out].index_with { |kind| valued.sum(0.to_d) { |holding| @flows[holding.id][kind] } }
      closing = valued.sum(0.to_d) { |holding| @figures.at(@to)[holding.id]&.fmv || 0 }
      change = closing - opening - flows[:purchases] - flows[:converted_in] + flows[:proceeds] + flows[:converted_out]
      { opening_value: opening, purchases: flows[:purchases], sale_proceeds: flows[:proceeds], converted_in: flows[:converted_in], converted_out: flows[:converted_out],
        value_change: change, closing_value: closing }
    end
  end

  # ---- Order and totals ---------------------------------------------------------------------------------------------------------

  # Highest first unless asked otherwise, a row with no figure last, ranked within its currency
  def ranked(rows)
    word, _, direction = @sort.to_s.rpartition("_")
    columns = SORTS.merge(VIEW_SORTS.fetch(@view, {}))
    column = @sort ? columns.fetch(word) : DEFAULT_SORT.fetch(@view, :fmv)
    if rows.any? && !rows.first.key?(column)
      raise Refused, "#{@sort} does not apply to view #{@view}#{' with a what-if' if what_if?}. It can be sorted by: #{columns.select { |_word, name| rows.first.key?(name) }.keys.join(', ')}."
    end

    rows.group_by { |built| built[:currency] }.sort_by { |_currency, same| -same.size }.flat_map do |_currency, same|
      with, without = same.partition { |built| built[column] }
      ordered = with.sort_by { |built| [direction == "asc" ? built[column] : -built[column], built[:portfolio_company].to_s] }
      ordered.each.with_index(1) { |built, place| built[:rank] = place }
      running_share(ordered, column)
      ordered + without
    end
  end

  # "Which three make up most of our value?" - the shares added up from the top, when the rows are in that order
  def running_share(rows, column)
    return unless column == :fmv && @view == "returns" && !what_if? && @sort != "value_asc"

    sum = 0.to_d
    whole = whole_of(rows.first[:currency]).fmv if rows.any?
    rows.each { |built| built[:running_share_of_value_percent] = percent(sum += built[:group].position.fmv, whole) }
  end

  # The first rows of one currency. "And the top three together?" was added up by the model, though the third row carries the share
  def top_of(rows)
    top = rows.first(@limit)
    share = top.last[:running_share_of_value_percent] if top.size > 1 && top.size < rows.size
    top.last[:note] = ["These #{top.size} together are #{share}% of the value of #{top.last[:share_of] || 'what was asked about'}.", top.last[:note]].compact.join(" ") if share
    top
  end

  # The rows of one currency added up from their own amounts, never from rounded figures
  def total_row(rows)
    groups = rows.pluck(:group)
    whole = Group.new(key: TOTAL, currency: rows.first[:currency], holdings: groups.flat_map(&:holdings), position: add_up(groups.map(&:position)), parts: groups)
    columns = blanked(whole, @view == "marks" ? { fmv: major(whole.position.fmv) } : send(:"#{@view}_columns", whole))
    # What belongs to one holding or date has no total
    columns = columns.merge(columns.slice(:irr_percent, :irr_as_of, :first_invested_on, :years_held, :last_sold_on).transform_values { nil })
    rows.first.transform_values { nil }.merge(TOTAL_IN[@by] || :portfolio_company => "Total of #{rows.size}", currency: whole.currency, as_of: I18n.l(@to), as_of_date: @to.iso8601, row_type: TOTAL, group: whole,
                                              note: [by_fund_note(whole), netted_note(whole), loan_note(whole), missing_price_note(whole), foreign_note(whole), (HIDDEN_INCOME if @view == "returns" && !what_if? && income_hidden?(whole))].compact.join(" ").presence, **columns)
  end

  # A total of rupees with a dollar holding in it is a converted figure: given as it stands, it was read as rupees put in
  def foreign_note(whole)
    others = whole.holdings.select { |holding| @figures.foreign?(holding) }.map { |holding| @figures.instrument_currency(holding) }.tally
    return if others.empty?

    "This total holds #{others.map { |currency, count| "#{count} #{count == 1 ? 'holding' : 'holdings'} in #{currency}" }.to_sentence}, converted into #{whole.currency}: say so when you give it."
  end

  # Everything the funds asked about hold in a currency: what a share is a share of
  def whole_of(currency)
    @wholes ||= {}
    @wholes[currency] ||= add_up(@figures.holdings.values.select { |holding| @figures.currency(holding) == currency }.filter_map { |holding| @figures.at(@to)[holding.id] })
  end

  # ---- What the figures are read from --------------------------------------------------------------------------------------------

  def prices = @prices ||= @figures.prices_with_previous(@to)

  def realized_price_effects = @realized_price_effects ||= @figures.realized_price_effects(@to)

  # The stored return, as [percent, the day it was worked out to]. A company or sector across funds has none, and nor does a holding that has
  # returned nothing: it is stored as 0, and "0 percent a year" is not what losing everything means
  def irr_of(group)
    owner_type, = IRR_NAMES[@by]
    return if owner_type.nil? || group.key == TOTAL || group.fund_ids.size > 1 || lost_all?(group) || part_of_owner? || unvalued?(group, @to)

    irrs[[group.fund_ids.first, group.key]]
  end

  # A row that is only some of the fund's or company's investments: the stored IRR is for all of them
  def part_of_owner? = (@by == "fund" && (@company_ids.any? || @sector)) || (@by == "company" && @sector)

  # Income counts as something back
  def lost_all?(group)
    position = group.position
    position.invested.positive? && position.fmv.zero? && position.proceeds.zero? && !position.unpriced && income(group).zero? && !income_hidden?(group)
  end

  # [fund, owner] => [percent, date]. A ratio follows its own policy. Asked for a past date, only a return worked out to that date will do
  def irrs
    @irrs ||= begin
      owner_type, name = IRR_NAMES.fetch(@by)
      scope = Pundit.policy_scope(@user, FundRatio).where(owner_type:, name:, fund_id: @figures.funds.keys, computation_context_id: nil, scenario: ["Default", nil])
      scope = @as_of ? scope.where(end_date: @to) : scope.where(latest: true)
      scope.unscope(:order).order(:id).pluck(:fund_id, :owner_id, :value, :end_date).to_h { |fund_id, owner_id, value, day| [[fund_id, owner_id], [value&.to_f&.round(2), day]] }
    end
  end

  # ---- Why a figure is missing, or not what it seems --------------------------------------------------------------------------------

  def notes(group)
    position = group.position
    [(irr_note(group) if @view == "returns" && !what_if?),
     (HIDDEN_INCOME if @view == "returns" && !what_if? && income_hidden?(group)),
     (converted_note(group) if @view == "returns" && position.converted_in.positive?),
     *(fund_notes(group) if @view == "returns" && @by == "fund" && !what_if?),
     netted_note(group), loan_note(group),
     ("Converted into another instrument of the company." if @view == "movement" && @by == "holding" && status_words(position) == "converted"),
     (each_funds_gain(group) if @view == "returns" && !what_if?), (each_funds_units(group) if @view == "returns" && !what_if?), mark_note(group), missing_price_note(group)].compact.join(" ").presence
  end

  # What a loan pays back is stored as a sale: "we sold three holdings for 37.1 crore" was two sales and a borrower's instalments
  def loan_note(group)
    return unless @view == "exits"

    loans, others = group.holdings.partition { |holding| loan_ids.include?(holding.id) }
    paid = sold(Group.new(key: group.key, holdings: loans, currency: group.currency, position: position_of(loans))) if loans.any?
    return unless paid && paid[:proceeds].positive?
    return "A loan paid back, not a sale of a company. Leave it out of what was sold." if others.empty?

    whole = sold(group)
    rest = whole.to_h { |key, cents| [key, Money.new((cents - paid[key]).round, group.currency).format] }
    "#{Money.new(paid[:proceeds].round, group.currency).format} of this is loans paid back, not sales. Without them: sold for #{rest[:proceeds]}, which cost #{rest[:cost_of_sold]}, a gain of #{rest[:realized]}. Give these."
  end

  def position_of(holdings) = add_up(holdings.filter_map { |holding| @figures.at(@to)[holding.id] })

  # Only the loans this user may see
  def loan_ids
    @loan_ids ||= Pundit.policy_scope!(@user, Loan).where(aggregate_portfolio_investment_id: @figures.holdings.keys).unscope(:order).pluck(:aggregate_portfolio_investment_id).to_set
  end

  # "Most of our gains" is asked of the firm and answered by fund: a company held by two funds has its gain told apart
  def each_funds_gain(group)
    return if group.fund_ids.size < 2 || @by != "company"

    day = @figures.at(@to)
    parts = group.holdings.group_by(&:fund_id).filter_map do |id, own|
      positions = own.filter_map { |holding| day[holding.id] }
      [@figures.funds[id].name, positions.sum { |position| position.fmv - position.cost + position.realized }] if positions.any?
    end
    "Of the total gain: #{parts.sort_by { |_, cents| -cents }.map { |name, cents| "#{name} #{Money.new(cents.round, group.currency).format}" }.join(', ')}." if parts.many?
  end

  # "Do two funds own the same company?" goes on to "how much each?". Two instruments of one fund are not added: 10 notes and 1,000 shares are not 1,010
  def each_funds_units(group)
    return if group.fund_ids.size < 2 || @by != "company"

    held = group.holdings.select { |holding| @figures.at(@to)[holding.id]&.units&.positive? }
    return if held.map(&:fund_id).uniq.size < 2

    words = held.map do |holding|
      "#{@figures.funds[holding.fund_id].name} #{ActiveSupport::NumberHelper.number_to_delimited(@figures.at(@to)[holding.id].units.to_f.round(2)).delete_suffix('.0')} #{@figures.instruments[holding.instrument_id]&.name}".squish
    end
    "Units held: #{words.join(', ')}."
  end

  # The whole portfolio's cost and value is asked for by people who run several funds: the split is given with the total, so no second lookup is needed
  def by_fund_note(whole)
    return if @view != "returns" || what_if? || @by == "fund" || whole.fund_ids.size < 2 || whole.fund_ids.size > MAX_NAMED_FUNDS

    parts = whole.holdings.group_by(&:fund_id).map do |id, own|
      position = position_of(own)
      cost, value = [position.cost, position.fmv].map { |cents| Money.new(cents.round, whole.currency).format }
      "#{@figures.funds[id].name} cost #{cost}, value #{value}"
    end
    "By fund, on what is still held: #{parts.join('; ')}."
  end

  # Why there is no return beside the multiple
  def irr_note(group)
    return if IRR_NAMES[@by].nil? || irr_of(group)
    return "Everything put in is lost so far, so there is no IRR. The reason is not recorded with the valuation: say so if asked why." if lost_all?(group)
    return if unvalued?(group, @to)
    return "An IRR belongs to one fund: ask by holding." if group.fund_ids.size > 1
    return "The stored IRR is for the whole #{@by}, not for this part of it: ask by holding." if part_of_owner?

    @as_of ? "No IRR was worked out to this date." : "No IRR has been worked out."
  end

  # The ratio screens add converted cost to the cost of what it became, so their multiple is lower (Fund I 1.53, against 1.57 here)
  def converted_note(group)
    stored = " The stored MOIC ratio counts it twice, so it is lower." if %w[company fund].include?(@by)
    # A fund's or sector's row does not say which company it was
    companies = group.holdings.select { |holding| @figures.at(@to)[holding.id]&.converted_in&.positive? }.map(&:company).uniq
    where = " (#{companies.size > MAX_NAMED ? "#{companies.size} companies" : companies.to_sentence})" if %w[fund sector].include?(@by)
    "Includes cost converted from another instrument#{where}, counted once.#{stored}"
  end

  # What a fund's own figures need beside them. Fund II's 33.63% on seven months stood above Fund I's 24.39% on three years, and 17.11% was
  # said without a word on fees
  def fund_notes(group)
    first_on = group.position.first_on
    [("It first invested less than a year before this date, so its returns say little yet: say so when comparing it with an older fund." if first_on && first_on > @to - 1.year),
     ("This IRR is before fees. The return to investors, after fees and before carry, is the fund's XIRR (fund_performance)." if irr_of(group))]
  end

  # Cost that went out of one instrument and into another inside the same row
  def netted_note(group)
    return unless @view == "movement"

    moved = movement(group)
    "What was converted went out of one instrument and into another here, so it adds nothing to the change: leave it out." if moved[:converted_in].positive? && moved[:converted_in] == moved[:converted_out]
  end

  def mark_note(group)
    return unless @view == "marks"

    price, previous = prices[group.one.id]
    return unless price

    from = if price.source == "cost"
             previous.nil? ? "Valued at what was paid: no valuation has been recorded since." : "The latest price is from a purchase, not a valuation."
           end
    [from, split_note(group.one, price)].compact.join(" ").presence
  end

  # Kirana's paper says 770.10 and the screen 154.02: the same price, before and after five shares were made of each one (G67)
  def split_note(holding, price)
    split = split_of(holding, price)
    return unless split

    "A share split is recorded on #{I18n.l(split.on)}: 1 share became #{split.factor.to_d.to_s('F').delete_suffix('.0')}. The prices on record were restated for it, " \
      "so a paper written before it shows this price as price_before_split."
  end

  Split = Struct.new(:factor, :on)

  # The splits recorded since this price, as one. StockAdjustmentJob divided every price recorded until then
  def split_of(holding, price)
    later = splits.fetch([holding.company_id, holding.instrument_id], []).select { |split| split.on >= price.date.to_date }
    Split.new(later.map(&:factor).inject(:*), later.map(&:on).max) if later.any?
  end

  # [company id, instrument id] => its splits: one small query, for the marks only
  def splits
    @splits ||= Pundit.policy_scope(@user, StockAdjustment).unscope(:order).where(portfolio_company_id: @figures.holdings.values.map(&:company_id).uniq)
                      .pluck(:portfolio_company_id, :investment_instrument_id, :adjustment, :created_at)
                      # Below 1 shares were joined, not split: no price is put in words for that
                      .select { |_company, _instrument, factor, _at| factor.to_d > 1 }
                      .group_by { |company, instrument, *| [company, instrument] }.transform_values { |list| list.map { |*, factor, at| Split.new(factor.to_d, at.to_date) } }
  end

  # A holding with units and no price counts as nothing in a total: that must be said, on its row and on the total
  def missing_price_note(group)
    days = unpriced_days(group)
    return if days.empty?

    count = days.map { |day| group.holdings.count { |holding| @figures.at(day)[holding.id]&.unpriced } }.max
    who = "#{count} of these holdings #{count == 1 ? 'has' : 'have'}"
    who = "It has" if group.one
    past = days.reject { |day| day == Time.zone.today }
    counted = @view == "movement" ? "left out of the sums" : "counted as nothing in totals"
    "#{who} not been valued#{" on #{past.map { |day| I18n.l(day) }.to_sentence}" if past.any?}: the worth is not known, and it is #{counted}."
  end

  def unpriced_days(group)
    [(@start if @view == "movement"), @to].compact.select { |day| group.holdings.any? { |holding| @figures.at(day)[holding.id]&.unpriced } }
  end

  # ---- Numbers ----------------------------------------------------------------------------------------------------------------

  def multiple(position) = ratio(position.fmv + position.proceeds, position.invested)

  def ratio(top, bottom) = bottom.positive? ? (top / bottom).round(2).to_f : nil

  def percent(part, whole) = whole.positive? ? (part / whole * 100).round(1).to_f : nil

  def change_percent(before, after) = before.to_d.positive? ? ((after - before) / before * 100).round(1).to_f : nil

  # From the first purchase to the last sale, or to the date asked about while anything is held
  def years_held(position)
    last = position.units.positive? ? @to : position.last_sold_on
    ((last - position.first_on).to_i / 365.25).round(1) if last && position.first_on
  end

  # Cents to a plain number in major units
  def major(cents) = (cents.to_d / 100).round(2).to_f

  def number(value) = value.to_d == value.to_i ? value.to_i : value.to_f
end
