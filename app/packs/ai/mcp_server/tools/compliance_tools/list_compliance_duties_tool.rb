# frozen_string_literal: true

# MCP tool: what a person must do and prove, such as a quarterly report, and by when — the Duties page.
# Worked example H26 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
class ListComplianceDutiesTool < ApplicationMcpTool
  extend McpComplianceSupport

  ontology "list_compliance_duties"

  STATES = %w[overdue due scheduled done].freeze
  # Staff looked at, and names given, when a duty's owner cannot finish it
  MAX_STAFF = 100
  MAX_NAMES = 5

  def self.call(server_context:, state: nil, fund_ids: nil, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    message = unknown_value("state", state, STATES)
    return error(message) if message

    # A duty hangs off a fund's pack, so the funds this user can see are reached through their packs, as on the page
    duties = lambda do |user|
      packs = compliance_rows(user, FundCompliancePack)
      packs = packs.where(fund_id: Array(fund_ids)) if fund_ids.present?
      in_state(compliance_rows(user, ComplianceDuty).where(fund_compliance_pack_id: packs.select(:id)), state)
    end
    # Asked once per person and fund, not once per row
    allowed = {}
    closers = {}
    can = lambda do |duty|
      next if duty.done? || duty.owner.nil?

      key = [duty.owner_id, duty.fund_compliance_pack.fund_id]
      allowed.fetch(key) { allowed[key] = ComplianceDutyPolicy.new(duty.owner, duty).complete? }
    end
    list_response(server_context:, model: ComplianceDuty, query:, sort: sort || "due_on asc", limit:, aggregate:, aggregate_field:, group_by_field:,
                  base: duties, includes: [:owner, :done_by, :documents, { fund_compliance_pack: %i[fund compliance_pack compliance_pack_version] }]) do |duty|
      allowed_now = can.call(duty)
      reason = allowed_now == false ? { why_owner_cannot: why_not(duty), who_can_mark_it_done: (closers[duty.fund_compliance_pack.fund_id] ||= who_can(duty)) } : {}
      row(duty, allowed_now).merge(reason)
    end
  end

  # What the owner's access lacks, by the same checks as ComplianceDutyPolicy#complete?
  def self.why_not(duty)
    owner = duty.owner
    return "has no access to Compliance" unless ComplianceAccess.viewer?(owner)

    [("can look at Compliance but has no right to edit there" unless ComplianceAccess.editor?(owner)),
     ("has no access to this fund" unless ComplianceAccess.fund_visible?(owner, duty.fund_compliance_pack.fund))].compact.join(" and ").presence
  end

  # The firm's active staff who may finish it, the first few by name
  def self.who_can(duty)
    staff = User.where(entity_id: duty.entity_id, active: true).includes(:roles, :entity).order(:id).limit(MAX_STAFF)
    staff.select { |user| ComplianceDutyPolicy.new(user, duty).complete? }.first(MAX_NAMES).map(&:full_name)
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

  def self.row(duty, owner_can)
    pack = duty.fund_compliance_pack
    { id: duty.id, fund: pack.fund.name, fund_id: pack.fund_id, pack: pack.pack_name, duty: duty.name, duty_key: duty.duty_key, period: duty.period_key.presence,
      due_on: duty.due_on, state: duty.state, evidence: duty.evidence_required? ? "required" : "optional", owner: duty.owner&.full_name,
      owner_can_mark_it_done: owner_can, done_on: duty.done_on, marked_done_by: duty.done_by&.full_name, note: duty.note.presence&.truncate(300), files_attached: duty.documents.size,
      days_late: (duty.late_days if duty.late_days.positive?), days_overdue: ((Time.zone.today - duty.due_on).to_i if duty.state == "overdue"), view_link: "/compliance/duties" }.compact
  end
end
