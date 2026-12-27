# frozen_string_literal: true

# MCP tool: the investors with a commitment who cannot sign in, and why (InvestorsWithoutLogin).
# Surface generated from the `investor` ontology.
class InvestorsWithoutLoginTool < ApplicationMcpTool
  ontology "investors_without_login"

  # About every investor of the firm: its staff only
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, fund_id: nil, investor_name: nil)
    result = InvestorsWithoutLogin.new(user: server_context[:user], fund_id:, investor_name:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
