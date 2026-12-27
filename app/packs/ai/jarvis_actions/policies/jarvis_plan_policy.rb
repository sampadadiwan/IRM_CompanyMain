# frozen_string_literal: true

# Who may have Jarvis prepare a plan, and approve it:
#   Switch  enable_jarvis, the one switch for all of Jarvis
#   Person  a GP user acting as themselves: never an investor persona, an RM, or CapHive support signed in as someone (AiSelfGpUser) - X7
#   Owner   only the person who asked sees, changes, approves or stops it (D13); to anyone else it is "not found" - X6
# Whether they may do each step is that record's own policy, asked when it is planned, approved AND run.
class JarvisPlanPolicy < ApplicationPolicy
  NOT_AVAILABLE = "Jarvis can't make changes for you."

  class Scope < BaseScope
    def resolve
      scope.where(user_id: user.id, entity_id: user.entity_id)
    end
  end

  def index? = create?

  def create? = (user.entity&.permissions&.enable_jarvis? || false) && AiSelfGpUser.allowed?(user)

  def show? = record.user_id == user.id && record.entity_id == user.entity_id && create?

  def update? = show?
  def approve? = show?
  def stop? = show?
  def dismiss? = show?
  def finish? = show?
end
