# Fixture: an access rule (left out of the copy)
class CapitalCommitmentPolicy
  def show?
    user.has_role?(:approver)
  end
end
