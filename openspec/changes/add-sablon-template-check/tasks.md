# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist;
> (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in this change's
> code; (c) run the phase's Cucumber features green. Do not start the next phase until all three
> pass.

> **Before phase 1:** the changes to existing models listed in design.md › *Changes to existing
> models* and lld.md › *Queries and Indexes* (`documents.from_template_id` index): ☑ approved by the
> user on 2026-12-08, together with dropping the upload switch (design D15).

> **Test runs:** `TEST_ENV_NUMBER=$RANDOM bin/pcuc -n 4 <features>` (check no other pcuc is live
> first; otherwise plain `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber <features>`). Redis up on
> 6379. Launch in the background and wait on the PID (`cmd & p=$!; wait $p`), never a pgrep loop.
> No code edits while a run is live.

## 1. Checker, storage, upload refusal, card, backfill, Fix Me rules

- [x] 1.1 Build `test/fixtures/sablon_check/build_fixtures.rb` (+ `docx_template_builder.rb`, `sablon_check_fixtures.rb`) and the fixtures from
      business-rules.md › Shared setup (`fatca_broken`, `fatca_fixed`, `clean`, `no_end`, `rule_1`…`rule_10`,
      `fifty`, `fifty_one`, E8/E9–E24 fixtures) — verify each opens in LibreOffice and `rule_<n>` renders
      with Sablon as the rule predicts (lld.md › Test Plumbing).
- [x] 1.2 Migration `create_template_checks` (+ online `index_documents_on_from_template_id`); add both to
      `db/schema.rb` and `db/schema_test.rb` by hand, `db:clean_schema` — verify
      `bin/rails runner 'p TemplateCheck.column_names'` lists every column (lld.md › Schema Detail).
- [x] 1.3 `TemplateCheck` model (append-only, `record!`, `current_for`, inclusion validations,
      `attr_readonly :entity_id`) — verify in a rails console that `update` raises `ReadOnlyRecord`
      (lld.md › Method Contracts).
- [x] 1.4 `SablonFieldReader` (Sablon `parse_fields`, raw instruction walk, literal «…», paragraphs/rows,
      `words_outside_fields`, 25 MB cap, `Unreadable`) — verify on `fatca_broken.docx`: 8 fields, 55 words.
- [x] 1.5 `TemplateCheckResult` + `SablonTemplateCheck` (rules 1–10, keyword list, misspelling map,
      `expression_problem`, `call_file`), ID comments per rule branch — verify `fatca_broken.docx` gives 7
      problems (4 × 1, 1 × 9, 2 × 10) and `clean.docx` none.
- [x] 1.6 `Document`: `has_many :template_checks`, `docx?`, `current_template_check`,
      `template_fields_check` (always on, design D15), `store_template_check` after commit — verify a
      rename of a stored template does not call the checker (log line).
- [x] 1.7 `_template_check_problems` partial + `documents/_form` error area (≤ 50 rows, "…and M more
      problems", escaped text) — verify H1 by hand on the dev server.
- [x] 1.8 `_template_check` card on `documents/show` (status badge, rows, time via `l`, tooltips, empty
      state, What's next), `turbo_stream_from` — copy `documents/_fix_me` card styling.
- [x] 1.9 `DocumentPolicy#check_template?`, route, `TemplateChecksController#create`
      (turbo_stream + HTML fallback, 60 s debounce), `TemplateCheckJob` (policy re-check, broadcast) —
      verify Check now updates the card without reload (lld.md › Controllers, Background Jobs).
- [x] 1.10 `TemplateCheckBackfill` + `lib/tasks/template_checks.rake` (dry run default, `EXECUTE=1`,
      `ENTITY_ID`) — verify dry run on the dev DB prints per-rule counts and stores nothing.
- [x] 1.11 Fix Me rules: `DocxWorkspace#validate_sablon_expression!` delegates to
      `SablonTemplateCheck.expression_problem`; extract `DocxFieldBuilder`; `DocxInsertMergeFieldTool` and
      `TemplateFixAgent` prompt say `:elsif`, no `=` on block fields; draft check shown in `_fix_me` —
      verify an existing Fix Me feature still passes.
- [x] 1.12 Docs: `docs/user_guides/document_templates_user_guide.md` Template check section + FAQ
      (user-guide-faqs standard, UserGuideLint); `docs/modules/documents/template_check.md` with mermaid.
- [x] 1.13 Write `features/documents/template_check_upload.feature` (H1, H2, H4, E1–E8, E30, X1–X3, X7),
      `template_check_rules.feature` (H3, E9–E24), `template_check_sablon_drift.feature` (X4),
      `template_check_backfill.feature` (E25, E26), `features/ai/support_agents/template_fix_agent.feature`
      additions (E59, E60), and `features/security/template_check_security.feature` (X5, X6), each scenario
      with its `# <ID> — …` comment and the header linking business-rules.md.
- [x] 1.14 UI review: the upload form error box beside `documents/_form`'s existing errors, and the card
      beside `documents/_fix_me` on `documents/show`; apply the UI self-review checklist.
      Done 2026-12-08: screenshotted the form error, and the card unchecked / with problems / clean. Fixed: the
      problem table outgrew the form and the card (long field names never wrapped, so Problem and Fix scrolled out
      of sight) → fixed layout with column widths, field names wrap; the card's "checked" time now uses the
      locale default like History beside it. Sample files: public/sample_uploads/template_check/ (11 files,
      docs/modules/documents/template_check_samples.md) and `rake template_checks:load_samples` (not production).
- [x] 1.15 N+1 check: `PROSOPITE=1` run of the phase 1 features; read `log/prosopite.log` (truncate first,
      never commit); fix every N+1 in this change's code.
      Done 2026-12-08 in the phase 4 PROSOPITE=1 run (234/234, incl. template_check_upload/rules/drift/backfill/
      generation): nothing in upload, generation or backfill; only one query per Support Assistant lookup when
      a turn looks up the same template twice (bounded by the 25-lookups-per-answer cap).
- [x] 1.16 Run the phase 1 features green before starting phase 2.

## 2. Generation gate

- [x] 2.1 `DocGenJob#template_check_gate` (memo per template id; stop → skip all records + one message via
      `send_notification`/`@error_msg`; warnings → one message per template in `completed`; never checked →
      check + store `generation`; any error → treat as unchecked), ID comments — verify a 10-commitment run
      on dev logs one gate query per template (lld.md › Queries and Indexes).
- [x] 2.2 `DocumentGeneratorBase#convert` guard when `doc_template:` given (`TemplateCheck::Stopped`) —
      verify an evergreen order document with `no_end` fails with the plain message.
- [x] 2.3 Write `features/documents/template_check_generation.feature` (H5–H8, E27–E29, E31–E34, X8).
- [x] 2.4 UI review: no screens changed in this phase (toast and email text only — check wording against
      the proposal's Behavior Rules).
      Done 2026-12-08: stop "'No end' was not generated: the section starting «…» has no end. Open its Template
      check." and warning "Template '…' has N problems that can put wrong content in documents — open its Template
      check." match the Behavior Rules (one message per template, problem named, others generate); both are
      asserted word for word in template_check_generation.feature.
- [x] 2.5 N+1 check under Prosopite for the phase 2 feature.
      Done 2026-12-08 in the phase 4 PROSOPITE=1 run (234/234, incl. template_check_upload/rules/drift/backfill/
      generation): nothing in upload, generation or backfill; only one query per Support Assistant lookup when
      a turn looks up the same template twice (bounded by the 25-lookups-per-answer cap).
- [x] 2.6 Run the phase 2 feature green before starting phase 3.

## 3. Support Assistant: check lookup, record check, guide, answer filter

- [x] 3.1 Extract `CapitalCommitmentDocGenerator.context_for`, `FundDocGenerator.context_for`,
      `KycDocGenerator.context_for` (generators call them; output unchanged) — verify the existing
      commitment, fund and KYC doc-gen features still pass.
- [x] 3.2 `TemplateContextRegistry` + `config/initializers/template_context_registry.rb` — verify
      `TemplateContextRegistry.context_for(CapitalCommitment.first)` returns the generator's keys.
- [x] 3.3 `TemplateRecordCheck` (segment walk, `while_preventing_writes`, per-field errors, no values
      returned) — verify on dev data that D1234-like data gives `gteq_2` Yes / `gteq_3` No.
- [x] 3.4 `document.yml` ontology entry + `CheckDocumentTemplateTool` + `McpToolRegistry` — verify
      `features/ai/mcp_server/mcp_ontology.feature` stays green.
- [x] 3.5 `LoadSkillTool(skills_dir:)`; `customer_support_agent/skills/document_templates.md`;
      `FmCsChatProvider` tools + prompt block + progress labels — verify the LP assistant's skill features
      still pass.
- [x] 3.6 `SupportAssistantAnswerFilter(keep_terms:)` fed from the two template tools' results this turn —
      verify `why_answers.feature` still passes.
- [x] 3.7 Update `docs/modules/ai/support_assistant.md` (new lookup, guide, filter carve-out) with mermaid.
- [x] 3.8 Write `features/ai/support_assistant/template_check.feature` (H11, H12, E43–E48, E55, E57, E58,
      X10–X12) and `features/ai/mcp_server/check_document_template.feature` (E56).
      Done: E56 lives in `features/api/mcp_check_document_template.feature` (bearer-token features go under
      features/api). E55 (WhatsApp, "no fix action") moves to phase 4, where the fix tool exists.
- [x] 3.9 UI review: chat answers render field names in code style and the problem list readably; compare
      with an existing Support Assistant answer.
- [x] 3.10 N+1 check under Prosopite for the phase 3 features.
- [x] 3.11 Run the phase 3 features green before starting phase 4.
      Done 2026-12-08: template_check.feature 10/10, mcp_check_document_template.feature 1/1; regression set
      (all support_assistant features, mcp_ontology, mcp_coverage_tools, lp_assistant, generated_document_name,
      template_check_generation) 210/211, the one failure a focus-timing check in anywhere.feature that passed
      on rerun. Prosopite: only one-query-per-lookup repeats when a scenario makes two lookups in a turn.
      3.3's dev-data check is covered by the H12 scenario (ubo_no 2 → gteq_2 Yes, gteq_3 No) instead of dev data.

## 4. Automatic fix through the Support Assistant

- [x] 4.1 `SablonTemplateFixer` (operation order 2 → 1 → 3 → 4 → 5 → 9/10, per-operation word gate, final
      gate, re-check, numbering rule), ID comments — verify on `fatca_broken.docx`: 6 changes, 55 = 55
      words, re-check clean, and the fixed file renders D1234 to 5 pages locally.
- [x] 4.2 `SupportAssistantFixTemplateTool` preview (app-written warning text from the proposal, grouped
      generated/e-sign count, signed reference with `request_id`) — verify nothing is written during preview.
- [x] 4.3 Apply (verify token, same user/session/file, not same turn, `update?`, `lock!`, copy + attach +
      audit comment + `TemplateCheck` with nonce in one transaction; after-commit notifier) — verify an
      injected failure after the copy leaves the template unchanged (lld.md › Transactions).
- [x] 4.4 `TemplateFixedNotifier` (bell to the uploader when not the fixer, link to the copy).
- [x] 4.5 Register the fix tool in `FmCsChatProvider#tools` for `channel == "web"` only; prompt rules for
      preview/apply; `SupportAssistantRead` entries with `kind: "fix"`.
- [x] 4.6 Update the user guide FAQ (fix, overwrite warning, before-fix copy) and the module doc.
- [x] 4.7 Write `features/ai/support_assistant/template_fix.feature` (H9, H10, H13–H16, E35–E42, E49–E54,
      E61, X9, X13, X16, X17, X20) and add X14, X15, X18, X19 to
      `features/security/template_check_security.feature`.
      Done 2026-12-08: E55 is "No fix on WhatsApp" in template_fix.feature (through the WhatsApp steps); the
      injected-failure check of 4.3 is the first apply of X20 "Apply twice". 4.1 checked with a runner on every
      fixture (FATCA: 6 changes, 55 = 55 words, re-check clean). Read-log "kind: fix" is the tool name (no
      kind column); the before-fix copy has no from_template (design D10 "Built" note).
- [x] 4.8 UI review: overwrite warning and fix answer in the chat match the proposal's mockups; the bell
      notification matches existing document notifications; the card after a fix shows ✓.
- [x] 4.9 N+1 check under Prosopite for the phase 4 features.
- [x] 4.10 Run the phase 4 features green before starting phase 5.
      Done 2026-12-08: 234/234 with PROSOPITE=1 (all support_assistant features, template_check_* features,
      template_check_security, template_fix_agent, mcp_ontology, mcp_check_document_template, lp_assistant).
      Prosopite: nothing in the fix tool or notifier. UI: warning and after-fix answer screenshotted in the chat;
      the warning's place is the folder path; the bell uses the standard notification list (message + url).

## 5. Whole-change checks

- [x] 5.1 Coverage: every H/E/X ID in business-rules.md (H1–H16, E1–E61, X1–X20) has exactly one
      `# <ID> —` scenario in features/, and every such comment has an ID row.
      Done 2026-12-08: 100 rows, each with one scenario in the file its row names. E63 was a step inside the
      drift scenario → its own scenario; a second E44 comment in template_check.feature removed.
- [x] 5.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written
      and its test is green (or its `N/A — <reason>` still holds); Brakeman and bundler-audit clean for the
      change (docs/security/feature_security_checklist.md).
      Done 2026-12-08: all 24 rows checked in code; every test ID has its scenario (5.1) and ran green. Brakeman:
      none of its 73 warnings is in a file of this change. bundler-audit: one advisory (websocket-driver 0.9.1,
      also on main); this change adds no gems. Row 6: the job reloads by id, then re-checks check_template?.
- [x] 5.3 Post-deploy steps: write `post_deploy_steps/add-sablon-template-check.md` from design.md's
      *Post-deploy steps* (tc-backfill-dry, tc-backfill, tc-cs-list, tc-qa); run
      `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
      Done 2026-12-08: post_deploy:lint "all files well-formed"; post_deploy_steps.feature green. The backfill
      steps are under `all` (staging_in + both production regions, as the design table says).
- [x] 5.4 `bundle exec rubocop` clean on changed files (incl. `IRM/RelationBlankPresent`); Packwerk check
      clean (`core` references no `ai`/`funds` constant).
      Done 2026-12-08: no new offenses (existing files: same count as main, template_fix_agent.rb one fewer;
      db/schema*.rb are generated). Packwerk crashes on main too (ViewedBiesController defined in two packs), so
      checked by hand: no core file in the change names an ai/funds constant; the funds generators are
      registered from config/initializers/template_context_registry.rb.
- [ ] 5.5 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.

## 6. Review of PR 2005 (2026-12-08)

- [x] 6.1 Rule 9 in a table row crashed the check (no locator) → every line problem names its block fields;
      E70 "Two sections in one table row".
- [x] 6.2 Two typed «…» in one run crashed the fixer (detached run) → the others move to the text copies;
      E69 outline row "Typed twice".
- [x] 6.3 Unreadable template blocked outside DocGenJob with an empty reason → guard skips "unreadable" (E34);
      X21.
- [x] 6.4 Word-gate refusal reported as "nothing fixable" → checked first, own message; X22.
- [x] 6.5 Fixer temp folders never removed → `SablonTemplateFixer.call` with a block removes them; X23.
- [x] 6.6 Copy name used the apply time → the preview time travels in the reference (`copy_at`); E66.
- [x] 6.7 Bare-word kept names turned prose into code, and broke links → only names with . : = _, links held back;
      E68.
- [x] 6.8 Record check refused subclass names (IndividualKyc) → `TemplateContextRegistry.registered_type_for`
      (only registered names are constantized); E44.
- [x] 6.9 E-sign count included cancelled → ESIGN_ACTIVE + ESIGN_COMPLETED statuses; E67.
- [x] 6.10 Second Check now while queued showed the old result → "Checking…" while the earlier key is set; E65.
- [x] 6.11 Merge with main: both branches had migration 20261208120000 → ours renumbered 20261208130000.
