# frozen_string_literal: true

# MCP tool: requests that need a second person, and who can decide them — the Approvals page. It only reads: deciding is done
# on the screen, which shows the effect first.
# Worked example H26 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
class ListComplianceRequestsTool < ApplicationMcpTool
  extend McpComplianceSupport

  ontology "list_compliance_requests"

  STATES = %w[waiting decided].freeze

  def self.call(server_context:, state: nil, for_me: nil, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    message = unknown_value("state", state, STATES)
    return error(message) if message

    user = server_context[:user]
    requests = lambda do |reader|
      rows = compliance_rows(reader, ComplianceRequest)
      rows = state == "waiting" ? rows.pending : rows.where.not(status: "pending") if state.present?
      for_me ? ComplianceAccess.to_decide(reader, rows) : rows
    end
    approvers = targets = nil
    list_response(server_context:, model: ComplianceRequest, query:, sort: sort || "created_at asc", limit:, aggregate:, aggregate_field:, group_by_field:,
                  base: requests, includes: %i[requested_by decided_by]) do |request|
      approvers ||= ComplianceAccess.eligible_approvers(user.entity)
      # The funds, packs and breaches the requests are about: loaded once for all of them, not one by one
      targets ||= ComplianceRequest.preload_targets(requests.call(user).limit(FundAssistantDataManager.row_cap(nil)).to_a).to_h { |r| [r.id, r.target] }
      request.target = targets[request.id]
      row(request, approvers)
    end
  end

  def self.row(request, approvers)
    fund = request.fund_compliance_pack&.fund
    others = approvers.reject { |a| a.id == request.requested_by_id }.presence || approvers
    { id: request.id, kind: request.kind, what: request.kind_label, fund: fund&.name, fund_id: fund&.id, check: request.check_name,
      change: ComplianceRequestEffect.new(request).change, reason: request.reason, asked_by: request.requested_by.full_name, asked_on: request.created_at.to_date,
      status: request.status, days_waiting: ((Time.zone.today - request.created_at.to_date).to_i if request.pending?),
      can_be_decided_by: (others.map(&:full_name) if request.pending?), decided_by: request.decided_by&.full_name, decided_on: request.decided_at&.to_date,
      decision_note: request.decision_note, view_link: "/compliance/requests/#{request.id}" }.compact
  end
end
