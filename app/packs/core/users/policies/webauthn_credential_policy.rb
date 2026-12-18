# frozen_string_literal: true

# A user manages only their own passkeys, and never while CapHive support is signed in as them (add-jarvis-outbox X222, X233).
# A passkey added during a support session would keep approving messages in the client's name after support leaves - the same
# reasoning as ApiTokenPolicy#create? (M6).
class WebauthnCredentialPolicy < ApplicationPolicy
  class Scope < Scope
    def resolve
      scope.where(user_id: user.id)
    end
  end

  def index? = true

  def new? = create?

  def create?
    user.support_user_id.blank?
  end

  def destroy?
    record.user_id == user.id && user.support_user_id.blank?
  end
end
