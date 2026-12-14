# frozen_string_literal: true

# MCP tool to list fund deadlines (calls, distributions, side letter obligations, compliance).
# Surface generated from the `fund_deadline` ontology; every field is virtual and interpreted by
# {FundAssistantDataManager#list_fund_deadlines}.
class ListFundDeadlinesTool < ApplicationMcpTool
  ontology "list_fund_deadlines"

  def self.call(server_context:, fund_ids: nil, query: {}, sort: nil, limit: nil)
    if (message = validation_error(query: query, sort: sort, fund_ids: fund_ids))
      return error(message)
    end

    result = FundAssistantDataManager.new(user: server_context[:user])
                                     .list_fund_deadlines(fund_ids:, query: query || {}, sort:, limit:)
    result.is_a?(Hash) && result[:error] ? error(result[:error]) : json(result)
  end
end
