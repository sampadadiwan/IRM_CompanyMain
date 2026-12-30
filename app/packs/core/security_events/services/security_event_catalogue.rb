# frozen_string_literal: true

# The fixed list of security event kinds (OWASP 2026-11 M11, design card ② and ③).
#
# A frozen constant, not configuration: a firm must not be able to mute its own watch, and a kind can't be
# invented at runtime. Each kind names
#   category    — its group, for the screen's filter and cards (sign_in, two_factor, account, access,
#                 support, credential, data)
#   label       — the plain-words name shown on the Security Events screen and in the spreadsheets
#   detail_keys — the only `details` keys that may be stored. Anything else a caller passes is dropped, so a
#                 hook can't leak a token or a code by passing params (E36, X5)
#   alert       — true when the kind can raise an admin alert (SecurityEventAlert decides the rest, D8)
#
# Unknown kinds are a programming error: SecurityEvents.record logs and drops them, never raises (E35).
module SecurityEventCatalogue
  CATEGORIES = {
    "sign_in" => { label: "Sign-in", icon: "ti-login" },
    "two_factor" => { label: "Two-factor", icon: "ti-shield-lock" },
    "account" => { label: "Account", icon: "ti-user-cog" },
    "access" => { label: "Access", icon: "ti-key" },
    "support" => { label: "Support access", icon: "ti-headset" },
    "credential" => { label: "Credentials", icon: "ti-plug" },
    "data" => { label: "Data export", icon: "ti-download" }
  }.freeze

  # The closed list of doors — how the person reached CapHive (design "Door")
  DOORS = {
    "web_password" => "Website",
    "two_factor" => "Website + code",
    "magic_link" => "Sign-in link",
    "password_reset" => "Password reset",
    "mobile" => "Mobile app",
    "api" => "API sign-in",
    "cross_region" => "Region switch",
    "mobile_handoff" => "App to website",
    "mail_addin" => "Mail add-in",
    "oauth" => "Connected app",
    "admin" => "Admin console",
    "system" => "System"
  }.freeze

  KINDS = {
    # ── Sign-in (S1a–S3) ──
    "sign_in.succeeded" => { category: "sign_in", label: "Signed in", detail_keys: %w[origin] },
    "sign_in.failed" => { category: "sign_in", label: "Sign-in failed", detail_keys: %w[reason] },
    # ── Two-factor (T1–T4) ──
    "two_factor.code_failed" => { category: "two_factor", label: "Wrong two-factor code", detail_keys: %w[attempt challenge_ended] },
    "two_factor.enabled" => { category: "two_factor", label: "Two-factor switched on", detail_keys: %w[from to] },
    "two_factor.disabled" => { category: "two_factor", label: "Two-factor switched off", detail_keys: %w[from to] },
    "two_factor.method_set" => { category: "two_factor", label: "Two-factor method set", detail_keys: %w[mode] },
    "two_factor.method_reset" => { category: "two_factor", label: "Two-factor method reset", detail_keys: %w[from] },
    # ── Account (A1–A6) ──
    "password.changed" => { category: "account", label: "Password changed", detail_keys: [] },
    "password.reset_requested" => { category: "account", label: "Password reset requested", detail_keys: [] },
    "phone.changed" => { category: "account", label: "Phone number changed", detail_keys: %w[from to] },
    "account.locked" => { category: "account", label: "Account locked", detail_keys: %w[reason] },
    "account.unlocked" => { category: "account", label: "Account unlocked", detail_keys: [] },
    "account.deactivated" => { category: "account", label: "Account deactivated", detail_keys: [] },
    "account.reactivated" => { category: "account", label: "Account reactivated", detail_keys: [] },
    "firm.deactivated" => { category: "account", label: "Firm deactivated", detail_keys: %w[name] },
    # ── Access (R1–R2) ──
    "role.granted" => { category: "access", label: "Role granted", detail_keys: %w[role resource_type resource_id], alert: true },
    "role.revoked" => { category: "access", label: "Role revoked", detail_keys: %w[role resource_type resource_id], alert: true },
    # Advisor LP onboarding (openspec/changes/advisor-lp-onboarding, Security item 20): the Onboard permission on a fund, opportunity, deal or sale
    "onboard.granted" => { category: "access", label: "Onboard given on a fund, opportunity, deal or sale", detail_keys: %w[fund opportunity deal secondary_sale] },
    "onboard.removed" => { category: "access", label: "Onboard removed from a fund, opportunity, deal or sale", detail_keys: %w[fund opportunity deal secondary_sale] },
    "onboard.refused" => { category: "access", label: "Onboarding refused", detail_keys: %w[fund opportunity deal secondary_sale] },
    "support_access.enabled" => { category: "access", label: "Support access switched on", detail_keys: %w[from to scope], alert: true },
    "support_access.disabled" => { category: "access", label: "Support access switched off", detail_keys: %w[from to scope], alert: true },
    # US SPV eligibility (openspec/changes/us-spv-investor-onboarding, Security item 20): the fund's decision on a declaration
    "eligibility.accepted" => { category: "access", label: "Eligibility accepted", detail_keys: %w[kyc_id declaration_id] },
    "eligibility.rejected" => { category: "access", label: "Eligibility rejected", detail_keys: %w[kyc_id declaration_id] },
    # ── Support access (P1–P3) ──
    "support.signed_in_as" => { category: "support", label: "Support signed in as", detail_keys: %w[via], alert: true },
    "support.session_ended" => { category: "support", label: "Support session ended", detail_keys: [] },
    "support.firm_switched" => { category: "support", label: "Support switched into the firm", detail_keys: %w[mapping_id], alert: true },
    "support.switched_back" => { category: "support", label: "Support switched back", detail_keys: %w[mapping_id] },
    # ── Credentials (K1–K3) ──
    "api_token.created" => { category: "credential", label: "API key created", detail_keys: %w[name] },
    "api_token.revoked" => { category: "credential", label: "API key revoked", detail_keys: %w[name] },
    "mobile_device.revoked" => { category: "credential", label: "Phone signed out", detail_keys: %w[name reason] },
    # add-jarvis-outbox H214/H215: a passkey (fingerprint or face confirmation) added to or removed from an account
    "passkey.added" => { category: "credential", label: "Passkey added", detail_keys: %w[nickname] },
    "passkey.removed" => { category: "credential", label: "Passkey removed", detail_keys: %w[nickname] },
    # Passkey sudo window (docs/security/passkey_sudo_window.md): an approve/delete held for a passkey, a window opened, or ended early
    "passkey.sudo_required" => { category: "credential", label: "Passkey asked for an approve or delete", detail_keys: %w[what] },
    "passkey.sudo_started" => { category: "credential", label: "Passkey confirmation started", detail_keys: %w[nickname] },
    "passkey.sudo_ended" => { category: "credential", label: "Passkey confirmation ended", detail_keys: %w[nickname] },
    "connected_app.authorised" => { category: "credential", label: "Connected app authorised", detail_keys: %w[app scopes] },
    # CKYC 2.0: a fund's hosted CKYC connection created, its service or API secret replaced, or CKYC switched on
    # (openspec/changes/archive/2026-12-24-ckyc-2-0-digio, Security item 20)
    "ckyc_connection.changed" => { category: "credential", label: "CKYC connection changed", detail_keys: %w[change environment entity] },
    # A fund's CVL KRA login created, changed or deleted (openspec/changes/archive/2026-12-24-kra-direct-cvl, Security item 20)
    "kra_connection.changed" => { category: "credential", label: "KRA connection changed", detail_keys: %w[change environment entity] },
    # Integrations (openspec/changes/integration-connections, design Security item 20)
    "integration.connected" => { category: "credential", label: "Integration connected", detail_keys: %w[system account simulated via], alert: true },
    "integration.reconnected" => { category: "credential", label: "Integration reconnected", detail_keys: %w[system account] },
    "integration.disconnected" => { category: "credential", label: "Integration disconnected", detail_keys: %w[system account], alert: true },
    # integration-webhook-out H4 — a webhook endpoint's signing secret replaced
    "integration.secret_rotated" => { category: "credential", label: "Webhook signing secret rotated", detail_keys: %w[system account], alert: true },
    "integration.investor_details_on" => { category: "credential", label: "Investor details sent to an integration", detail_keys: %w[system account], alert: true },
    "integration.capture_on" => { category: "credential", label: "Integration capture switched on", detail_keys: %w[system account], alert: true },
    "integration.capture_off" => { category: "credential", label: "Integration capture switched off", detail_keys: %w[system account] },
    "integration.investor_details_off" => { category: "credential", label: "Investor details no longer sent to an integration", detail_keys: %w[system account] },
    # Jarvis voice spike: CapHive support switched Jarvis on for a firm (openspec/changes/add-jarvis-voice-spike, E17)
    "jarvis_enabled" => { category: "credential", label: "Jarvis switched on", detail_keys: %w[entity], alert: true },
    # add-jarvis-wow D70, E424: CapHive support allowed or stopped full-screen "stage" Jarvis for a firm (real client data must not be shown on stage)
    "jarvis_stage_allowed" => { category: "credential", label: "Jarvis stage mode changed", detail_keys: %w[entity allowed] },
    # JarvisChanges: CapHive support let Jarvis make changes for a firm, or stopped it
    "jarvis_changes_allowed" => { category: "credential", label: "Jarvis making changes switched on or off", detail_keys: %w[entity allowed] },
    # debt-fund-management X30: a company admin switched one of the loan agents (e.g. Loan Setup) on or off for the firm
    "loan_agent_on" => { category: "credential", label: "Loan agent switched on", detail_keys: %w[name] },
    "loan_agent_off" => { category: "credential", label: "Loan agent switched off", detail_keys: %w[name] },
    # slack-firm-owned-app — the firm's own Slack app: its keys saved, its secrets replaced, the app removed
    "integration.slack_app_saved" => { category: "credential", label: "Slack app details saved", detail_keys: %w[system account], alert: true },
    "integration.slack_app_secrets_replaced" => { category: "credential", label: "Slack app secrets replaced", detail_keys: %w[system account] },
    "integration.slack_app_removed" => { category: "credential", label: "Slack app removed", detail_keys: %w[system account], alert: true },
    # ── Data (D1–D4) ──
    "data.exported" => { category: "data", label: "Data exported", detail_keys: %w[what name] }
  }.freeze

  # "What to do" — the per-row popup on the Security Events screen (user requests 2026-11-09: a suggestion per row
  # instead of one general help line, shown in a styled info popup). Each kind has two plain-words parts:
  #   normal — when this event is expected (the popup's green "When this is normal" card)
  #   act    — what to do if it wasn't expected (the amber card); nil means nothing to check (a grey card)
  # A kind whose failed rows need other words has a :failure entry of the same shape.
  SUPPORT_REPORT = "write to support@caphive.com"
  CONFIRM_WITH_PERSON = "Check with the person that it was them. If it wasn't, reset their password and their " \
                        "two-factor method on their user page, and #{SUPPORT_REPORT}.".freeze
  SUPPORT_VISIT = {
    normal: "CapHive support visiting your firm's account, usually because your firm asked for help.",
    act: "If nobody in your firm asked for help, #{SUPPORT_REPORT}."
  }.freeze
  ADVICE = {
    # ── Sign-in ──
    "sign_in.succeeded" => { normal: "Expected whenever the person signs in.",
                             act: "If they didn't sign in at this time, deactivate them on their user page and " \
                                  "#{SUPPORT_REPORT}." },
    "sign_in.failed" => { normal: "One or two failed sign-ins are usually a typo.",
                          act: "Many for one account, or from an IP you don't recognise, may be someone guessing. " \
                               "Ask the person, ask them to change their password, and filter by the IP to see " \
                               "every account it tried." },
    # ── Two-factor ──
    "two_factor.code_failed" => { normal: "One wrong two-factor code is usually a typo.",
                                  act: "Several in a row mean someone may have the password: ask the person to " \
                                       "change it." },
    "two_factor.enabled" => { normal: "Good: the account now asks for a second step at sign-in.", act: nil },
    "two_factor.disabled" => { normal: "Expected only when the person chose to turn two-factor off.",
                               act: CONFIRM_WITH_PERSON },
    "two_factor.method_set" => { normal: "Expected when the person sets up or changes their two-factor method.",
                                 act: CONFIRM_WITH_PERSON },
    "two_factor.method_reset" => { normal: "Expected when the person lost their phone and asked an admin or " \
                                           "CapHive support to reset their method.",
                                   act: CONFIRM_WITH_PERSON },
    # ── Account ──
    "password.changed" => { normal: "Expected when the person changes or resets their password.",
                            act: CONFIRM_WITH_PERSON },
    "password.reset_requested" => { normal: "Expected when the person forgot their password.",
                                    act: "Many requests they didn't make mean someone is trying their account: " \
                                         "#{SUPPORT_REPORT}." },
    "phone.changed" => { normal: "Expected when the person changed their number. Two-factor codes now go to the " \
                                 "new number.",
                         act: CONFIRM_WITH_PERSON },
    "account.locked" => { normal: "The account locks after 6 wrong passwords in a row.",
                          act: "If the person didn't try to sign in, someone else may have: ask them to reset " \
                               "their password." },
    "account.unlocked" => { normal: "The person can sign in again.", act: nil },
    "account.deactivated" => { normal: "Expected when someone leaves or no longer needs access.",
                               act: "If it wasn't intended, reactivate the person on their user page." },
    "account.reactivated" => { normal: "Expected when someone needs access again.",
                               act: "If they shouldn't have access, deactivate them on their user page." },
    "firm.deactivated" => { normal: "Expected only when the firm stops using CapHive.",
                            act: "If it wasn't intended, #{SUPPORT_REPORT}." },
    # ── Access ──
    "role.granted" => { normal: "Expected when someone in your firm gives this access.",
                        act: "If nobody meant to, remove the role on the person's user page and " \
                             "#{SUPPORT_REPORT}." },
    "role.revoked" => { normal: "Expected when someone in your firm removes this access.",
                        act: "If nobody meant to, give the role back on the person's user page." },
    "onboard.granted" => { normal: "Expected when your firm lets an advisor from another firm onboard LPs into this fund, opportunity, deal or sale.",
                           act: "If nobody meant to, remove the advisor on its Onboarding Partners screen." },
    "onboard.removed" => { normal: "Expected when your firm stops letting an advisor onboard into this fund, opportunity, deal or sale. LPs already onboarded stay with the advisor.",
                           act: "If nobody meant to, give Onboard again on its Onboarding Partners screen." },
    "eligibility.accepted" => { normal: "A KYC approver accepted an investor's US eligibility declaration, so the investor can be sent SPV documents to sign.",
                                act: "If the evidence was not checked, reject a new declaration on the KYC to stop further documents." },
    "eligibility.rejected" => { normal: "A KYC approver rejected an investor's US eligibility declaration. No SPV documents go out to them until a new one is accepted.",
                                act: nil },
    "onboard.refused" => { normal: "An advisor tried to onboard into a fund, opportunity, deal or sale they no longer hold Onboard on, or typed a wrong one.",
                           act: "Several in a row for one the advisor never had may be someone trying others: check with the advisor, and remove their Onboard if unsure." },
    "support_access.enabled" => { normal: "Expected when your firm asks CapHive support for help with this " \
                                          "person's account.",
                                  act: "If nobody asked, switch support access off on the person's user page." },
    "support_access.disabled" => { normal: "CapHive support can no longer sign in as this person. Switch it back " \
                                           "on if you still need their help.",
                                   act: nil },
    # ── Support ──
    "support.signed_in_as" => SUPPORT_VISIT,
    "support.session_ended" => SUPPORT_VISIT,
    "support.firm_switched" => SUPPORT_VISIT,
    "support.switched_back" => SUPPORT_VISIT,
    # ── Credentials and data ──
    "api_token.created" => { normal: "Expected when the person sets up a script or an integration.",
                             act: "If they don't need it, revoke the key on their API tokens page." },
    "api_token.revoked" => { normal: "The key no longer works.", act: nil },
    "mobile_device.revoked" => { normal: "The phone is signed out of the CapHive app.", act: nil },
    "passkey.added" => { normal: "Expected when the person sets up fingerprint or face confirmation for approving messages.",
                         act: "If they didn't, remove the passkey in My profile and #{SUPPORT_REPORT}." },
    "passkey.removed" => { normal: "The passkey no longer confirms approvals. The person can still confirm with a code.", act: nil },
    "passkey.sudo_required" => { normal: "Expected: the person clicked approve or delete and was asked to confirm with their passkey first. Nothing was changed.", act: nil },
    "passkey.sudo_started" => { normal: "Expected: the person confirmed with their passkey and can approve and delete for the next 10 minutes.",
                                act: "If they didn't, remove the passkey in My profile and #{SUPPORT_REPORT}." },
    "passkey.sudo_ended" => { normal: "Expected: the person ended the 10-minute confirmation early.", act: nil },
    "connected_app.authorised" => { normal: "Expected when the person connects an app, such as an AI assistant.",
                                    act: "If they didn't mean to, ask them to sign out of it and " \
                                         "#{SUPPORT_REPORT}." },
    "ckyc_connection.changed" => { normal: "Expected when CapHive support sets up or changes the firm's CKYC registry connection (such as its signing key), or switches CKYC on.",
                                   act: "If nobody meant to, #{SUPPORT_REPORT}." },
    "kra_connection.changed" => { normal: "Expected when CapHive support sets up, changes or removes the firm's login at the KRA.",
                                  act: "If nobody meant to, #{SUPPORT_REPORT}." },
    "integration.connected" => { normal: "Expected when a company admin connects the firm to another system, such as Slack.",
                                 act: "If nobody meant to, disconnect it in Settings › Integrations and #{SUPPORT_REPORT}." },
    "integration.reconnected" => { normal: "Expected after the other system refused access and an admin signed in again.", act: nil },
    "integration.secret_rotated" => { normal: "Expected when a company admin issues a new signing secret for a webhook endpoint. The old one stops working after 24 hours.",
                                      act: "If nobody meant to, rotate it again in Settings › Integrations and #{SUPPORT_REPORT}." },
    "integration.disconnected" => { normal: "Expected when an admin removes a connection. CapHive deleted its stored access.",
                                    act: "If nobody meant to, connect it again in Settings › Integrations." },
    "integration.investor_details_on" => { normal: "Expected when a company admin chooses to include investor names and amounts in a channel's messages.",
                                           act: "If that channel is wider than intended, switch it off on the connection's Events tab." },
    "integration.capture_on" => { normal: "Expected when a company admin lets people save messages from another system (Slack) into CapHive.",
                                  act: "If nobody meant to, switch it off on the connection's Events tab." },
    "integration.capture_off" => { normal: "Expected when an admin stops saving from another system.", act: nil },
    "integration.investor_details_off" => { normal: "Expected when an admin stops investor names and amounts going to a channel.", act: nil },
    "jarvis_enabled" => { normal: "Expected when CapHive support switches Jarvis (voice questions on the dashboard) on for your firm, usually because your firm asked for it.",
                          act: "If nobody in your firm asked for it, #{SUPPORT_REPORT}." },
    "jarvis_stage_allowed" => { normal: "Expected when CapHive support allows (or stops) full-screen Jarvis demos for your firm, usually a demo firm.",
                                act: "If your firm holds real client data and nobody asked for stage mode, #{SUPPORT_REPORT}." },
    "jarvis_changes_allowed" => { normal: "Expected when CapHive support lets Jarvis make changes for your firm, or stops it, usually because your firm asked.",
                                  act: "If nobody in your firm asked for it, #{SUPPORT_REPORT}." },
    "loan_agent_on" => { normal: "Expected when a company admin switches a loan agent on under AI Agents, so your team can use AI on the loan screens.",
                         act: "If your firm doesn’t want loan text sent to an AI provider, switch the agent off under AI Agents." },
    "loan_agent_off" => { normal: "Expected when a company admin switches a loan agent off. The loan screens work without it.", act: nil },
    "integration.slack_app_saved" => { normal: "Expected when a company admin sets up the firm's own Slack app in CapHive.",
                                       act: "If nobody meant to, remove it on Settings › Integrations › Your Slack app and #{SUPPORT_REPORT}." },
    "integration.slack_app_secrets_replaced" => { normal: "Expected when a company admin pastes new secrets from the firm's Slack app.",
                                                  act: "If nobody meant to, reset the secrets in Slack and paste them again on Your Slack app." },
    "integration.slack_app_removed" => { normal: "Expected when a company admin removes the firm's Slack app. Its Slack channels were disconnected.",
                                         act: "If nobody meant to, set the Slack app up again and reconnect its channels." },
    "data.exported" => { normal: "Expected when the person downloads reports or data.",
                         act: "If they weren't expected to download this, ask them why and #{SUPPORT_REPORT}." }
  }.freeze
  # For a kind with no wording of its own
  DEFAULT_ADVICE = { normal: "Expected when someone in your firm did this.",
                     act: "If it wasn't expected, #{SUPPORT_REPORT}." }.freeze

  # A stored detail value is short text: a name, a reason, a role — never a document
  MAX_DETAIL_LENGTH = 200

  module_function

  # @param kind [String]
  # @return [Hash] the kind's entry
  # @raise [KeyError] for a kind that is not in the catalogue (E35)
  def fetch(kind)
    KINDS.fetch(kind.to_s)
  end

  def kinds
    KINDS.keys
  end

  def label(kind)
    KINDS.dig(kind.to_s, :label) || kind.to_s
  end

  # The "What to do" popup's two parts for a row: the kind's :failure wording on a failed row when it has one, else
  # the kind's own, else the default
  # @param kind [String]
  # @param failure [Boolean] the row's outcome
  # @return [Hash{Symbol=>String,nil}] normal:, act: (nil act = nothing to check)
  def advice(kind, failure: false)
    # The kind's wording (none for an unknown kind)
    entry = ADVICE[kind.to_s]
    return DEFAULT_ADVICE if entry.nil?

    # A failed row uses its own wording only where the kind has one
    (failure && entry[:failure]) || entry.slice(:normal, :act)
  end

  def category_label(category)
    CATEGORIES.dig(category.to_s, :label) || category.to_s
  end

  def door_label(door)
    DOORS[door.to_s] || door.to_s.humanize
  end

  # E36 — keeps only the kind's allowlisted keys, each value cut to short text. Booleans and integers stay
  # as they are (attempt numbers, challenge_ended), everything else becomes a string.
  # @return [Hash{String=>Object}]
  def slice_details(kind, details)
    # The allowlist for this kind; a kind with none stores nothing
    allowed = fetch(kind)[:detail_keys]
    (details || {}).to_h.stringify_keys.slice(*allowed).each_with_object({}) do |(key, value), out|
      # Skip empty values, so a row never carries "role": ""
      next if value.nil? || value == ""

      out[key] = case value
                 when true, false, Integer then value
                 else value.to_s.truncate(MAX_DETAIL_LENGTH)
                 end
    end
  end
end
