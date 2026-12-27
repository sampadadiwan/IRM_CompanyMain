# frozen_string_literal: true

# MCP tool: which cost line moved a margin (PortfolioMarginBridge).
# Surface generated from the `company_review` ontology.
class ExplainMarginChangeTool < ApplicationMcpTool
  ontology "explain_margin_change"

  # The firm's own reading of its companies and their board papers
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, portfolio_company_id:, measure: nil, compare_with: nil, as_of: nil)
    # The enums are advertised, but a client can still send another word: refuse it rather than answer another question
    [[measure, PortfolioMarginBridge::MEASURES], [compare_with, PortfolioMarginBridge::COMPARISONS]].each do |given, allowed|
      return error("`#{given}` is not one of: #{allowed.join(', ')}.") if given.present? && allowed.exclude?(given)
    end

    result = PortfolioMarginBridge.new(user: server_context[:user], portfolio_company_id:, measure:, compare_with:, as_of:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
