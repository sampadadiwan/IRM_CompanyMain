# frozen_string_literal: true

# MCP tool: the first reason a ratio is missing, blank or 0 for a fund, a date or an investor
# (RatioReview::MissingRatio). Reads only.
# Worked examples H16, E1-E4, E10, E19-E22, X1 — docs/modules/ai/support_assistant_plans/fund_performance.md
class WhyNoFundRatioTool < ApplicationMcpTool
  ontology "why_no_fund_ratio"

  # X4 — never offered to an investor
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, fund_id:, name:, end_date: nil, folio_id: nil, investor_name: nil)
    # X1 — another firm's fund reads as missing; E17 candidates; E21 closest_names
    result = RatioReview::MissingRatio.new(server_context[:user], fund_id:, name:, end_date:, folio_id:, investor_name:).call
    result.keys == [:error] ? error(result[:error]) : json(result)
  rescue Date::Error
    error("end_date must be a date as YYYY-MM-DD")
  end
end
