# frozen_string_literal: true

# MCP tool: what one portfolio company has sent for each period, KPIs and papers, and what is missing (PortfolioSubmissions).
# Surface generated from the `company_submission` ontology.
class CompanySubmissionsTool < ApplicationMcpTool
  ontology "company_submissions"

  # An investor does not see what the firm's companies owe it, or the names of their board papers
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, portfolio_company_id:, periods: nil)
    result = PortfolioSubmissions.new(user: server_context[:user], portfolio_company_id:, periods:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
