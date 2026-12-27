class StockConversionPolicy < FundBasePolicy
  def index?
    user.entity.permissions.enable_fund_portfolios?
  end

  def report?
    update?
  end

  def show?
    user.entity.permissions.enable_fund_portfolios? &&
      permissioned_employee?
  end

  def create?
    user.entity.permissions.enable_fund_portfolios? &&
      permissioned_employee? && !loan_purchase?
  end

  def new?
    create?
  end

  # A conversion a loan restructure made is undone on the loan, by an approver (X-J — debt-fund-management). Any other as before
  def reverse?
    user.entity.permissions.enable_fund_portfolios? &&
      permissioned_employee? && !loan_purchase?
  end

  def update?
    false # permissioned_employee?(:update)
  end

  def edit?
    false # update?
  end

  def destroy?
    false
  end

  private

  # A loan's purchase can't be swapped here: the button is hidden, and a direct request is refused too (X20)
  def loan_purchase?
    purchase = record.from_portfolio_investment if record.is_a?(StockConversion)
    purchase.present? && LoanMadeRows.made?(purchase)
  end
end
