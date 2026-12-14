# frozen_string_literal: true

# Authorizes access to customer support escalation records.
# Restricted to support users mapped to the escalation's entity
# via SupportClientMapping.
#
# @see CustomerSupportEscalationsController
# @see CustomerSupportEscalation
class CustomerSupportEscalationPolicy < ApplicationPolicy
  # @return [Boolean] true if user is support for the escalation's firm
  def show?
    support_for?(record)
  end

  # @return [Boolean] true if user is support for the escalation's firm
  def update?
    support_for?(record)
  end

  class Scope < ApplicationPolicy::Scope
    # Returns escalations scoped to the support user's assigned entities.
    #
    # @return [ActiveRecord::Relation] escalations for the user's mapped entities
    def resolve
      if user.support?
        # Same firms as support_for?, so the list never shows a row that will not open
        scope.where(entity_id: CsFeedbackReviewPolicy.mapped_firm_ids(user))
      else
        scope.none
      end
    end
  end
end
