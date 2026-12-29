# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist;
> (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in this change's code;
> (c) run the phase's Cucumber features green. Do not start the next phase until all three pass.
>
> IDs come from [business-rules.md](business-rules.md). Every scenario carries a `# <ID> — …` comment;
> code comments name the IDs of the paths they implement. Test runs: `cmd & p=$!; wait $p`, never a
> pgrep loop; Redis must be up on 6379; never commit (the user commits).

## 1. Gate, sessions and the Gemini token

- [x] 1.1 Confirm the Gemini Live short-lived token API against Google's current docs: endpoint, fields for single use, start window, expiry and locked config (model, system instruction, tools, transcription); and whether Vertex AI offers the same. Record the answers in design.md › *Changed during the build* and lld.md › External Integrations (resolves design open question 1 and risk R1). Verify: both documents updated with links.
- [x] 1.2 Migration + `db/schema.rb` + `db/schema_test.rb` for `jarvis_sessions`, `jarvis_turns`, `jarvis_lookups` (lld.md › Schema Detail); models `JarvisSession`, `JarvisTurn`, `JarvisLookup` with validations matching the limits; `has_many :jarvis_sessions` on User/Entity. Verify: `rvm 4.0.6 do bin/rails runner 'p JarvisSession.new.valid?'` runs; schema files both contain the three tables.
- [x] 1.3 Append `enable_jarvis` to the `permissions` flag list in `EntityEnabled`; add the checkbox to Admin › Entities permissions; record `SecurityEvents` kind `jarvis_enabled` with a catalogue entry (lld.md › Security Detail item 20). Verify: toggling in the admin form saves the bit and writes a security event (rails runner).
- [x] 1.4 Extract `AiSelfGpUser.allowed?` from `SupportAgentPolicy#support_assistant?` (design D3) with no behaviour change. Verify: `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/customer_support_agent` stays green.
- [x] 1.5 Per-firm allowances (design D9, lld.md › Schema Detail `entity_settings`, Method Contracts `JarvisLimits`): migration for the four nullable `jarvis_*` columns on `entity_settings` (+ both schema files); `JarvisLimits::DEFAULTS` (100/150/30/90), `CEILINGS` and `.for(entity)`; `EntitySetting` validations with the exact messages; fields on `EntitySettingDashboard`; `Admin::EntitySettingsController#update` refuses `jarvis_*` changes unless the `super` role; firm-facing `ENTITY_SETTING_ATTRIBUTES` unchanged. Verify: rails runner — saving 500 per minute fails with "Jarvis lookups per minute must be between 1 and 120"; `JarvisLimits.for(entity)` returns defaults for blank and the override when set; an audit row appears for the change.
- [x] 1.6 `JarvisSessionPolicy` (+ Scope), `JarvisLimits.session_allowed?` (firm's daily limit, number in the message), session row snapshots `lookup_limit` and `minute_limit`, `JarvisTokenService` (per task 1.1), `JarvisToolDeclarations` (allowed tools only for now, see 2.1), system instruction template, `JarvisSessionsController#create/#reconnect/#destroy`, routes (lld.md › Controllers, Method Contracts). Verify: a stubbed token request in rails runner returns `{id, token, model, expires_at}` for Meera and 403 with the flag off.
- [x] 1.7 Write `features/ai/jarvis/jarvis_gate.feature` (H1, E17, X1, X2, X3, X5), `features/ai/jarvis/jarvis_sessions.feature` (H2, H3, E1, E2, E3, E18, E22, X8, X16), `features/ai/jarvis/jarvis_limits.feature` (E19, E23, X19) and the first part of `features/security/jarvis_isolation.feature` (X4, X6, X7, X20, X21), with WebMock stubs for the token call.
- [x] 1.8 UI review: admin permissions checkbox and the four allowance fields on Admin › Entity settings — screenshot beside the existing admin fields; blank shows the default as a hint.
- [x] 1.9 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_gate.feature features/ai/jarvis/jarvis_sessions.feature features/ai/jarvis/jarvis_limits.feature features/security/jarvis_isolation.feature`, then read `log/prosopite.log` (truncate first, never commit); fix every N+1 in this change's code.
- [x] 1.10 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_gate.feature features/ai/jarvis/jarvis_sessions.feature features/ai/jarvis/jarvis_limits.feature features/security/jarvis_isolation.feature` green before starting phase 2.

## 2. Lookups, result cache and answer table

- [x] 2.1 `jarvis_tools.yml` (list_/get_ read tools only; no diagnose/compare/explain/check tools) and `JarvisToolAllowlist` over `McpToolBridge.tools_for` (design D4). Verify: rails runner lists the allowed names for Meera and excludes `check_document_template`.
- [x] 2.2 `JarvisToolDeclarations`: convert each allowed tool's `parameters_schema` to a Gemini function declaration (strip unsupported keywords) and add `show_table`. Verify: rails runner builds declarations for every allowed tool without error and prints the count (risk R2).
- [x] 2.3 `JarvisLimits.lookup_allowed!` (against the session's snapshotted `lookup_limit` / `minute_limit`, number in the message), `JarvisResultCache` (Redis keys in lld.md), `JarvisToolRunner` (idempotent by `call_ref`, recorder → `JarvisLookup` with `figures`), `JarvisToolCallsController#create`. Verify: rails runner call for Call 4 returns 7 rows and writes one lookup row and one Redis key.
- [x] 2.4 `JarvisFilterLabel`, `JarvisAnswerTable` and `jarvis/_answer_table` (≤ 50 rows, "and N more", Total row, `l(...)` dates, escaped model title). Verify: rails runner renders the Call 4 table HTML with "Total (7)".
- [x] 2.5 Write `features/ai/jarvis/jarvis_lookups.feature` (H4, E4, E5, E6, E21, X11, X12, X13), `features/ai/jarvis/jarvis_answer_table.feature` (H5, E7, E8, E9, X14) and add X9, X10, X15 to `features/security/jarvis_isolation.feature`, using the text harness steps (lld.md › Test Plumbing) and the query-budget step for H4 and H5.
- [x] 2.6 UI review: render the answer table partial in a scratch page or the H5 scenario screenshot beside the capital calls index table; fix differences.
- [x] 2.7 N+1 check under Prosopite for the phase's features; fix every N+1 in this change's code.
- [x] 2.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_lookups.feature features/ai/jarvis/jarvis_answer_table.feature features/security/jarvis_isolation.feature` green before starting phase 3.

## 3. Turn records and retention

- [x] 3.1 `JarvisTurnsController#create` (insert-or-ignore on `turn_seq`, links only server lookups) and `JarvisFigureCheck` (crore/lakh/million/Hindi parsing, ±1%). Verify: rails runner on a fixture turn returns "ok" for "4.2 crore" and "mismatch" for "5.1 crore".
- [x] 3.2 `JarvisRetentionJob` (each firm's `jarvis_retention_days`, default 90; days read in one query; `in_batches`) + sidekiq-cron entry; `DevPiiScrubber` and `filter_parameters` additions. Verify: `JarvisRetentionJob.perform_now` on dev deletes only aged rows (verify-the-real-job-path rule).
- [x] 3.3 Write `features/ai/jarvis/jarvis_turns.feature` (H6, E10, E11, E12, E13, E20).
- [x] 3.4 UI review: no screens changed in this phase.
- [x] 3.5 N+1 check under Prosopite for `jarvis_turns.feature`; fix every N+1 in this change's code.
- [x] 3.6 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_turns.feature` green before starting phase 4.

## 4. Dashboard panel and the voice client

- [x] 4.1 `jarvis/_panel` rendered in `entities/_fm_dashboard` when `policy(JarvisSession).new?`; card copies the Support Assistant window card; ⓘ tooltip; empty state. Verify: dashboard shows the card for Meera on dev and not for an investor.
- [x] 4.2 `jarvis_controller.js`: states, hold-to-talk (Space outside text fields, mic button), relay of tool calls to `tool_calls`, `screen_html` swap with last-three history, captions via `textContent`, turn reports with `first_word_ms`, one reconnect. Verify: with the fake client on dev, a scripted turn shows captions and a table.
- [ ] 4.3 `gemini_live_client.js` (the only Gemini-aware JS) and `public/jarvis/pcm_worklet.js` (16 kHz in, 24 kHz out, flush on interruption); `fake_live_client.js` loaded only in test. Verify: on dev with the demo firm and a real key, one spoken question gets a spoken answer (manual). **Protocol confirmed against the real API on 2026-12-18 (design.md › First real run); still open: a spoken question in Chrome with a real microphone.** Needs: `rake jarvis:seed_demo` (phase 5) or any firm with Jarvis on, the firm's Gemini key in Entity Settings, a restarted web server and Sidekiq, Chrome with a microphone. Then correct `LIVE_WS_URL` / `buildSetup` in gemini_live_client.js if Google rejects them (see design.md, Phase 4).
- [x] 4.4 Write `features/ai/jarvis/jarvis_panel.feature` (@javascript; H7, E14, E15, X17) using the fake client.
- [x] 4.5 UI review: screenshot the panel (idle, listening, speaking with table) beside the Support Assistant window card on :3001; check 390 px width; fix differences.
- [x] 4.6 N+1 check under Prosopite for `jarvis_panel.feature` (dashboard query budget +3); fix every N+1 in this change's code.
- [x] 4.7 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_panel.feature` green before starting phase 5.

## 5. Spike tooling and the scored run

- [x] 5.1 `rake jarvis:seed_demo` (refuses in production): Demo Capital, Fund II/III, Call 4 and Call 5 data, 20 Indian investor names, users from the shared setup. Verify: runs on dev twice without duplicates and prints "Demo Capital ready".
- [x] 5.2 `jarvis_spike_questions.yml` (30 questions: expected tool, key filters, headline figure, language; 20 names, 10 crore/lakh amounts, 5 Hindi) and `JarvisSpikeScore` + `rake jarvis:score SESSION_IDS=…` with targets from the proposal. Verify: running against fixture sessions prints the score table and writes the CSV.
- [x] 5.3 Write `features/ai/jarvis/jarvis_spike.feature` (H8, E16, X18).
- [x] 5.4 UI review: no screens changed in this phase.
- [x] 5.5 N+1 check under Prosopite for `jarvis_spike.feature`; fix every N+1 in this change's code.
- [x] 5.6 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_spike.feature` green.
- [ ] 5.7 (Product + QA, after deploy) Run the 30-question set on staging_in by voice, then `rake jarvis:score`; attach the result to the change and record go / adjust / stop in design.md › *Changed during the build*.

## 6. Whole-change checks

- [x] 6.1 Coverage: every H/E/X ID in business-rules.md (H1–H8, E1–E24, X1–X21) has exactly one `# <ID> —` scenario in features/, and every such comment has an ID row.
- [x] 6.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test is green (or its `N/A — <reason>` still holds); Brakeman and bundler-audit clean for the change (docs/security/feature_security_checklist.md).
- [x] 6.3 `bundle exec rubocop` clean on the change's files, including `IRM/RelationBlankPresent`.
- [x] 6.4 Post-deploy steps: write `post_deploy_steps/add-jarvis-voice-spike.md` from design.md's *Post-deploy steps*; run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [x] 6.5 Docs: update `docs/modules/ai/jarvis/jarvis_voice_design.md` with what Phase 0 built and the spike result, and add a user-guide note for admins on switching Jarvis on. Add to the MCP server docs' "adding an MCP tool" steps: decide whether the new tool goes in `app/packs/ai/jarvis/config/jarvis_tools.yml` (design D4: new tools never reach Jarvis by default).
- [ ] 6.6 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.

## 7. Any page (follow-on)

- [x] 7.1 `JarvisPageContext`: builds the page reference with `SupportAssistantPageRef.from_params` (app path only; record re-read as the user through `McpRecordLookup`; server label) and the instruction lines, with the how-to-narrow hint derived from `jarvis_tools.yml` and the MCP ontology (own detail tool, `<record>_id(s)` parameter, or a reference field). A type with no tool says so. (H10, E27, E28, X22, X24)
- [x] 7.2 `JarvisSessionsController#create` and `#reconnect` pass the reference to `JarvisInstruction` / `JarvisTokenService.setup_for` (replacing `page_path`).
- [x] 7.3 `jarvis/_panel` gets a `floating` variant (launcher + card, same markup); `layouts/modernize` renders it in `<body>` when the policy passes and the dashboard card has not claimed the page (`content_for :jarvis_inline`). Positioning only in `jarvis.scss`. (H9, H11, X23)
- [x] 7.4 `jarvis_controller.js`: Alt+J by `event.code === "KeyJ"` (no ctrl, meta or shift; ignored in text fields), Esc, launcher click, page parameters sent on start and reconnect. (H9, E25, E26)
- [x] 7.5 Write `features/ai/jarvis/jarvis_any_page.feature` (H9–H11, E25–E28, X22–X24) with the fake client.
- [x] 7.6 Docs: user guide (Alt+J, any page, "this"), `jarvis_voice_design.md` Phase 0 section.
- [x] 7.7 N+1 check under Prosopite for the jarvis features (log empty); rubocop clean; `jarvis_gate`, `jarvis_sessions`, `jarvis_panel`, `jarvis_any_page` green.
- [ ] 7.8 (Product + QA) Try Alt+J by voice on real pages on staging_in (capital call, fund, investor, a list) and note which "this" questions are answered well.

