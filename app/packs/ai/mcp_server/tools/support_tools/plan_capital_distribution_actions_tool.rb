# frozen_string_literal: true

# MCP tool: what the asking user can do to one capital distribution now, what each thing would do, and what is in the way
# (DistributionActionPlan). Reads only: it changes nothing and cannot be used to change anything.
# Worked examples H3, X1, X2 — docs/modules/ai/jarvis/jarvis_distribution_management_design.md
class PlanCapitalDistributionActionsTool < ApplicationMcpTool
  ontology "plan_capital_distribution_actions"

  # X2 — running a distribution is the fund team's business: never offered to an investor
  def self.accessible_by?(user) = !user.curr_role_investor?

  def self.call(server_context:, capital_distribution_id:)
    user = server_context[:user]
    # X1 — a distribution of another firm reads as missing
    dist, message = McpRecordLookup.find(user, "CapitalDistribution", capital_distribution_id)
    return error(message) unless dist

    plan = JourneyReadCache.around { DistributionActionPlan.new(user, dist).actions }
    json(distribution: dist.title, fund: dist.fund.name, approved: dist.approved, view_link: "/capital_distributions/#{dist.id}",
         actions: plan.map { |action| describe(action) }, on_screen_only: DistributionActionPlan::ON_SCREEN)
  end

  def self.describe(action)
    { action: action.label, state: action.state, reason: action.reason, payments: action.payments,
      would_do: action.effects.map { |effect| [effect.title, effect.desc].compact.join(". ") }.presence }.compact
  end
end
