# frozen_string_literal: true

# MCP tool: where one company's papers and our KPIs disagree (PortfolioPaperCheck).
# Surface generated from the `company_review` ontology.
class CheckPapersAgainstKpisTool < ApplicationMcpTool
  ontology "check_papers_against_kpis"

  # The firm's own reading of its companies and their board papers
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, portfolio_company_id:, as_of: nil)
    result = PortfolioPaperCheck.new(user: server_context[:user], portfolio_company_id:, as_of:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
