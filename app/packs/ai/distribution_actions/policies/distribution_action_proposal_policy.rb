# frozen_string_literal: true

# Who may propose and confirm a change to a capital distribution through Jarvis:
#   Switch  enable_jarvis, the one switch for all of Jarvis (CapHive support)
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

  # @param entity [Entity, nil]
  def self.switched_on?(entity)
    permissions = entity&.permissions
    permissions.present? && permissions.enable_jarvis?
  end

  def create? = self.class.switched_on?(user.entity) && AiSelfGpUser.allowed?(user) && user.enable_funds

  def show? = record.user_id == user.id && record.entity_id == user.entity_id && create?

  def options? = show?

  def confirm? = show?
end
