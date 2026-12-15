# frozen_string_literal: true

# MCP tool: the first reason a folio, or the fund, has no account entry of a given name for a period
# (AllocationReview::EntryGates).
class WhyNoAllocationEntryTool < ApplicationMcpTool
  extend AllocationRunLookup

  ontology "why_no_allocation_entry"

  def self.call(server_context:, fund_id:, name:, period_end:, folio_id: nil)
    fund = find_fund(server_context[:user], fund_id)
    return error("Fund #{fund_id} #{McpRecordLookup::NOT_FOUND}") unless fund

    json(AllocationReview::EntryGates.new(fund, name:, folio_id:, period_end: Date.iso8601(period_end.to_s)).call)
  rescue Date::Error
    error("period_end must be a date as YYYY-MM-DD")
  end
end
