# frozen_string_literal: true

# MCP tool: why a ratio rose or fell between two dates, as effects that add up to the change
# (RatioReview::RatioChange). Reads only.
# Worked examples H11-H13, E7, E27, X1 — docs/modules/ai/support_assistant_plans/fund_performance.md
class ExplainRatioChangeTool < ApplicationMcpTool
  ontology "explain_ratio_change"

  # X4 — never offered to an investor
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, fund_id:, name:, from_date: nil, to_date: nil, folio_id: nil, investor_name: nil)
    # X1 — another firm's fund reads as missing; E17 candidates; E27 only_one_date comes back as a result, not an error
    result = RatioReview::RatioChange.new(server_context[:user], fund_id:, name:, from_date:, to_date:, folio_id:, investor_name:).call
    result.keys == [:error] ? error(result[:error]) : json(result)
  rescue Date::Error
    error("from_date and to_date must be a date as YYYY-MM-DD")
  end
end
