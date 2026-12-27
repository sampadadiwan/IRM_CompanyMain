# frozen_string_literal: true

# MCP tool: what to look at before one distribution is paid, investor by investor (PaymentReadiness).
# Surface generated from the `fund_operations` ontology.
class CheckBeforePayingTool < ApplicationMcpTool
  ontology "check_before_paying"

  # The fund's own staff: it says what is missing from other investors' KYCs
  def self.accessible_by?(user) = !user.curr_role_investor?

  def self.call(server_context:, capital_distribution_id:, check: nil)
    return error("`#{check}` is not one of: #{PaymentReadiness::CHECKS.join(', ')}.") if check.present? && PaymentReadiness::CHECKS.exclude?(check)

    result = PaymentReadiness.new(user: server_context[:user], capital_distribution_id:, check:).call
    result.is_a?(Hash) && result[:error] ? error(result[:error]) : json(result)
  end
end
