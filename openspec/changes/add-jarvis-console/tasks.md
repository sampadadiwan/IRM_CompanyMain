# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist;
> (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in this change's code;
> (c) run the phase's Cucumber features green. Do not start the next phase until all three pass.
>
> IDs come from [business-rules.md](business-rules.md) (H101–H120, E101–E182, X101–X132). Every scenario
> carries a `# <ID> — …` comment; code comments name the IDs of the paths they implement.
> Gemini is never called in tests: reuse Phase 0's WebMock token stub, text harness and fake Live client.
> Test runs: `cmd & p=$!; wait $p`, never a pgrep loop; Redis must be up on 6379; `rvm 4.0.6 do` for
> Rails commands; never commit (the user commits). Phase 0 features (`features/ai/jarvis/`,
> `features/security/jarvis_isolation.feature`) must stay green in every phase.
>
> **Before phase 1:** `add-jarvis-voice-spike` is archived first, so `ai/jarvis-voice` exists for this
> change's MODIFIED requirements (design R12).

## 1. Result cache and comparison tables

- [x] 1.1 Split the cache constants and bound it (design D12; lld.md › Redis keys, Method Contracts): `JarvisResultCache::MAX_CACHED_ROWS = 500`, `MAX_ENTRY_BYTES = 262_144` (trim rows, set `cut`), `MAX_ENTRIES = 12` via the `jarvis:results:<sid>` list (evict oldest, `DEL` its entry, TTL on both); `JarvisAnswerTable::MAX_SHOWN_ROWS = 50` for display. Verify: rails runner writes 13 entries for one session — the first reads nil, the list holds 12; a 600-row write stores 500; Phase 0 `jarvis_answer_table.feature` stays green.
- [x] 1.2 `JarvisPeriodOrder.sort` (design D11; lld.md › Algorithms "Period parse"): ISO, `I18n.t("date.formats.default")`, `%b %Y`, `%B %Y` → time order; else natural order. Verify: rails runner — `["30/06/2026","31/03/2026"]` sorts March first; `["Call 10","Call 3"]` sorts Call 3 first.
- [x] 1.3 `JarvisPivot.build` and `jarvis/_pivot_table.html.erb` (design D10, card ⑥; lld.md › Algorithms "Pivot"): cells, "n values", blanks, 12-column / 50-row caps with notes, Change and % for exactly two across values ("—" from zero), Total row only for one-currency money, "built from the first N of M rows" when the entry is `cut`. Verify: rails runner over the H101 rows prints Saffron +5.5 / +13.1%, Kestrel −1.3 / −7.1%, Nilgiri +2.7 / +28.7%.
- [x] 1.4 `show_table` gains `pivot` (lld.md › Tool argument shapes): `JarvisToolDeclarations::SHOW_TABLE` schema; `JarvisAnswerTable.render(pivot:)` hands off to `JarvisPivot`; refusals "pivot needs 1 or 2 row columns, an across column different from them, and a value column" and "no table shown: <col> not available"; notes returned in `for_model`. Verify: rails runner `JarvisToolRunner` call with a pivot returns "table shown" and `screen_html` containing the Change header.
- [x] 1.5 `JarvisDemoSeed`: Saffron Foods, Kestrel Labs, Nilgiri Health with the quarterly Revenue and EBITDA from business-rules.md › Shared setup, plus Arora Family Trust, Bhavna Shah, Anil Kulkarni, Mehta & Sons, Iyer Ventures (idempotent). Verify: running `rake jarvis:seed_demo` twice on the test DB leaves one copy of each.
- [x] 1.6 Write `features/ai/jarvis/jarvis_comparison_table.feature` (H101, H102, E101–E113, X101–X103), header linking business-rules.md § 1, using the text harness and the query-budget step.
- [x] 1.7 UI review: the H101 comparison and H102 money comparison in the panel beside the Phase 0 answer table and the capital calls index table; fix differences.
- [x] 1.8 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_comparison_table.feature`, then read `log/prosopite.log` (truncate first, never commit); fix every N+1 in this change's code.
- [x] 1.9 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_comparison_table.feature features/ai/jarvis/jarvis_answer_table.feature` green before starting phase 2.

## 2. Charts and headline tiles

- [x] 2.1 `JarvisAnswerChart` and `jarvis/_answer_chart.html.erb` (design D13, card ⑥): Chart.js config shaped like `ReportBuilderChartSuggestion#chart`; kinds line / bar / stacked_bar; x by `JarvisPeriodOrder`, newest 24; ≤ 8 series A–Z; money y in major units, currency as the axis title; refusals for an unknown kind, nothing to plot, mixed currencies, unknown lookup; duplicate point → null + note; card copied from `report_builder/_report_chart`, spec passed to the existing `chart-renderer` controller as an escaped value. Verify: rails runner over the H103 rows prints 3 datasets of 4 points, oldest first.
- [x] 2.2 `show_chart` declaration and runner dispatch; `jarvis:chart:<sid>:<turn_seq>` key → `replace_chart` (lld.md › Redis keys, Transactions). Verify: rails runner — a second chart in the same turn answers "chart replaced".
- [x] 2.3 `JarvisKpiTiles`, `jarvis/_kpi_tiles.html.erb` and `show_kpis` (design D14): ≤ 4 items, pick total / count / value, `match`, label ≤ 30 escaped, header subline; tile style copied from `security_events/_grid_stats`; KPI values never totalled. Verify: rails runner over the Call 4 entry returns tiles "₹4,20,00,000.00" and "7".
- [x] 2.4 Panel slots (card ①; lld.md › File Map): `screen_html` carries `slot`; `jarvis_controller.js` swaps tiles and chart, keeps table history; table and chart side by side, stacked under 768 px (`custom/jarvis.scss`, theme variables only). Verify: on the dev page a pasted `screen_html` with `slot: "chart"` draws a chart (manual, no server restart needed beyond JS reload).
- [x] 2.5 Write `features/ai/jarvis/jarvis_chart.feature` (H103, H104, E114–E118, X104–X108) and `features/ai/jarvis/jarvis_tiles.feature` (H105, E119–E122); add X107 and X108 to `features/security/jarvis_console_isolation.feature` (create it, header linking business-rules.md).
- [x] 2.6 UI review: chart card beside Report Builder's chart card; tiles beside the Security Events cards; panel at 1280 px and 390 px.
- [x] 2.7 N+1 check under Prosopite for the phase's features; fix every N+1 in this change's code.
- [x] 2.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_chart.feature features/ai/jarvis/jarvis_tiles.feature features/security/jarvis_console_isolation.feature` green before starting phase 3.

## 3. Spoken money, house rules and the instruction

- [x] 3.1 Migration `*_add_jarvis_console.rb` (+ `db/schema.rb` + `db/schema_test.rb`; local drift rule): `jarvis_house_rules` table; `jarvis_sessions.house_rules_version`; `jarvis_turns.input_mode`, `first_tool_ms`, `tools_ms`, `after_tools_ms`, `figure_notes`, index `(entity_id, created_at)`; `jarvis_lookups.server_ms`, `for_model_bytes` (lld.md › Schema Detail). Verify: both schema files contain every column; `rvm 4.0.6 do bin/rails runner 'p JarvisHouseRule.new.valid?'` runs.
- [x] 3.2 `JarvisHouseRule` (design D22; lld.md › Method Contracts): `Trackable.new(associated_with: :entity)`, validations with the exact messages ("At most 10 preferences", "Each preference must be 200 characters or fewer", "Decimals must be 0, 1 or 2"), `.for(entity)` defaults, `#version`, `#rules_at(version)`; `Entity has_one :jarvis_house_rule`. Verify: rails runner — two saves give version 2; `rules_at(1)` returns the first values.
- [x] 3.3 `JarvisSpokenMoney.say` (design D18; lld.md › Algorithms "Spoken money") and `JarvisToolRunner` adds `<col>_spoken` (≤ 50 rows) and `summary.totals`. Verify: rails runner — 4,20,00,000 INR → "4.2 crore rupees" (by_currency, 1), "42.0 million rupees" (international), "4 crore rupees" (0); $1,100,000 → "1.1 million dollars".
- [x] 3.4 `JarvisHouseRulesController#edit/#update`, `JarvisHouseRulePolicy` (company admin, `AiSelfGpUser`, own entity), singular route, `edit.html.erb` in NewCard + FormCard (radios, decimals select, `.ios-toggle` for English, preferences textarea, PAN/bank/address note, tooltips), `_history` from audits, Settings menu entry guarded by the policy (lld.md › Controllers, Security Detail). Verify: signed in as Arjun on :3001 the form saves and shows the flash; as Meera the menu entry is absent.
- [x] 3.5 Instruction (design D24, card ②): new fixed rules in `jarvis_instruction.md.erb` (honesty, resolve first, pivot/chart/tiles, spoken fields, explain), the Phase 0 "can't chart" wording removed, house rules block after the fixed rules (flattened lines); `JarvisSessionsController#create` snapshots `house_rules_version`; `#reconnect` uses `rules_at(version)`. Verify: rails runner renders the instruction for Demo Capital with two preferences and prints the block last.
- [x] 3.6 Write `features/ai/jarvis/jarvis_house_rules.feature` (H106, H107, E128–E130, E132, X109–X111), `features/ai/jarvis/jarvis_spoken_money.feature` (H108, E123–E127) and `features/ai/jarvis/jarvis_instruction.feature` (E131); add X112–X114 to `features/security/jarvis_console_isolation.feature`.
- [x] 3.7 UI review: house rules form beside an existing FormCard settings form; Settings menu entry; history list.
- [x] 3.8 N+1 check under Prosopite for the phase's features; fix every N+1 in this change's code.
- [x] 3.9 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_house_rules.feature features/ai/jarvis/jarvis_spoken_money.feature features/ai/jarvis/jarvis_instruction.feature features/security/jarvis_console_isolation.feature` green before starting phase 4.

## 4. Name resolution and the briefing

- [x] 4.1 `jarvis_tools:` section in `jarvis_tools.yml`; `JarvisToolAllowlist` merges Jarvis tools with MCP tools; declarations for `resolve_investor`, `resolve_fund`, `resolve_portfolio_company`, `what_changed`; `JarvisToolRunner` dispatches by name (counted, recorded, cached, idempotent; arg errors answered as `outcome: error`, not counted) (design D15). Verify: rails runner lists the four names in the allowlist for Meera; a blank name returns an error and leaves the lookup count unchanged.
- [x] 4.2 `JarvisNameFold` and `JarvisNameResolver` (design D16; lld.md › Algorithms "Name fold", "Name score", Queries): candidates via `policy_scope` as the user, 20,000 cap with LIKE prefilter, `DidYouMean::JaroWinkler`, thresholds as constants. Verify: rails runner — "Bhawna Shah" → one Bhavna Shah; "Arora" → several (2); "अनिल कुलकर्णी" → Anil Kulkarni; "Fund two" → Fund II; "Fund Q" → none, nearest Fund II.
- [x] 4.3 Migration `*_add_entity_created_at_index_to_documents.rb` (`disable_ddl_transaction!`, `algorithm: :inplace, lock: :none`; + both schema files) and `JarvisBriefing` (design D17; lld.md › Queries): window from the previous session clamped to 24 h – 7 d, explicit date ≤ 31 d, future/unreadable refused; four kinds with count + 5 newest; payments total; ≤ 14 queries. Verify: rails runner on the business-rules § 5 fixtures reports the payments total ₹3,10,00,000.00.
- [x] 4.4 Write `features/ai/jarvis/jarvis_name_resolution.feature` (H109–H111, E133–E142, X115, X118) and `features/ai/jarvis/jarvis_briefing.feature` (H112, E143–E151, X120), with the query-budget step for E141 and E150; add X116, X117, X119, X121 to `features/security/jarvis_console_isolation.feature`.
- [x] 4.5 UI review: the briefing table and a resolver "several" table in the panel beside the Phase 0 answer table.
- [x] 4.6 N+1 check under Prosopite for the phase's features; fix every N+1 in this change's code.
- [x] 4.7 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_name_resolution.feature features/ai/jarvis/jarvis_briefing.feature features/security/jarvis_console_isolation.feature` green before starting phase 5.

## 5. Figure check and turn timings

- [x] 5.1 `JarvisSpokenNumber.scan` (design D19; lld.md › Algorithms "Spoken number"): English number words, "point", "and a half", lakh / crore / million / billion, compound units, Devanagari digits with करोड़ / लाख, hedge words within 3 words before. Verify: rails runner — "seven lakh fifty thousand" → 750000; "approximately three hundred seventy-five crore" → 3,750,000,000 hedged.
- [x] 5.2 `JarvisFigureCheck` uses it: tolerance 1%, or max(1%, half the stated unit) when hedged; returns check + `figure_notes` (≤ 20). Verify: rails runner — "about four crore" vs 4.3 crore → ok; "four crore" → mismatch.
- [x] 5.3 Turn report and timings (design D20; lld.md › Controllers): `JarvisTurnsController#create` permits `input_mode` and the three timings (0–120,000; "Input must be voice or text"), never `figure_notes` / `server_ms` / version; `JarvisToolRunner` records `server_ms` and `for_model_bytes`; `jarvis_controller.js` marks t0–t3 and posts them; `DevPiiScrubber` blanks `figure_notes`. Verify: rails runner posting a report with a forged `figure_notes` stores the server's notes.
- [x] 5.4 Write `features/ai/jarvis/jarvis_figure_check.feature` (H113, E152–E160) and `features/ai/jarvis/jarvis_turn_timings.feature` (H114, E161–E164, X122, X123); add X124 to `features/security/jarvis_console_isolation.feature`.
- [x] 5.5 UI review: no screens changed in this phase (the timing bar is shown in phase 6).
- [x] 5.6 N+1 check under Prosopite for the phase's features; fix every N+1 in this change's code.
- [x] 5.7 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_figure_check.feature features/ai/jarvis/jarvis_turn_timings.feature features/ai/jarvis/jarvis_turns.feature features/security/jarvis_console_isolation.feature` green before starting phase 6.

## 6. Jarvis activity screen and "how do you know"

- [x] 6.1 `JarvisTurnPolicy` (+ Scope: admin → firm, `AiSelfGpUser` user → own, else none; index allowed when `enable_jarvis` or the firm still holds sessions via `exists?`) and `JarvisTurnFilter` (permitted keys, retention clamp with notice, `sanitize_sql_like`, `user_id` honoured only for admins within scope) (design D21; lld.md › Security Detail, Queries). Verify: rails runner — Meera's scope excludes Arjun's turns; a crafted `user_id` changes nothing for her.
- [x] 6.2 `JarvisTurnsController#index/#show`, routes, views copied from `security_events/index`, `_filter`, `_grid_stats` (four cards: turns, flagged figures, refused/failed, median first word) and a show page (heard/said, input, rules version, timing bar, lookups with Took and Size, figure notes); breadcrumbs, ⓘ tooltip, empty state; Settings menu entry and the panel's "My activity ›" link (card ⑧). Verify: signed in as Arjun on :3001 the list shows both users' turns and the detail opens.
- [x] 6.3 `JarvisEvidence`, `jarvis/_evidence.html.erb` and `explain_last_answer` (not counted, not recorded; link to the turn when reported) (design card ⑥). Verify: rails runner after a two-lookup turn renders a card with two rows and a `/jarvis_turns/` link.
- [x] 6.4 Write `features/ai/jarvis/jarvis_activity.feature` (H115–H117, E165–E175), with the query-budget step for E172; add X125–X130 to `features/security/jarvis_console_isolation.feature`.
- [x] 6.5 UI review: activity list beside Security Events (cards, filter, table, pagination); turn detail beside a show page; both at 390 px.
- [x] 6.6 N+1 check under Prosopite for the phase's features; fix every N+1 in this change's code.
- [x] 6.7 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_activity.feature features/security/jarvis_console_isolation.feature` green before starting phase 7.

## 7. Panel typing, silent answers and the console question set

- [x] 7.1 Panel (design D23, card ①): text box (≤ 500, "Questions can be at most 500 characters.", Enter sends, Space never talks while focused), "You typed:" caption via `textContent`, Speak answers `.ios-toggle` (drops audio chunks), new turn clears tiles / chart / evidence; `gemini_live_client.js#sendText`; fake Live client gains text input and a played-chunk counter. Verify: on :3001 with the fake client, typing a question shows the caption and posts a turn with `input_mode: "text"`.
- [x] 7.2 (Developer, with a real key on staging_in or dev) Confirm the Live text message shape (`realtimeInput.text`, else `clientContent`); record the answer in design.md › *Changed during the build* and lld.md › External Integrations (risk R10). Verify: both documents updated; one real typed question answered.
- [x] 7.3 `jarvis_console_questions.yml` (demo steps 1–4, comparisons, names, three read-only questions) and `JarvisSpikeScore` / `rake jarvis:score` with `SET=` (default `spike`, unchanged) and the "offered an action" check; unknown set message (design D24). Verify: `rake jarvis:score SET=nope` prints "unknown question set nope (known: spike, console)".
- [x] 7.4 Write `features/ai/jarvis/jarvis_console_panel.feature` (@javascript; H118, H119, E176–E179), `features/ai/jarvis/jarvis_console_score.feature` (H120, E180, E181, X132); add X131 to `features/security/jarvis_console_isolation.feature`.
- [x] 7.5 UI review: the panel (dashboard card and Alt+J floating) with text box and switch, at 1280 px and 390 px, beside the Phase 0 panel.
- [x] 7.6 N+1 check under Prosopite for the phase's features; fix every N+1 in this change's code.
- [x] 7.7 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_console_panel.feature features/ai/jarvis/jarvis_console_score.feature features/ai/jarvis/jarvis_panel.feature features/security/jarvis_console_isolation.feature` green.

## 8. Whole-change checks

- [x] 8.1 Coverage: every H/E/X ID in business-rules.md (H101–H120, E101–E182, X101–X132) has exactly one `# <ID> —` scenario in features/, and every such comment has an ID row; the six carried Phase 0 IDs (H5, E7, E9, E10, E12, E20) are still green.
- [x] 8.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test is green (or its `N/A — <reason>` still holds); Brakeman and bundler-audit clean for the change (docs/security/feature_security_checklist.md).
- [x] 8.3 `bundle exec rubocop` clean on the change's files, including `IRM/RelationBlankPresent`. Verify: zero offences.
- [x] 8.4 Post-deploy steps: write `post_deploy_steps/add-jarvis-console.md` from design.md's *Post-deploy steps*; run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [x] 8.5 Docs: `docs/modules/ai/jarvis/jarvis_voice_design.md` marks Phase 1 built (with what changed from this plan); `docs/user_guides/jarvis_voice_user_guide.md` gains comparisons, charts, tiles, typing, the activity screen and house rules, with FAQs to the user-guide FAQ standard. Verify: `UserGuideLint` passes on the guide.
- [x] 8.6 Run all Jarvis features together: `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis features/security/jarvis_isolation.feature features/security/jarvis_console_isolation.feature` green.
- [ ] 8.7 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.
