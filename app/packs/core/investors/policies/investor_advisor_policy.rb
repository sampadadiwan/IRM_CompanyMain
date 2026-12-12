class InvestorAdvisorPolicy < ApplicationPolicy
  class Scope < Scope
    def resolve
      scope.where(entity_id: user.entity_id)
    end
  end

  def index?
    # Finding 4: Ensure the feature flag is checked.
    user.enable_investor_advisors && !user.investor_advisor?
  end

  def show?
    index? && belongs_to_entity?(user, record)
  end

  def create?
    # Finding 4: Feature flag must be enforced for write operations, not just index.
    # Also restricted to company_admin to prevent regular employees from creating advisors.
    user.enable_investor_advisors &&
      belongs_to_entity?(user, record) &&
      user.has_cached_role?(:company_admin)
  end

  def switch?
    user.has_cached_role?(:investor_advisor) && record.user_id == user.id
  end

  # The Advisor KYC Status report over all of an advisor's clients: may this grant's client be in it?
  # Yes only when switching into the client (switch?) would let the advisor see its folios as an
  # investor, judged without switching:
  # - an active client other than their own firm. An older account with no firm recorded never counts
  #   as switched (User#investor_advisor?), so the report is refused to it for one client as well
  # - the Funds module on for both the client and this grant, as FundPolicy#show? asks after a switch
  # - a client company they act for as an investor; any other kind gives them a staff role there, and
  #   the rm role swaps in the relationship manager's rules, so both are left out
  def kyc_status_all_clients?
    client = record.entity
    switch? && client.present? && client.active &&
      user.advisor_entity_id.present? && client.id != user.advisor_entity_id &&
      record.permissions.enable_funds? && client.permissions.enable_funds? &&
      ["Investor", "Investment Advisor", "Family Office"].include?(client.entity_type) &&
      Array(record.allowed_roles).map(&:to_s).exclude?("rm")
  end

  def new?
    create?
  end

  def new_for_investor?
    investor = record[:investor]
    return false if investor.nil?

    # Finding 1: Check that the current user belongs to the managing entity
    # of the investor. This prevents IDOR where a user from one entity
    # could add an advisor to an investor belonging to another entity.
    belongs_to_entity?(user, investor) && user.has_cached_role?(:company_admin) &&
      fund_of_investors_company?(record[:fund], investor)
  end

  def create_for_investor?
    investor = record[:investor]
    return false if investor.nil?

    # Finding 1: Same IDOR protection as new_for_investor?.
    belongs_to_entity?(user, investor) && user.has_cached_role?(:company_admin) &&
      fund_of_investors_company?(record[:fund], investor)
  end

  # The fund the advisor is granted must be one of the investor's fund company. fund_id comes from
  # the request, and AddFolioInvestorAdvisor writes an AccessRight on whatever fund it is given, so
  # without this an admin could grant an advisor any other tenant's fund.
  # nil = a caller that names no fund (the not-found branches), which are judged as before.
  # Worked examples S2, S2-H — openspec/changes/fix-tenant-isolation-batch1/report.md#verification
  def fund_of_investors_company?(fund, investor)
    fund.nil? || fund.entity_id == investor.entity_id
  end

  def update?
    create?
  end

  # The "Fund Access" screen for an advisor linked to this company: the same AccessRight rows an
  # employee gets, granted by a company admin of the grant's company (update?) with funds enabled
  # for them and the company (user.enable_funds). Only grants that act as staff once switched in -
  # employee or company_admin roles; an investor-only grant sees funds as an LP and is not offered.
  def manage_fund_access?
    user.enable_funds && update? && record.user.present? && (record.is_employee? || record.is_company_admin?)
  end

  def edit?
    update?
  end

  def destroy?
    update?
  end
end
