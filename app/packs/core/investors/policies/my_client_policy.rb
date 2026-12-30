# My Clients: an investor advisor's clients on one screen. The same people as Advisor KYC Status
# (FundPolicy#my_advisor_kyc_status?): only an advisor switched into one of their clients, never an ordinary investor, the
# firm's staff or a Fund Advisor. What it lists is limited by AdvisorClientAccess.
class MyClientPolicy < ApplicationPolicy
  def show?
    user.present? && user.has_cached_role?(:investor_advisor) && user.investor_advisor? && user.curr_role_investor?
  end
end
