module InvestorAdvisors
  # "Fund Access" for an advisor linked to this company (Company menu -> Advisors -> Show). Same
  # screen and rules as an employee's (Users::FundAccessesController); only the subject differs:
  # the advisor's login belongs to their own firm, so the funds listed are those of the company
  # the advisor grant is for, not the user's home entity.
  #
  # Advisors added for an investor from a commitment are a different flow (AddFolioInvestorAdvisor:
  # their grant sits on the investor's entity and also needs an InvestorAccess) and never reach here -
  # InvestorAdvisorPolicy scopes this to grants of the acting user's own company.
  class FundAccessesController < Users::FundAccessesController
    private

    def load_subject
      @investor_advisor = InvestorAdvisor.find(params[:investor_advisor_id])
      authorize @investor_advisor, :manage_fund_access?

      @user = @investor_advisor.user
      @fund_entity_id = @investor_advisor.entity_id
      @kind = "advisor"
      # Switching in replaces the advisor's roles with the grant's, so a company_admin grant sees every fund
      @sees_every_fund = @investor_advisor.is_company_admin?
      @back_path = investor_advisor_path(@investor_advisor)
      @edit_path = edit_investor_advisor_fund_access_path(@investor_advisor)
      @form_path = investor_advisor_fund_access_path(@investor_advisor)
      @bread_crumbs = { 'Investor Advisors': investor_advisors_path, @investor_advisor.email => @back_path, 'Fund Access': nil }
    end
  end
end
