# 9. Redeem units — every completed payment that can redeem units has fund units. "Can" mirrors
# DefaultUnitAllocationEngine#allocate_distribution_payment: completed, a face value for redemption
# (cost_of_investment_with_fees) above zero, and a unit type on the commitment.
# Worked examples H8, E13 — openspec/changes/archive/2026-10-02-capital-distribution-journey/design.md#worked-examples
module WorkflowChecks
  module CapitalDistribution
    class RedeemUnits < WorkflowChecks::Base
      include Support

      self.key = "capital_distribution.redeem_units"
      self.label = "Redeem units"
      self.workflowable_type = "CapitalDistribution"
      # What the step popup says (journey_step_info): what to do, why the step exists, and what
      # completing it changes — including whether anyone outside the team is emailed
      self.how = "Click Redeem Units."
      self.why = "Reduces each investor's fund units by the face value redeemed, keeping their holding correct."
      self.effects = "Units are redeemed from each investor's holding. No emails are sent."

      # D-G5 — the unit types the distribution has a positive price for; a payment of any other type cannot redeem
      # (the engine skips it with "Invalid unit price in distribution, for unit type"), so pressing Redeem Units
      # cannot finish it. Shared with DistributionReview::StepInvestors.
      def self.priced_types(dist) = dist.priced_unit_types

      # B2 decision 10 — how many payments of a scope have a unit type the distribution has no price for. Compared
      # exactly in Ruby: on MySQL a SQL "NOT IN" folds case ("a" = "A") and would count a mistyped type as priced.
      def self.unpriced_count(scope, dist)
        priced = priced_types(dist)
        scope.joins(:capital_commitment).pluck("capital_commitments.unit_type").count { |type| priced.exclude?(type) }
      end

      def call(dist)
        # B2 decision 1 — no positive price for any unit type: the distribution has no unit prices, so there is nothing
        # to redeem and nothing to fix (the per-payment message below is for a partly priced distribution)
        return pass(message: "No unit prices, so no units to redeem") if self.class.priced_types(dist).empty?

        redeemable = payments(dist).where(completed: true).where("capital_distribution_payments.cost_of_investment_with_fees_cents > 0")
                                   .joins(:capital_commitment).where.not(capital_commitments: { unit_type: [nil, ""] })
        units = ::FundUnit.where(owner_type: "CapitalDistributionPayment", owner_id: redeemable.select(:id))
        total = redeemable.count
        without_scope = redeemable.where.not(id: units.select(:owner_id))
        # A buyer's copy of a payment whose units were redeemed before the transfer waits for nothing
        without_scope = without_scope.where.not(id: TransferredUnits.for_distribution_payments(without_scope).settled)
        without = without_scope.count
        # Units are redeemed against completed payments only: say so rather than "0 of 0"
        return fail_with(message: "Units are redeemed once every payment is marked completed") unless completed_all?(dist)
        return pass(message: total.zero? ? "No units to redeem" : "Units redeemed", passed_since: units.maximum(:created_at)) if without.zero?

        # D-G5 — of those still waiting, the ones whose unit type has no price in the distribution
        unpriced = self.class.unpriced_count(without_scope, dist)
        if unpriced == without
          return fail_with(message: unpriced_message(unpriced) + approval_note(dist), action_label: "Edit Distribution",
                           action_path: routes.edit_capital_distribution_path(dist))
        end

        message = "#{total - without} of #{total} payments have redeemed units"
        message = "#{message}; #{unpriced_message(unpriced)}" if unpriced.positive?
        fail_with(message:, action_label: "Redeem Units", action_path: distribution_path(dist), action_target: REDEEM_UNITS_BTN)
      end

      private

      # D-G5 — says the cause and the fix: Redeem Units alone cannot finish these payments
      def unpriced_message(count)
        "#{count} #{count == 1 ? 'payment has' : 'payments have'} no unit price for their unit type — edit the distribution's unit prices, then press Redeem Units"
      end

      # B2 decision 4 — unit_prices is an approval-watched figure (APPROVAL_FIGURES): with maker-checker on, editing it on an
      # approved distribution takes the approval back, which the user should know before pressing Edit Distribution
      def approval_note(dist)
        dist.approved && dist.maker_checker_on? ? ". Editing unit prices on an approved distribution needs it approved again" : ""
      end

      # Units are redeemed against completed payments only, so the task can't be done while some
      # payment is still to be completed
      def completed_all?(dist)
        payments(dist).exists? && !payments(dist).exists?(completed: false)
      end
    end
  end
end
