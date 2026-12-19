# frozen_string_literal: true

# Who may use Jarvis (voice), and which sessions are theirs. Every switch must be on; a refusal is silent in the UI
# (the panel is simply not drawn) and carries a plain message on a direct request.
#
#   1. CapHive's switch for the firm (Admin › Entities › Permissions, enable_jarvis)            — X1
#   2. AI client integration: CapHive switch, firm switch, allowed role (McpGovernance)         — X2, X3
#   3. A GP user acting as themselves (AiSelfGpUser: no "Login as", no investor persona, no RM) — X4, X6
# The Gemini key (X5) and the daily limit (E1) are checked by JarvisSessionsController after this gate, as they need
# an answer other than 403.
#
# @see openspec/changes/add-jarvis-voice-spike/design.md (card ② Gate and session)
class JarvisSessionPolicy < ApplicationPolicy
  NOT_AVAILABLE = "Jarvis is not available for your firm."
  NOT_FOR_YOU = "Jarvis is not available for your account."
  # add-jarvis-wow D70, X409/X410
  NOT_ON_STAGE = "Stage mode is for firms CapHive has allowed on stage."

  # Own firm and own user only (X7): a session id from anyone else is not found
  class Scope < BaseScope
    def resolve
      scope.where(entity_id: user.entity_id, user_id: user.id)
    end
  end

  # @return [Boolean] H1 — the panel is offered
  def new?
    refusal.nil?
  end

  # On the class: the start request. On a session: one more tool call or turn report for the user's own session (the gate
  # is asked again, so switching Jarvis off mid-sitting stops lookups)
  def create?
    new? && (record.is_a?(Class) || own?)
  end

  # add-jarvis-slow-brain: the browser posts what the user asked, to be sorted A / B / C. The same gate as a lookup: own session, switches on.
  def route?
    create?
  end

  # H3 — the gate is asked again on reconnect: a firm may switch Jarvis off mid-sitting
  def reconnect?
    new? && own?
  end

  # The "This page" pill: own session, gate open
  def page_scope?
    reconnect?
  end

  # add-jarvis-wow D70, X409/X410 — stage mode (full screen, demos): the normal gate plus CapHive's per-firm switch, so real
  # client data never reaches a stage by accident. Asked by the stage page and by a session started with surface "stage".
  def stage?
    new? && user.entity&.entity_setting&.jarvis_stage_allowed? == true
  end

  # add-jarvis-wow D73: the floating panel reports the page it moved to; same gate as a reconnect
  def page?
    reconnect?
  end

  # add-jarvis-slow-brain D48, H321 — typed mode without voice: the firm switched voice off and its front door has Jarvis (both / jarvis).
  # The session then needs no Gemini key and no token (the quick profile answers typed A/B; a why question offers the deep dive as ever).
  def typed_only?
    setting = user.entity&.entity_setting
    setting.present? && setting.jarvis_voice_enabled == false && %w[both jarvis].include?(setting.jarvis_front_door)
  end

  # A user can always end their own session, even after the gate has gone off
  def destroy?
    own?
  end

  # @return [String, nil] the message for a refused request, nil when the gate is open
  def refusal
    entity = user.entity
    # X1 — CapHive's Jarvis switch for the firm
    return NOT_AVAILABLE unless entity&.permissions&.enable_jarvis?

    # X2, X3 — the same switches and role list as /mcp, with the same words AI clients get today
    reason = McpGovernance.check(user: user, entity: entity)
    return McpGovernance::ERRORS.fetch(reason).last unless reason == :ok

    # X4, X6 — GP acting as themselves
    return NOT_FOR_YOU unless AiSelfGpUser.allowed?(user)

    nil
  end

  private

  def own?
    !record.is_a?(Class) && record.user_id == user.id && record.entity_id == user.entity_id
  end
end
