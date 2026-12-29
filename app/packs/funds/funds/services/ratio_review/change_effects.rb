# frozen_string_literal: true

# The working of explain_ratio_change: why a ratio moved between two dates, as numbers that ADD UP to the change. Shared
# by the lookup (RatioChange, the summary) and by list_ratio_inputs `effect` / `irr_step` (InputSet, the records), so the
# two can never drift.
#
# A MULTIPLE is M = N / P (N the numerator after the fund's ratio formulas, P the denominator). Between two dates,
# exactly and additively:
#
#     M1 - M0  =  (N1 - N0) / P1   +   N0 * (1/P1 - 1/P0)
#                 \_ by component _/    \_ paid-in effect _/
#
# The first term splits by what N is made of: distributions, the portfolio value (new investments at cost, and holdings
# revalued or sold), Cash In Hand, Net Current Assets, ratio-formula adjustments. All arithmetic is in Rational, so the
# effects add to the change with no rounding; only the display is rounded, to 4 decimals, by largest remainder so the
# shown points add up to the shown change too.
#
# An IRR is moved by sequential substitution, in the order time -> flows -> value (R4): (A) the `from` flows with their
# end values moved to the `to` date, (B) plus the calls and distributions in between, (C) plus the new end values.
# A + B + C = IRR1 - IRR0 exactly (the rates are the service's own, at 2 dp). Two extra service calls (A and B); the
# two ends are the rebuilds' own rates.
#
# Read-only: reads the two rebuilds' calculators (their memoised readers) and the records between the dates.
#
# Worked examples H11, H12, H13, H22, H23 — docs/modules/ai/support_assistant_plans/fund_performance.md
module RatioReview
  class ChangeEffects
    include Formatting

    MULTIPLES = %i[dpi rvpi tvpi].freeze

    END_VALUE_KINDS = %i[fmv cash_in_hand net_current_assets estimated_carry adjustment_cash].freeze

    # One effect: `cents` is its amount in money (the records behind it add to this), `points` its share of the change
    # (exact, Rational), `arithmetic` the sum with the real numbers up to its "=" (the shown points follow it)
    Effect = Struct.new(:kind, :label, :cents, :points, :arithmetic, keyword_init: true)

    # What a multiple's numerator and denominator are made of, all in cents (the fund's currency)
    Components = Struct.new(:distributions, :fmv, :cash, :nca, :numerator, :denominator, :adj_numerator, :adj_denominator, keyword_init: true)

    # The 4-decimal scale effects are shown at
    SCALE = 10_000

    attr_reader :from, :to, :from_parts, :to_parts, :irr_error

    # @param from [RatioRebuild::Result] a rebuilt ratio at the earlier date
    # @param to [RatioRebuild::Result] the same ratio, rebuilt at the later date
    def initialize(from, to)
      @from = from
      @to = to
      @from_parts = RatioParts.new(from)
      @to_parts = RatioParts.new(to)
    end

    def multiple? = MULTIPLES.include?(to.base)

    def irr? = to.base == :xirr

    def currency = to_parts.fund.currency

    # The days between the two ratio dates, from the day after `from` to `to`
    def window = (from.end_date + 1)..to.end_date

    # --- multiples -------------------------------------------------------------------------------------------

    # @return [Array<Effect>] biggest effect first; empty when no capital was paid in on either date (see #note)
    def effects
      @effects ||= build_effects
    end

    # Why there are no effects, when there are none
    # @return [String, nil]
    def note
      effects
      @note
    end

    # The change in the ratio between the two rebuilds: exact, from the engine's own figures
    # @return [Rational]
    def change = to.rebuilt.to_r - from.rebuilt.to_r

    # The effects' points as shown (4 dp), adding up to the change as shown
    # @return [Hash{Effect => BigDecimal}, ...]
    def shown_points
      @shown_points ||= begin
        exact = effects.map(&:points)
        rounded = round_to_sum(exact, change)
        effects.zip(rounded).to_h
      end
    end

    # The change as shown (4 dp): the same rounding target the effects are shown against
    def shown_change = BigDecimal((change * SCALE).round, 20) / SCALE

    # Do the effects add up to the change? Exact, in Rational (the engine's rate is a float: 1e-9 is its own noise)
    def ties?
      (effects.sum(&:points) - change).abs < Rational(1, 1_000_000_000)
    end

    # Components of one rebuild's numerator and denominator (formulas applied as the engine applies them)
    # @param parts [RatioParts]
    # @return [Components]
    def components(parts)
      @components ||= {}
      @components[parts.result.end_date] ||= begin
        base = parts.result.base
        value = %i[rvpi tvpi].include?(base)
        dist = %i[dpi tvpi].include?(base) ? parts.distribution_cents : 0
        fmv = value ? parts.fmv_cents : 0
        cash = value ? parts.cash_in_hand_cents : 0
        nca = value ? parts.net_current_assets_cents : 0
        numerator = dist + fmv + cash + nca
        denominator = parts.collected_cents
        # The engine's own formula step, on the same arguments the ratio itself used
        adj_n, adj_d = parts.calc.send(:apply_static_formulas, RatioParts::FORMULA_CODES.fetch(base), numerator, denominator, parts.tracking?,
                                       parts.calc.ratio_formula_level, label: parts.result.label, fmv:)
        Components.new(distributions: dist, fmv:, cash:, nca:, numerator:, denominator:, adj_numerator: adj_n, adj_denominator: adj_d)
      end
    end

    # Per holding (fund level): its FMV at both dates, what was bought in the window at cost, and the rest (revalued or
    # sold). Read from the two calculators' memoised holding FMVs: no valuation is looked up again here.
    # `converted` is cost that moved between holdings when one instrument was turned into another (a bridge note into
    # shares): in for the new holding, out for the old one. It is neither new money nor a change in value.
    # @return [Array<Hash>] { api:, from:, to:, new_cost:, converted:, revalued: } (cents), by holding id
    def holdings
      @holdings ||= begin
        fund = to_parts.fund
        apis = fund.aggregate_portfolio_investments.unscope(:order).order(:id).to_a
        bought = new_investments.group(:aggregate_portfolio_investment_id).sum(:amount_cents)
        apis.map do |api|
          before = from_parts.calc.holding_fmv_cents(api)
          after = to_parts.calc.holding_fmv_cents(api)
          cost = bought.fetch(api.id, 0)
          moved = converted_cost.fetch(api.id, 0)
          { api:, from: before, to: after, new_cost: cost, converted: moved, revalued: after - before - cost - moved }
        end
      end
    end

    # The purchases between the two dates that put new money in. Shares that came from a conversion are left out, whenever
    # it was made: they carry the first instrument's purchase date, and their cost was paid when that was bought
    # (CareFirst's bridge note of 3 crore was counted as 6)
    # @return [ActiveRecord::Relation<PortfolioInvestment>]
    def new_investments
      from_conversions = to_parts.fund.stock_conversions.unscope(:order).where.not(to_portfolio_investment_id: nil).select(:to_portfolio_investment_id)
      to_parts.fund.portfolio_investments.buys.where(investment_date: window).where.not(id: from_conversions).unscope(:order)
    end

    # --- IRR -------------------------------------------------------------------------------------------------

    # @return [Array<Hash>, nil] { step:, label:, flows:, rate:, points:, arithmetic: } for A, B, C; nil when the IRR
    #   service did not answer (the error is in #irr_error)
    def irr_steps
      return @irr_steps if defined?(@irr_steps)

      @irr_steps = compute_irr_steps
    end

    # What stands behind the three steps, in cents: money put in and given back between the two dates, and how far the value moved
    # @return [Hash] { put_in:, given_back:, value_change: }
    def irr_money
      ends0, body0 = from.cash_flows.to_a.partition { |flow| end_value?(flow) }
      ends1, body1 = to.cash_flows.to_a.partition { |flow| end_value?(flow) }
      put_in, given_back = [body0, body1].map { |flows| [flows.sum { |flow| [flow.amount, 0].min }, flows.sum { |flow| [flow.amount, 0].max }] }.transpose.map { |before, after| after - before }
      { put_in: -put_in, given_back:, value_change: ends1.sum(&:amount) - ends0.sum(&:amount) }
    end

    # --- internals -------------------------------------------------------------------------------------------

    private

    # The conversions made between the two dates: that is when cost moves from one holding to the other, whatever date the
    # new shares carry
    def conversions
      @conversions ||= to_parts.fund.stock_conversions.unscope(:order).where(conversion_date: window).where.not(to_portfolio_investment_id: nil)
                               .includes(:from_portfolio_investment, :to_portfolio_investment).to_a
    end

    # Holding id => cost that came in (plus) or went out (minus) by conversion. The two sides are the same amount, so
    # together they add nothing
    def converted_cost
      @converted_cost ||= conversions.each_with_object(Hash.new(0)) do |conversion, moved|
        cents = conversion.to_portfolio_investment.amount_cents
        moved[conversion.to_portfolio_investment.aggregate_portfolio_investment_id] += cents
        moved[conversion.from_portfolio_investment.aggregate_portfolio_investment_id] -= cents
      end
    end

    def build_effects
      c0 = components(from_parts)
      c1 = components(to_parts)
      p0 = c0.adj_denominator.to_r
      p1 = c1.adj_denominator.to_r
      # The engine shows 0 when nothing verified was paid in: the ratio has no working to split on that side
      if p1 <= 0
        @note = p0 <= 0 ? "No verified capital had been paid in on either date, so the ratio is 0 on both" : "No verified capital was paid in on #{date(to.end_date)}, so the ratio is 0 there"
        return p0.positive? ? [no_paid_in_effect(c0, p0)] : []
      end

      c0 = zero_components if p0 <= 0
      p0 = nil if p0 <= 0
      n0 = c0.adj_numerator.to_r
      list = []
      list << over_paid_in(:distributions, "Distributions", c1.distributions - c0.distributions, p1) if %i[dpi tvpi].include?(to.base)
      list.concat(value_effects(c0, c1, p1)) if %i[rvpi tvpi].include?(to.base)
      # What the ratio formulas add or take off the numerator (skip_portfolio_fmv backs the FMV out of it too)
      formula = (c1.adj_numerator - c1.numerator) - (c0.adj_numerator - c0.numerator)
      list << over_paid_in(:formula_adjustments, "Ratio formula adjustments to the numerator", formula, p1)
      list << paid_in_effect(n0, p0, p1, c0, c1)
      list.sort_by { |effect| -effect.points.abs }
    end

    def zero_components = Components.new(distributions: 0, fmv: 0, cash: 0, nca: 0, numerator: 0, denominator: 0, adj_numerator: 0, adj_denominator: 0)

    # An amount's share of the ratio: amount over the later paid in (the first term of the split)
    def over_paid_in(kind, label, cents, denominator)
      points = cents.to_r / denominator
      Effect.new(kind: kind.to_s, label:, cents:, points:, arithmetic: "#{money(cents, currency)} ÷ #{money(denominator, currency)} (paid in on #{date(to.end_date)}) = ")
    end

    # The portfolio value, Cash In Hand and Net Current Assets
    def value_effects(c0, c1, p1)
      out = []
      value_change = c1.fmv - c0.fmv
      if to_parts.fund_level?
        new_cost = holdings.sum { |row| row[:new_cost] }
        out << over_paid_in(:fmv_new_investments, "New investments (at cost)", new_cost, p1)
        out << over_paid_in(:fmv_revalued, "Holdings revalued or sold", value_change - new_cost, p1)
      else
        out << over_paid_in(:fmv_revalued, "Portfolio FMV entry", value_change, p1)
      end
      out << over_paid_in(:cash_in_hand, "Cash In Hand", c1.cash - c0.cash, p1)
      out << over_paid_in(:net_current_assets, "Net Current Assets", c1.nca - c0.nca, p1)
      out
    end

    # The second term: the same numerator spread over more (or less) paid-in capital
    def paid_in_effect(n0, p0, p1, c0, c1)
      cents = c1.adj_denominator - c0.adj_denominator
      points = p0 ? n0 * ((1 / p1) - (1 / p0)) : 0r
      arithmetic = if p0
                     "#{money(n0, currency)} × (1 ÷ #{money(p1, currency)} − 1 ÷ #{money(p0, currency)}) = "
                   else
                     "No verified capital was paid in on #{date(from.end_date)}, so the earlier ratio was 0 and there is no earlier numerator to spread = "
                   end
      Effect.new(kind: "paid_in", label: "Capital paid in", cents:, points:, arithmetic:)
    end

    def no_paid_in_effect(c0, p0)
      m0 = c0.adj_numerator.to_r / p0
      Effect.new(kind: "paid_in", label: "No verified capital paid in", cents: -c0.adj_denominator, points: -m0,
                 arithmetic: "#{money(c0.adj_numerator, currency)} ÷ #{money(p0, currency)} (paid in on #{date(from.end_date)}) = ")
    end

    # Round each exact amount to SCALE so the rounded amounts add to the rounded total (largest remainder). The total
    # is the engine's own change, rounded; `ties?` is the exact check.
    # @return [Array<BigDecimal>]
    def round_to_sum(exact, total)
      scaled = exact.map { |value| value * SCALE }
      floors = scaled.map(&:floor)
      remaining = (total * SCALE).round - floors.sum
      order = scaled.each_index.sort_by { |index| -(scaled[index] - floors[index]) }
      remaining.abs.times { |turn| floors[order[turn % [order.size, 1].max]] += (remaining.positive? ? 1 : -1) } unless order.empty?
      floors.map { |units| BigDecimal(units, 20) / SCALE }
    end

    # --- IRR steps -------------------------------------------------------------------------------------------

    def compute_irr_steps
      flows0 = from.cash_flows.to_a
      flows1 = to.cash_flows.to_a
      ends0, body0 = flows0.partition { |flow| end_value?(flow) }
      _ends1, body1 = flows1.partition { |flow| end_value?(flow) }
      # The earlier end values, moved to the later date (nothing else about them changes)
      moved = ends0.map { |flow| XirrTransaction.new(flow.amount, date: to.end_date, notes: flow.notes) }
      flows_a = (body0 + moved).sort_by(&:date)
      flows_b = (body1 + moved).sort_by(&:date)
      rate0 = pct(from.rebuilt)
      rate_a = service_rate(flows_a, "ratio_change_a")
      rate_b = service_rate(flows_b, "ratio_change_b")
      rate1 = pct(to.rebuilt)
      [
        step("A", "The same flows and values, #{months(from.end_date, to.end_date)} later", flows_a, rate_a, rate_a - rate0, rate_a, rate0),
        step("B", "Calls and distributions in between", flows_b, rate_b, rate_b - rate_a, rate_b, rate_a),
        step("C", "The value on #{date(to.end_date)}", flows1, rate1, rate1 - rate_b, rate1, rate_b)
      ]
    rescue *RatioRebuild::SERVICE_ERRORS => e
      Rails.logger.warn { "ChangeEffects: IRR service: #{e.class}: #{e.message}" }
      @irr_error = RatioRebuild::SERVICE_DOWN
      nil
    end

    def step(letter, label, flows, rate, points, later, earlier)
      { step: letter, label:, flows:, rate:, points:,
        arithmetic: "#{percent(later)} − #{percent(earlier)} = #{plain(points)}" }
    end

    # A flow that is a value on the end date, not a payment
    def end_value?(flow)
      END_VALUE_KINDS.include?(FlowSummary.kind_of(flow))
    end

    # The IRR service's own rate for a flow list, shown the way the engine shows it (percent at 2 dp)
    def service_rate(flows, caller_id)
      rate = XirrApi.new.xirr(flows, "#{caller_id}_#{to.fund.id}_#{to.end_date}") || 0
      pct((rate * 100).round(2))
    end

    def pct(value) = BigDecimal(value.to_d.round(2).to_s)

    def plain(value) = format("%.2f", value)

    def months(from_date, to_date)
      days = (to_date - from_date).to_i
      days >= 28 ? "#{(days / 30.4375).round} months" : "#{days} days"
    end
  end
end
