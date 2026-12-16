# frozen_string_literal: true

# MCP tool: the first reason an investor has no payment in a distribution (DistributionReview::MissingPayment). Reads only.
# Worked examples H8, H9, E20, E21, E27–E32, X1, X3 — docs/modules/ai/support_assistant_plans/distributions.md § 7
class WhyNoDistributionPaymentTool < ApplicationMcpTool
  ontology "why_no_distribution_payment"

  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, capital_distribution_id:, investor_name: nil, folio_id: nil)
    finder = DistributionReview::InvestorFinder.new(server_context[:user])
    # X1 — a distribution of another firm reads as missing
    dist, message = finder.distribution_for(capital_distribution_id)
    return error(message) unless dist

    # E21 no such investor → the closest names; E20 several folios → candidates
    commitment, other = finder.commitment(dist, investor_name:, folio_id:)
    return other.is_a?(Hash) ? json(other) : error(other) unless commitment

    json(DistributionReview::MissingPayment.new(dist, commitment).call)
  end
end
