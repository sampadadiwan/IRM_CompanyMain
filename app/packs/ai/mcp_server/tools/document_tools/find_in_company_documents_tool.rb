# frozen_string_literal: true

# MCP tool: what a portfolio company's own papers say about something, in short passages (PortfolioDocumentPassages).
# Surface generated from the `document` ontology.
#
# Offered to every assistant and /mcp client alike (owner, Dec 21, 2026). Its passages leave CapHive for the AI model that is talking, so
# PortfolioDocumentPassages gives a few short ones, and only from documents this user may open
class FindInCompanyDocumentsTool < ApplicationMcpTool
  ontology "find_in_company_documents"

  # An investor does not read the firm's IC notes or a company's board minutes
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, portfolio_company_id:, words:, document_name: nil, as_of: nil)
    result = PortfolioDocumentPassages.new(user: server_context[:user], portfolio_company_id:, words:, document_name:, as_of:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
