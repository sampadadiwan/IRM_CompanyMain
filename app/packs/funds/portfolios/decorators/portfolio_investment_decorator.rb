class PortfolioInvestmentDecorator < ApplicationDecorator
  include ActiveSupport::NumberHelper

  delegate :category, to: :investment_instrument, prefix: true

  def portfolio_company_name
    # An LP cannot open the fund team's investor dashboard (access denied), so they get the company's LP page instead
    return lp_portfolio_company_cell if h.current_user&.curr_role_investor?

    h.link_to portfolio_investment.portfolio_company_name,
              h.dashboard_investor_path(portfolio_investment.portfolio_company_id)
  end

  def investment_instrument_name
    # The instrument page is fund-team only, so an LP sees the name as plain text (as on the holdings list)
    return object.investment_instrument.name if h.current_user&.curr_role_investor?

    h.link_to object.investment_instrument, object.investment_instrument
  end

  def amount
    money_to_currency portfolio_investment.amount
  end

  def cost
    money_to_currency portfolio_investment.cost
  end

  def fmv
    money_to_currency portfolio_investment.fmv
  end

  def cost_of_sold
    money_to_currency portfolio_investment.cost_of_sold
  end

  def quantity
    number_to_delimited(object.quantity)
  end

  def category
    "#{portfolio_investment.category} : #{portfolio_investment.sub_category}"
  end

  private

  # Same rule as the LP holdings list (AggregatePortfolioInvestmentsController#annotate_lp_company_links, E44):
  # link to the company's LP page only when it is shared with LPs and visible to this LP through the fund,
  # otherwise plain text so the LP never lands on an access-denied page
  def lp_portfolio_company_cell
    name = portfolio_investment.portfolio_company_name
    company = portfolio_investment.portfolio_company
    fund = portfolio_investment.fund
    # Request-memoised visibility, so a full grid of rows costs one membership query
    openable = company&.show_to_lps && LpPortfolioVisibility.for_user(h.current_user).openable?(company, fund)
    return name unless openable

    h.link_to name, h.lp_company_dashboard_path(company, fund_id: fund.id), data: { turbo: false }
  end
end
