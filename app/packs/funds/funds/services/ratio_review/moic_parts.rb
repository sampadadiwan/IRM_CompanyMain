# frozen_string_literal: true

# What MOIC is made of, by holding: cost bought, proceeds sold and FMV, from the fund's portfolio investments up to
# the ratio date. Reads the records the way FundRatioCalcs#moic_components does (same query, same `as_of`, same tracking
# conversion) and adds them up per holding; the engine's own `apply_static_formulas` then applies the ratio formulas,
# so the ratio worked out here is the engine's rule on the engine's records (R9: the tie check compares it with the
# rebuilt MOIC).
#
# Fund level only (MOIC is not worked out for a folio; ratio_rebuild.rb FUND_ONLY).
#
# Worked examples H6 — docs/modules/ai/support_assistant_plans/fund_performance.md
module RatioReview
  class MoicParts
    # One holding's share: cents in the ratio's currency (the fund's, or its tracking currency)
    Holding = Struct.new(:id, :name, :bought, :sold, :fmv, :investments, keyword_init: true)

    attr_reader :holdings, :total_bought, :total_sold, :total_fmv, :numerator, :denominator

    # @param parts [RatioParts] a rebuilt MOIC (fund level)
    def initialize(parts)
      @parts = parts
      @calc = parts.calc
      @holdings = {}
      @total_bought = 0.to_d
      @total_sold = 0.to_d
      @total_fmv = 0.to_d
      read
      @numerator, @denominator = adjusted
    end

    # The engine's MOIC rounding: total amount over bought, 2 dp (fund_ratio_calcs.rb moic)
    # @return [BigDecimal]
    def moic = @denominator.zero? ? 0.to_d : (@numerator.to_d / @denominator.to_d).round(2)

    private

    # The loop of FundRatioCalcs#moic_components, per record. The engine reads each investment's sold / converted
    # quantities with queries of its own (about four an investment); here every buy's are read for the whole fund in
    # grouped queries first (PortfolioInvestment.with_buy_quantities / with_net_quantities_on, the batch forms
    # AggregatePortfolioInvestment#as_of uses), so the same `as_of` per record costs a few queries in all.
    def read
      tracking = @parts.tracking?
      fund = @parts.fund
      end_date = @parts.end_date
      investments = fund.portfolio_investments.where(portfolio_investments: { investment_date: ..end_date })
                        .includes(:fund, :investment_instrument, :portfolio_company).to_a
      buys = investments.select(&:buy?)
      PortfolioInvestment.with_buy_quantities(buys, date: end_date)
      PortfolioInvestment.with_net_quantities_on(buys, end_date) unless end_date == Time.zone.today
      investments.each do |investment|
        pi = investment.as_of(end_date)
        amount = @calc.convert_amount(fund, pi.amount_cents, pi.investment_date, tracking)
        holding = (@holdings[pi.aggregate_portfolio_investment_id] ||= Holding.new(
          id: pi.aggregate_portfolio_investment_id, bought: 0.to_d, sold: 0.to_d, fmv: 0.to_d, investments: [],
          name: [pi.portfolio_company_name, pi.investment_instrument&.name].compact_blank.join(" - ")
        ))
        # Positive quantity is a buy, negative a sale; the engine counts neither for a zero quantity
        if pi.quantity.positive?
          holding.bought += amount
          @total_bought += amount
          holding.investments << { id: pi.id, date: pi.investment_date, amount: amount, kind: :bought }
        elsif pi.quantity.negative?
          holding.sold += amount
          @total_sold += amount
          holding.investments << { id: pi.id, date: pi.investment_date, amount: amount, kind: :sold }
        end
        value = @calc.convert_amount(fund, pi.fmv_cents, end_date, tracking)
        holding.fmv += value
        @total_fmv += value
      end
    end

    # The engine's own formula step, on these totals (skip_portfolio_fmv backs FMV out of the numerator)
    def adjusted
      @calc.send(:apply_static_formulas, "MOIC", @total_fmv + @total_sold, @total_bought, @parts.tracking?,
                 @calc.ratio_formula_level, label: @parts.result.label, fmv: @total_fmv)
    end
  end
end
