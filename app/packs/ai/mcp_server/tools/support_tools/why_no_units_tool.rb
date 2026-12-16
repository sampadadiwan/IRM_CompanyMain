# frozen_string_literal: true

# MCP tool: why a remittance has no fund units, in the unit engine's own words, or the units it has
# (CallReview::MissingUnits). Reads only.
# Worked examples H8, H9, E33–E37 — openspec/changes/add-support-assistant-capital-calls/business-rules.md § 4
class WhyNoUnitsTool < ApplicationMcpTool
  ontology "why_no_units"

  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, capital_remittance_id: nil, capital_call_id: nil, investor_name: nil, folio_id: nil)
    remittance, other = CallReview::InvestorFinder.new(server_context[:user])
                                                  .remittance(capital_remittance_id:, capital_call_id:, investor_name:, folio_id:)
    return other.is_a?(Hash) ? json(other) : error(other) unless remittance

    json(CallReview::MissingUnits.new(remittance).call)
  end
end
