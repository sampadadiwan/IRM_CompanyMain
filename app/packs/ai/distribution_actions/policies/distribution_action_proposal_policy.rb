# frozen_string_literal: true

# Who may propose and confirm a change to a capital distribution through Jarvis:
#   Switch  enable_jarvis for all of Jarvis, and the firm's switch for making changes (JarvisChanges); both set by CapHive support
#   Person  a GP user acting as themselves: never an investor persona, an RM, or CapHive support signed in as someone (AiSelfGpUser)
#   Owner   a proposal is seen and confirmed only by the person who made it; to anyone else it is "not found"
# Whether they may do the action itself is CapitalDistributionPolicy's answer, asked when it is proposed AND when it is confirmed.
class DistributionActionProposalPolicy < ApplicationPolicy
  NOT_AVAILABLE = "Managing distributions with Jarvis is not available to you."

  class Scope < BaseScope
    def resolve
      scope.where(user_id: user.id, entity_id: user.entity_id)
    end
  end

  # The questions about distributions (what needs attention, who is missing what): answered even where changes are switched off
  def index? = (user.entity&.permissions&.enable_jarvis? || false) && AiSelfGpUser.allowed?(user) && user.enable_funds

  def create? = index? && JarvisChanges.on?(user.entity)

  def show? = record.user_id == user.id && record.entity_id == user.entity_id && create?

  def options? = show?

  def confirm? = show?
end
