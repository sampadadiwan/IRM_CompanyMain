# frozen_string_literal: true

# MCP tool: a deal's steps, for one pipeline row, for every investor at once, or the deal's plan (add-support-assistant-coverage, card ④; H8).
# The deal must be one the user may open; the steps come from DealActivityPolicy's scope.
class ListDealStepsTool < ApplicationMcpTool
  extend McpFixedListSupport

  ontology "list_deal_steps"

  # The firm's own staff: it names every investor in the deal
  def self.accessible_by?(user) = !user.curr_role_investor?

  def self.call(server_context:, deal_id: nil, deal_investor_id: nil, who: nil, late_only: false, limit: nil)
    return error(DealPipelineReading::WHO_REFUSED) if who.present? && DealPipelineReading::WHO.exclude?(who)

    user = server_context[:user]
    # X7 — the deal must be one the user may open
    deal, row, message = DealPipelineReading.find(user, deal_id:, deal_investor_id:)
    return error(message) unless deal

    steps = Pundit.policy_scope(user, DealActivity).where(deal_id: deal.id)
    # H8 — the deal's own plan, in pipeline order
    return listed(steps.where(deal_investor_id: nil).reorder(:sequence), limit:) unless row || who.present? || late_only

    # Steps of investors this user may see. Whose: the one named, else those still in unless others are asked for
    whose = DealPipelineReading.investors(user, deal, who: who.presence || (row ? "all" : "still_in"))
    whose = whose.where(id: row.id) if row
    steps = steps.where(deal_investor_id: whose.select(:id))
    # The step a declined investor stopped at is not late work
    steps = steps.where(status: "Incomplete", by_date: ...Time.zone.today).where.not(deal_investors: { status: DealInvestor::DECLINED }) if late_only
    steps = steps.joins(:deal_investor).includes(:deal_investor)
    listed(late_only ? steps.reorder(:by_date, "deal_investors.investor_name", :sequence) : steps.reorder("deal_investors.investor_name", "deal_investors.id", :sequence), limit:)
  end

  # The rows, whether the cap cut them, and then how many there are in all
  def self.listed(steps, limit:)
    cap = capped_limit(limit)
    # One extra row tells us the list was cut without a second COUNT query
    records = steps.limit(cap + 1).to_a
    cut = records.size > cap
    json({ rows: records.first(cap).map { |step| serialize(step) }, limited: cut, total_count: (steps.unscope(:order, :includes).count if cut) }.compact)
  end

  def self.serialize(step)
    row = { title: step.title, status: step.status, due_date: step.by_date, sequence: step.sequence, days: step.days }
    investor = step.deal_investor
    return row unless investor

    late = step.Incomplete? && step.by_date && step.by_date < Time.zone.today && !investor.declined?
    row.merge(investor_name: investor.investor_name, investor_status: investor.status, deal_investor_id: investor.id, days_late: ((Time.zone.today - step.by_date).to_i if late))
  end
  private_class_method :listed, :serialize
end
