# frozen_string_literal: true

# MCP tool: the records behind one figure of a ratio, with their total and whether they add up to the figure
# (RatioReview::InputSet). Reads only.
# Worked examples H7, H8, H17-H20, H22-H26, E28-E36, X9 — docs/modules/ai/support_assistant_plans/fund_performance.md
class ListRatioInputsTool < ApplicationMcpTool
  ontology "list_ratio_inputs"

  # X4 — never offered to an investor
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, input:, fund_ratio_id: nil, fund_id: nil, name: nil, end_date: nil, folio_id: nil, investor_name: nil,
                kind: nil, from_date: nil, step: nil, ratio_formula_id: nil, of: nil, group: nil, verify: false, offset: 0)
    user = server_context[:user]
    # X1, X2 — another firm's fund or ratio reads as missing; E17 several folios → candidates
    ratio, other = RatioReview::RatioFinder.new(user).call(fund_ratio_id:, fund_id:, name:, end_date:, folio_id:, investor_name:)
    return other.is_a?(Hash) ? json(other) : error(other) unless ratio
    return error("FundRatio #{ratio.id} #{McpRecordLookup::NOT_FOUND}") unless Pundit.policy(user, ratio).show?

    result = RatioReview::InputSet.new(user, ratio, input:, group:, verify:, offset:, ratio_formula_id:, of:, kind:, step:, from_date:).call
    # An argument the set cannot use (a left_out `of` not allowed, an unknown step) comes back as { error: } alone
    result.keys == [:error] ? error(result[:error]) : json(result)
  rescue Date::Error
    error("end_date and from_date must be a date as YYYY-MM-DD")
  end
end
