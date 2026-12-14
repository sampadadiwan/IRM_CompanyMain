# frozen_string_literal: true

# MCP tool: the fund manager's investors (add-support-assistant, new tool 1). Surface from the
# `investor` ontology; rows from the user's Pundit scope.
class ListInvestorsTool < ApplicationMcpTool
  extend McpListToolSupport

  ontology "list_investors"

  def self.call(server_context:, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    list_response(server_context:, model: Investor, query:, sort:, limit:, aggregate:, aggregate_field:, group_by_field:) do |investor|
      { id: investor.id, investor_name: investor.investor_name, category: investor.category, city: investor.city,
        tag_list: investor.tag_list, investor_access_count: investor.investor_access_count,
        unapproved_investor_access_count: investor.unapproved_investor_access_count,
        view_link: "/investors/#{investor.id}" }
    end
  end
end
