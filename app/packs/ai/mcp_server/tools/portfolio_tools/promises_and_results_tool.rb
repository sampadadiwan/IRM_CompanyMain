# frozen_string_literal: true

# MCP tool: what a board asked for and a company promised, beside the figures that followed (PortfolioPromises).
# Surface generated from the `company_review` ontology.
class PromisesAndResultsTool < ApplicationMcpTool
  ontology "promises_and_results"

  # The firm's own reading of its companies and their board papers
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, portfolio_company_id:, as_of: nil)
    result = PortfolioPromises.new(user: server_context[:user], portfolio_company_id:, as_of:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
