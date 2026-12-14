# Tasks

> **Depends on:** `integration-connections` phases 1–3 complete and green.
>
> **Phase gate:** each numbered group is a phase ending with (a) UI review where screens change,
> (b) the N+1 check under Prosopite, and (c) a green run of the phase's features. Don't start the
> next phase until all three pass. IDs come from [business-rules.md](business-rules.md); every
> scenario carries `# <ID> — <path>`, and code branches name their IDs.

## 1. Capture foundation (connector-neutral, proven with the Test messenger)

- [x] 1.1 Migration: `integration_connections.inbound_account_key` + index `[provider, inbound_account_key]`;
      update both schema files; rake `integrations:backfill_inbound_account_key` (dry run, then
      `EXECUTE=1`). Verify with `rvm 4.0.6 do bin/rails runner` on a seeded Slack connection. (LLD Schema Detail)
- [x] 1.2 Capture members on `IntegrationProvider`, plus `InboundRequest`, `CaptureResult` and
      `InboundInvalid`. (LLD Method Contracts)
- [x] 1.3 `IntegrationInboundController#create` + route; `IntegrationInboundRateLimit`; the
      `verify_authorized` exclusion with its written reason. (IDs X1, X2, X14)
- [x] 1.4 `IntegrationCaptureConnectionFinder`. (IDs E7, X3–X7)
- [x] 1.5 `IntegrationSenderMatcher` on `IntegrationRecordLink` (local `User`). (IDs H5, E1, X8–X10)
- [x] 1.6 `IntegrationCaptureKinds` + `NoteCapture`. (IDs E3–E6, E10, E11)
- [x] 1.7 `IntegrationOwnerPicker`. (IDs H2, X11, X12)
- [x] 1.8 `IntegrationCaptureFiler`: save once, edited-since, policy as user, link, run
      (kind `capture`, trigger `inbound`). (IDs H1, H3, E2, E8)
- [x] 1.9 Capture tab: `#capture` action, `configure_capture?`, `_capture` pane (`.ios-toggle`,
      not-ready message, greyed Task/Event), security event kinds `integration.capture_on` / `_off`.
      (IDs H4, E9, X13)
- [x] 1.10 `features/support/integrations/test_messenger_provider.rb` (`@integrations_test_messenger`);
      write `features/integrations/inbound_capture.feature` (H1–H5, E1–E11, X1–X4, X6–X9, X14) and
      `features/security/integrations_capture.feature` (X5, X10–X13).
- [ ] 1.11 UI review: Capture tab beside `funds/_owner_fund_details`.
- [x] 1.12 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/integrations/inbound_capture.feature features/security/integrations_capture.feature`;
      fix this change's N+1s.
- [x] 1.13 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/integrations/inbound_capture.feature features/security/integrations_capture.feature`
      green before phase 2.

## 2. Slack shortcut and command

- [x] 2.1 `SlackProvider`: request scopes `incoming-webhook,commands,users:read,users:read.email`;
      store `granted_scopes` and `inbound_account_key` (team id) on connect and reconnect;
      `capture_ready?`. (IDs H10, X15)
- [x] 2.2 `verify_inbound!` (v0 HMAC, 300 s) and `parse_inbound` for slash commands,
      `message_action`, `block_suggestion` and `view_submission`. (IDs X16)
- [x] 2.3 `SlackClient#users_info`, `#views_open` with 1.0 s / 1.2 s timeouts; a 24h
      display-name cache. (LLD External Integrations)
- [x] 2.4 `SlackTextConverter` (mentions, channels, links, formatting, attachment count). (IDs E13, E14)
- [x] 2.5 `SlackCaptureViews` (form, options, saved view, already-saved notice) and `render`.
      (IDs H6, H7, E12)
- [x] 2.6 `/caphive` parsing: help, `note <investor>: <text>`, exact / several / none, no colon.
      (IDs H8, H9, E15–E18, X17)
- [x] 2.7 Reconnect banner on the Capture tab for not-ready connections.
- [x] 2.8 `docs/modules/integrations/slack_app_manifest.md`: the app manifest (scopes, command,
      shortcut, URLs) for each region.
- [x] 2.9 Write `features/integrations/slack_capture.feature` (H6–H10, E12–E18, X15, X17); add X16
      to `features/security/integrations_capture.feature`.
- [ ] 2.10 UI review: Capture tab reconnect banner; Slack modal checked in a test workspace.
- [x] 2.11 N+1 check under Prosopite for `slack_capture.feature`.
- [x] 2.12 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/integrations/ features/security/integrations_capture.feature` green.

## 3. Whole-change checks

- [x] 3.1 Coverage: every H/E/X ID in business-rules.md has exactly one `# <ID> —` scenario, and vice versa.
- [ ] 3.2 Security checklist: all 24 rows of design.md's Security table implemented and tested
      (or N/A still holds); Brakeman and bundler-audit clean.
- [x] 3.3 Post-deploy steps: write `post_deploy_steps/slack-capture.md` from design.md; run
      `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [x] 3.4 (Built in this change instead, with M1 — business rules § 3) Follow-up recorded: propose `slack-capture-tasks-events` (`TaskCapture`, `EventCapture`,
      "Save as" field, `/caphive task|event`) from design.md *Extending*.
- [ ] 3.5 (QA, not the apply agent) Run qa-checklist.md on staging and record the sign-off.
