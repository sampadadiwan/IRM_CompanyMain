# frozen_string_literal: true

# MCP tool to list events on fund calendars. Surface generated from the `event` ontology.
# Delegates to {FundAssistantDataManager#list_fund_events}.
class ListFundEventsTool < ApplicationMcpTool
  ontology "list_fund_events"

  def self.call(server_context:, fund_ids: nil, query: {}, sort: nil,
                limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    if (message = validation_error(query: query, sort: sort, aggregate: aggregate,
                                   aggregate_field: aggregate_field, group_by_field: group_by_field,
                                   fund_ids: fund_ids))
      return error(message)
    end

    json FundAssistantDataManager.new(user: server_context[:user]).list_fund_events(
      fund_ids: fund_ids,
      query: ransack_query(query, aggregate_field: aggregate_field, group_by_field: group_by_field),
      sort: sort, limit: limit, aggregate: aggregate
    )
  end
end
