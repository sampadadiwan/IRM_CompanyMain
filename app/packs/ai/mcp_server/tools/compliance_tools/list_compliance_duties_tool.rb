# frozen_string_literal: true

# MCP tool: what a person must do and prove, such as a quarterly report, and by when — the Duties page.
# Worked example H26 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
class ListComplianceDutiesTool < ApplicationMcpTool
  extend McpComplianceSupport

  ontology "list_compliance_duties"

  STATES = %w[overdue due scheduled done].freeze

  def self.call(server_context:, state: nil, fund_ids: nil, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    message = unknown_value("state", state, STATES)
    return error(message) if message

    # A duty hangs off a fund's pack, so the funds this user can see are reached through their packs, as on the page
    duties = lambda do |user|
      packs = compliance_rows(user, FundCompliancePack)
      packs = packs.where(fund_id: Array(fund_ids)) if fund_ids.present?
      in_state(compliance_rows(user, ComplianceDuty).where(fund_compliance_pack_id: packs.select(:id)), state)
    end
    list_response(server_context:, model: ComplianceDuty, query:, sort: sort || "due_on asc", limit:, aggregate:, aggregate_field:, group_by_field:,
                  base: duties, includes: [:owner, { fund_compliance_pack: %i[fund compliance_pack compliance_pack_version] }]) { |duty| row(duty) }
  end

  # The same days as ComplianceDuty#state
  def self.in_state(duties, state)
    today = Time.zone.today
    soon = today + ComplianceDuty::REMINDER_DAYS
    case state
    when "done" then duties.where.not(done_on: nil)
    when "overdue" then duties.not_done.where(due_on: ...today)
    when "due" then duties.not_done.where(due_on: [nil, today..soon])
    when "scheduled" then duties.not_done.where(due_on: (soon + 1)..)
    else duties
    end
  end

  def self.row(duty)
    pack = duty.fund_compliance_pack
    { id: duty.id, fund: pack.fund.name, fund_id: pack.fund_id, pack: pack.pack_name, duty: duty.name, duty_key: duty.duty_key, period: duty.period_key.presence,
      due_on: duty.due_on, state: duty.state, evidence: duty.evidence_required? ? "required" : "optional", owner: duty.owner&.full_name,
      done_on: duty.done_on, days_late: (duty.late_days if duty.late_days.positive?), view_link: "/compliance/duties" }.compact
  end
end
