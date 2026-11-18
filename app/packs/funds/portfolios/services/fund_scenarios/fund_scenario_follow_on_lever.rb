# Follow-on: invest more in a company on a date, funded from fund cash or by a capital call.
# The new money is valued at cost, plus an optional markup by the horizon date.
class FundScenarioFollowOnLever < FundScenarioLever
  FUNDING = { "fund_cash" => "Fund cash", "capital_call" => "Capital call" }.freeze

  def funding
    assumption.param(:funding).presence || "fund_cash"
  end

  def apply(state)
    amount = dec(:amount).to_f * 100
    value = amount * (1 + (dec(:markup_pct, 0).to_f / 100))

    hs = state.holdings_for(company_id, assumption.investment_instrument_id)
    price = dec(:price_per_share).to_f
    if hs.any?
      hs.first.fmv_cents += value
      hs.first.cost_cents += amount
      hs.first.quantity += amount / (price * 100) if price.positive?
    else
      state.add_holding FundScenarioBaseline::Holding.new(company_id:, instrument_id: assumption.investment_instrument_id, name: assumption.target_label,
                                                          quantity: price.positive? ? amount / (price * 100) : 0.0, cost_cents: amount, fmv_cents: value)
    end

    state.fmv_delta += value
    state.bought_delta += amount
    if funding == "capital_call"
      state.calls_delta += amount
      state.lp_flows << FundScenarioFlow.new(date:, amount: -amount, label: "Capital call for #{assumption.target_label} follow-on", source: :scenario)
    else
      state.cash_delta -= amount
    end

    c = state.touch_company(company_id, date)
    c.fmv_delta += value
    c.bought += amount
    c.flows << FundScenarioFlow.new(date:, amount: -amount, label: "Follow-on #{summary}", source: :scenario)
  end

  def summary
    text = "Invest #{money(dec(:amount, 0))}"
    text += " at #{money(dec(:price_per_share))} per share" if dec(:price_per_share)
    text += ", marked #{pct_text(dec(:markup_pct))}" if dec(:markup_pct).to_f.nonzero?
    "#{text} (#{FUNDING[funding]&.downcase})"
  end

  def validate
    errors.add(:base, "Enter an amount above zero") unless dec(:amount).to_f.positive?
    errors.add(:base, "Choose how the follow-on is funded") unless FUNDING.key?(funding)
    errors.add(:base, "Markup can't be below −100%") if dec(:markup_pct, 0) < -100
  end
end
