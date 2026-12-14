# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens; (b) **N+1 check** — the phase's features
> under Prosopite, fixing every N+1 in this change's code; (c) the phase's Cucumber features green. Do
> not start the next phase until all three pass.
>
> **Runs:** every Cucumber run is `TEST_ENV_NUMBER=$RANDOM pcuc -n 4 <files>` (Redis up on 6379), in the
> background, waiting on its PID; no code edits while a run is live. IDs are from
> [business-rules.md](business-rules.md); every scenario has `# <ID> — <kind>: …` above it and the code
> names the IDs of the paths it implements.

## 1. Area gate, record types and list rules (Phase 1)

- [ ] 1.1 (BLOCKED — needs the prod copy's credentials; run `bundle exec rake mcp:area_check` against it) Run the pre-ship report idea by hand on the dev prod-dump (33066): for each area in design card ②,
      count firms with `enable_mcp`/`enable_support_assistant` that have rows in the area's main table but
      the switch off; record the counts in design.md › Risks. Verify: counts written, area map adjusted if
      a mapping is wrong (LLD › Review Summary).
- [x] 1.2 Add `config/mcp_areas.yml` and `McpAreas` (`open?`, `names`, `validate!`) with the 18 areas of
      design card ②; call `validate!` from an initializer (LLD › Method Contracts). Verify:
      `bin/rails runner 'p McpAreas.names.size'` prints 18; a test file with `enable_dealz` raises
      `UnknownFlag`.
- [x] 1.3 Add `Entity#area` / `Tool#area` to `McpOntology`, raising `MissingArea` / `UnknownArea` at build;
      add `area:` to all 29 existing ontology files per design card ①; add `ApplicationMcpTool.area`
      (LLD › Method Contracts). Verify: `McpOntology.tools.values.map(&:area).uniq` lists only known areas.
- [x] 1.4 Gate `McpToolRegistry.for(user)` on `McpAreas.open?(user, tool.area)` (LLD › Method Contracts).
      Verify: in the console, a user of a firm with Account entries off gets no `list_account_entries`.
- [x] 1.5 Change `McpRecordLookup::TYPES` to `{model:, area:}`, check the area before any query, and add
      the 13 new types; update the `record_type` descriptions in `record_history.yml`, `notification.yml`,
      `workflow_instance.yml` (design card ⑥, LLD › Queries and Indexes). Verify: existing
      `features/api/mcp_coverage_tools.feature` still green in 1.12.
- [x] 1.6 Fix `TaskPolicy::Scope` (assigned-to-me within `user.entity_id`), `NotePolicy::Scope` (non-admin
      within `user.entity_id`), add `DealingDatePolicy::Scope` (`none` for investor persona and RM), fix
      `FinancialStatementBasePolicy::Scope` (funds in `policy_scope(Fund)`) (design card ⑤). Verify:
      console counts for Arun / Kiran match E21–E23.
- [x] 1.7 Add the system-prompt line to `FmCsChatProvider#system_prompt` (design card ⑦). Verify: the
      prompt names no area or switch (X24).
- [x] 1.8 Add `lib/tasks/mcp_area_check.rake` (`mcp:area_check`, read-only, `exists?` probes) (LLD ›
      Configuration and Rollout). Verify: runs on dev and prints a per-firm list; writes nothing.
- [x] 1.9 Write the Phase 1 scenarios:
      `features/api/mcp_feature_gating.feature` (E1, X23),
      `features/ai/support_assistant/coverage_gating.feature` (X24),
      `features/security/list_scope_fixes.feature` (H21, H22, E21, E22, E24, X17),
      `features/security/support_assistant_coverage_isolation.feature` (X21),
      `features/api/mcp_domain_tools.feature` (H24, H25, E25–E27, X22 — record-type rows on existing lookups),
      `features/ai/mcp_server/mcp_ontology.feature` additions (H1, X1–X3), with new steps in
      `features/step_definitions/api/mcp_domain_tools_steps.rb` (grep step text first).
- [x] 1.10 UI review: no screens changed in this phase (the four lists only return fewer rows) — the Tasks,
      Notes and Dealing screens are opened in the browser by list_scope_fixes.feature and the existing task,
      note, evergreen and statement features (layout untouched; no view changed).
- [x] 1.11 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM pcuc -n 4` on the 1.9 files; truncate
      `log/prosopite.log` first, fix every N+1 in this change's code, never commit the log. (2026-12-06: none.)
- [x] 1.12 Run the 1.9 files plus `features/api/mcp_coverage_tools.feature`,
      `features/security/support_assistant_isolation.feature` and `features/ai/support_assistant/` green
      before starting phase 2.

## 2. Deals, tasks, notes and email templates (Phase 2)

- [x] 2.1 Add `McpFixedListSupport` (`fixed_list`, `date_window`, `capped_limit`, `cut_text`) (LLD ›
      Method Contracts). Verify: used by 2.3; `date_window(nil, nil)` is the last 90 days.
- [x] 2.2 Add ontology `deal.yml`, `deal_investor.yml`, `deal_activity.yml` (area `deals`) and
      `ListDealsTool`, `ListDealPipelineTool` (`days_idle`, deal's `stagnant_days`, not `stagnant?`),
      `ListDealStepsTool`; register in `TOOL_CLASS_NAMES` (LLD › Queries and Indexes). Verify: Meera's
      console `McpToolRegistry.for` includes them; Kiran's does not.
- [x] 2.3 Add `task.yml`, `note.yml` and `ListTasksTool`, `ListNotesTool` (record via `McpRecordLookup`;
      notes cut to 300, reminder date only) (design card ④). Verify: Ravi's tasks and note returned in console.
- [x] 2.4 Add `custom_notification.yml` (`attachment_password` under `unavailable:`) and
      `ListNoticeTemplatesTool`, `ExplainNoticeTemplateTool` (calls the record's own `custom_notification`;
      text cut to 500) (design card ④ sequence). Verify: Capital Call 3 returns its own, else the fund's.
- [x] 2.5 Write the Phase 2 scenarios in `features/api/mcp_domain_tools.feature` (H6–H12, E8–E14, X9–X11,
      H23), `features/api/mcp_feature_gating.feature` (H2, H3, H5, E2, E5, E6, X4),
      `features/ai/support_assistant/coverage_gating.feature` (X5, X6, H26) and
      `features/security/support_assistant_coverage_isolation.feature` (X7, X8, X18, X19); each query-budget row of design ›
      Performance for these lookups asserts "runs at most N database queries" on 30+ rows.
- [x] 2.6 UI review: no screens changed in this phase.
- [x] 2.7 N+1 check under Prosopite on the 2.5 files; fix every N+1 in this change's code.
- [x] 2.8 Run the 2.5 files and `features/ai/mcp_server/mcp_ontology.feature` green before starting phase 3.

## 3. Open-ended funds, side letters and fund fees (Phase 3)

- [x] 3.1 Add `fund_nav.yml`, `dealing_order.yml`, `dealing_date.yml`, `evergreen_terms.yml` (area
      `evergreen`; `payment_instructions` unavailable) and `ListFundNavsTool`, `ListDealingOrdersTool`
      (`distinct` after `unscope(:order)`), `ListDealingDaysTool`, `GetEvergreenTermsTool` (via
      `EvergreenFundSettingPolicy#show?`) (LLD › Queries and Indexes). Verify: the Open Fund's 3 NAVs in
      console; Fund I → "not an open-ended fund".
- [x] 3.2 Add `side_letter.yml`, `side_letter_obligation.yml` (area `side_letters`) and
      `ListSideLettersTool`, `ListSideLetterObligationsTool` (fulfilment counts grouped). Verify: Ravi's 3
      obligations in console.
- [x] 3.3 Add `fee_rate.yml`, `call_fee.yml`, `remittance_fees.yml` (area `funds`) and `ListFeeRatesTool`,
      `ListCallFeesTool`, `ExplainRemittanceFeesTool` (fixed `FEE_AUDIT_KEYS` from
      `capital_remittance_fees.rb`; nothing else of `json_fields`). Verify: ₹1,00,000 + ₹18,000 = ₹1,18,000.
- [x] 3.4 Write the Phase 3 scenarios in `features/api/mcp_domain_tools.feature` (H13–H18, E15–E19, X14),
      `features/api/mcp_feature_gating.feature` (H4, E3, E4), `features/ai/support_assistant/coverage_gating.feature`
      (E7) and `features/security/support_assistant_coverage_isolation.feature` (X12, X13, X15), with query
      budgets.
- [x] 3.5 UI review: no screens changed in this phase.
- [x] 3.6 N+1 check under Prosopite on the 3.4 files; fix every N+1 in this change's code.
- [x] 3.7 Run the 3.4 files and the drift guard green before starting phase 4.

## 4. Fund ledger and financial statements (Phase 4)

- [x] 4.1 Add `fund_ledger_journal.yml` (area `fund_ledger`), `financial_statement.yml` (area `statements`;
      `frozen_data` unavailable) and `ListLedgerJournalsTool` (lines via journal), `ListFinancialStatementsTool`,
      `GetStatementChecksTool` (no `frozen_data` selected) (LLD › Queries and Indexes). Verify: JV-17 and
      the Q3 cash check in console.
- [x] 4.2 Write the Phase 4 scenarios in `features/api/mcp_domain_tools.feature` (H19, H20, E20),
      `features/api/mcp_feature_gating.feature` (X16) and
      `features/security/support_assistant_coverage_isolation.feature` (E23, X20),
      with query budgets.
- [x] 4.3 UI review: no screens changed in this phase.
- [x] 4.4 N+1 check under Prosopite on the 4.2 files; fix every N+1 in this change's code.
- [x] 4.5 Run the 4.2 files and the drift guard green.

## 5. Whole-change checks

- [x] 5.1 Coverage: every H/E/X ID in business-rules.md (H1–H26, E1–E27, X1–X24) has exactly one
      `# <ID> —` scenario in features/, and every such comment has an ID row.
- [x] 5.2 (2026-12-06: Brakeman — no warnings on the changed files; bundler-audit flags rack 3.2.8, which this change does not touch — Gemfile.lock unchanged — reported to the user) Security checklist: each of the 24 rows in design.md › Security is implemented as written and its
      test is green (or its `N/A — <reason>` still holds); Brakeman and bundler-audit clean for the change
      (docs/security/feature_security_checklist.md).
- [x] 5.3 Post-deploy steps: write `post_deploy_steps/add-support-assistant-coverage.md` from design.md ›
      Post-deploy steps (`area-check` per region); run `bin/rails post_deploy:lint` and
      `TEST_ENV_NUMBER=$RANDOM pcuc -n 4 features/core/post_deploy_steps.feature` green.
- [x] 5.4 Update the Support Assistant user guide FAQ (docs/user_guides) with "what can it look up" by area,
      linted with UserGuideLint. Verify: lint passes.
- [x] 5.5 (2026-12-06: 208/208 green) Run the whole change's features together green (all files in phases 1–4 plus
      `features/api/mcp_coverage_tools.feature` and `features/ai/support_assistant/`).
- [ ] 5.6 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.
