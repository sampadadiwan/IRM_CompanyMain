# frozen_string_literal: true

# MCP tool: the fees one capital call collects (add-support-assistant-coverage, card ④; E18). The call must be
# one the user may open (McpRecordLookup → CapitalCallPolicy#show?).
class ListCallFeesTool < ApplicationMcpTool
  ontology "list_call_fees"

  def self.call(server_context:, capital_call_id:)
    call, message = McpRecordLookup.find(server_context[:user], "CapitalCall", capital_call_id)
    return error(message) unless call

    # E18 — the call's own fees and the fee formulas it picked, the list CapitalRemittance#setup_call_fees works from
    fees = call.all_call_fees.sort_by { |fee| [fee.start_date || Date.new(1900), fee.name.to_s] }
    json(fees.map do |fee|
      { name: fee.name, fee_type: fee.fee_type, start_date: fee.start_date, end_date: fee.end_date, formula: fee.formula,
        picked_formula: fee.capital_call_id != call.id }
    end)
  end
end
