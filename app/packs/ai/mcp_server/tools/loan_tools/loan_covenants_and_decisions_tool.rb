# frozen_string_literal: true

# MCP tool: covenant tests, and credit decisions with who asked and who decided, across all of a fund's loans (LoanCovenantsAndDecisions).
class LoanCovenantsAndDecisionsTool < ApplicationMcpTool
  extend McpLoanSupport

  ontology "loan_covenants_and_decisions"

  def self.call(server_context:, view:, fund_id: nil, sort: nil, show: nil)
    reviews = LoanCovenantsAndDecisions
    # X-MD
    problem = unknown_value("view", view.presence || "nothing", reviews::VIEWS) || unknown_value("sort", sort, reviews::SORTS) || unknown_value("show", show, reviews::SHOWS)
    return error(problem) if problem

    user = server_context[:user]
    fund, message = LoanLookup.fund_for(self, user, fund_id)
    return error(message) unless fund

    review = reviews.new(user, fund)
    json(view == "covenants" ? review.covenants(sort.presence || "urgent") : review.decisions(show.presence || "all"))
  end
end
