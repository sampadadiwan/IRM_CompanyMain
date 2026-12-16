# frozen_string_literal: true

# MCP tool: why one investor gets the amount they get in a distribution, from the figures stored on the payment
# (DistributionReview::AmountExplanation). Reads only.
# Worked examples H6, H7, E14–E26, X2, X3 — docs/modules/ai/support_assistant_plans/distributions.md § 7
class ExplainDistributionPaymentTool < ApplicationMcpTool
  ontology "explain_distribution_payment"

  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, capital_distribution_payment_id: nil, capital_distribution_id: nil, investor_name: nil, folio_id: nil)
    # E20 several folios → candidates; E21 no such name → closest names; X2 another firm's payment reads as missing
    payment, other = DistributionReview::InvestorFinder.new(server_context[:user])
                                                       .payment(capital_distribution_payment_id:, capital_distribution_id:, investor_name:, folio_id:)
    return other.is_a?(Hash) ? json(other) : error(other) unless payment

    json(DistributionReview::AmountExplanation.new(payment).call)
  end
end
