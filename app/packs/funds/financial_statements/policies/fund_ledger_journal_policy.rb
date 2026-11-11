# ④ Manual journals. Viewing: read access to the fund. Creating, editing a draft or submitted journal and submitting:
# update access. Approving, rejecting and reversing: update access + the Approver role, and never a person who
# prepared the journal (design D7 — always two-person, whatever the firm's maker–checker setting).
# Worked examples X10, X20, X22, E25, E27 — openspec/changes/fund-ledger-derived/business-rules.md
class FundLedgerJournalPolicy < FundLedgerSettingPolicy
  def update?
    super && record.editable?
  end

  def destroy?
    create? && record.draft?
  end

  def submit?
    create? && record.draft?
  end

  # X10 / E25 / E27: approver role, update access, submitted, and not in the preparer log
  def approve?
    record.submitted? && checker?
  end

  def reject?
    approve?
  end

  # H14: an approved journal can be reversed by an approver (the reversal still needs someone else to approve)
  def reverse?
    record.approved? && create? && user.has_cached_role?(:approver)
  end

  # Why Approve is disabled for this user (shown as the button's tooltip), or nil
  def approve_refusal
    return nil if approve? || !record.submitted?
    return "You prepared this journal, so someone else must approve it" if prepared_by_user?
    return "Only users with the Approver role can approve journals" unless user.has_cached_role?(:approver)

    "You need edit access to this fund to approve journals"
  end

  private

  def checker?
    create? && user.has_cached_role?(:approver) && !prepared_by_user?
  end

  def prepared_by_user?
    record.persisted? && record.preparer_ids.include?(user.id)
  end
end
