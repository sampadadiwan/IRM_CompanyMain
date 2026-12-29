# frozen_string_literal: true

# A deep run is the asking user's own. Everyone else, in any firm, gets "not found" (the controller loads through policy_scope).
class JarvisDeepRunPolicy < ApplicationPolicy
  class Scope < BaseScope
    def resolve
      scope.where(entity_id: user.entity_id, user_id: user.id)
    end
  end

  def index? = user.present? && AiSelfGpUser.allowed?(user)

  def show? = own?

  def cancel? = own? && AiSelfGpUser.allowed?(user)

  def delivered? = own?

  private

  def own? = record.user_id == user.id && record.entity_id == user.entity_id
end
