# frozen_string_literal: true

# MCP tool: where one capital distribution is and what it waits for, as its step bar shows it (DistributionReview::Diagnosis).
# Reads only. Worked examples H1–H5, E1–E13, X1, X3 — docs/modules/ai/support_assistant_plans/distributions.md § 7
# Routed, not looked up here: H13 (a notice or email not received goes to notices_not_sent), H14 (carry and hurdle go to
# allocation_runs), X4 (asked to act: the guide names the button, nothing is changed), X5 (an access question gets
# SupportAssistantAnswerFilter::ACCESS_REPLY). All four live in the distributions guide.
class DiagnoseCapitalDistributionTool < ApplicationMcpTool
  ontology "diagnose_capital_distribution"

  # X3 — how a fund runs its distributions is the fund team's business: never offered to an investor
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, capital_distribution_id:)
    # X1 — a distribution of another firm reads as missing
    dist, message = McpRecordLookup.find(server_context[:user], "CapitalDistribution", capital_distribution_id)
    return error(message) unless dist

    json(DistributionReview::Diagnosis.new(dist).call)
  end
end
