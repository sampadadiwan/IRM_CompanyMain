class PortfolioCashflowPolicy < FundBasePolicy
  def index?
    user.entity.permissions.enable_fund_portfolios?
  end

  def report?
    permissioned_employee?(:update)
  end

  def show?
    user.entity.permissions.enable_fund_portfolios? &&
      permissioned_employee?
  end

  def create?
    user.entity.permissions.enable_fund_portfolios? &&
      permissioned_employee?
  end

  def new?
    create?
  end

  def update?
    permissioned_employee?(:update) && !loan_row?
  end

  def edit?
    update?
  end

  def destroy?
    permissioned_employee?(:destroy) && !loan_row?
  end

  # Income made by a loan receipt can be viewed only, or the loan would say one amount was received and the fund's income
  # another (X20 — openspec/changes/debt-fund-management/business-rules.md)
  def loan_row? = LoanMadeRows.made?(record)
end
