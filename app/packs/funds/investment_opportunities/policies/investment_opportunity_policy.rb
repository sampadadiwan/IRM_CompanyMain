class InvestmentOpportunityPolicy < IoBasePolicy
  include SpvFreeze

  def index?
    user.enable_inv_opportunities
  end

  def show?
    user.enable_inv_opportunities &&
      (
        permissioned_employee? ||
        permissioned_investor?
      )
  end

  def create?
    user.enable_inv_opportunities && permissioned_employee?(:create)
  end

  def new?
    # investors must not access the new form; mirror create? restriction
    user.enable_inv_opportunities && permissioned_employee?(:create)
  end

  def update?
    permissioned_employee?(:update)
  end

  def edit?
    update?
  end

  # X17 — an opportunity with an SPV cannot be deleted, re-allocated or unlocked (SpvFreeze)
  def destroy?
    unless_spv_frozen(permissioned_employee?(:destroy))
  end

  def allocate?
    unless_allocations_locked(unless_spv_frozen(update?))
  end

  def toggle?
    update?
  end

  # Locking or unlocking the allocations (the same toggle action, lock_allocations)
  def toggle_lock_allocations?
    unless_spv_frozen(toggle?)
  end

  def send_notification?
    update?
  end

  def finalize_allocation?
    update?
  end

  def show_email_list?
    send_notification?
  end
end
