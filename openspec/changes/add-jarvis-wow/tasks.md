# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist;
> (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in this change's code;
> (c) run the phase's Cucumber features green. Do not start the next phase until all three pass.
>
> IDs come from [business-rules.md](business-rules.md) (H401–H415, E401–E429, X401–X416). Every scenario
> carries a `# <ID> — …` comment; code comments name the IDs of the paths they implement.
> Gemini is never called in tests: reuse Phase 0's token stub, text harness and fake Live client.
> Test runs: `cmd & p=$!; wait $p`, never a pgrep loop; Redis up on 6379; `rvm 4.0.6 do` for Rails
> commands; never commit (the user commits); never touch port 33066 data; the dev server on :3001 is
> only looked at, never restarted (ask the user to restart it and Sidekiq after new pack files).
> Phase 0 and Phase 1 Jarvis features must stay green in every phase.
>
> **Before phase 1:** `add-jarvis-voice-spike` and `add-jarvis-console` are archived (or at least built),
> so the result cache, screen builders, Jarvis read tools and house rules exist (design R12).
>
> **Sizes (for a Sonnet builder):** phase 1 M (~3 days) · phase 2 M (~3 days) · phase 3 L (~4–5 days) ·
> phase 4 M (~3 days) · phase 5 M–L stretch (~4 days) · phase 6 S (~1 day). About 3–4 weeks; phases 1–2
> ship alone; phase 5 can be dropped.
>
> **Decisions the owner may want to revisit** (built as decided unless told otherwise):
> 1. No push audio: card + Brief me; only stage mode speaks at Start (D63).
> 2. Firm admins don't see a "whole firm" briefing; everyone hears only what they can open (D61).
> 3. One large-payment amount per firm across currencies (R31).
> 4. Briefing kinds limited to four; "deep answers ready" and "drafts waiting" wait for Phases 2a/2b.
> 5. Deck downloads unlock only after Mark reviewed; decks are private to their builder (D69).
> 6. PowerPoint built in the browser by the existing export, PDF by print (D68).
> 7. Navigation only to ids already returned in this sitting, six record types (D71).
> 8. Stage mode needs CapHive's per-firm switch; no name masking for real firms (D70).

## 1. Noticing briefing events

- [x] 1.1 Migration `*_add_jarvis_wow.rb` (+ `db/schema.rb` + `db/schema_test.rb`, local drift rule): `jarvis_briefing_events`, `jarvis_decks`, `jarvis_sessions.briefed_through` / `surface`, `jarvis_house_rules.briefing_kinds` / `briefing_large_amount` / `briefing_swept_at`, `entity_settings.jarvis_stage_allowed` (lld.md › Schema Detail). Verify: both schema files hold every column and index; `rvm 4.0.6 do bin/rails runner 'p JarvisBriefingEvent.new.valid?'` runs.
- [x] 1.2 `JarvisBriefingEvent` model and `Entity has_many`; `JarvisHouseRule` validations for `briefing_kinds` ⊆ `JarvisBriefingKinds::ALL` and amount > 0 ("Large payment must be more than 0") (design D64). Verify: rails runner — saving kinds `["nope"]` or amount 0 is invalid with the message.
- [x] 1.3 `JarvisBriefingKinds` (four kinds, queries, dedupe keys) and `JarvisBriefingSweep.call(entity)` with cursor, 7-day window, 2-day backdate, 200 cap, `insert_all` unique (design D60, card ①; lld.md › Queries). Check every document-generation path sets `from_template_id` (risk R30); if one doesn't, add the `owner_tag` exclusion and log it in design.md › *Changed during the build*. Verify: rails runner on the test DB with the § 1 fixtures prints `{inserted: 2}` then `{inserted: 0}` on a second call.
- [x] 1.4 `JarvisBriefingSweepJob` (per-firm rescue, error report) + `config/schedule.rb` every 15 minutes; `JarvisRetentionJob` deletes events older than 7 days in batches; `JarvisDemoSeed` adds Fund IX, the expired Bhavna KYC, switches on three kinds (design card ①). Verify: `bundle exec whenever | grep jarvis_briefing_sweep` shows the entry; seed twice leaves one copy.
- [x] 1.5 Write `features/ai/jarvis/jarvis_briefing_events.feature` (H401–H404, E401–E410, X401), header linking business-rules.md § 1, with the query-budget step (≤ 8 queries per firm) for E409.
- [x] 1.6 UI review: no screens changed in this phase.
- [x] 1.7 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_briefing_events.feature`, read `log/prosopite.log` (truncate first, never commit); fix every N+1 in this change's code.
- [x] 1.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_briefing_events.feature` green before starting phase 2.

## 2. Briefing card, Brief me and switches

- [x] 2.1 `JarvisBriefingInbox` (`for`, `since_for`, `mark_heard`; one `policy_scope` per kind; figures read now; 20 listed / 5 for the model; order overdue, KYC, payment, documents) (design D61, D62, card ③; lld.md › Method Contracts). Verify: rails runner as Meera on the § 2 fixtures prints 2 items with Call 4 "₹3,00,00,000.00 owed by 6"; as Kabir prints none.
- [x] 2.2 `read_briefing` Jarvis read tool: `jarvis_tools.yml`, `JarvisToolDeclarations::READ_BRIEFING`, runner dispatch (counted, cached with `*_spoken` money, recorded, sets `briefed_through`), instruction line "when the user asks to be briefed, call read_briefing" (design D65). Verify: rails runner `JarvisToolRunner` call returns `for_model` with "1.1 crore rupees" and the session's `briefed_through` is 08:12.
- [x] 2.3 `JarvisBriefingsController#show/#dismiss`, routes, `jarvis/_briefing_card.html.erb` (card copied from Phase 1 `_kpi_tiles` card, line links via route helpers, Brief me / Dismiss), panel fetch on open, Brief me starts the session if needed and sends the text turn (design card ③ ④; lld.md › Controllers). Verify: rails runner/integration request as Meera returns the card HTML; after `dismiss`, a second GET returns 204.
- [x] 2.4 House rules form gains the Briefings section (four `.ios-toggle` switches, amount field shown only with large payments on, tooltips); permitted params extended; history shows the change (design Screen standards). Verify: as Arjun on :3001 saving shows "House rules saved. They apply from the next Jarvis session."
- [x] 2.5 Write `features/ai/jarvis/jarvis_briefing_card.feature` (H405–H408, E411–E417, X402) with the query-budget step (≤ 10 queries for the card with 26 events) and create `features/security/jarvis_wow_isolation.feature` (header linking business-rules.md) with X403, X404.
- [x] 2.6 UI review: card in the panel beside Phase 1 tiles (1280 px and 390 px); Briefings section beside the Phase 1 house rules form.
- [x] 2.7 N+1 check under Prosopite for the phase's features; fix every N+1 in this change's code.
- [x] 2.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_briefing_card.feature features/security/jarvis_wow_isolation.feature features/ai/jarvis/jarvis_house_rules.feature` green before starting phase 3.

## 3. IC deck

- [x] 3.1 `JarvisDeck` (status draft/reviewed, `review!`, `retitle!` with `with_lock`, title 1–80 with the exact messages, `slides` ≤ 64 KB, audited) and `JarvisDeckPolicy` (+ Scope: own `user_id` in own entity; `AiSelfGpUser`) (design D67, D69; lld.md › Method Contracts). Verify: rails runner — `retitle!` on a reviewed deck sets status draft; another user's `policy_scope` excludes it.
- [x] 3.2 (builder built and tested; `build_deck` declaration/dispatch/instruction pending, see design.md › Pending wiring after Outbox phase 6) `JarvisDeckBuilder` + `build_deck` declaration and runner dispatch: re-run Phase 1 builders on cache entries with the same args, 12 rows per table slide, header from `JarvisFilterLabel`, trim to 3, notes for missing call_refs, refusal when no answers (design D67, card ⑦). Verify: rails runner with three cached entries returns a deck with 3 slides; with none returns the refusal text.
- [x] 3.3 `JarvisDecksController#show/#update/#review/#destroy`, routes, `jarvis_decks/show` + `_slide` (copy `capital_calls/show` structure; slide frames; header status), Immediate Actions review modal mounted in `<body>`, print stylesheet (one slide per page). Verify: on :3001 a seeded deck renders, a title edit updates without reload, review shows "Reviewed by …".
- [x] 3.4 Wire `ppt_export_controller.js` on the deck page (smallest option needed, e.g. a root selector or per-slide title; no fork), downloads enabled only when reviewed; file name `<title> <yyyy-mm-dd>.pptx` with `[\w .-]` only (design D68). Verify: on :3001 Download PowerPoint saves a 3-slide file that opens.
- [x] 3.5 `JarvisRetentionJob` deletes decks past the firm's retention; `DevPiiScrubber` blanks `slides` and `title`. Verify: rails runner — a deck aged 91 days is removed by `JarvisRetentionJob.perform_now`.
- [x] 3.6 Write `features/ai/jarvis/jarvis_deck.feature` (H409, H410 @javascript, E418–E422, X405, X406); add X407, X408 to `features/security/jarvis_wow_isolation.feature`.
- [x] 3.7 UI review: deck page beside `capital_calls/show`; review modal beside `users/api_tokens/_revoke_modal`; print preview; 390 px.
- [x] 3.8 N+1 check under Prosopite for the phase's features; fix every N+1 in this change's code.
- [x] 3.9 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_deck.feature features/security/jarvis_wow_isolation.feature` green before starting phase 4.

## 4. Stage mode and speech-timed charts

- [x] 4.1 `entity_settings.jarvis_stage_allowed` in the super-admin Jarvis allowances block of Admin › Entities; `SecurityEvents.record("jarvis_stage_allowed", …)` with a catalogue entry; `JarvisDemoSeed` sets it (design D70). Verify: rails runner — toggling it as a super admin creates one security event; Arjun's posted value is ignored.
- [x] 4.2 `JarvisSessionPolicy#stage?`; `JarvisSessionsController#create` accepts `surface` (`inline` / `floating` / `stage`), refuses stage without the flag; `JarvisToolDeclarations.for(…, surface:)` (design D74). Verify: rails runner — creating a stage session for Northwind raises/refuses with "Stage mode is for firms CapHive has allowed on stage."
- [x] 4.3 `JarvisStageController#show`, route `/jarvis/stage`, view rendering the panel with `surface: stage` in `content_for :jarvis_inline` (modernize layout, so `_locale_date_meta` is present), `.jarvis-stage` styles from theme variables (captions ×3, latest slot only, sidebar hidden, fixed demo-firm label), Fullscreen API button, ⌨ text box toggle, Start sends "brief me" (design card ⑧). Verify: on :3001 as Priya the stage page fills the screen and shows "Demo firm · Demo Capital".
- [x] 4.4 Chart reveal (design D66): `_answer_chart` adds `data-jarvis-reveal`; `jarvis_controller.js#revealChart` masks points, reveals on transcript matches and on a timer, done by 6 s, off for reduced motion / Speak answers off; fake Live client can emit spoken chunks. Verify: on :3001 with the fake client a 4-bar chart grows bar by bar.
- [x] 4.5 Write `features/ai/jarvis/jarvis_stage.feature` (H411 @javascript, E423 @javascript, E424, X411) and `features/ai/jarvis/jarvis_chart_reveal.feature` (@javascript; H412, E425, E426); add X409, X410, X412 to `features/security/jarvis_wow_isolation.feature`.
- [x] 4.6 UI review: stage at 1920 × 1080 and 1280 px beside the Phase 1 panel; refusal page beside the app's standard alert card; chart reveal recorded as a short screen capture for the owner.
- [x] 4.7 N+1 check under Prosopite for the phase's features; fix every N+1 in this change's code.
- [x] 4.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_stage.feature features/ai/jarvis/jarvis_chart_reveal.feature features/security/jarvis_wow_isolation.feature features/ai/jarvis/jarvis_chart.feature` green before starting phase 5.

## 5. Ghost navigation and carry-over (stretch)

- [x] 5.1 Spike (risk R32): give the floating panel `id="jarvis-floating"` + `data-turbo-permanent`, defer `disconnect()` teardown to a macrotask cancelled by `connect()`; confirm on :3001 with the fake client that a Turbo visit keeps the same controller instance, socket and mic stream. Record the result in design.md › *Changed during the build*; if it fails, fall back to resume-by-click on every visit (D73) and tell the owner. Verify: the design.md log row exists.
- [x] 5.2 `PATCH /jarvis_sessions/:id/page` (re-check via `JarvisPageContext`, Redis `jarvis:page:<sid>` with the session TTL) posted on `turbo:load`; `current_page` tool (design D73). Verify: rails runner/integration — posting Fund II then calling `current_page` returns Fund II; another firm's id returns "no record on this page".
- [x] 5.3 `JarvisNavigation` (`TYPES`, cache provenance scan, `policy_scope` + `show?`, route helpers) and `navigate_to` declaration/dispatch, floating only; panel `Turbo.visit` only for paths starting with a single `/` (design D71, card ⑤). Verify: rails runner — Call 4 from fc_1 returns `/capital_calls/<id>`; Call 9 returns the "this conversation" refusal.
- [x] 5.4 `config/jarvis_highlights.yml`, `JarvisHighlights`, `highlight` tool; `data-jarvis-key` on Call 4 / Fund / Investor show views (three pages, keys listed in D72); panel ring with `CSS.escape`, 4 s (design D72). Verify: on :3001 "show me the outstanding" on a capital call rings the card.
- [x] 5.5 Full-reload resume: on `pagehide` (non-Turbo) store `{session id, handle, at}` in `sessionStorage` without ending the server session; Resume Jarvis button for 2 minutes calls `#reconnect` (cap counted); clear on End (design D73, risk R33). Verify: on :3001 F5 mid-session shows the button and resuming continues the same session id.
- [x] 5.6 Instruction: navigation lines only when floating; never claim to click or type. Write `features/ai/jarvis/jarvis_ghost_navigation.feature` (H413–H415 @javascript, E427 @javascript, E428, E429, X416); add X413–X415 to `features/security/jarvis_wow_isolation.feature`.
- [x] 5.7 UI review: ring on the three pages (light and dark theme), resume button in the floating panel, 390 px.
- [x] 5.8 N+1 check under Prosopite for the phase's features; fix every N+1 in this change's code.
- [x] 5.9 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_ghost_navigation.feature features/ai/jarvis/jarvis_any_page.feature features/ai/jarvis/jarvis_panel.feature features/security/jarvis_wow_isolation.feature` green.

## 6. Whole-change checks

- [x] 6.1 Coverage: every H/E/X ID in business-rules.md (H401–H415, E401–E429, X401–X416) has exactly one `# <ID> —` scenario in features/, and every such comment has an ID row.
- [x] 6.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test is green (or its `N/A — <reason>` still holds); Brakeman and bundler-audit clean for the change (docs/security/feature_security_checklist.md).
- [x] 6.3 `bundle exec rubocop` clean on the change's files, including `IRM/RelationBlankPresent`. Verify: zero offences.
- [x] 6.4 Post-deploy steps: write `post_deploy_steps/add-jarvis-wow.md` from design.md's *Post-deploy steps*; run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [x] 6.5 Docs: `docs/modules/ai/jarvis/jarvis_voice_design.md` marks Phase 3 built (with what changed from this plan, incl. §4.1's ActionCable idea replaced by D63); `docs/user_guides/jarvis_voice_user_guide.md` gains briefings, IC decks, stage mode and "open / show me" with FAQs to the user-guide FAQ standard (why, how, what happens; `**Q?**` + answer). Verify: `UserGuideLint` passes on the guide.
- [ ] 6.6 Run all Jarvis features together: `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis features/security/jarvis_isolation.feature features/security/jarvis_console_isolation.feature features/security/jarvis_wow_isolation.feature` green.
- [ ] 6.7 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build, run the 3-minute stage script, and record the sign-off.
