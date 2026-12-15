# frozen_string_literal: true

# MCP tool: why an investor's ratio differs from the fund's, side by side with the differences in how the two are
# worked out (RatioReview::FolioVsFund). Reads only.
# Worked examples H14, H15, H25, E8, E17, E18, E23, E24, X1, X3 — docs/modules/ai/support_assistant_plans/fund_performance.md
class CompareFolioWithFundTool < ApplicationMcpTool
  ontology "compare_folio_with_fund"

  # X4 — never offered to an investor
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, fund_id:, name:, end_date: nil, folio_id: nil, investor_name: nil)
    # X1 — another firm's fund reads as missing; X3 closest_names come from this fund only; E17 candidates
    result = RatioReview::FolioVsFund.new(server_context[:user], fund_id:, name:, end_date:, folio_id:, investor_name:).call
    result.keys == [:error] ? error(result[:error]) : json(result)
  rescue Date::Error
    error("end_date must be a date as YYYY-MM-DD")
  end
end
