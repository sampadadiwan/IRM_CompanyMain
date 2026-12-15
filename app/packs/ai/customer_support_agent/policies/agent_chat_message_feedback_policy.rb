# frozen_string_literal: true

# Authorizes feedback actions on agent chat messages.
# FM users can only rate messages from their own chat sessions.
#
# @see AgentChatMessageFeedback
# @see SupportAgentChatFeedbacksController
class AgentChatMessageFeedbackPolicy < ApplicationPolicy
  # Support only for firms they are mapped to: the record's own firm is checked, as its id comes from the URL
  # @return [Boolean] true if the message belongs to the current user's session
  def update?
    support_for?(record) || record.agent_chat_message.agent_chat_session.analyst_id == user.id
  end

  # Support users can view feedback for their mapped entities
  def show?
    support_for?(record) || record.agent_chat_message.agent_chat_session.analyst_id == user.id
  end

  # Support users can re-test feedback items of their mapped entities
  def retest?
    support_for?(record)
  end

  class Scope < ApplicationPolicy::Scope
    # @return [ActiveRecord::Relation] feedbacks scoped to support user's mapped entities, or user's own entity
    def resolve
      if user.support?
        # Same firms as support_for?, so the list never shows a row that will not open
        scope.where(entity_id: CsFeedbackReviewPolicy.mapped_firm_ids(user))
      else
        scope.where(entity_id: user.entity_id)
      end
    end
  end
end
