# frozen_string_literal: true

# MCP tool: one fund formula's rule (add-support-assistant, new tool 7). Returns the stored facts —
# expression, description, saved explanation — and leaves the explaining to the asking model, so no
# second LLM call is made on anyone's key.
class ExplainFundFormulaTool < ApplicationMcpTool
  ontology "explain_fund_formula"

  def self.call(server_context:, id:)
    # X43 — another firm's formula reads as not found
    formula, message = McpRecordLookup.find(server_context[:user], "FundFormula", id)
    return error(message) unless formula

    json(id: formula.id, name: formula.name, fund: formula.fund&.name, rule_type: formula.rule_type,
         entry_type: formula.entry_type, sequence: formula.sequence, enabled: formula.enabled,
         formula: formula.formula.to_s.truncate(2_000), description: formula.description.to_s.truncate(1_000),
         # `explain` is a switch, not words: it came back as the explanation "true"
         explanation: formula.ai_description.to_s.truncate(2_000).presence)
  end
end
