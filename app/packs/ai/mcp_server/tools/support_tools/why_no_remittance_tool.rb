# frozen_string_literal: true

# MCP tool: the first reason an investor has no remittance in a call (CallReview::MissingRemittance). Reads only.
# Worked examples H6, H7, E27–E32, X6 — openspec/changes/add-support-assistant-capital-calls/business-rules.md § 3
class WhyNoRemittanceTool < ApplicationMcpTool
  ontology "why_no_remittance"

  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, capital_call_id:, investor_name: nil, folio_id: nil)
    finder = CallReview::InvestorFinder.new(server_context[:user])
    # X6 — a call of another firm reads as missing
    call, message = finder.call_for(capital_call_id)
    return error(message) unless call

    # E32 no such investor → the closest names; several folios → candidates
    commitment, other = finder.commitment(call, investor_name:, folio_id:)
    return other.is_a?(Hash) ? json(other) : error(other) unless commitment

    json(CallReview::MissingRemittance.new(call, commitment).call)
  end
end
