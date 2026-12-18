# frozen_string_literal: true

# A proposal belongs to the person who made it (add-jarvis-outbox card ⑤, X217): nobody else can see, fetch the options of, send a
# code for or confirm it - another user of the same firm, and another firm, get "not found" (the scope never returns it).
# CapHive support signed in as a client may not make or confirm one (AiSelfGpUser, X222). Which DRAFTS may be in it is the
# draft policy's job (AgentOutboxMessagePolicy#approve?), asked per draft by AgentOutboxProposal.
class AgentOutboxApprovalPolicy < ApplicationPolicy
  class Scope < BaseScope
    def resolve
      scope.where(user_id: user.id, entity_id: user.entity_id)
    end
  end

  def create?
    AgentOutboxMessagePolicy.viewer?(user) && AiSelfGpUser.allowed?(user)
  end

  def show?
    owner? && create?
  end

  def options? = show?

  def send_code? = show?

  def confirm? = show?

  private

  def owner?
    record.user_id == user.id && record.entity_id == user.entity_id
  end
end
