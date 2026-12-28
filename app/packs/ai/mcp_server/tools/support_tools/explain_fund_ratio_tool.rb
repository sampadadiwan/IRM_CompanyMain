# frozen_string_literal: true

# MCP tool: why one stored fund, folio or investor ratio is what it is. The ratio is rebuilt with the engine's own
# calculator and explained only when it matches the stored value (RatioReview::RatioExplanation). Reads only.
# Worked examples H1-H6, H9, H10, H21, E5, E9, E11-E17, E26, X1, X2, X8 — docs/modules/ai/support_assistant_plans/fund_performance.md
class ExplainFundRatioTool < ApplicationMcpTool
  ontology "explain_fund_ratio"

  # X4 — never offered to an investor: the working of a fund's ratios is the fund team's business
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, fund_ratio_id: nil, fund_id: nil, name: nil, end_date: nil, folio_id: nil, investor_name: nil)
    user = server_context[:user]
    # E16 unknown name → names_on_date; E17 several folios → candidates; X1, X2 another firm's fund or ratio reads as missing
    ratio, other = RatioReview::RatioFinder.new(user).call(fund_ratio_id:, fund_id:, name:, end_date:, folio_id:, investor_name:)
    return other.is_a?(Hash) ? json(other) : error(other) unless ratio
    # X2 — a ratio found by name still needs the policy's show?, as one found by id does
    return error("FundRatio #{ratio.id} #{McpRecordLookup::NOT_FOUND}") unless Pundit.policy(user, ratio).show?

    json(RatioReview::RatioExplanation.new(user, ratio).call.merge(not_completed(ratio)))
  rescue Date::Error
    error("end_date must be a date as YYYY-MM-DD")
  end

  # The IRR takes a distribution payment by its date, finished or not; the DPI only finished ones. So "paid out" is not one figure
  def self.not_completed(ratio)
    return {} unless ratio.fund_id && ratio.name.to_s.match?(/IRR/i)

    waiting = CapitalDistributionPayment.where(fund_id: ratio.fund_id, completed: false, payment_date: ..ratio.end_date).unscope(:order)
    waiting = waiting.where(capital_commitment_id: ratio.capital_commitment_id) if ratio.capital_commitment_id
    rows = waiting.limit(6).pluck(:folio_id, :investor_id, :gross_payable_cents)
    return {} if rows.empty?

    names = Investor.where(id: rows.map(&:second)).pluck(:investor_name)
    total = Money.new(waiting.sum(:gross_payable_cents), ratio.fund.currency).format
    { counted_as_paid_out_but_not_completed: "#{total} (#{names.first(5).to_sentence}) is in the money paid out here, though the payment is not marked completed" }
  end
end
