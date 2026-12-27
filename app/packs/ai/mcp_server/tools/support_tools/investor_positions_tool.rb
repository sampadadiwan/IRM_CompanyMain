# frozen_string_literal: true

# MCP tool: where one investor stands across the funds, all investors side by side, and commitments changed or transferred (InvestorPositions).
# Surface generated from the `investor_position` ontology.
class InvestorPositionsTool < ApplicationMcpTool
  ontology "investor_positions"

  # The fund's own staff only: it names investors beside each other. Never an investor or an advisor, nor a relationship manager, who sees only
  # their own investors: every share and rank here would be of a part
  def self.accessible_by?(user) = !user.curr_role_investor? && !user.investor_advisor? && !user.has_cached_role?(:rm)

  def self.call(server_context:, view: nil, investor_name: nil, investor_id: nil, fund_id: nil, not_in_fund_id: nil, only: nil, sort: nil, as_of: nil, split_by: nil,
                name: nil)
    # The words are advertised, but a client can still send others: refused, rather than another question answered
    return error("view must be one of: #{InvestorPositions::VIEWS.join(', ')}.") unless InvestorPositions::VIEWS.include?(view)

    [[only, InvestorPositions::ONLY], [sort, InvestorPositions::SORTS.keys], [split_by, CapitalAccount::SPLITS]].each do |given, allowed|
      return error("`#{given}` is not one of: #{allowed.join(', ')}.") if given.present? && allowed.exclude?(given)
    end
    # These choose who is compared; on another view they would be dropped in silence
    return error("only, sort and not_in_fund_id go with view compare.") if view != "compare" && [only, sort, not_in_fund_id].any?(&:present?)
    return error("as_of, split_by and name go with view capital_account. The other views are as things stand today.") if view != "capital_account" && [as_of, split_by, name].any?(&:present?)

    result = InvestorPositions.new(user: server_context[:user], view:, investor_name:, investor_id:, fund_id:, not_in_fund_id:, only:, sort:, account: { as_of:, split_by:, name: }).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
