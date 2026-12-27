# frozen_string_literal: true

# Who may have Jarvis prepare a plan, and approve it:
#   Switch  enable_jarvis for all of Jarvis, and the firm's switch for making changes (JarvisChanges)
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

  # With changes switched off the person can still read what was done, stop what is running and dismiss what is left
  def index? = (user.entity&.permissions&.enable_jarvis? || false) && AiSelfGpUser.allowed?(user)

  def create? = index? && JarvisChanges.on?(user.entity)

  def show? = record.user_id == user.id && record.entity_id == user.entity_id && index?

  def update? = show? && create?
  def approve? = update?
  def finish? = update?
  def stop? = show?
  def dismiss? = show?
end
