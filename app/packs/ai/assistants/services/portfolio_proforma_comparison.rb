# frozen_string_literal: true

# The portfolio as it stands, beside how it would stand if the proforma investments went ahead (compare_portfolio_holdings, view proforma).
#
# A proforma investment is a planned purchase or sale entered on the fund. It is left out of every actual figure, and list_portfolio_investments
# could only list them: nothing said what they would do to the cost, the value or how much of the fund is in one company (Dec 21, 2026).
#
#   a planned purchase adds what it would cost, and the value CapHive holds for it (what it would cost, when it has none)
#   a planned sale takes out units held on its day, planned purchases included, in the fund's own order: oldest first, or a share of each
#
# The actual side is PortfolioHoldingFigures', the same as every other view. Nothing is written.
class PortfolioProformaComparison < PortfolioHoldingComparison
  VIEW = "proforma"
  COLUMNS = %i[id aggregate_portfolio_investment_id fund_id portfolio_company_id portfolio_company_name investment_instrument_id investment_date quantity amount_cents
               fmv_cents].freeze
  Plan = Struct.new(*COLUMNS, keyword_init: true) do
    def buy? = quantity.positive?
  end

  # One holding: what it is, the actual position (nil when nothing is held yet), its purchases still held, its planned deals and how the
  # fund costs a sale
  Part = Struct.new(:holding, :position, :lots, :plans, :average, keyword_init: true) do
    def unpriced? = position.present? && position.units.positive? && position.unpriced
    def cost = position&.cost.to_d
    def fmv = position&.fmv.to_d
    def purchases = plans.select(&:buy?).sum(0.to_d) { |plan| plan.amount_cents.to_d.abs }
    def proceeds = plans.reject(&:buy?).sum(0.to_d) { |plan| plan.amount_cents.to_d.abs }
    def cost_after = after[:cost]
    def value_after = after[:fmv]
    # Units a planned sale could not find
    def oversold = after[:oversold]

    # The planned deals in the order of their dates, applied to what is held
    def after
      @after ||= begin
        held = lots.map(&:dup)
        short = 0.to_d
        # A purchase before a sale on the same day, as it would have to be
        plans.sort_by { |plan| [plan.investment_date, plan.buy? ? 0 : 1, plan.id] }.each do |plan|
          plan.buy? ? held << bought(plan) : short += sell(held, plan)
        end
        # What is not in any lot (rounding in the stored figures) stays as it is
        { cost: cost + held.sum(0.to_d) { |lot| lot[:cost] } - lots.sum(0.to_d) { |lot| lot[:cost] }, fmv: fmv + held.sum(0.to_d) { |lot| lot[:fmv] } - lots.sum(0.to_d) { |lot| lot[:fmv] }, oversold: short }
      end
    end

    # A purchase with no value yet is worth what it would cost
    def bought(plan)
      cost = plan.amount_cents.to_d.abs
      # In a holding nobody has valued, its worth is as little known as the rest
      worth = plan.fmv_cents.to_d.positive? ? plan.fmv_cents.to_d : cost
      { on: plan.investment_date, from: plan.investment_date, units: plan.quantity.to_d, cost:, fmv: unpriced? ? 0.to_d : worth }
    end

    # Takes the units out of the lots by AttributionService's rules (a planned purchase only from its own day) and returns how many could not be found
    def sell(held, plan)
      wanted = plan.quantity.to_d.abs
      open = held.select { |lot| (lot[:from].nil? || lot[:from] <= plan.investment_date) && lot[:units].positive? }.sort_by.with_index { |lot, at| [lot[:on], at] }
      there = open.sum(0.to_d) { |lot| lot[:units] }
      share = there.positive? ? [wanted / there, 1.to_d].min : 0.to_d
      left = wanted
      open.each do |lot|
        out = average ? lot[:units] * share : [lot[:units], left].min
        left -= out
        keep = (lot[:units] - out) / lot[:units]
        lot.merge!(units: lot[:units] - out, cost: lot[:cost] * keep, fmv: lot[:fmv] * keep)
      end
      [wanted - there, 0.to_d].max
    end
  end

  # @return [Array<Hash>, Hash] the rows, or { error: } in words the model can act on
  def call
    return { error: "This comparison is for the firm's own team." } if @user.curr_role_investor?

    read_numbers
    check_unused
    @to = Time.zone.today
    @figures = PriceResolver.with_cache { PortfolioHoldingFigures.new(user: @user, fund_ids: @fund_ids) }
    load_plans
    parts = read_parts
    check_asked(parts)
    rows = parts.select { |part| wanted?(part) }.group_by { |part| [key_of(part), currency_of(part)] }.map { |(key, currency), same| built(key, currency, same) }
    listed(rows)
  rescue Refused => e
    { error: e.message }
  rescue PortfolioHoldingFigures::TooMany
    { error: "That is too many purchases and sales to read at once: pass fund_ids for one fund." }
  end

  private

  # What this view does not do is refused, never dropped in silence
  def check_unused
    unused = { "as_of" => @as_of, "from" => @from, "status" => @status, "sort" => @sort, "price_older_than_months" => @older_than, "a what-if" => what_if? || nil }.compact.keys
    raise Refused, "view proforma is as of today and does not take #{unused.to_sentence}." if unused.any?
  end

  # The planned deals this user may see, through the same policy as the actual ones
  def load_plans
    allowed = Pundit.policy_scope(@user, PortfolioInvestment.proforma).unscope(:order).select(:id)
    scope = PortfolioInvestment.proforma.where(id: allowed)
    scope = scope.where(fund_id: @fund_ids) if @fund_ids.any?
    rows = scope.order(:id).limit(PortfolioHoldingFigures::MAX_LOTS + 1).pluck(*COLUMNS)
    raise PortfolioHoldingFigures::TooMany if rows.size > PortfolioHoldingFigures::MAX_LOTS

    @plans = rows.map { |row| Plan.new(**COLUMNS.zip(row).to_h) }.reject { |plan| plan.quantity.to_d.zero? }
  end

  # Every holding with something in it now, and every one that would have
  def read_parts
    positions = @figures.at(@to).select { |_id, position| position.units.positive? }
    plans = @plans.group_by(&:aggregate_portfolio_investment_id)
    load_names(plans)
    (positions.keys | plans.keys).map do |id|
      Part.new(holding: @figures.holdings[id] || planned_holding(id, plans[id].first), position: positions[id], plans: plans.fetch(id, []),
               lots: positions[id] ? @figures.lots_held(id) : [], average: @funds[@figures.holdings[id]&.fund_id || plans[id].first.fund_id].portfolio_cost_type == "WTD_AVG")
    end
  end

  def planned_holding(id, plan)
    PortfolioHoldingFigures::Holding.new(id:, fund_id: plan.fund_id, company_id: plan.portfolio_company_id, company: plan.portfolio_company_name, instrument_id: plan.investment_instrument_id)
  end

  # A fund, instrument or company that so far has only planned deals is not among the actual figures
  def load_names(plans)
    first = plans.values.map(&:first)
    @funds = @figures.funds.merge(Fund.where(id: first.map(&:fund_id).uniq - @figures.funds.keys).index_by(&:id))
    @instruments = @figures.instruments.merge(InvestmentInstrument.where(id: first.map(&:investment_instrument_id).uniq - @figures.instruments.keys).index_by(&:id))
    companies = @figures.holdings.values.map(&:company_id) | first.map(&:portfolio_company_id)
    @company_sectors = Investor.where(id: companies).pluck(:id, :sector).to_h
  end

  def check_asked(parts)
    funds = @fund_ids - parts.map { |part| part.holding.fund_id }
    raise Refused, "No such fund, or it holds and plans no investments you can see: id #{funds.join(', ')}." if funds.any?

    companies = @company_ids - parts.map { |part| part.holding.company_id }
    raise Refused, "No investment, held or planned, that you can see in this company: id #{companies.join(', ')}." if companies.any?

    sectors = parts.map { |part| sector_of(part.holding) }.uniq
    raise Refused, "Nothing is held or planned in the sector \"#{@sector}\". The sectors are: #{sectors.sort.join(', ')}." if @sector && sectors.none? { |name| name.casecmp?(@sector) }
    raise Refused, "No proforma investments are recorded for this: there is nothing planned to add." if parts.none? { |part| wanted?(part) && part.plans.any? }

    @parts = parts
  end

  def wanted?(part) = asked_for?(part.holding)

  def sector_of(holding) = @instruments[holding.instrument_id]&.sector.presence || @company_sectors[holding.company_id].presence || "Not recorded"

  def currency_of(part) = @funds[part.holding.fund_id].currency

  def key_of(part)
    case @by
    when "company" then part.holding.company_id
    when "fund" then part.holding.fund_id
    when "sector" then sector_of(part.holding)
    else part.holding.id
    end
  end

  def built(key, currency, parts)
    holding = parts.first.holding
    names = parts.map { |part| part.holding.fund_id }.uniq.map { |id| @funds[id].name }
    { rank: nil, portfolio_company: (holding.company if %w[holding company].include?(@by)), fund: names.size > MAX_NAMED ? "#{names.size} funds" : names.to_sentence,
      instrument: (@instruments[holding.instrument_id]&.name if @by == "holding"), sector: (sector_of(holding) if @by == "sector"), currency:, as_of: I18n.l(@to), as_of_date: @to.iso8601,
      **figures_of(parts, currency), note: note_of(parts), view_link: link_of(key), row_type: @by, parts: }
  end

  def link_of(key)
    case @by
    when "holding" then "/aggregate_portfolio_investments/#{key}"
    when "company" then "/investors/#{key}"
    when "fund" then "/funds/#{key}"
    end
  end

  def figures_of(parts, currency)
    whole = @parts.select { |part| currency_of(part) == currency }
    sum = ->(name, of = parts) { of.sum(0.to_d) { |part| part.public_send(name) } }
    # Held with no price: its worth is not known, now or after
    known = parts.any? { |part| !part.unpriced? }
    share = percent(sum.call(:fmv), sum.call(:fmv, whole))
    share_after = percent(sum.call(:value_after), sum.call(:value_after, whole))
    plans = parts.flat_map(&:plans)
    { planned_deals: plans.size, planned_from: plans.map(&:investment_date).min&.iso8601, planned_to: plans.map(&:investment_date).max&.iso8601,
      planned_purchases: major(sum.call(:purchases)), planned_sales: major(sum.call(:proceeds)), cost_of_remaining: major(sum.call(:cost)), cost_after: major(sum.call(:cost_after)),
      fmv: (major(sum.call(:fmv)) if known), value_after: (major(sum.call(:value_after)) if known), share_of_value_percent: (share if known), share_after_percent: (share_after if known) }
  end

  def note_of(parts)
    plans = parts.flat_map(&:plans)
    past = plans.count { |plan| plan.investment_date < @to }
    unpriced = parts.count(&:unpriced?)
    oversold = parts.sum(0.to_d, &:oversold)
    [(past_note(past, plans.size) if past.positive?),
     ("A planned sale is for more units than would be held on its day: only those held are taken out." if oversold.round(4).positive?),
     ("#{unpriced} of these holdings #{unpriced == 1 ? 'has' : 'have'} not been valued: the worth is not known, and is counted as nothing now and after, planned purchases included." if unpriced.positive?)].compact.join(" ").presence
  end

  # A plan whose day has gone by may be done, dropped or late: the record does not say
  def past_note(past, all)
    who = if all == 1 then "The planned deal is"
          elsif past == all then "All #{all} planned deals are"
          else "#{past} of the #{all} planned deals #{past == 1 ? 'is' : 'are'}"
          end
    "#{who} dated before today and still marked proforma: check what became of it."
  end

  # Ranked by the value each would have, within its currency. What is planned is listed first, or a small deal in a long list was cut off
  # by its size; the total is of every row
  def listed(rows)
    groups = rows.group_by { |row| row[:currency] }.values.sort_by { |same| -same.size }
    shown = groups.flat_map do |same|
      ordered = same.sort_by { |row| [-row[:value_after].to_f, row[:portfolio_company].to_s] }
      ordered.each.with_index(1) { |row, place| row[:rank] = place }
      ordered.partition { |row| row[:planned_deals].positive? }.flatten(1).first(@limit)
    end
    totals = groups.select { |same| same.size > 1 }.map { |same| total_of(same) }
    (shown + totals).each { |row| row.except!(:parts) }
  end

  def total_of(rows)
    parts = rows.pluck(:parts).flatten(1)
    left_out = [rows.size - @limit, 0].max
    note = [note_of(parts), ("#{left_out} other #{left_out == 1 ? 'row is' : 'rows are'} counted here and not listed." if left_out.positive?)].compact.join(" ").presence
    total = rows.first.transform_values { nil }.merge(TOTAL_IN[@by] || :portfolio_company => "Total of #{rows.size}", currency: rows.first[:currency], as_of: I18n.l(@to), as_of_date: @to.iso8601,
                                                      row_type: TOTAL, note:, **figures_of(parts, rows.first[:currency]))
    left_out.positive? ? total.merge(rows_not_listed: left_out) : total
  end
end
