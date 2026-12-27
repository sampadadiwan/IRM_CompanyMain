# frozen_string_literal: true

# MCP tool: the latest result of every check on each fund, with the room left before its limit — the fund's Compliance tab.
# A fund with no pack comes back as not monitored, never as compliant.
# Worked examples H25, E51, E52 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
class ListComplianceLimitsTool < ApplicationMcpTool
  extend McpComplianceSupport

  ontology "list_compliance_limits"

  STATES = %w[breach explained needs_review could_not_check warning pass].freeze

  def self.call(server_context:, fund_ids: nil, state: nil, close_to_limit: nil, check_key: nil, limit: nil)
    message = unknown_value("state", state, STATES)
    return error(message) if message

    user = server_context[:user]
    funds = Fund.where(id: ComplianceAccess.fund_ids(user)).order(:name)
    funds = funds.where(id: Array(fund_ids)) if fund_ids.present?
    funds = funds.to_a
    # X20 — a fund this user can't see reads like one that doesn't exist
    return error("No fund found, or no access") if funds.empty? && fund_ids.present?

    packs = compliance_rows(user, FundCompliancePack).active.where(fund_id: funds.map(&:id)).includes(:fund, :compliance_pack, :compliance_pack_version).to_a
    lines = ComplianceLines.new(packs).all
    if check_key.present?
      # A name that is on none of these funds is said, never answered with an empty list. Read before the other filters
      known = lines.map { |l| l.result.check_key }.uniq
      return error("check_key must be one of: #{known.sort.join(', ')}") if known.exclude?(check_key)

      lines = lines.select { |l| l.result.check_key == check_key }
    end
    lines = lines.select { |l| l.state == state } if state.present?
    lines = lines.select(&:close?) if close_to_limit
    json(answer(funds, packs, lines, capped_limit(limit), working: check_key.present?))
  end

  def self.answer(funds, packs, lines, cap, working: false)
    by_pack = packs.index_by(&:id)
    monitored = packs.to_set(&:fund_id)
    stale = out_of_date(monitored.to_a)
    # A pack attached today has no results until its first run
    ran = ComplianceResult.where(fund_compliance_pack_id: by_pack.keys).distinct.pluck(:fund_compliance_pack_id)
    never_run = packs.reject { |p| ran.include?(p.id) }.map { |p| p.fund.name }.uniq
    rows = lines.first(cap).map do |line|
      found = row(line, by_pack.fetch(line.result.fund_compliance_pack_id), stale)
      working ? found.merge(how_it_was_checked: GetComplianceItemTool.steps(line.result.working_hash)).compact : found
    end
    { checks: rows, matching: lines.size, limited: lines.size > cap,
      # E51 — said for every fund asked about that nothing watches
      not_monitored: funds.reject { |f| monitored.include?(f.id) }.map { |f| { fund: f.name, message: "Not monitored: no rule pack is attached, so nothing is checked" } }.presence,
      no_results_yet: never_run.presence, reminder: McpComplianceSupport::REMINDER }.compact
  end

  def self.row(line, pack, stale)
    result = line.result
    working = result.working_hash
    { fund: pack.fund.name, fund_id: pack.fund_id, pack: pack.pack_name, check: working["check_name"] || result.check_key.humanize, check_key: result.check_key,
      state: line.state, result: working["verdict"].presence || working["message"], room_left: line.room.text, no_room_because: line.room.why_none,
      close_to_limit: (true if line.close?), accepted_until: (line.item&.review_on if line.state == "explained"),
      result_of: result.compliance_run.run_date, out_of_date: stale[pack.fund_id], view_link: "/compliance/results/#{result.id}" }.compact
  end
end
