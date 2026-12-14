# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist
> (breadcrumbs, lazy tabs, Turbo streams, stats cards, filters, Actions dropdown, tooltips/help,
> full width); (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in
> this change's code; (c) run the phase's Cucumber features green. Do not start the next phase
> until all three pass — fix the phase you're on rather than coming back later.

- Worked examples (H/E/X) are in [business-rules.md](business-rules.md); files, contracts and formats in [lld.md](lld.md).
- Node tests are named `no-pii <ID> — …`. Each Cucumber scenario runs one with
  "the support machine tests matching "no-pii <ID> —" run" / "they pass", and carries an `# <ID> — …` comment.
- Code comments name the IDs of the paths they implement (e.g. `# E7 LIKE refused; E17 sort refused`).
- Feature runs: `bin/pcuc -n 4 <files>` with a fresh `TEST_ENV_NUMBER`, launched in the background and
  waited on by PID; Redis up on 6379; no code edits while a run is going.

## 1. Lookups: personal-fields list, lookup check, stand-ins, last check, lookup record

- [x] 1.1 Spike: confirm what `mysql2` reports as `orgTable`/`orgName` for a plain column, an alias, a derived table, a CTE and a UNION on dev MySQL (port 33066, read-only `SELECT`s); record the answer in lld.md › Method Contracts › `sql_rules.js`. Verify: the table in lld.md is filled in
- [x] 1.2 Write `config/support_console/personal_fields.yml`: seed from the 116-column name scan, `DevPiiScrubber::COLUMNS` and every text/json column of `db/schema.rb`; hand-review false positives; text groups `safe` / `cleaned`; `reply_keys`; patterns; detectors (LLD Data Formats). Verify: `ruby -ryaml -e 'YAML.safe_load_file(...)'` loads it and the scan lists no unreviewed column
- [x] 1.3 `SupportConsolePersonalFields` (`.config`, `.detectors`, `.kind`, `.resolve`) and `SupportConsoleCodeArchive#write_personal_fields` writing `personal_fields.json` beside `join_map.json` (LLD Method Contracts, File Map). Verify: a local `support_console:local_setup` archive contains the file with `investor_kycs.PAN` "personal:pan"
- [x] 1.4 Machine `lib/personal_fields.js` + `scripts/check.js` lines (list present, unlisted columns) + `test/personal_fields.test.js` (DevPiiScrubber in step; shared detector samples, also run from Ruby) (LLD Data Formats › Detectors). Verify: `npm test` in `support_console/machine` green
- [x] 1.5 `sql_rules.js`: `personalUse` (safe-use grammar, tracing through aliases/derived/CTE/UNION, `*` rule, JSON reply keys and custom-field keys) and `prepareStatement` returning `outputs`; `scope_guard.js` passes the list and the new help texts (LLD Method Contracts, Error Mapping). Verify: node tests for §2 rows pass
- [x] 1.6 `stand_ins.js` (`conversationKey`, `maskRows`, `standIn`, facts per kind, MySQL-origin cross-check) and the relay's per-turn `piiKey` → `SUPPORT_PII_KEY` in `mcp.json` only (LLD Data Formats › Stand-in cell, External Integrations). Verify: node tests for §3 rows pass; `buildClaudeRun` env holds no `SUPPORT_PII_KEY`
- [x] 1.7 `last_check.js` (`knownNames` with its own `LIMIT 50000`, `scrubRows`, `scrubText`) wired into `db.js` `runLookup` (prepare → run → mask → scrub → event with `masked_count`, `flagged`, `reason`); error text scrubbed before the AI and the events file (LLD Queries and Indexes, Error Mapping). Verify: node tests for §4 rows pass; the session's `sql_select_limit` is still 201 after the names load
- [x] 1.8 `describe_tables` labels (`personal` / `text`) and `claude/personal_data_brief.md` appended by `claude_command.js` only when hidden (design card ⑥). Verify: E29 node test passes; a visible-mode run's system prompt equals today's
- [x] 1.9 The machine side of the switch: relay `hidePiiEnv` (`SUPPORT_HIDE_PII` = `"0"` only for `hide_pii === false`) into `dbEnv` and the hook env; `prepareStatement(…, {hidePii})` and `runLookup` skip ③④⑤ when `"0"`; every reader treats anything else as hidden; events carry `hide_pii` (design card ⑨, D14; LLD Method Contracts › relay). Verify: node tests for E59, E61, E62, X16 pass
- [x] 1.10 Migration `add_pii_columns_to_support_console_queries` (`masked_count` integer not null default 0; `hide_pii` boolean not null default false; no backfill) with `schema.rb` and `schema_test.rb` hand-updated; `SupportConsoleQuery.record_event!` stores both (`hide_pii` only when the event says `true`); notifier message by reason; dashboard "Personal data" and "Hidden values" columns (LLD Schema Detail, Method Contracts). Verify: `bin/rails db:migrate` on a scratch DB and `bundle exec rubocop` on the touched files clean
- [x] 1.11 Extend `support_console/probes/attacks.mjs` with the extraction attacks (LIKE oracle, SUBSTRING, CONCAT, HEX/CAST, JSON_EXTRACT of a personal key, alias laundering through a CTE and a UNION, `= 'guess'`, ORDER BY) as "must refuse", and the §2 happy rows as "must pass". Verify: `node support_console/probes/attacks.mjs` exits 0
- [x] 1.12 Write `features/support_console/no_pii_lookups.feature` (H3–H14, E7–E35, E59, E61, E62, X4–X11, X16) and the phase-1 part of `features/support_console/no_pii_rollout.feature` (H1, H2, H15, H16, E1–E6, E36–E39, X1–X3, X12), header linking to business-rules.md, one `# <ID> — …` comment per scenario
- [x] 1.13 UI review: the Admin › Support Console queries page beside its current version (two new columns, tooltip); no other screen changed in this phase
- [x] 1.14 N+1 check: `PROSOPITE=1` run of both feature files with `bin/pcuc -n 4`; truncate `log/prosopite.log` first, read it, fix every N+1 in this change's code (never commit the log)
- [x] 1.15 Run `bin/pcuc -n 4 features/support_console/no_pii_lookups.feature features/support_console/no_pii_rollout.feature` and the existing `features/support_console/` features (tenant scope, relay, ask) green, plus `npm test` in `support_console/machine`, before starting phase 2

## 2. Questions and screen: the switch, question cleaning, notice, badges, help line

- [x] 2.0 The Rails side of the switch: `create_turn` stores `hide_pii` / `hide_pii_by_id` on a new conversation's first question and ignores the parameter when `session_id` is present; `SupportConsoleTurnJob#hide_pii?` (absent key = legacy = visible); `request[:hide_pii]` (design card ⑨, D13; LLD Controllers, Params and Responses). Verify: the relay stub's `last_request` holds `hide_pii: false` for a conversation started with `hide_pii=0`, and `true` on a forged follow-up in a hidden conversation
- [x] 2.1 `SupportConsoleQuestionCleaner.call(entity, text)` → `Result(text, replacements)`: detectors from `SupportConsolePersonalFields`, name windows over the grouped name plucks, value lookups per kind, KYC-and-own-investor as one match, "one of" up to 5, markers (design card ②, LLD Method Contracts, Queries and Indexes). Verify: a Rails runner script against a seeded test client prints the H17 and E40 results
- [x] 2.2 `SupportConsoleTurnJob#run_turn`: when hidden, clean after `claim_turn` and the access re-check; store `sent_question` / `replacements`; re-broadcast the question bubble; send `cleaned.text` (LLD Background Jobs). Verify: the relay stub's `last_request` holds the cleaned question in a quick Cucumber dry run of H17
- [x] 2.3 `AiChatItem#replacements`, the notice in `ai_chat/_question.html.erb` (escaped, at most 5 then "and N more"), `AiChatHelper#decorate_stand_ins` in `:strict` after sanitising; in `support_console/_composer.html.erb` the switch (new conversations only, checked, hidden `0` fallback, ⓘ tooltip) and the help line (hidden mode only); the header mode badge in `support_console/_chat.html.erb`; en.yml strings (design cards ⑧ ⑨, LLD Method Contracts). Verify: a new conversation shows the switch; a seeded hidden conversation shows the notice, a badge and "🛡 Personal data hidden"; a visible one shows "Personal data visible to the AI" with "chosen by …"
- [x] 2.4 `SupportConsoleRelayStub` gains `last_request`; new steps in `features/step_definitions/support_console_no_pii_steps.rb` ("the relay received the question {string}", "I see the notice {string}", "I see a {string} badge") — grep existing step text first to avoid ambiguous steps (LLD Test Plumbing). Verify: `bin/cuc --dry-run` on the new feature shows no undefined or skipped steps
- [x] 2.5 Write `features/support_console/no_pii_question.feature` (H17–H23, E40–E58, E60, X13–X15, X17) driving the real screen in the browser, with the query-budget scenario E50 ("runs at most 9 database queries"), one `# <ID> — …` comment per scenario
- [x] 2.6 UI review: screenshot a new conversation (switch), a hidden conversation (header badge, notice, a badge inside text and inside a table, help line) and a visible one (header badge only) beside the current Support Console conversation (design *Screen standards* row); check narrow width
- [x] 2.7 N+1 check: `PROSOPITE=1` run of `no_pii_question.feature` with `bin/pcuc -n 4`; fix every N+1 in this change's code
- [x] 2.8 Run `bin/pcuc -n 4 features/support_console/` green (all console features, including other AI chat screens touched by `ai_chat/_question`) before starting phase 3

## 3. Proof and docs: replay, user guide, technical docs

- [ ] 3.1 (Replayed on the dev copy's 34 lookups: 22 unchanged, 9 with stand-ins, 3 refused as intended. Still to do on staging's.) Replay: extend `support_console/probes/replay.mjs` to report each recorded lookup's treatment in hidden mode (unchanged / stand-ins / refused with reason); export staging's recorded lookups read-only per the probes README and replay them; review every refusal and move needed text fields to `cleaned` in the YAML. Verify: a replay report in `support_console/probes/out/` (gitignored) with every refusal reviewed
- [x] 3.2 Docs: `docs/modules/ai/support_console/design.md` and `technical_guide.md` gain a "Personal data" section with a mermaid diagram (the switch, the four checks, fail-closed); `docs/user_guides/support_console_user_guide.md` gains FAQs on the switch, hidden values and the notice (user-guide FAQ standard, lint with `UserGuideLint`). Verify: the lint passes
- [x] 3.3 UI review: no screen changed in this phase
- [x] 3.4 N+1 check: no new code paths in this phase; re-run `PROSOPITE=1 bin/pcuc -n 4 features/support_console/` only if 3.1 changed the YAML-driven code
- [x] 3.5 Run `bin/pcuc -n 4 features/support_console/` green and `npm test` in `support_console/machine` green (the YAML may have changed in 3.1)

## 4. Whole-change checks

- [x] 4.1 Coverage: every H/E/X ID in business-rules.md (H1–H23, E1–E62, X1–X17) has exactly one `# <ID> —` scenario in `features/support_console/no_pii_*.feature`, and every such comment has an ID row; any edge case found during apply gets a new row AND a scenario
- [x] 4.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test is green (or its `N/A — <reason>` still holds); Brakeman and bundler-audit clean for the change (docs/security/feature_security_checklist.md)
- [x] 4.3 Post-deploy steps: write `post_deploy_steps/support-console-no-pii.md` from design.md's *Post-deploy steps*; run `bin/rails post_deploy:lint` and `bin/pcuc -n 4 features/core/post_deploy_steps.feature` green
- [x] 4.4 Design sync: add a "Changed during the build" table to design.md for anything the build changed (e.g. the spike's finding in 1.1), so design.md never contradicts the code
- [ ] 4.5 (QA, not the apply agent) Run [qa-checklist.md](qa-checklist.md) on a deployed staging build and record the sign-off
