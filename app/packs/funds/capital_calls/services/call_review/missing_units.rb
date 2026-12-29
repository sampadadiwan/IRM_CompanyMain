# frozen_string_literal: true

# Why one remittance has no fund units, in the unit engine's own words (DefaultUnitAllocationEngine#allocate_skip_reasons,
# the reasons Allocate Units reports), or the units it has (design D8).
#
#   CallReview::MissingUnits.new(remittance).call
#   # => { reasons: ["Remittance not verified"], what_to_do: "…" }
#
# Worked examples H8, H9, E33–E37 — openspec/changes/add-support-assistant-capital-calls/business-rules.md § 4
module CallReview
  class MissingUnits
    include Formatting

    # The engine's skip reason → what the user does about it
    WHAT_TO_DO = {
      "Remittance not verified" => "Verify the remittance, then press Allocate Units on the call",
      "No collected amount" => "Record the investor's payment and verify the remittance, then press Allocate Units",
      "No unit prices in call" => "Edit the call to add unit prices, then press Allocate Units",
      "No unit type in commitment" => "Set the unit type on the investor's commitment, then press Allocate Units",
      "Invalid unit price in call, for unit type" => "Edit the call to add a price for this unit type, then press Allocate Units"
    }.freeze
    TRANSFERRED = "Nothing to do for this call"

    def initialize(remittance)
      @remittance = remittance
      @call = remittance.capital_call
    end

    def call
      base = { investor: @remittance.investor_name, folio_id: @remittance.folio_id, call: @call.name,
               view_link: remittance_link(@remittance.id) }
      units = unit_rows
      # H9 — it has units
      return base.merge(units:) if units.any?

      # Bought from another investor: the units came in one block with the transfer, and nothing has been paid since
      moved = TransferredUnits.for_remittances([@remittance.id])
      if moved.settled.any?
        words = "No units are missing: they came with a transfer, not from this call (#{moved.with_units[@remittance.id]})"
        return base.merge(reasons: [words], what_to_do: [TRANSFERRED])
      end

      base.merge(reasons:, what_to_do: reasons.filter_map { |reason| WHAT_TO_DO[reason] }.uniq.presence).compact
    end

    private

    # H9 — quantity and price as Allocate Units issued them
    def unit_rows
      currency = @call.fund.currency
      ::FundUnit.where(owner_type: "CapitalRemittance", owner_id: @remittance.id).order(:id).limit(MAX_NAMES)
                .pluck(:unit_type, :quantity, :price_cents, :issue_date)
                .map { |type, quantity, price, issued| { unit_type: type, quantity: quantity.to_d.round(4).to_s("F"), price: money(price, currency), issued_on: date(issued) }.compact }
    end

    def reasons
      @reasons ||= begin
        # E36 — the engine skips the whole call when the fund has no unit types (DefaultUnitAllocationEngine#allocate_call)
        fund_reason = @call.fund.unit_types.blank? ? ["The fund has no unit types"] : []
        # H8, E33–E35, E37 — its own list, without its "Skipping fund units generation for …" heading
        engine = DefaultUnitAllocationEngine.new.allocate_skip_reasons(@remittance).drop(1)
        # E35 — with no prices at all, "no price for this unit type" is the same cause said twice
        engine -= ["Invalid unit price in call, for unit type"] if engine.include?("No unit prices in call")
        found = fund_reason + engine
        found.presence || ["Nothing blocks it; units have not been allocated yet. Press Allocate Units on the call"]
      end
    end
  end
end
