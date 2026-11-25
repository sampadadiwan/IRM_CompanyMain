class CapitalCommitmentPolicy < FundBasePolicy
  include WorkflowablePolicyMethods # journey?, assign_workflow?

  def index?
    user.enable_funds
  end

  def create?
    permissioned_employee?(:create)
  end

  def report?
    update?
  end

  # funds-json-api-hardening ⑦ H9 X22: a folio's statement is the commitment page's own data — same access
  def statement?
    show?
  end

  def show?
    permissioned_employee? ||
      permissioned_investor?
  end

  # Account Entries Period Report, folio-level - mirrors show? (own folio is visible
  # to the investor it belongs to). Not an alias of report?, which maps to update?.
  def period_report?
    show?
  end

  def performance_chart?
    show?
  end

  def documents?
    true
  end

  def new?
    create?
  end

  # New Commitment from a stakeholder's Commitments tab opens the form with no fund: the form's
  # Fund select asks for one. Allowed when there is a fund the user may create commitments in.
  def new_without_fund?
    creatable_funds.any?
  end

  # The funds of the record's entity the user may create a commitment in: the new commitment
  # form's Fund select
  def creatable_funds
    Pundit.policy_scope!(user, Fund).where(entity_id: record.entity_id).order(:name).select do |fund|
      self.class.new(user, CapitalCommitment.new(fund:, entity_id: fund.entity_id)).create?
    end
  end

  def update?
    permissioned_employee?(:update)
  end

  def transfer_fund_units?
    update?
  end

  def preview?
    update?
  end

  def generate_documentation?
    record.investor_kyc&.verified && update? && !record.esign_completed
  end

  def generate_soa_form?
    generate_soa?
  end

  def generate_soa?
    record.investor_kyc&.verified && update?
  end

  def edit?
    update?
  end

  def destroy?
    permissioned_employee?(:destroy)
  end
end
