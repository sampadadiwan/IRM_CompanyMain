# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist
> (breadcrumbs, lazy tabs, Turbo streams, stats cards, filters, Actions dropdown, tooltips/help,
> full width); (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in
> this change's code; (c) run the phase's Cucumber features green. Do not start the next phase
> until all three pass — fix the phase you're on rather than coming back later.
>
> Cucumber runs: one worker only, `TEST_ENV_NUMBER=$RANDOM`, Redis up on 6379, wait on the run's PID.
> Every scenario has a `# <ID> — <path in plain words>` comment above it; code carries the same IDs.

## 1. Own custom fields: list, key rule, picker, read, type

- [x] 1.1 Add `ReportBuilderCustomFields` and its `Field` value object (lld [Method Contracts](lld.md#method-contracts),
      [Queries](lld.md#queries-and-indexes)): two `pluck` queries per instance, GridColumns / blank types dropped,
      dedup by name (form type id, position), `base_type` / `sql_kind` / `cast` as specified. No class-level state.
      Verify: `bin/rails runner` on a dev firm prints its InvestorKyc fields; `bundle exec rubocop` on the file is clean.
- [x] 1.2 `ReportBuilderConfig#initialize(template, entity: nil, custom_fields: nil)` and `#custom_fields`
      (lld Method Contracts). Verify: existing `features/core/report_builder/config.feature` still green.
- [x] 1.3 `ReportBuilderColumnType`: `root_key?`, `custom_field_ref`, custom `relation_for` / `base_type` /
      `resolve_column`; switch `default_aggregate`, `totalable?`, `resolve_type` to `root_key?`
      (lld [Root-key rule](lld.md#root-key-rule-every-call-site), rows for `report_builder_column_type.rb`).
      Verify: existing `aggregation.feature`, `totals.feature`, `display_formatting.feature` green.
- [x] 1.4 `ReportBuilderColumnCatalog`: `custom_fields:` keyword on `columns_for`, `grouped_for`, `label_for`;
      custom entries with `custom: true`; `grouped_for` keeps custom keys ending `_id`/`_cents`; `read_custom`
      (lld Method Contracts). Verify: existing `column_catalog.feature` green.
- [x] 1.5 `ReportBuilderQueryEngine`: `custom_fields:` kwarg; `root_column_keys`, `merge`, `sort_rows` per lld
      Root-key rule rows. `ReportBuilderXlsxExporter` builds its config with `entity: report.entity`.
      Verify: existing `query_engine.feature`, `view_sort.feature`, `xlsx_exporter.feature` green.
- [x] 1.6 `ReportBuilderController`: `report_custom_fields` memo and private `builder_config`; replace the 10
      `ReportBuilderConfig.new(@report.template)` sites; pass the memo to the engine and health check;
      `load_builder_columns` / `columns_for_model` pass it to the catalog; `column_key_allowed?`,
      `store_default_aggregate` use `root_key?` (lld [Controllers](lld.md#controllers-params-and-responses)).
      Verify: existing `editor_columns.feature`, `security.feature` green.
- [x] 1.7 `ReportBuilderHealthCheck`: `custom_fields:` kwarg; `blank_columns` warning text for a deleted root custom
      field as in lld [Error Mapping](lld.md#error-mapping-and-logging); `currencies_behind`, `default_totals` via
      `root_key?`. Verify: existing `editor_health.feature` green.
- [x] 1.8 Pickers: *Custom* badge (`bg-info-subtle text-info`, tooltip "A field your firm added to this form") in
      `wizard/columns.html.erb` and `_column_groups.html.erb`; `wizard_type_icon_for` reads ③ for custom keys
      (lld File Map ⑤). Verify: the Columns step on a dev KYC report shows custom fields with the badge.
- [x] 1.9 Add ID comments in code for the paths this phase implements (H1–H3, H5–H7, H11, E1–E4, E7–E10, E12, X1, X3).
      Verify: `grep -rn "H1\b\|E8\b\|X3\b" app/packs/core/base` finds them.
- [x] 1.10 Write `features/core/report_builder/custom_fields.feature` (header links to design.md#worked-examples) and
      `features/step_definitions/report_builder_custom_fields_steps.rb` (shared setup from design.md, form types and
      fields created with `FormType.create!` / `FormCustomField.create!`) covering **H1, H2, H3, H5, H6, H7, H11,
      E1, E2, E3, E4, E7, E8, E9, E10, E12, X1, X3**.
- [x] 1.11 UI review: screenshot Guided setup › Columns and the builder Columns tab beside themselves on `main`
      (design.md *Screen standards*); badge, tooltip, icon alignment match; fix differences.
- [x] 1.12 N+1 check: truncate `log/prosopite.log`, run
      `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/report_builder/custom_fields.feature`,
      fix every N+1 whose stack is in this change's code; list shared-code ones with call sites. Never commit the log.
- [x] 1.13 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/report_builder/custom_fields.feature`
      plus the existing `features/core/report_builder/` folder in chunks, and confirm green before starting phase 2.

## 2. Custom fields of one-per-row related data

- [x] 2.1 `ReportBuilderColumnCatalog.related_columns_for(klass, custom_fields:, one_per_row:)`; `grouped_for` passes
      `one_per_row` from `strategy_for(relation) == :anchored_one` (lld Method Contracts, design D8).
      Verify: Related data tab on a dev commitment report lists Investor KYC custom fields; a KYC report's
      Capital commitments lists none.
- [x] 2.2 `ReportBuilderChildAggregator`: `custom_fields:` kwarg; `column_path_valid?`, `db_col`
      (`WithCustomField.json_value_node(Arel::Table.new(table), name, as: field.sql_kind).to_sql`), `read_value`
      custom branches; the engine passes the instance (lld Method Contracts, [Queries](lld.md#queries-and-indexes)).
      Verify: existing `related_data.feature`, `aggregation.feature` green.
- [x] 2.3 Controller and wizard: `load_builder_columns` and `Wizard#wizard_step` build `@joined_columns` with
      `custom_fields:` and `one_per_row:`; `column_key_allowed?` refuses many-per-row custom keys; `auto_join_for`
      uses `relation_for` (lld Root-key rule rows for `report_builder_controller.rb`, `wizard.rb`).
      Verify: existing `wizard.feature` green.
- [x] 2.4 `ReportBuilderHealthCheck#blank_columns` for related custom keys (field gone on the related class).
      Verify: `editor_health.feature` green.
- [x] 2.5 *Custom* badge in `wizard/joins.html.erb` and `_tab_related.html.erb`. Verify: visible on a dev commitment
      report after adding Investor KYC.
- [x] 2.6 ID comments in code for H4, E5, E6, E13, X2.
- [x] 2.7 Extend `features/core/report_builder/custom_fields.feature` with **H4, E5, E6, E13, X2**; E13 uses a new
      `Then opening the report {string} runs at most {int} database queries` step (same counter as
      `fund_ledger_steps.rb:1779`), measured on 3 and 30 KYCs, budget written as the measured count on `main` + 2.
- [x] 2.8 UI review: Guided setup › Related Data columns and builder Related data tab beside `main`; fix differences.
- [x] 2.9 N+1 check under Prosopite for `custom_fields.feature`; fix every N+1 in this change's code.
- [x] 2.10 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/report_builder/custom_fields.feature`
      and `features/core/report_builder/related_data.feature` green before starting phase 3.

## 3. AI draft uses custom fields

- [x] 3.1 `ReportDraftGenerator#own_columns` and `#related_data` list custom fields (`key | label | type (custom)`;
      related only for `(one)` relations) from `ReportBuilderCustomFields.new(@entity)` (lld File Map ⑦).
      Verify: `bin/rails runner` printing `spec_prompt("InvestorKyc")` for a dev firm shows its custom fields and
      no values.
- [x] 3.2 `ReportSpecValidator`, `ReportSpecPruner` (`kept_config`), `ReportSpecApplier` (configs with
      `entity: report.entity`; `aggregates_for` via `root_key?`) per lld Root-key rule rows.
      Verify: existing `assistant.feature`, `starting_points.feature`, `templates.feature` green.
- [x] 3.3 ID comments in code for H8, X4, X5.
- [x] 3.4 Extend `features/core/report_builder/custom_fields.feature` with **H8, X4, X5**, reusing the fake AI chat
      from `report_builder_assistant_steps.rb`; X5 asserts on the recorded prompt text.
- [x] 3.5 UI review: no screens changed in this phase (draft page renders the same component).
- [x] 3.6 N+1 check under Prosopite for `custom_fields.feature` and `assistant.feature`.
- [x] 3.7 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/report_builder/custom_fields.feature
      features/core/report_builder/assistant.feature` green before starting phase 4.

## 4. Report page: Edit columns instead of Configure Grids

- [x] 4.1 `reports/show.html.erb`: for `@report.report_builder?` show *Edit columns*
      (`edit_report_builder_path(@report, tab: "columns")`, tooltip "Opens the builder on its Columns tab") instead
      of Configure Grids, inside the existing `policy(@report).edit?` block (lld File Map ⑧).
      Verify: dev builder report page shows the button; a classic report still shows Configure Grids.
- [x] 4.2 `GridViewPreferencesController#configure_grids`: after `authorize … :configure_grids?`, redirect a
      `Report` owner with `report_builder?` to `edit_report_builder_path(@parent, tab: "columns")`
      (lld [Controllers](lld.md#controllers-params-and-responses)). Verify: dev URL from H10 lands on the builder.
- [x] 4.3 ID comments in code for H9, H10, E11, X6, X7.
- [x] 4.4 Extend `features/core/grid_columns_inline_settings.feature` with **H9, H10, E11, X6, X7** (steps in
      `grid_columns_inline_settings_steps.rb`, reusing report-builder steps where they exist).
- [x] 4.5 UI review: report page beside `main` (design.md *Screen standards* row "Reports › report page").
- [x] 4.6 N+1 check under Prosopite for `grid_columns_inline_settings.feature`.
- [x] 4.7 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/grid_columns_inline_settings.feature
      features/security/grid_columns_inline_settings_isolation.feature` green before starting phase 5.

## 6. Search in Guided setup's column lists (added after review — design D12)

- [x] 6.1 Search box above the Columns step's list and the Summarize step's related lists, outside the frames the
      Add buttons re-render, wired to `report-builder-select`; rows carry `data-search-text` (label, "custom",
      related data name). Verify: typing "custom" on a dev KYC report leaves only Custom rows.
- [x] 6.2 `report_builder_select_controller.js`: `rowTargetConnected` re-applies the typed search to rows rendered
      after an Add; opens only the `<details>` holding rows. Verify: E16 fails with the hook removed, passes with it.
- [x] 6.3 Extend `features/core/report_builder/custom_fields.feature` with **H12, H13, E16** (browser scenarios).
- [x] 6.4 UI review: both steps screenshotted with "custom" typed; Summarize's pivot section stays closed.
- [x] 6.5 N+1 check: no new queries (client-side filter only).
- [x] 6.6 Run `custom_fields.feature`, `builder_ui.feature`, `editor_columns.feature`, `wizard.feature` green; user
      guide updated (Guided setup steps, custom fields, Configure Grids → Edit columns).

## 7. Code review fixes (design log 12–14)

- [x] 7.1 KYC subtype forms: `ReportBuilderCustomFields` reads every form name the table declares
      (`workflow_rule_form_type_names`); shared fields merge (first non-blank label; differing types → text); fields
      carry their forms (hint, Custom tooltip, search). Verify: firm 1097 offers 314 KYC fields instead of 0.
- [x] 7.2 Multi-select joins "A, B"; related custom values read as text in SQL; check box and Calculation sorts;
      health warning for many-per-row custom columns; Excel header via `root_key?`; catalog order untouched without
      custom fields.
- [x] 7.3 Background's KYC fields moved to an "IndividualKyc" form; **E17–E26** added to `custom_fields.feature`.
      Mutation checks: undoing the subtype fix fails H1 and E17; restoring the SQL number cast fails E21.
- [x] 7.4 UI review: form hints in Guided setup and the builder picker.
- [x] 7.5 Run `features/core/report_builder/` and `grid_columns_inline_settings.feature` green.

## 5. Whole-change checks

- [x] 5.1 Root-key sweep: `grep -n 'include?("\.")' app/packs/core/base` shows only rows marked "safe" in lld
      [Root-key rule](lld.md#root-key-rule-every-call-site).
- [x] 5.2 Coverage: every H/E/X ID in design.md Worked examples (H1–H13, E1–E26, X1–X7) has exactly one
      `# <ID> —` scenario in features/, and every such comment has an ID row.
- [x] 5.3 Full regression: run `features/core/report_builder/` and `features/core/grid_columns_*.feature` in chunks,
      one worker, all green.
- [x] 5.4 `bundle exec rubocop` on every modified file clean (incl. `IRM/RelationBlankPresent`).
- [x] 5.5 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its
      test is green (or its `N/A — <reason>` still holds); `bundle exec brakeman` and bundler-audit clean for the
      change (docs/security/feature_security_checklist.md).
- [x] 5.6 Post-deploy steps: write `post_deploy_steps/report-builder-custom-fields.md` with `None — additive change,
      no flags, data changes or rake tasks`; run `bin/rails post_deploy:lint` and
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [x] 5.7 Update design.md with a "Changed during the build" table for anything the build changed.
- [x] 5.8 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.
