# frozen_string_literal: true

# MCP tool: one deal's pipeline — each investor's step, amounts and days idle, the deal's totals worked out on the server, and who can see the deal
# (add-support-assistant-coverage, card ④; H7, E9, X7). The deal must be one the user may open (McpRecordLookup); the rows come from
# DealInvestorPolicy's scope.
class ListDealPipelineTool < ApplicationMcpTool
  extend McpListToolSupport

  ontology "list_deal_pipeline"

  VIEWS = %w[investors access].freeze
  # Left out when no row has one, so a list of many investors does not repeat empty fields
  OPTIONAL = %i[pre_money_valuation tier source their_adviser companys_adviser deal_lead steps_skipped current_step_due current_step_days_late late_steps last_step_due last_step_days_after_closing
                next_open_task next_open_task_due late_tasks documents_on_file tags decline_reason decline_comment].freeze
  DOCUMENTS_CUT = "Not every document was looked at: a name that is missing here may still be on file."

  # Refused, not ignored: the answer would read as the filtered one
  ACCESS_TAKES_NO_FILTER = "view access takes no query and no aggregate: use who, or deal_investor_id for one investor."

  # The firm's own staff: it names every investor in the deal
  def self.accessible_by?(user) = !user.curr_role_investor?

  def self.call(server_context:, deal_id: nil, deal_investor_id: nil, who: nil, view: nil, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil,
                group_by_field: nil)
    return error(DealPipelineReading::WHO_REFUSED) if who.present? && DealPipelineReading::WHO.exclude?(who)
    return error("view must be one of: #{VIEWS.join(', ')}.") if view.present? && VIEWS.exclude?(view)

    return error(ACCESS_TAKES_NO_FILTER) if view == "access" && (query.present? || aggregate.present?)

    user = server_context[:user]
    deal, row, message = DealPipelineReading.find(user, deal_id:, deal_investor_id:)
    return error(message) unless deal

    # A total asked for without saying whose is of those still in: one with a declined investor in it answers no question
    asked = DealPipelineReading.investors(user, deal, who: who.presence || (aggregate.present? ? "still_in" : "all"))
    asked = asked.where(id: row.id) if row
    return json(DealAccessCheck.new(user:, deal:, rows: asked).call) if view == "access"

    details = DealPipelineDetails.new(user:, deal:, rows: asked)
    list_response(server_context:, model: DealInvestor, query:, sort:, limit:, aggregate:, aggregate_field:, group_by_field:, base: ->(_user) { asked },
                  includes: %i[deal_activity], wrap: ->(rows) { answer(rows, details, (DealPipelineSummary.new(user:, deal:).call unless row)) }) do |investor|
      serialize(investor, deal, details)
    end
  end

  # One investor's row. Its amounts are in the deal's currency
  def self.serialize(investor, deal, details)
    days_idle = details.days_idle(investor)
    # E9 — idle days against the deal's own threshold, not DealInvestor#stagnant? (which hard-codes 7 days)
    { id: investor.id, investor_name: investor.investor_name, status: investor.status, current_step: investor.deal_activity&.title,
      total_amount: DealPipelineReading.money(deal, investor.total_amount_cents), primary_amount: DealPipelineReading.money(deal, investor.primary_amount_cents),
      last_interaction_date: investor.last_interaction_date, days_idle:, stagnant: details.stagnant?(investor, days_idle),
      view_link: "/deal_investors/#{investor.id}" }.merge(details.for(investor))
  end

  # The rows with the deal's totals beside them. One investor's row comes without: the totals are about all of them
  def self.answer(rows, details, summary)
    total = rows.total_count if rows.is_a?(CutList)
    empty = OPTIONAL.select { |field| rows.all? { |row| row[field].nil? } }
    { summary:, rows: rows.map { |row| row.except(*empty) }, limited: rows.is_a?(CutList), total_count: total, note: (DOCUMENTS_CUT if rows.any? && details.documents_cut?) }.compact
  end
  private_class_method :serialize, :answer
end
