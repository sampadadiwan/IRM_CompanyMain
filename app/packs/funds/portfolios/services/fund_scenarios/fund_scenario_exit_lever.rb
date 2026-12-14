# Exit: sell part or all of a holding on a date. Proceeds land in fund cash (a Distribute
# assumption below it can pay them out); that share of the holding's FMV leaves the terminal value.
# Only the exited company's flows change - other companies keep their terminal FMV.
class FundScenarioExitLever < FundScenarioLever
  BASES = { "multiple_of_cost" => "Multiple of cost", "price_per_share" => "Price per share", "proceeds" => "Total proceeds" }.freeze

  def basis
    assumption.param(:price_basis).presence || "multiple_of_cost"
  end

  def portion
    dec(:portion_pct, 100).to_f / 100
  end

  def apply(state)
    hs = holdings(state)
    return if hs.empty?

    cost = hs.sum(&:cost_cents)
    qty = hs.sum(&:quantity)
    fmv = hs.sum(&:fmv_cents)
    proceeds = case basis
               when "price_per_share" then qty * portion * dec(:price_value).to_f * 100
               when "proceeds" then dec(:price_value).to_f * 100
               else cost * portion * dec(:price_value).to_f
               end
    fmv_removed = fmv * portion
    hs.each do |h|
      h.fmv_cents *= (1 - portion)
      h.cost_cents *= (1 - portion)
      h.quantity *= (1 - portion)
    end

    state.fmv_delta -= fmv_removed
    state.cash_delta += proceeds
    state.sold_delta += proceeds
    c = state.touch_company(company_id, date)
    c.fmv_delta -= fmv_removed
    c.sold += proceeds
    c.flows << FundScenarioFlow.new(date:, amount: proceeds, label: "Exit #{summary}", source: :scenario)
    state.proceeds << FundScenarioState::Proceeds.new(date:, cents: proceeds, remaining: proceeds, company_id:)
  end

  def summary
    share = "Sell #{plain_pct(dec(:portion_pct, 100))}"
    case basis
    when "price_per_share" then "#{share} at #{money(dec(:price_value, 0))} per share"
    when "proceeds" then "#{share} for #{money(dec(:price_value, 0))}"
    else "#{share} at #{dec(:price_value, 0).to_s('F').sub(/\.0+\z/, '')}× cost"
    end
  end

  def validate
    p = dec(:portion_pct, 100)
    errors.add(:base, "Portion of holding must be above 0% and at most 100%") unless p.positive? && p <= 100
    errors.add(:base, "Choose a price basis") unless BASES.key?(basis)
    errors.add(:base, "Enter a price above zero") unless dec(:price_value).to_f.positive?
  end
end
