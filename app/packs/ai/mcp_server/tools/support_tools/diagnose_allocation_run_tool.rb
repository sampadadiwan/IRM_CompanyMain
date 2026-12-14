# frozen_string_literal: true

# MCP tool: whether one allocation run's figures can be relied on, and what to fix first. Reads the run
# checker's stored result and what can be seen now (AllocationReview::Diagnosis); it starts nothing.
class DiagnoseAllocationRunTool < ApplicationMcpTool
  extend AllocationRunLookup

  ontology "diagnose_allocation_run"

  def self.call(server_context:, allocation_run_id: nil, fund_id: nil, period_end: nil)
    run, message = find_run(server_context[:user], allocation_run_id:, fund_id:, period_end:)
    return error(message) unless run

    json(AllocationReview::Diagnosis.new(run).call)
  end
end
