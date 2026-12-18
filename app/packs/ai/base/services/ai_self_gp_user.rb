# frozen_string_literal: true

# "A GP user acting as themselves": the rule the Support Assistant and Jarvis share, so the two can never drift
# apart (openspec/changes/add-jarvis-voice-spike, design D3). Moved out of SupportAgentPolicy#support_assistant?
# with no change in behaviour.
module AiSelfGpUser
  module_function

  # @param user [User]
  # @return [Boolean] false for CapHive support signed in as a client (X7 / Jarvis X4), an investor persona or an RM
  #   (X64 / Jarvis X6)
  def allowed?(user)
    # X7 — support using "Login as" never gets it: the window would open the client's own conversations, use
    # up their daily questions and save support's questions as theirs. H41 — support's own login in the firm
    # is let through: its conversations and its count are its own, and the lookups run as that login
    return false if user.support_user_id.present?
    # X64 — the GP team's assistant only: an investor persona or an RM is scoped to other firms' funds
    # (FundBasePolicy for_investor / for_rm), so it is refused here as the window already hides it
    # (SupportAssistantWindowHelper) — a direct post, the job and WhatsApp included
    return false if user.curr_role_investor? || user.has_cached_role?(:rm)

    true
  end
end
