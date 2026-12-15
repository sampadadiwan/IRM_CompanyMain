# frozen_string_literal: true

# MCP tool: who would pay what in a capital call not yet made, worked out as the New Capital Call form does, and
# what would stop its notices later (CallReview::Preview). Saves nothing.
# Worked examples H10, H11, E38–E44, X7, X8 — openspec/changes/add-support-assistant-capital-calls/business-rules.md § 5
class PreviewCapitalCallTool < ApplicationMcpTool
  ontology "preview_capital_call"

  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, fund_id:, percentage: nil, amount: nil, call_basis: nil, fund_closes: nil, call_date: nil,
                excluded_folio_ids: nil, cover_shortfall: nil)
    user = server_context[:user]
    # X8 — another firm's fund reads as missing; X7 (may not create a call here) is refused inside Preview
    fund = Pundit.policy_scope(user, Fund).find_by(id: fund_id.to_i)
    return error("Fund #{fund_id} #{McpRecordLookup::NOT_FOUND}") unless fund

    result = CallReview::Preview.new(user, fund, percentage:, amount:, call_basis:, fund_closes:, call_date:,
                                                 excluded_folio_ids:, cover_shortfall:).call
    result[:error] ? error(result[:error]) : json(result)
  rescue Date::Error
    error("call_date must be a date as YYYY-MM-DD")
  end
end
