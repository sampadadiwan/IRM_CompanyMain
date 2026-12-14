class CapitalRemittanceAction < Trailblazer::Operation
  def save(_ctx, capital_remittance:, **)
    capital_remittance.save
  end

  def handle_errors(ctx, capital_remittance:, **)
    unless capital_remittance.valid?
      ctx[:errors] = capital_remittance.errors.full_messages.join(", ")
      Rails.logger.error "Capital remittance errors: #{capital_remittance.errors.full_messages}"
    end
    capital_remittance.valid?
  end

  def set_call_amount(ctx, capital_remittance:, **)
    capital_remittance.set_call_amount(recompute_call_amount: ctx[:recompute_call_amount] || false)
    true
  end

  def setup_call_fees(_ctx, capital_remittance:, **)
    capital_remittance.setup_call_fees
    true
  end

  def set_status(_ctx, capital_remittance:, **)
    capital_remittance.set_status
    true
  end

  def touch_investor(ctx, capital_remittance:, **)
    # A bulk creator (CapitalCallJob, defer_entity_touch: true) touches the fund manager's entity once
    # after its loop instead of once per remittance - the same row, updated 500 times on a 500-LP call.
    # The LP's own entity is still touched here, so each investor's dashboards refresh as before.
    if ctx[:defer_entity_touch]
      capital_remittance.investor.investor_entity&.touch
      true
    else
      capital_remittance.touch_investor
    end
  end

  def set_payment_date(_ctx, capital_remittance:, **)
    capital_remittance.set_payment_date
    true
  end
end
