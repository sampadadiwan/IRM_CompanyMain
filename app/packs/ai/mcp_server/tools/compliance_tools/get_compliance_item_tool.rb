# frozen_string_literal: true

# MCP tool: one breach in full — who fails and by how much, which names are new since it was accepted, how it was checked.
# Worked examples H24, X20 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
class GetComplianceItemTool < ApplicationMcpTool
  extend McpComplianceSupport

  ontology "get_compliance_item"

  MOST_NAMES = 50
  # What needs attention first, as on the item's page
  ORDER = %w[new worse accepted].freeze

  def self.call(server_context:, compliance_item_id: nil)
    # X20 — another firm's item, one of a fund this user can't see, and a number that doesn't exist read the same
    item, message = McpRecordLookup.find(server_context[:user], "ComplianceRegisterItem", compliance_item_id)
    return error(message) unless item

    working = item.last_result&.working_hash || {}
    json({ **ListComplianceItemsTool.row(item, out_of_date: out_of_date([item.fund_id])[item.fund_id]),
      about: item.check&.dig("description"), source: item.check&.dig("citation"), result: working["verdict"].presence || working["message"],
      **who_fails(item), how_it_was_checked: steps(working), waiting_for_approval: waiting(item),
      found_by_the_first_check: (true if first_check?(item)), reminder: McpComplianceSupport::REMINDER }.compact)
  end

  # H24 — the names as the item's page lists them: new ones first, then those that got worse, then the accepted ones
  def self.who_fails(item)
    failures = ComplianceFailures.new(item.last_result, item.check)
    changes = failures.changes_since(item.approved_result) if item.approved_result
    fresh = Array(changes&.new_rows).to_set(&:key)
    worse = Array(changes&.worse_rows).to_set(&:key)
    rows = failures.rows.map do |r|
      since = if item.approved_result
                if fresh.include?(r.key) then "new"
                else worse.include?(r.key) ? "worse" : "accepted"
                end
              end
      { name: r.label, figure: r.text, off_by: r.short, since_the_approval: since }.compact
    end
    rows = rows.sort_by { |r| [ORDER.index(r[:since_the_approval]) || 0, r[:name].to_s] }
    { failing_count: failures.total, failing: rows.first(MOST_NAMES), more_names_on_the_page: (true if failures.total > MOST_NAMES) }.compact
  end

  # Opened on the day the fund was first checked: it may be much older than the breach's own date says
  def self.first_check?(item) = item.opened_on.present? && ComplianceRun.where(fund_id: item.fund_id).minimum(:run_date) == item.opened_on

  def self.steps(working)
    Array(working["steps"]).map { |s| { step: s["label"], calculation: s["calc"], value: s["value"], from: s.dig("source", "label") }.compact }.presence
  end

  def self.waiting(item)
    request = item.pending_explanation if item.status == "pending_approval"
    { asked_by: request.requested_by.full_name, reason: request.reason, accept_until: request.review_on || "no date was asked for", view_link: "/compliance/requests/#{request.id}" }.compact if request
  end
end
