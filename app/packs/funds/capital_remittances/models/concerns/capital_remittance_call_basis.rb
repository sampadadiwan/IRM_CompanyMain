module CapitalRemittanceCallBasis
  extend ActiveSupport::Concern

  included do
    # A CapitalCallAllocationPlan built once by the job saving many remittances (see #apply_allocation_row)
    attr_accessor :allocation_plan
  end

  # Computes the call amount as a percentage of the commitment amount.
  # The percentage is derived from the fund's closing percentages.
  def call_basis_percentage_commitment
    # Determine the applicable percentage from capital call's close percentages.
    self.percentage = if capital_call.close_percentages&.dig(capital_commitment.fund_close).present?
                        capital_call.close_percentages[capital_commitment.fund_close].to_d
                      else
                        BigDecimal(0)
                      end

    # Calculate the folio's portion of the call amount in its currency.
    self.folio_call_amount_cents = percentage * capital_commitment.folio_committed_amount_cents / 100.0

    # Convert FX
    self.computed_amount_cents = convert_currency(
      capital_commitment.folio_currency, fund.currency, folio_call_amount_cents, remittance_date
    )

    # Include capital fees in both folio and fund currency calculations.
    self.folio_call_amount_cents += folio_capital_fee_cents + folio_investment_amount_cents
    self.call_amount_cents = computed_amount_cents + capital_fee_cents + investment_amount_cents

    logger.info "call_basis_percentage: computed_amount_cents = #{computed_amount_cents}, \
                  call_amount_cents = #{call_amount_cents}, \
                  folio_call_amount_cents = #{folio_call_amount_cents} \
                  for #{capital_commitment} in #{capital_call}"
  end

  # Computes the call amount based on a specific account entry, such as
  # "Investable Capital Percentage" or "Foreign Investable Capital Percentage".
  def call_basis_account_entry(account_entry_name)
    # Fetch the latest applicable account entry for the commitment before the due date.
    ae = capital_commitment.account_entries.where(
      name: account_entry_name, reporting_date: ..capital_call.due_date
    ).order(reporting_date: :desc).first

    # Assign the percentage from the account entry or default to zero.
    self.percentage = ae&.amount_cents || 0

    # Log the result for debugging purposes.
    if ae.nil?
      logger.warn "No #{account_entry_name} found for #{capital_commitment} in #{capital_call}"
    else
      logger.info "#{ae.amount_cents} found for #{capital_commitment} in #{capital_call.to_json}"
    end

    # Compute the call amount based on the retrieved percentage.
    self.computed_amount_cents = capital_call.amount_to_be_called_cents * percentage / 100.0
    self.call_amount_cents = computed_amount_cents + capital_fee_cents + investment_amount_cents

    # Convert FX
    self.folio_call_amount_cents = convert_currency(
      fund.currency, capital_commitment.folio_currency, call_amount_cents, remittance_date
    )

    # Log computation details for auditing purposes.
    logger.info "call_basis_account_entry: computed_amount_cents = #{computed_amount_cents}, \
                  call_amount_cents = #{call_amount_cents}, \
                  folio_call_amount_cents = #{folio_call_amount_cents} \
                  for #{capital_commitment} in #{capital_call}"
  end

  # The call-level allocation's row for this remittance (CapitalCallAllocation). Jobs that save many
  # remittances build the plan once and hand it over here; otherwise the call builds (and memoises) it.
  # openspec/changes/capital-call-excluded-investors/design.md card ⑤ (D2, D11).
  def apply_allocation_row
    plan = allocation_plan || capital_call.allocation_plan
    row = plan.row(capital_commitment_id)

    # E4, E5 — nothing excluded spread to this row, no cap, no rounding: today's amount stands, no breakdown
    unless row&.adjusted?
      self.allocation_breakdown = nil
      return
    end

    # D11 — the plan decides the capital part only; fees stay as the basis method added them
    self.computed_amount_cents = row.final_cents
    self.call_amount_cents = computed_amount_cents + capital_fee_cents + investment_amount_cents
    if call_basis == "Percentage of Commitment"
      self.folio_call_amount_cents = row.final_folio_cents + folio_capital_fee_cents + folio_investment_amount_cents
      # H2, H5 — the investor's own % of commitment (13.5%), not the call's 10%
      self.percentage = row.folio_committed_cents.positive? ? row.final_folio_cents * 100 / row.folio_committed_cents : 0
      base_pct = capital_call.close_percentages&.dig(capital_commitment.fund_close).to_d
    else
      self.folio_call_amount_cents = convert_currency(fund.currency, capital_commitment.folio_currency, call_amount_cents, remittance_date)
      # H3 — share of the amount to be called after rescaling (37.5%, not the raw 30%)
      amount = capital_call.amount_to_be_called_cents
      self.percentage = amount.positive? ? row.final_cents * 100 / amount : 0
      base_pct = amount.positive? ? row.base_cents * 100 / amount : 0
    end

    # H9 — the stored working the remittance card and the Allocation tab show (D10)
    self.allocation_breakdown = plan.breakdown_for(row, basis: call_basis, base_pct:)
  end

  # Computes the call amount based on an uploaded remittance.
  # This method assumes the folio_call_amount already includes capital fees.
  def call_basis_upload
    # Convert the adjusted folio call amount to the fund's currency.
    if call_amount_cents.zero?
      self.call_amount_cents = convert_currency(
        capital_commitment.folio_currency, fund.currency, folio_call_amount_cents, remittance_date
      )
    end

    self.computed_amount_cents = call_amount_cents - capital_fee_cents

    # Calculate the percentage of the committed folio amount that is being called.

    # 0.0/0.0 gives NAN
    # expression becomes [Float(NAN) , 100.0].minimum which gives error
    # so it is handled by checking if both amounts are zero then percentage is 0.0
    self.percentage = if folio_call_amount_cents.zero? && capital_commitment.folio_committed_amount_cents.zero?
                        0.0
                      else
                        [(folio_call_amount_cents / capital_commitment.folio_committed_amount_cents) * 100.0, 100.0].min
                      end
    # if percentage is less than -100 then limit to -100.0
    self.percentage = -100.0 if percentage < -100.0
    logger.info "call_basis_upload: computed_amount_cents = #{computed_amount_cents}, \
                  call_amount_cents = #{call_amount_cents}, \
                  folio_call_amount_cents = #{folio_call_amount_cents} \
                  for #{capital_commitment} in #{capital_call}"
  end
end
