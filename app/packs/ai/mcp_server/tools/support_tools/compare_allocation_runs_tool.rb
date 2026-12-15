# frozen_string_literal: true

# MCP tool: what moved between an allocation run's period and the one before
# (AllocationReview::RunComparison).
class CompareAllocationRunsTool < ApplicationMcpTool
  extend AllocationRunLookup

  ontology "compare_allocation_runs"

  def self.call(server_context:, allocation_run_id: nil, fund_id: nil, period_end: nil, name: nil)
    run, message = find_run(server_context[:user], allocation_run_id:, fund_id:, period_end:, name:)
    return error(message) unless run

    json(AllocationReview::RunComparison.new(run, name:).call)
  end
end
