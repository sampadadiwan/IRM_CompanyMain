# frozen_string_literal: true

# Authorizes access to the CS Feedback Review Dashboard.
# Restricted to support users (Caphive internal team) who can view
# and action feedback items and escalations across all entities.
#
# @see CsFeedbackReviewsController
# @see AgentChatMessageFeedback
class CsFeedbackReviewPolicy < ApplicationPolicy
  # The firms whose reviews and escalations a support user sees: an enabled, unexpired mapping, and the firm
  # allows support. The same test as ApplicationPolicy#support_mapped_to_firms?, for lists.
  #
  # @param user [User]
  # @return [Array<Integer>] entity ids
  def self.mapped_firm_ids(user)
    SupportClientMapping.joins(:entity)
                        .where(user_id: user.id, enabled: true)
                        .where("support_client_mappings.end_date IS NULL OR support_client_mappings.end_date >= ?", Time.zone.today)
                        .merge(Entity.where_permissions(:enable_support))
                        # Entity sorts by name by default; MySQL refuses that sort with DISTINCT
                        .unscope(:order).distinct.pluck(:entity_id)
  end

  # @return [Boolean] true if user is a support team member
  def index?
    support?
  end

  # @return [Boolean] true if user is a support team member
  def show?
    support?
  end

  # @return [Boolean] true if user is a support team member
  def update?
    support?
  end

  # @return [Boolean] true if user is a support team member
  def retest?
    support?
  end

  class Scope < ApplicationPolicy::Scope
    # Returns feedback records scoped to the support user's assigned entities.
    # Support users only see entities they are mapped to via SupportClientMapping.
    #
    # @return [ActiveRecord::Relation] feedback records for the user's mapped entities
    def resolve
      if user.support?
        scope.where(entity_id: CsFeedbackReviewPolicy.mapped_firm_ids(user))
      else
        scope.none
      end
    end
  end
end
