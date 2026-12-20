# frozen_string_literal: true

# MCP tool: the fund manager's investors (add-support-assistant, new tool 1). Surface from the
# `investor` ontology; rows from the user's Pundit scope.
class ListInvestorsTool < ApplicationMcpTool
  extend McpListToolSupport

  ontology "list_investors"

  def self.call(server_context:, fund_ids: nil, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    base = lambda do |user|
      investors = Pundit.policy_scope(user, Investor)
      next investors if fund_ids.blank?

      investors.where(id: CapitalCommitment.where(fund_id: McpListToolSupport.funds_for(user, fund_ids)).select(:investor_id))
    end
    list_response(server_context:, model: Investor, base:, query:, sort:, limit:, aggregate:, aggregate_field:, group_by_field:) do |investor|
      { id: investor.id, investor_name: investor.investor_name, category: investor.category, city: investor.city,
        tag_list: investor.tag_list, investor_access_count: investor.investor_access_count,
        unapproved_investor_access_count: investor.unapproved_investor_access_count,
        view_link: "/investors/#{investor.id}" }
    end
  end
end
