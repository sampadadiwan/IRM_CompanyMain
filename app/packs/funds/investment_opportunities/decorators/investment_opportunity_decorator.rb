# The Investment Opportunities table's rich cells (InvestmentOpportunity::LIST_COLUMNS); the rest are plain attributes
# (openspec/changes/grid-columns-inline-settings — D21).
class InvestmentOpportunityDecorator < ApplicationDecorator
  # The name opens the opportunity. Same key as the plain attribute, so a firm's own chosen columns get the link too
  def company_name
    h.link_to object.company_name, h.investment_opportunity_path(object)
  end

  def status_badge
    h.io_status_badge(object)
  end
end
