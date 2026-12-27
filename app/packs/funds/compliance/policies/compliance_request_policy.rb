# ⑦ Maker–checker. Requesting needs editor rights on the target's fund; deciding needs approver rights.
# "Approver ≠ requester unless the only eligible user" is enforced in ComplianceRequestDecide (X18, X30, X57, X64).
# Approvals shows an approver every request about the funds they can see; anyone else only their own (E21, X7, X8, X9)
# — openspec/changes/compliance-trust-and-daily-use/business-rules.md
class ComplianceRequestPolicy < ComplianceBasePolicy
  def index?
    editor? || approver?
  end

  def show?
    viewer? && same_firm? && target_visible? && (approver? || record.requested_by_id == user.id)
  end

  def create?
    editor? && same_firm? && target_visible?
  end

  def approve?
    approver? && same_firm? && target_visible?
  end

  def reject?
    approve?
  end

  # Whether to offer the buttons: waiting, and not one's own unless there is nobody else (E17, E21)
  def decide?
    approve? && record.pending? && (record.requested_by_id != user.id || ComplianceAccess.only_approver?(user))
  end

  class Scope < ComplianceBasePolicy::Scope
    def resolve
      # The table has no fund: the funds are reached through each request's fund pack or register item
      mine = super.for_funds(ComplianceAccess.fund_ids(user))
      ComplianceAccess.approver?(user) ? mine : mine.where(requested_by_id: user.id)
    end
  end

  private

  def target_visible?
    fp = record.fund_compliance_pack
    fp.present? && fund_visible?(fp.fund)
  end
end
