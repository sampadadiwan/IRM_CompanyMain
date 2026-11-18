# FundPortfolioCalcs with the ratio numerators/denominators exposed, so the scenario engine can add
# its deltas to exactly the figures the fund's reported DPI/RVPI/TVPI/MOIC are built from (ratio
# formulas included). apply_static_formulas is protected on the parent; a subclass may call it.
#
# FMV per holding is memoised: the fund XIRR, the fund FMV total and every company's cash flows each
# ask for it, and AggregatePortfolioInvestment#fmv_on_date runs several queries per call (valuations,
# instruments, quantity sums). One calc instance is always for one end date, so the cache is safe.
class FundScenarioCalcs < FundPortfolioCalcs
  def fmv_on_date(aggregate_portfolio_investment = nil, scenarios: nil)
    return super if scenarios.present?

    if aggregate_portfolio_investment
      (@scenario_api_fmv ||= {})[aggregate_portfolio_investment.id] ||= super
    else
      # Same total as the parent (sum over the fund's holdings), but through the per-holding cache
      @scenario_fmv_total ||= @fund.aggregate_portfolio_investments.includes(:fund).sum { |api| fmv_on_date(api) }
    end
  end

  # { dpi: [num, den], rvpi: [num, den], tvpi: [num, den], moic: [num, den] } in fund-currency cents
  def fund_ratio_components
    level = ratio_formula_level
    cc = collected_cents
    dc = distribution_cents
    fmv = fmv_cents
    residual = fmv + net_current_assets_cents + cash_in_hand_cents

    moic_num, moic_den, = moic_components(level:)
    {
      dpi: apply_static_formulas('DPI', dc, cc, false, level),
      rvpi: apply_static_formulas('RVPI', residual, cc, false, level, fmv:),
      tvpi: apply_static_formulas('TVPI', dc + residual, cc, false, level, fmv:),
      moic: [moic_num, moic_den]
    }
  end
end
