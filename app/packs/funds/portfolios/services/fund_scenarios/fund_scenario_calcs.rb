# FundPortfolioCalcs with the ratio numerators/denominators exposed, so the scenario engine can add
# its deltas to exactly the figures the fund's reported DPI/RVPI/TVPI/MOIC are built from (ratio
# formulas included). apply_static_formulas is protected on the parent; a subclass may call it.
class FundScenarioCalcs < FundPortfolioCalcs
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
