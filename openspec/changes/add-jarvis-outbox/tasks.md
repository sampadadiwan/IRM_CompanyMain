# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist;
> (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in this change's code;
> (c) run the phase's Cucumber features green. Do not start the next phase until all three pass.
>
> IDs come from [business-rules.md](business-rules.md) (H201–H222, E201–E281, X201–X233). Every scenario carries a
> `# <ID> — …` comment; code comments name the IDs of the paths they implement. No LLM is ever called (Phase 0 WebMock
> token stub, text harness); no real email (`:test` delivery; WhatsApp forced off in test); passkeys via
> `WebAuthn::FakeClient` / Playwright virtual authenticator. Test runs: `cmd & p=$!; wait $p`, never a pgrep loop;
> Redis up on 6379; `TEST_ENV_NUMBER=$RANDOM` on every run; `rvm 4.0.6 do` for Rails commands; never commit.
> Phase 0 and Phase 1 Jarvis features must stay green in every phase. The new pack folder `app/packs/ai/agent_outbox/`
> needs a web server and Sidekiq restart before it autoloads — say so in the hand-over.
>
> **Sizes** (for a Sonnet builder, one person-day ≈ one session): 1 ≈ 4 d · 2 ≈ 5 d · 3 ≈ 4 d · 4 ≈ 6 d · 5 ≈ 2 d · 6 ≈ 5 d · 7 ≈ 2 d (≈ 28 d, the roadmap's 4–5 weeks).
>
> **Before phase 6:** `add-jarvis-voice-spike` and `add-jarvis-console` are archived (design R19) and Phase 1's Jarvis read tools exist.

## 1. Outbox record, kinds and drafting (≈ 4 days)

- [x] 1.1 Migrations for `agent_outbox_messages`, `agent_outbox_approvals`, `webauthn_credentials`, `users.webauthn_id`, `entity_settings.outbox_*_per_day` exactly as lld.md › Schema Detail; update `schema.rb` and `schema_test.rb`. Verify: `rvm 4.0.6 do bin/rails db:migrate` then `db:rollback STEP=5` and migrate again succeed; `SHOW INDEX` lists the unique open-slot index.
- [x] 1.2 Append `enable_agent_outbox` to the `EntityEnabled` permissions list; `EntitySetting` validations 1..1000; super-admin-only params in `Admin::EntitiesController` and the admin form (design D37). Verify: rails runner — `entity.permissions.set(:enable_agent_outbox)` round-trips and older flags keep their bits; a company-admin param is dropped.
- [x] 1.3 `AgentOutboxMessage` with `TRANSITIONS`, `transition!`, `open_slot`, `expired?`, scopes, `Trackable` (lld.md › Method Contracts; design Lifecycles). Verify: rails runner — `pending → sent` raises `BadTransition`; `discard` sets `open_slot` nil.
- [x] 1.4 `AgentOutboxKinds` for `capital_call_reminder` and `kyc_reminder` with batched eligibility (lld.md › Algorithms › Eligibility). Refactor `CapitalRemittance#notification_blocked_reasons` to read shared reason constants (no behaviour change). Verify: rails runner over Call 4 with each E205–E210 condition — batched and single answers match.
- [x] 1.5 `AgentOutboxNoteFilter`, `AgentOutboxFingerprint`, `AgentOutboxLimits` (design D27, D28, D37; lld.md › Algorithms). Verify: rails runner — "₹62 lakh" refused, "1st week, Dec 6" accepted; fingerprint stable across two runs and changes when the note changes.
- [x] 1.6 `AgentOutboxDraft.call` (card ②): allowance lock, `policy_scope`, ≤ 50, eligibility, permission per record, insert with batch ref, skips with reasons and refusal sentences from proposal.md › Behavior Rules. Verify: rails runner as Meera for Call 4 — 7 drafted, second run 0 drafted / 7 `already_drafted`.
- [x] 1.7 RuboCop cop `IRM/AgentDirectInvestorSend` (design D38) registered in `.rubocop.yml` for `app/packs/ai/**`, allowlisting `AgentOutboxKinds`. Verify: `bundle exec rubocop --only IRM/AgentDirectInvestorSend app/packs/ai` clean; a temp fixture calling `send_notification(` is flagged (delete fixture after).
- [x] 1.8 Factories `:agent_outbox_message`, demo-seed additions to `JarvisDemoSeed` (Call 4's 7 unpaid + 2 paid, Call 5, 4 KYCs, contacts per business-rules.md › Shared setup; idempotent). Verify: `rake jarvis:seed_demo` twice on the test DB leaves one copy.
- [x] 1.9 Write `features/ai/agent_outbox/agent_outbox_drafting.feature` (H201–H206, E201–E222, X201–X207), header linking business-rules.md § 1.
- [x] 1.10 UI review: no screens changed in this phase (admin form field only — screenshot Admin › Entities beside its current layout).
- [x] 1.11 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/agent_outbox/agent_outbox_drafting.feature`; read `log/prosopite.log` (truncate first, never commit); fix every N+1 in this change's code.
- [x] 1.12 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/agent_outbox/agent_outbox_drafting.feature` green before starting phase 2.

## 2. Outbox screens (≈ 5 days)

- [x] 2.1 `AgentOutboxMessagePolicy` with the per-kind record scope and `update?`/`approve?` delegating to the kind policy; `AiSelfGpUser` view-only for Login-as (design card ④; lld.md › Security Detail). Verify: rails runner — Kiran's `update?` false, Dev's scope excludes Fund II rows.
- [x] 2.2 Controller, routes, index with lazy tab frames, cards, filter, search, pagy 25 (copy `capital_calls/_index`, `funds/_owner_fund_details`); menu entry. Verify: dev page opens with H201 data (no restart of :3001 — ask the user if routes need it).
- [x] 2.3 Draft page (`capital_calls/show` layout), history (audits ≤ 50 + approvals), preview via `WithEmailPreview` passing `agent_outbox_message_id`, in a sandboxed `srcdoc` iframe. Verify: preview of a draft with a note shows the note once the mailer note (task 4.6) lands; before that, the template renders.
- [x] 2.4 Note edit form (FormCard in NewCard col-md-8), optimistic locking, filter; hold/release/discard (action-summary discard popup) and bulk, all Turbo streams replacing row + cards. Verify: manual on the dev page — Hold moves the row without reload.
- [x] 2.5 Write `features/ai/agent_outbox/agent_outbox_screens.feature` (H207–H211, E223–E236, X214) and create `features/security/agent_outbox_isolation.feature` with X208–X213, header linking business-rules.md § 2.
- [x] 2.6 UI review: Outbox beside Capital calls index, draft page beside a capital call page, discard popup beside `users/_reset_two_factor_modal`, at 1280 px and 390 px; fix differences.
- [x] 2.7 N+1 check under Prosopite for the phase's features; fix every N+1 in this change's code.
- [x] 2.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/agent_outbox/agent_outbox_screens.feature features/security/agent_outbox_isolation.feature` green before starting phase 3.

## 3. Passkeys (≈ 4 days)

- [x] 3.1 Add `gem "webauthn"` (cedarcode 3.x); `config/initializers/webauthn.rb` from `BASE_URL` (design D30; lld.md › Configuration). Verify: `bundle exec bundler-audit check` clean; rails runner prints `WebAuthn.configuration.rp_id` = host of `BASE_URL`.
- [x] 3.2 `WebauthnCredential`, `User#webauthn_credentials`, `PasskeyRegistration`, `PasskeyAssertion` with error mapping (lld.md › Error Mapping). Verify: rails runner with `WebAuthn::FakeClient` registers and asserts; a tampered challenge raises the mapped refusal.
- [x] 3.3 `PasskeysController`, `PasskeyPolicy` (owner, no Login-as), `passkey_controller.js`, `users/_passkeys_card` in My profile, remove popup (action summary), `PasskeyMailer` (email dates via `EmailDateLocalization`), `SecurityEventCatalogue` entries + `SecurityEvents.record`, rack-attack throttle, filter params, `DevPiiScrubber`. Verify: on the dev profile page (existing :3001 server) adding a passkey with the browser's authenticator shows "Passkey added."
- [x] 3.4 Write `features/auth/passkeys.feature` (H214, H215, E248, E249, X220, X232) and add X233 to `features/security/agent_outbox_isolation.feature`.
- [x] 3.5 UI review: Passkeys card beside the two-factor card on My profile; remove popup beside `users/api_tokens/_revoke_modal`.
- [x] 3.6 N+1 check under Prosopite; fix every N+1 in this change's code.
- [x] 3.7 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/auth/passkeys.feature features/security/agent_outbox_isolation.feature features/auth/login/two_factor_verification.feature` green before starting phase 4.

## 4. Proposal, confirmation and sending (≈ 6 days)

- [x] 4.1 `AgentOutboxApproval` and `AgentOutboxProposal` (design D29; lld.md › Algorithms › Digest and challenge): re-check + withdraw, validation, supersede, digest, nonce, challenge, 5-minute expiry. Verify: rails runner — two proposals for Meera leave the first `superseded`; challenge recomputes from stored fields.
- [x] 4.2 `ApprovalConfirmation`: passkey path and code path via `TwoFactorVerifier.start/verify/record_user_miss`, 3 attempts, refusals with the proposal.md wording (design card ⑥). Verify: rails runner with FakeClient — assertion for approval A refused on B.
- [x] 4.3 `AgentOutboxConfirm` operation: lock order, send allowance, re-check, transitions, result, `after_commit` enqueue (design D33; lld.md › Transactions). Verify: rails runner — changing Arora's collected amount before confirm yields `sent 4, skipped Arora changed`.
- [x] 4.4 `AgentOutboxSendJob` with the `sending` claim and at-most-once rules, bell via `ApplicationJob#send_notification`, `ExceptionNotifier` (design D34; lld.md › Background Jobs). Verify: rails runner — a row left `sending` becomes `failed/uncertain` and no mail is queued.
- [x] 4.5 Thread `outbox_message_id` through `CapitalRemittance#send_notification`, `CapitalRemittanceNotifier#email_data`, `InvestorKyc#send_kyc_form`, `SendKycFormJob`, `InvestorKycNotifier#email_data` (defaults keep today's behaviour). Verify: existing remittance and KYC reminder features still green (`features/funds/capital_remittances/`, `features/kyc/` reminder scenarios).
- [x] 4.6 `ApplicationMailer#agent_note` (entity-scoped), `layouts/mailer` + `agent_outbox/_note` (escaped plain text). Verify: rails runner — `CapitalRemittanceMailer.with(…, agent_outbox_message_id:).reminder_capital_remittance.body` contains the note; an Other Capital id renders none.
- [x] 4.7 `AgentOutboxApprovalsController` (create/show/options/send_code/confirm), `AgentOutboxApprovalPolicy`, action-summary popup (`_modal`, `_result`, `_code_form`), `outbox_approval_controller.js`, rack-attack `outbox/confirm`. Verify: on the dev page, approving two drafts with the browser authenticator shows "2 reminders sent." and mails appear in the dev mail log (no real delivery).
- [x] 4.8 Write `features/ai/agent_outbox/agent_outbox_approval.feature` (H212, H213, E237–E247, X215, X221) and `features/ai/agent_outbox/agent_outbox_sending.feature` (H216, H217, E263–E275, X223, X224); add X216–X219, X222, X225, X231 to the security feature.
- [x] 4.9 UI review: approval popup beside `users/_reset_two_factor_modal`; result state; code form; 390 px.
- [x] 4.10 N+1 check under Prosopite (confirm ≤ 24 queries for 50 drafts); fix every N+1 in this change's code.
- [x] 4.11 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/agent_outbox/agent_outbox_approval.feature features/ai/agent_outbox/agent_outbox_sending.feature features/security/agent_outbox_isolation.feature` green before starting phase 5.

## 5. Upkeep (≈ 2 days)

- [x] 5.1 `AgentOutboxUpkeepJob`: expire, withdraw (batched per kind), expire proposals, re-enqueue stuck `approved`, Redis guard; `config/schedule.rb` at :07 (design card ⑧). Verify: rails runner with `travel_to` Dec 21 09:07 expires an Dec 18 09:00 draft.
- [x] 5.2 Write `features/ai/agent_outbox/agent_outbox_upkeep.feature` (E276–E281).
- [x] 5.3 UI review: no screens changed in this phase (statuses already rendered in phase 2 — check the Other tab shows "Withdrawn · Paid in full").
- [x] 5.4 N+1 check under Prosopite (≤ 6 queries per 200-row batch).
- [x] 5.5 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/agent_outbox/agent_outbox_upkeep.feature` green before starting phase 6.

## 6. Jarvis drafts, proposes and is told (≈ 5 days)

- [x] 6.1 `jarvis_tools.yml` `category: outbox` entries; `JarvisToolAllowlist` drops them when the flag is off; `JarvisToolDeclarations` for the four tools (design D40; card ①). Verify: rails runner — declarations for a flag-off firm contain no `draft_` tool.
- [x] 6.2 `JarvisOutboxTools`: drafts via `AgentOutboxDraft` (records via `policy_scope` as the session user; KYC ids only from the cached lookup rows), `list_outbox` with batch re-check, `propose_outbox_decision` with in-batch name matching (`JarvisNameFold`) and `said_count`; `JarvisLookup` rows; replay on repeated `call_ref`. Verify: text harness in rails runner — draft then propose returns the H219 `for_model`.
- [x] 6.3 Panel: `_outbox_batch`, `_outbox_approval_card` (slot `outbox`), Approve opens the same popup; `relayOutboxUpdate` sends the confirm `for_model` as text while a session is open (design D39). Verify: on the dev panel, a typed "draft reminders for Call 4" shows the batch card.
- [x] 6.4 Instruction: outbox-on and outbox-off variants replacing console's read-only line (spec JV › Jarvis says it only reads); outbox question set `jarvis_outbox_questions.yml` and the "claimed sent" check in `JarvisSpikeScore`. Verify: rails runner renders both instruction variants.
- [x] 6.5 Write `features/ai/jarvis/jarvis_outbox.feature` (H218–H222, E250–E262, X228, X229) and add X226, X227, X230 to the security feature.
- [x] 6.6 UI review: batch and approval cards beside console's answer table card; floating panel at 390 px.
- [x] 6.7 N+1 check under Prosopite for the phase's features.
- [x] 6.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/ features/security/agent_outbox_isolation.feature features/security/jarvis_isolation.feature` green before starting phase 7.

## 7. Whole-change checks (≈ 2 days)

- [x] 7.1 Docs: `docs/user_guides/agent_outbox_user_guide.md` (via the user-guide-faqs skill: Where to find it, flow with the Call 4 example, FAQ in `**Q?**` + next-line answer, Related Guides); update `jarvis_voice_user_guide.md`, `two_factor_authentication_user_guide.md` (passkeys), and `docs/modules/ai/jarvis/jarvis_voice_design.md` (Phase 2a built section). Verify: `features/core/user_guide_lint.feature` green.
- [x] 7.2 Coverage: every H/E/X ID in business-rules.md has exactly one `# <ID> —` scenario in features/, and every such comment has an ID row.
- [x] 7.3 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test is green (results in design.md, Phase 7) (or its `N/A — <reason>` still holds); Brakeman and bundler-audit clean for the change (docs/security/feature_security_checklist.md).
- [x] 7.4 Post-deploy steps: write `post_deploy_steps/add-jarvis-outbox.md` from design.md's *Post-deploy steps*; run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [x] 7.5 `bundle exec rubocop` clean for changed files (incl. `IRM/RelationBlankPresent`, `IRM/AgentDirectInvestorSend`); design.md "Changed during the build" table filled for anything that differed.
- [ ] 7.6 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build — including "Send five, hold Bluepeak" end to end with nothing sent without a tap — and record the sign-off.
