class CapitalDistributionPaymentPolicy < FundBasePolicy
  def index?
    user.enable_funds
  end

  def show?
    permissioned_employee? ||
      permissioned_investor?
  end

  def new?
    create?
  end

  def update?
    permissioned_employee?(:update)
  end

  # Same rule as the bulk Mark Payments Completed (CapitalDistributionPolicy#payments_completed?): only on an
  # approved or imported distribution. Worked examples DIST-COV-3/4 —
  # features/funds/distributions/distribution_payment_completion_and_fees.feature
  def payments_completed?
    permissioned_employee?(:update) && CapitalDistributionPolicy.new(user, record.capital_distribution).payments_completed?
  end

  def edit?
    update?
  end

  def preview?
    update?
  end

  def send_notification?
    update? && record.completed
  end

  def destroy?
    permissioned_employee?(:destroy)
  end

  def reminder?
    update?
  end

  def generate_docs?
    update?
  end
end
