# X16, X17 — while an opportunity has an SPV, its expressions of interest and allocations are read-only (design ③,
# D6). Included by the two opportunity policies: the refusal keeps its reason for the access-denied message.
module SpvFreeze
  # Set only when the freeze itself was the reason: someone otherwise refused learns nothing about the SPV
  attr_reader :denial_message

  private

  def unless_spv_frozen(allowed)
    return allowed unless allowed && spv_frozen_opportunity&.spv_converted?

    @denial_message = SpvConversion::FROZEN_MESSAGE
    false
  end

  # X21 — "Lock Allocations" stops running, setting and clearing allocations until they are unlocked
  def unless_allocations_locked(allowed)
    return allowed unless allowed && spv_frozen_opportunity&.lock_allocations

    @denial_message = "Allocations are locked. Unlock them on the opportunity to change them."
    false
  end

  def spv_frozen_opportunity
    record.is_a?(InvestmentOpportunity) ? record : record.try(:investment_opportunity)
  end
end
