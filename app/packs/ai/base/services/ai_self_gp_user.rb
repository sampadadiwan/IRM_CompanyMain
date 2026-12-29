# frozen_string_literal: true

# "A GP user acting as themselves": the rule for Jarvis, the agent outbox and approvals
# (openspec/changes/add-jarvis-voice-spike, design D3). The Support Assistant no longer uses it: support may ask it
# questions under "Login as" (SupportAgentPolicy#support_assistant?), but still never act as the client.
module AiSelfGpUser
  module_function

  # @param user [User]
  # @return [Boolean] false for CapHive support signed in as a client (X7 / Jarvis X4), an investor persona or an RM
  #   (X64 / Jarvis X6)
  def allowed?(user)
    # Jarvis X4 — support using "Login as" never acts as the client. H41 — support's own login in the firm is let
    # through: what it does is its own
    return false if user.support_user_id.present?
    # X64 — the GP team's assistant only: an investor persona or an RM is scoped to other firms' funds
    # (FundBasePolicy for_investor / for_rm)
    return false if user.curr_role_investor? || user.has_cached_role?(:rm)

    true
  end
end
