# frozen_string_literal: true

# MCP tool: the units a distribution payment redeemed, or what the stored figures say about why there are none
# (DistributionReview::MissingUnits). Reads only.
# Worked examples H10, H11, E33–E39, X2, X3 — docs/modules/ai/support_assistant_plans/distributions.md § 7
class WhyNoUnitsRedeemedTool < ApplicationMcpTool
  ontology "why_no_units_redeemed"

  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, capital_distribution_payment_id: nil, capital_distribution_id: nil, investor_name: nil, folio_id: nil)
    # E20 several folios → candidates; X2 another firm's payment reads as missing
    payment, other = DistributionReview::InvestorFinder.new(server_context[:user])
                                                       .payment(capital_distribution_payment_id:, capital_distribution_id:, investor_name:, folio_id:)
    return other.is_a?(Hash) ? json(other) : error(other) unless payment

    json(DistributionReview::MissingUnits.new(payment).call)
  end
end
