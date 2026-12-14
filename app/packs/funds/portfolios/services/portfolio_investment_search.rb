class PortfolioInvestmentSearch
  def self.perform(portfolio_investments, current_user, params)
    # No .distinct: every join on this list (fund, portfolio_company, investment_instrument, and the policy
    # scope's fund) is belongs_to, so rows never repeat. DISTINCT would also make MySQL reject a header sort on
    # a related record's column ("ORDER BY clause is not in SELECT list"), e.g. Fund.Name → q[s]=fund_name asc
    if params[:search] && params[:search][:value].present?
      portfolio_investments.where(id: search_ids(params, current_user))
    else
      portfolio_investments
    end
  end

  def self.search_ids(params, current_user)
    query = "#{params[:search][:value]}*"
    entity_ids = [current_user.entity_id]
    PortfolioInvestmentIndex.filter(terms: { entity_id: entity_ids })
                            .query(simple_query_string: { fields: PortfolioInvestmentIndex::SEARCH_FIELDS,
                                                          query:, default_operator: 'and' }).per(1000).map(&:id)
  end
end
