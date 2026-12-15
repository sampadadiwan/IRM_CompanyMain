# Skip for Redeem units: the distribution has no unit prices, so no units are redeemed
# (Redeem Units is only offered with unit prices).
# Worked examples E7 — openspec/changes/archive/2026-10-02-capital-distribution-journey/design.md#worked-examples
module WorkflowChecks
  module CapitalDistribution
    class NoUnitPrices < WorkflowChecks::Base
      include Support

      self.key = "capital_distribution.no_unit_prices"
      self.label = "Skip: no unit prices"
      self.workflowable_type = "CapitalDistribution"

      def call(dist)
        # B2 decision 1 — the form saves {"A" => ""} when nothing is priced: no positive price means no unit prices
        dist.priced_unit_types.empty? ? pass(message: "The distribution has no unit prices") : fail_with(message: "Unit prices set")
      end
    end
  end
end
