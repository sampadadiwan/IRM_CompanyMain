# frozen_string_literal: true

# The papers filed for one portfolio company, for the lookups that name them (company_submissions) or read them (find_in_company_documents).
# One rule for which papers are the company's, so that a paper listed by one is searched by the other.
# The including class has @user and @company. What it gets back still has to pass DocumentPolicy#show?, paper by paper.
module PortfolioCompanyPapers
  # A period end typed a few days off is still that period
  PERIOD_SLACK = 15

  private

  # Filed on the company, on our investments in it (where IC notes often are) or on its KPI reports
  # @param period_end [Date, nil] only papers filed with the KPI report of this period
  # @return [ActiveRecord::Relation<Document>] unordered and not limited: the caller does both
  def filed_papers(period_end: nil)
    base = Pundit.policy_scope(@user, Document).unscope(:order)
    reports = Pundit.policy_scope(@user, KpiReport).unscope(:order).where(portfolio_company_id: @company.id)
    if period_end
      # The report's date is the paper's period. The day it was uploaded says nothing: a year of papers can be filed in one afternoon
      near = reports.where(as_of: (period_end - PERIOD_SLACK)..(period_end + PERIOD_SLACK))
      return base.where(owner_type: "KpiReport", owner_id: near.select(:id))
    end

    investments = Pundit.policy_scope(@user, PortfolioInvestment).unscope(:order).where(portfolio_company_id: @company.id)
    base.where(owner_type: "Investor", owner_id: @company.id).or(base.where(owner_type: "KpiReport", owner_id: reports.select(:id)))
        .or(base.where(owner_type: "PortfolioInvestment", owner_id: investments.select(:id)))
  end

  # @return [Date, nil] the period a paper was filed for; nil for one filed on the company itself, such as an IC note
  def paper_period(document) = (document.owner.as_of.to_date if document.owner_type == "KpiReport" && document.owner)
end
