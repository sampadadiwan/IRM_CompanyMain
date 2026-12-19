# frozen_string_literal: true

# Who may open and change an IC deck (add-jarvis-wow D69, X407): its builder, acting as themselves, in their own firm. A deck is
# one person's working notes, so a firm admin, a colleague, another firm's user and CapHive support "Login as" (AiSelfGpUser) are all
# refused. The scope is the same rule, so a list or a forged id can never reach someone else's deck.
class JarvisDeckPolicy < ApplicationPolicy
  class Scope < BaseScope
    def resolve
      return scope.none unless AiSelfGpUser.allowed?(user)

      scope.where(entity_id: user.entity_id, user_id: user.id)
    end
  end

  def show?
    AiSelfGpUser.allowed?(user) && record.entity_id == user.entity_id && record.user_id == user.id
  end

  def update? = show?
  def review? = show?
  def destroy? = show?
end
