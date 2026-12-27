# frozen_string_literal: true

# MCP tool: the firm's investments ranked, totalled and explained (PortfolioHoldingComparison).
# Surface generated from the `holding_comparison` ontology.
class ComparePortfolioHoldingsTool < ApplicationMcpTool
  ontology "compare_portfolio_holdings"

  # Planned deals beside the actual holdings, single deals beside our valuations, and what a quarter's valuations still need: each has a class
  # of its own. Every other view is PortfolioHoldingComparison's
  OWN_CLASSES = { PortfolioProformaComparison::VIEW => PortfolioProformaComparison, PortfolioPriceCheck::VIEW => PortfolioPriceCheck,
                  PortfolioValuationChecklist::VIEW => PortfolioValuationChecklist }.freeze
  VIEWS = [*PortfolioHoldingComparison::VIEWS, *OWN_CLASSES.keys].freeze

  # Marks, movements and past values are the firm's own. An investor has list_portfolio_holdings, limited to what its screens show
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, view: nil, by: nil, fund_ids: nil, portfolio_company_ids: nil, sector: nil, status: nil, as_of: nil, as_of_dates: nil, from: nil, sort: nil,
                limit: nil, price_older_than_months: nil, what_if_change_percent: nil, what_if_multiple: nil, leave_out_company_ids: nil)
    # The enums are advertised, but a client can still send another word: refuse it rather than answer another question
    [[view, VIEWS], [by, PortfolioHoldingComparison::GROUPS], [status, PortfolioHoldingComparison::STATUSES],
     [sort, PortfolioHoldingComparison::SORT_OPTIONS]].each do |given, allowed|
      return error("`#{given}` is not one of: #{allowed.join(', ')}.") if given.present? && allowed.exclude?(given)
    end

    given = { view:, by:, fund_ids:, portfolio_company_ids:, sector:, status:, as_of:, from:, sort:, limit:, price_older_than_months:, what_if_change_percent:, what_if_multiple: }
    user = server_context[:user]
    return without_companies(user, leave_out_company_ids, as_of_dates:, **given) if leave_out_company_ids.present?

    # Several days in one answer, or one day in the view asked for
    result = as_of_dates.present? ? PortfolioHoldingHistory.new(user:, dates: as_of_dates, **given).call : OWN_CLASSES.fetch(view, PortfolioHoldingComparison).new(user:, **given).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end

  # The same funds with some companies taken out. Any other argument would be dropped without a word, so it is refused
  def self.without_companies(user, company_ids, view:, fund_ids:, as_of:, **others)
    ignored = others.compact_blank.keys
    ignored << :view if view.present? && view != "returns"
    return error("leave_out_company_ids goes with fund_ids and as_of only, not with #{ignored.join(', ')}.") if ignored.any?

    result = PortfolioWithoutCompanies.new(user:, company_ids:, fund_ids:, as_of:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
