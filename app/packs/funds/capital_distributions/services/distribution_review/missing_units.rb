# frozen_string_literal: true

# The units a distribution payment redeemed, or why there are none, read from what is stored: the fund units owned by the
# payment (and, for an evergreen settlement, the dealing date's fill).
#
#   DistributionReview::MissingUnits.new(payment).call
#   # => { units: [{ unit_type: "A", quantity: "-16000", price: "₹100.00", issued_on: "15/12/2026" }], worked_out_as: "…" }
#   # => { reasons: ["Payment not completed"], what_to_do: ["…"], reasons_note: "…" }
#
# The reasons are NOT the unit engine's own: its skip reasons cannot be asked for without redeeming (G3 in the plan is
# not built). Only facts that are stored are named: the payment's completed flag and amount, the distribution's unit
# prices, the commitment's unit type, the fund's unit types. The engine's own reasons will come with a later change.
# Worked examples H10, H11, E33–E39 — docs/modules/ai/support_assistant_plans/distributions.md § 7
module DistributionReview
  class MissingUnits
    include Formatting

    # A stored fact → what the user does about it
    WHAT_TO_DO = {
      "Payment not completed" => "Mark the payment completed, then press Redeem Units on the distribution",
      "No payment amount" => "This payment has no face value for redemption, so there is nothing to redeem",
      "No unit prices in distribution" => "Edit the distribution to add unit prices, then press Redeem Units",
      "No unit type in commitment" => "Set the unit type on the investor's commitment, then press Redeem Units",
      "The fund has no unit types" => "Add unit types to the fund, then press Redeem Units on the distribution"
    }.freeze
    NO_PRICE_TODO = "Edit the distribution to add a price for this unit type, then press Redeem Units"
    REASONS_NOTE = "These are read from the stored figures only. The unit engine's own reasons will come with a later change"

    def initialize(payment)
      @payment = payment
      @dist = payment.capital_distribution
    end

    def call
      base = { investor: @payment.investor_name, folio_id: @payment.folio_id, distribution: @dist.title, view_link: payment_link(@payment.id) }
      # H10, E37, E38 — it has units
      return base.merge(units:, **worked_out).compact if units.any?

      # H11, E33–E36, E39 — it has none
      base.merge(reasons:, what_to_do: reasons.filter_map { |reason| WHAT_TO_DO[reason] || (NO_PRICE_TODO if reason.start_with?("No price for unit type")) }.uniq.presence, reasons_note: REASONS_NOTE, **fill_detail).compact
    end

    private

    # H10 — the units as redeemed
    def units
      @units ||= ::FundUnit.where(owner_type: "CapitalDistributionPayment", owner_id: @payment.id).order(:id).limit(MAX_NAMES)
                           .pluck(:unit_type, :quantity, :price_cents, :issue_date)
                           .map { |type, quantity, price, issued| { unit_type: type, quantity: number(quantity), price: (money(price, currency) if price.to_d.nonzero?), issued_on: date(issued) }.compact }
    end

    # E38 — an evergreen payment's units come from the dealing date's fill, not from amount ÷ price
    def fill
      return @fill if defined?(@fill)

      @fill = ::DealingFill.where(capital_distribution_payment_id: @payment.id).pick(:units, :nav_per_unit_cents, :unit_type)
    end

    def worked_out
      return { worked_out_as: "From the dealing date's fill: #{number(fill[0])} units of unit type #{fill[2]} at the dealing NAV of #{money(fill[1], currency)}" } if fill

      first = units.first
      # Older units kept no price: nothing to divide by, so nothing to say
      return {} if first[:price].nil? && first[:quantity].to_d.nonzero?

      price = @dist.unit_prices.to_h[first[:unit_type]]
      # E37 — a price missing for the type leaves 0 units, and the distribution says why
      return { worked_out_as: "0 units: the distribution has no price for unit type #{first[:unit_type]}" } if price.to_d.zero? && first[:quantity].to_d.zero?

      { worked_out_as: "Face value for redemption with fees #{money(@payment.cost_of_investment_with_fees_cents, currency)} ÷ #{first[:price]} for unit type #{first[:unit_type]}" }
    end

    # An evergreen payment with a fill but no units yet: say where its units will come from
    def fill_detail
      fill ? { fill: "The dealing date's fill is for #{number(fill[0])} units of unit type #{fill[2]}; redeeming cancels exactly those" } : {}
    end

    # What the stored figures say, in a reader's order; none of them is the engine's own verdict
    def reasons
      @reasons ||= begin
        commitment = @payment.capital_commitment
        found = []
        # H11 — the payment is completed or not
        found << "Payment not completed" unless @payment.completed
        # E33 — nothing to redeem (the face value for redemption with fees)
        found << "No payment amount" unless @payment.cost_of_investment_with_fees_cents.to_d.positive?
        # E34 — the distribution has no unit prices at all
        found << "No unit prices in distribution" if @dist.unit_prices.blank?
        # E35 — the commitment has no unit type
        found << "No unit type in commitment" if commitment.unit_type.blank?
        # E36 — the fund has no unit types
        found << "The fund has no unit types" if @dist.fund.unit_types.blank?
        # E37 — prices exist but none for this folio's type
        found << "No price for unit type #{commitment.unit_type} in the distribution" if @dist.unit_prices.present? && commitment.unit_type.present? && @dist.unit_prices[commitment.unit_type].to_d.zero?
        # E39 — nothing stored stands in the way; the engine has not been run for it
        found.presence || ["Nothing in the stored figures blocks it; units have not been redeemed yet. Press Redeem Units on the distribution"]
      end
    end

    def number(value) = value.to_d.round(4).to_s("F").sub(/\.0+\z/, "").sub(/(\.\d*?)0+\z/, '\1')

    def currency = @dist.fund.currency
  end
end
