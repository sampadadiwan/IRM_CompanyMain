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

  # Undoing a conversion is not converting a loan's purchase
  def reverse?
    user.entity.permissions.enable_fund_portfolios? &&
      permissioned_employee?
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
