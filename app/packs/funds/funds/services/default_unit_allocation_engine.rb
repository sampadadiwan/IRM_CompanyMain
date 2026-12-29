class DefaultUnitAllocationEngine
  include CurrencyHelper

  # Allocates units for a capital call based on remittances
  def allocate_call(capital_call, reason, user_id)
    @error_msg = []

    # Check if the fund has unit types
    if capital_call.fund.unit_types.present?
      # Process each verified capital remittance
      capital_call.capital_remittances.verified.each do |cr|
        _, error_msg = allocate_remittance(cr, reason)
        # Collect errors for each remittance, if any
        @error_msg << { folio: cr.folio_id, errors: error_msg.join(",") } if error_msg.present?
      end
    end

    # Perform cleanup and send notifications
    cleanup("Unit allocations", user_id)
  end

  # Allocates units for a capital distribution based on payments
  def allocate_distribution(capital_distribution, reason, user_id)
    @error_msg = []

    # Check if the fund has unit types
    if capital_distribution.fund.unit_types.present?
      # Process each completed capital distribution payment
      # B2 decision 1 — a distribution with no positive price has no unit prices: nothing to redeem, so no error email.
      # An evergreen payment redeems its dealing fill, which needs no price, so it still goes through.
      nothing_priced = capital_distribution.priced_unit_types.empty?
      capital_distribution.capital_distribution_payments.completed.each do |cdp|
        next if nothing_priced && !DealingFill.exists?(capital_distribution_payment_id: cdp.id)

        _, error_msg = allocate_distribution_payment(cdp, reason)
        # Collect errors for each payment, if any
        @error_msg << { folio: cdp.capital_commitment.folio_id, errors: error_msg.join(",") } if error_msg.present?
      end
    end

    # Perform cleanup and send notifications
    cleanup("Unit redemptions", user_id)
  end

  # Allocates units for a specific remittance
  def allocate_remittance(capital_remittance, reason)
    capital_commitment = capital_remittance.capital_commitment
    capital_call = capital_remittance.capital_call
    unit_type = capital_commitment.unit_type
    unit_price_cents = capital_call.unit_prices[unit_type] ? capital_call.unit_prices[unit_type]["price"] : nil
    unit_premium_cents = capital_call.unit_prices[unit_type] ? capital_call.unit_prices[unit_type]["premium"] : nil

    # Determine the amount to allocate based on collected or call amount
    # We also need to check if units have already been allocated, and if so only allocate remaining amount
    amount_cents, re = capital_remittance.pending_amount_for_units_allocation
    # Bought from another investor: the units for what the seller had paid came with the transfer, so they are never issued again.
    # Only what the buyer has paid since is left
    came_with_transfer = cents_moved_by_transfer(capital_remittance)
    if came_with_transfer.positive?
      amount_cents -= came_with_transfer
      re = "Issuing units for amount paid since the transfer #{money_to_currency(Money.new(amount_cents, capital_remittance.fund.currency))}"
    end
    reason += re

    # Validate remittance and required data
    if capital_remittance.verified && capital_remittance.collected_amount_cents.positive? &&
       capital_call.unit_prices.present? && capital_commitment.unit_type.present? && unit_price_cents.present? && unit_premium_cents.present? && amount_cents.positive?

      # Calculate price and premium in cents
      price_cents = unit_price_cents.to_d * 100
      premium_cents = unit_premium_cents.to_d * 100

      # Calculate the quantity of units to allocate
      quantity = price_cents.positive? ? (amount_cents / (price_cents + premium_cents)) : 0

      # Create or update fund unit
      fund_unit, msg = new_fund_unit(capital_remittance, unit_type, quantity, price_cents, premium_cents, reason)

      [fund_unit, msg]
    else
      # Collect reasons for skipping allocation
      msg = allocate_skip_reasons(capital_remittance)
      Rails.logger.debug msg.join(", ")
      [nil, msg]
    end
  end

  # Generates reasons for skipping fund unit allocation
  def allocate_skip_reasons(capital_remittance)
    msg = []
    msg << "Skipping fund units generation for #{capital_remittance.folio_id}"
    msg << "Remittance not verified" unless capital_remittance.verified
    msg << "No collected amount" unless capital_remittance.collected_amount_cents.positive?
    msg << "No unit prices in call" if capital_remittance.capital_call.unit_prices.blank?
    unit_type = capital_remittance.capital_commitment.unit_type
    msg << "No unit type in commitment" if unit_type.blank?
    msg << "Invalid unit price in call, for unit type" if unit_type.present? && capital_remittance.capital_call.unit_prices[unit_type].blank?
    # D-G3 — exists?, not present?: no need to load the units to know there are some
    msg << "Fund Units already allocated" if capital_remittance.fund_units.exists?
    msg << "Units already came with a transfer" if TransferredUnits.for_remittances([capital_remittance.id]).settled.any?
    msg
  end

  # The part of the amount units are issued on that the seller had paid, for a remittance copied by a transfer whose units moved. 0 for any other
  def cents_moved_by_transfer(capital_remittance)
    moved = TransferredUnits.for_remittances([capital_remittance.id])
    return 0 if moved.with_units.empty?

    [capital_remittance.call_amount_cents, capital_remittance.collected_amount_cents - moved.paid_since(capital_remittance.id)].min.clamp(0..)
  end

  # Creates or updates a fund unit for a remittance
  def new_fund_unit(capital_remittance, unit_type, quantity, price_cents, premium_cents, reason)
    fund_unit = FundUnit.new(entity_id: capital_remittance.entity_id, fund_id: capital_remittance.fund_id, capital_commitment: capital_remittance.capital_commitment, investor_id: capital_remittance.investor_id, unit_type:, owner: capital_remittance)

    # Update fund unit attributes
    fund_unit.quantity = quantity
    fund_unit.price_cents = price_cents
    fund_unit.premium_cents = premium_cents
    fund_unit.total_premium_cents = (premium_cents * quantity)
    fund_unit.reason = reason

    # Set issue date based on payment or due date
    fund_unit.issue_date = if capital_remittance.payment_date
                             [capital_remittance.payment_date, capital_remittance.capital_call.due_date].max
                           else
                             capital_remittance.capital_call.due_date
                           end

    # Save fund unit and return result
    if fund_unit.save
      [fund_unit, []]
    else
      [fund_unit, fund_unit.errors]
    end
  end

  # Allocates units for a specific distribution payment
  def allocate_distribution_payment(capital_distribution_payment, reason)
    # Evergreen redemptions cancel the exact units dealt, not amount ÷ price. The lookup is false for
    # every closed-ended payment, so the method below runs unchanged for them.
    # Backward compatibility B6 — openspec/changes/open-ended-funds/design.md#backward-compatibility
    if (dealing_fill = DealingFill.find_by(capital_distribution_payment_id: capital_distribution_payment.id))
      return allocate_dealing_redemption(capital_distribution_payment, dealing_fill, reason)
    end

    capital_commitment = capital_distribution_payment.capital_commitment
    capital_distribution = capital_distribution_payment.capital_distribution
    msg = []

    # D-G3 — the reasons are asked of one method (also used by the assistant), which saves nothing
    # B2 (decision 9) — the fill was looked up above, so ask the closed-ended half directly: no second DealingFill query
    reasons = closed_ended_skip_reasons(capital_distribution_payment)
    if reasons.empty?
      # Get the price for the unit type
      unit_type = capital_commitment.unit_type
      price_cents = capital_distribution.unit_prices[unit_type].to_d * 100

      # Calculate the quantity to be allocated (D-G5: the guard above means the price is positive here)
      quantity = capital_distribution_payment.cost_of_investment_with_fees_cents / price_cents

      # Create or update fund unit
      fund_unit = find_or_new_payment(capital_distribution_payment, unit_type)

      # Update fund unit attributes
      fund_unit.quantity = -quantity
      fund_unit.price = (price_cents / 100)
      fund_unit.reason = reason
      fund_unit.issue_date = capital_distribution_payment.payment_date

      # Save fund unit and return result
      fund_unit.save
      [fund_unit, msg]
    else
      # Collect reasons for skipping allocation
      msg << "Skipping fund units generation for #{capital_distribution_payment.folio_id}"
      msg.concat(reasons)
      Rails.logger.debug msg.join(", ")
      [nil, msg]
    end
  end

  # D-G3 — why a distribution payment would NOT redeem units; [] when it would. Saves nothing, so the support
  # assistant asks the engine itself instead of keeping its own copy of the reasons. The header line
  # ("Skipping fund units generation for …") is added by the caller.
  # An evergreen payment redeems the exact dealt units, so only its own two checks apply (as allocate_dealing_redemption).
  def distribution_skip_reasons(capital_distribution_payment)
    # Evergreen: the dealing fill gives the units, so only these two reasons exist (same order as allocate_dealing_redemption)
    if DealingFill.exists?(capital_distribution_payment_id: capital_distribution_payment.id)
      return ["Fund units already redeemed"] if capital_distribution_payment.fund_units.exists?

      return capital_distribution_payment.completed ? [] : ["Payment not completed"]
    end

    closed_ended_skip_reasons(capital_distribution_payment)
  end

  # The closed-ended reasons, for a payment with no dealing fill (allocate_distribution_payment has already looked)
  def closed_ended_skip_reasons(capital_distribution_payment)
    reasons = []
    reasons << "Payment not completed" unless capital_distribution_payment.completed
    capital_commitment = capital_distribution_payment.capital_commitment
    unit_prices = capital_distribution_payment.capital_distribution.unit_prices
    # B2 decision 1 — a hash of blanks ({"A" => ""}) is "no unit prices": nothing to redeem, not a per-payment error
    priced = capital_distribution_payment.capital_distribution.priced_unit_types
    unit_type = capital_commitment.unit_type
    reasons << "No payment amount" unless capital_distribution_payment.cost_of_investment_with_fees_cents.positive?
    reasons << "No unit prices in distribution" if priced.empty?
    reasons << "No unit type in commitment" if unit_type.blank?
    # D-G5 — a missing or zero price for this folio's unit type used to save a 0-unit FundUnit; now it is a skip reason
    reasons << "Invalid unit price in distribution, for unit type" if priced.any? && unit_type.present? && !unit_prices[unit_type].to_d.positive?
    # D-G3 — exists?, not blank?: no need to load the units
    reasons << "Fund units already redeemed" if capital_distribution_payment.fund_units.exists?
    # The buyer was given what the seller had left after this distribution, so redeeming the copied payment would take the units twice
    reasons << "Units were already redeemed before a transfer" if TransferredUnits.for_distribution_payments([capital_distribution_payment.id]).settled.any?
    reasons
  end

  # Cancels exactly the units an evergreen dealing date filled for this payment, at its NAV per unit.
  # Idempotent: a payment that already owns a unit is skipped.
  # Worked examples H24, E32 — openspec/changes/open-ended-funds/design.md#worked-examples
  def allocate_dealing_redemption(capital_distribution_payment, dealing_fill, reason)
    return [nil, ["Fund units already redeemed"]] if capital_distribution_payment.fund_units.exists?
    return [nil, ["Payment not completed"]] unless capital_distribution_payment.completed

    fund_unit = find_or_new_payment(capital_distribution_payment, dealing_fill.unit_type)
    fund_unit.quantity = -dealing_fill.units
    fund_unit.price_cents = dealing_fill.nav_per_unit_cents
    fund_unit.reason = reason
    fund_unit.issue_date = capital_distribution_payment.payment_date
    fund_unit.save ? [fund_unit, []] : [fund_unit, fund_unit.errors.full_messages]
  end

  # Finds or initializes a fund unit for a distribution payment
  def find_or_new_payment(capital_distribution_payment, unit_type)
    # Initialize a new fund unit if none exists
    FundUnit.new(entity_id: capital_distribution_payment.entity_id, fund_id: capital_distribution_payment.fund_id, capital_commitment: capital_distribution_payment.capital_commitment, investor_id: capital_distribution_payment.investor_id, unit_type:, owner: capital_distribution_payment)
  end

  # Handles cleanup and sends notifications after allocation
  def cleanup(case_name, user_id)
    if @error_msg.present?
      # Notify user of errors
      msg = "#{case_name} completed, with #{@error_msg.length} errors. Errors will be sent via email"
      send_notification(msg, user_id, :danger)
      EntityMailer.with(entity_id: User.find(user_id).entity_id, user_id:, error_msg: @error_msg).doc_gen_errors.deliver_now
    else
      # Notify user of successful completion
      msg = "#{case_name} completed"
      send_notification(msg, user_id, :success)
    end
  end

  # Sends a notification to the user
  def send_notification(message, user_id, level = "success")
    UserAlert.new(user_id:, message:, level:).broadcast if user_id.present? && message.present?
  end
end
