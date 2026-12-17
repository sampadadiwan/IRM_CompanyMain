# frozen_string_literal: true

# MCP tool: where one capital call is and what it waits for, as its step bar shows it (CallReview::Diagnosis).
# Reads only. Worked examples H1–H3, E1–E17, X1, X2 — openspec/changes/add-support-assistant-capital-calls/business-rules.md § 1
class DiagnoseCapitalCallTool < ApplicationMcpTool
  ontology "diagnose_capital_call"

  # X2 — how a fund runs its calls is the fund team's business: never offered to an investor
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, capital_call_id:)
    # X1 — a call of another firm reads as missing
    call, message = McpRecordLookup.find(server_context[:user], "CapitalCall", capital_call_id)
    return error(message) unless call

    json(CallReview::Diagnosis.new(call).call)
  end
end
