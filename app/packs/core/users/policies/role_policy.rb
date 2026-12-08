class RolePolicy < ApplicationPolicy
  class Scope < Scope
    def resolve
      scope.none
    end
  end

  # A role row is global (every firm's users hold it), so it has no firm to map support to: removing one
  # is an admin-panel write, super users only, like the other LA2 admin writes (SUP-5)
  def destroy?
    super_user?
  end
end
