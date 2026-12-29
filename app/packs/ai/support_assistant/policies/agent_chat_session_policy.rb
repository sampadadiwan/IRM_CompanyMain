# frozen_string_literal: true

# Who may open one Support Assistant conversation from its link, or download it as a PDF.
#
#   H47 — its own user, always (while the Support Assistant is on for them)
#   H48 — a colleague in the same firm, with the Support Assistant on, who can open every record the conversation
#         links to and the page it was asked from (SupportAssistantSharedRecords): the answers were worked out
#         with the asker's access, so they show nothing the colleague could not open themselves
#   X75 — a colleague missing any one of those records: refused, the whole conversation
#   X76 — anyone in another firm: refused (SupportAgentPolicy#support_assistant? is this firm's agent only)
#   E60 — a deleted conversation (H49): refused for everyone, its own user included
#
# Read-only: no one asks in another person's conversation (the window only ever continues the user's own).
#
# @see openspec/changes/add-support-assistant/business-rules.md (H47, H48, X75, X76, E60)
class AgentChatSessionPolicy < ApplicationPolicy
  def show?
    return false if record.deleted?
    # The same gate as asking: this firm's Support Assistant, on for this user (X76 included)
    return false unless SupportAgentPolicy.new(user, record.support_agent).support_assistant?
    return true if record.owned_by?(user)
    # "Login as" — support's conversations are never shown to the client's firm, nor the firm's to support
    return false if record.support_user_id.present? || user.support_user_id.present?

    SupportAssistantSharedRecords.new(record).all_viewable_by?(user)
  end
end
