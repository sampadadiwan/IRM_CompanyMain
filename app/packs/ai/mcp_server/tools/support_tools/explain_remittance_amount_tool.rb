# frozen_string_literal: true

# MCP tool: why one investor is called what they are in a call, from the working stored when it was worked out
# (CallReview::AmountExplanation). Reads only.
# Worked examples H4, H5, E18–E26, X5 — openspec/changes/add-support-assistant-capital-calls/business-rules.md § 2
class ExplainRemittanceAmountTool < ApplicationMcpTool
  ontology "explain_remittance_amount"

  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, capital_remittance_id: nil, capital_call_id: nil, investor_name: nil, folio_id: nil)
    # E25 several folios → candidates; X5 another firm's remittance reads as missing
    remittance, other = CallReview::InvestorFinder.new(server_context[:user])
                                                  .remittance(capital_remittance_id:, capital_call_id:, investor_name:, folio_id:)
    return other.is_a?(Hash) ? json(other) : error(other) unless remittance

    json(CallReview::AmountExplanation.new(remittance).call)
  end
end
