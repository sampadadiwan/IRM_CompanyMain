# frozen_string_literal: true

# MCP tool: the scenarios saved on a fund and what each came to (FundScenarioListing). Read only: it never runs or changes one.
# Surface generated from the `fund_scenario` ontology.
class ListFundScenariosTool < ApplicationMcpTool
  extend McpFixedListSupport

  ontology "list_fund_scenarios"

  # Scenarios are the firm's own thinking: FundScenarioPolicy shows them to staff only
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, fund_ids: nil, name: nil, limit: nil)
    user = server_context[:user]
    return error("Scenarios are for the firm's own team.") if user.curr_role_investor? || !Pundit.policy(user, FundScenario).index?

    # An unknown fund is refused: an empty list would read as "no scenarios"
    ids = Array(fund_ids).compact
    unknown = ids.map(&:to_s) - Pundit.policy_scope(user, Fund).unscope(:order).where(id: ids).distinct.pluck(:id).map(&:to_s)
    return error("No such fund that you can see: id #{unknown.join(', ')}. Resolve the name first.") if unknown.any?

    json FundScenarioListing.new(user:, fund_ids:, name:, limit: capped_limit(limit)).call
  end
end
