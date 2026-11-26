# Report Builder: custom fields as columns — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This document records the implementation-level decisions
> a reviewing developer must check. It adds to [design.md](design.md): link to its diagrams and
> worked examples rather than repeating them.

---

## Contents

- [Review Summary](#review-summary)
- [File Map](#file-map)
- [Schema Detail](#schema-detail)
- [Method Contracts](#method-contracts)
- [Root-key rule: every call site](#root-key-rule-every-call-site)
- [Controllers, Params and Responses](#controllers-params-and-responses)
- [Queries and Indexes](#queries-and-indexes)
- [Transactions, Locking and Concurrency](#transactions-locking-and-concurrency)
- [Background Jobs](#background-jobs)
- [External Integrations](#external-integrations)
- [Error Mapping and Logging](#error-mapping-and-logging)
- [Security Review](#security-review)
- [Configuration and Rollout](#configuration-and-rollout)
- [Test Plumbing](#test-plumbing)
- [Pattern Conformance](#pattern-conformance)
- [Security Detail](#security-detail)
- [Project Rules Checklist](#project-rules-checklist)
- [Sign-off](#sign-off)

---

## Review Summary

- **The root-key rule is the riskiest part.** About 20 places decide "related" with `key.include?(".")`; each one
  that `custom_fields.x` reaches is listed with its fix in [Root-key rule](#root-key-rule-every-call-site). A missed
  one blanks a column or drops its total (e.g. `ReportBuilderColumnType#totalable?` would never total a root
  custom Money column).
- **The firm's list loads everything once:** two `pluck` queries per `ReportBuilderCustomFields` instance, all of the
  firm's form types and fields — see [Queries](#queries-and-indexes). Bounded by the firm's form setup, not report rows.
- **One instance per request, passed down** (design [D2](design.md#d2-per-firm-list-memoised-per-request)) — new
  `custom_fields:` keyword on `ReportBuilderConfig`, `ReportBuilderQueryEngine`, `ReportBuilderHealthCheck`,
  `ReportBuilderChildAggregator`. Default builds one from the entity, so jobs need no change of shape.
- **Checkbox with exactly two options reads as the option label (type `:text`),** otherwise `:boolean` — see
  [Method Contracts](#method-contracts). Matches `form_custom_fields/display/_check_box`.
- **Related custom SQL** uses `WithCustomField.json_value_node(Arel::Table.new(table), name, as:)` inside the
  existing anchored GROUP BY — see [Queries](#queries-and-indexes).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① Firm's list | `app/packs/core/base/models/report_builder_custom_fields.rb` | New | One firm's custom fields per table; `Field` value object (type, cast, SQL kind) |
| ② Catalog | `app/packs/core/base/models/report_builder_column_catalog.rb` | Modified | `custom_fields:` / `one_per_row:` keywords; custom entries; `read_custom` |
| ③ Key reader | `app/packs/core/base/models/report_builder_column_type.rb` | Modified | `root_key?`, `custom_field_ref`, custom `relation_for` / `base_type`; `totalable?`, `default_aggregate`, `resolve_type` use `root_key?` |
| ③ Key reader | `app/packs/core/base/models/report_builder_config.rb` | Modified | `initialize(template, entity: nil, custom_fields: nil)`, `#custom_fields` |
| ④ Engine | `app/packs/core/base/models/report_builder_query_engine.rb` | Modified | `custom_fields:` kwarg; `merge`, `root_column_keys`, `sort_rows` |
| ④ Engine | `app/packs/core/base/models/report_builder_child_aggregator.rb` | Modified | `custom_fields:` kwarg; `column_path_valid?`, `db_col`, `read_value` custom branch |
| ④ Engine | `app/packs/core/base/models/report_builder_xlsx_exporter.rb` | Modified | builds config with `entity: report.entity` |
| ⑤ Pickers | `app/packs/core/base/controllers/report_builder_controller.rb` | Modified | `report_custom_fields` memo; pass to configs/engine/health check; `load_builder_columns`, `columns_for_model` |
| ⑤ Pickers | `app/packs/core/base/controllers/concerns/report_builder/wizard.rb` | Modified | `wizard_step` `@joined_columns` with `one_per_row:`; `wizard_type_icon_for` via ③ |
| ⑤ Pickers | `app/packs/core/base/views/report_builder/wizard/columns.html.erb` | Modified | *Custom* badge; search box outside the frame, rows as search targets (D12) |
| ⑤ Pickers | `app/packs/core/base/views/report_builder/wizard/joins.html.erb` | Modified | *Custom* badge on related columns |
| ⑤ Pickers | `app/packs/core/base/views/report_builder/_column_groups.html.erb` | Modified | *Custom* badge |
| ⑤ Pickers | `app/packs/core/base/views/report_builder/_tab_related.html.erb` | Modified | *Custom* badge |
| ⑥ Gatekeepers | `app/packs/core/base/controllers/report_builder_controller.rb` | Modified | `column_key_allowed?`, `store_default_aggregate`, `auto_join_for` |
| ⑥ Gatekeepers | `app/packs/core/base/models/report_spec_validator.rb` | Modified | config with entity; `catalog_column?` / `catalog_column_problems` via ③ |
| ⑥ Gatekeepers | `app/packs/core/base/models/report_spec_pruner.rb` | Modified | `kept_config` with entity |
| ⑥ Gatekeepers | `app/packs/core/base/models/report_spec_applier.rb` | Modified | configs with `entity: report.entity`; `aggregates_for` via `root_key?` |
| ⑥ Gatekeepers | `app/packs/core/base/models/report_builder_health_check.rb` | Modified | `custom_fields:` kwarg; `blank_columns`, `currencies_behind`, `default_totals` via ③ |
| ⑦ AI | `app/packs/core/base/services/report_draft_generator.rb` | Modified | `own_columns`, `related_data` include custom fields |
| ⑧ Report page | `app/packs/core/base/views/reports/show.html.erb` | Modified | *Edit columns* for builder reports |
| ⑧ Report page | `app/packs/misc/grid_view_preferences/controller/grid_view_preferences_controller.rb` | Modified | `configure_grids` redirect for builder reports |
| Tests | `features/core/report_builder/custom_fields.feature` | New | H1–H8, H11–H13, E1–E10, E12–E16, X1–X5 (H12, H13, E16 in the browser) |
| Tests | `features/step_definitions/report_builder_custom_fields_steps.rb` | New | shared setup |
| ⑤ Pickers | `app/packs/core/base/views/report_builder/_custom_badge.html.erb` | New | the one *Custom* tag every picker renders |
| ⑤ Pickers | `app/javascript/controllers/report_builder_select_controller.js` | Modified | `rowTargetConnected` re-applies the search to re-rendered rows; opens only `<details>` holding rows (D12) |
| ⑤ Pickers | `app/packs/core/base/views/report_builder/wizard/aggregates.html.erb` | Modified | *Custom* badge + icon in the Summarize step's "Add a column"; custom fields left out of its pivot form; search box outside the frame (D12) |
| ⑤ Pickers | `app/packs/core/base/views/report_builder/_column_menu.html.erb` | Modified | no Total on a root custom column (E14) |
| ⑦ AI | `app/packs/core/base/views/report_builder/_draft_understood.html.erb` | Modified | root custom column carded as the row's own (E15) |
| ⑥ Gatekeepers | `app/packs/core/base/views/report_builder/_health.html.erb` | Modified | passes the request's custom field list |
| Tests | `features/step_definitions/report_builder_steps.rb`, `report_builder_editor_steps.rb` | Modified | braced hash for `ReportBuilderConfig.new` |
| Tests | `features/core/grid_columns_inline_settings.feature` | Modified | H9, H10, E11, X6, X7 |
| Tests | `features/step_definitions/grid_columns_inline_settings_steps.rb` | Modified | builder-report steps if not reusable |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here, and nothing here is missing from it
- [ ] Files follow the pack layout (`app/packs/<domain>/<sub_domain>/...`) and Packwerk boundaries
- [ ] `Current` is not modified (design D2)

---

## Schema Detail

N/A — no tables, columns or indexes change. Keys reuse `grid_view_preferences.key` (string); values come from
existing `json_fields` columns.

**Reviewer checks**
- [ ] No migration in the diff; `db/schema.rb` and `db/schema_test.rb` untouched by this change

---

## Method Contracts

**`ReportBuilderCustomFields`** (Model — plain Ruby, no table)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.new(entity)` | `Entity` or nil | instance | — | none (lazy) | Yes |
| `#fields_for(klass)` | `Class` | `Array<Field>`, label-sorted; `[]` when entity nil or no form type | — | 2 queries on first call per instance | Yes (memo) |
| `#field(klass, name)` | `Class`, `String` | `Field` or nil | — | same memo | Yes |

**`ReportBuilderCustomFields::Field`** (`Data.define(:name, :label, :field_type, :options, :sources, :other_labels, :hint)`) — `field_type` is `"Mixed"` when the forms disagree (reads as text); `#source_title` is the Custom tooltip

| Method | Returns | Rule |
|---|---|---|
| `#base_type` | `:number` / `:date` / `:boolean` / `:text` | NumberField, Money → `:number`; DateField → `:date`; CheckBox with ≠ 2 options → `:boolean`; CheckBox with 2 options and everything else → `:text` |
| `#cast(raw)` | typed value or nil | an Array (multi-select) → `"A, B"`; a MultiSelect's JSON text from SQL → `"A, B"`; blank / `"null"` → nil; `:number` → `BigDecimal` or the raw string when unreadable; `:date` → `Date` via `WithCustomField.normalize_date_value` then `Date.iso8601`, raw on failure; CheckBox → `true`/`false` (`"true"`, `true`, `"1"`, `1`) or the option label when 2 options; else `to_s` |

- Forms: those whose name the table declares (`workflow_rule_form_type_names`, else `[base_class.name]`), every tag.
- Merge by `name`: first non-blank label; differing types → `"Mixed"`; `sources` in form id order; `hint` = up to 2 sources (+N more) only when the field is on some, not all, of the table's forms.
- Excluded: `field_type` nil, `GridColumns`, `Header`, `File` (case-insensitive) — none holds a value in `json_fields`.
- Label: `label.presence || name.humanize.titleize` (same as `FormCustomField#human_label`, computed from the plucked
  columns so no model instantiation).

**`ReportBuilderConfig`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#initialize(template, entity: nil, custom_fields: nil)` | Hash, Entity, `ReportBuilderCustomFields` | — | — | none | Yes |
| `#custom_fields` | — | given instance, else `ReportBuilderCustomFields.new(entity)` memoised | — | lazy | Yes |

**`ReportBuilderColumnType`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#root_key?(clean_key)` | String | true when no dot or starts with `custom_fields.` | — | — | Yes |
| `#custom_field_ref(clean_key)` | String | `{ relation: String or nil, klass:, name:, field: Field or nil }` or nil when not a custom key | — | — | Yes |
| `#relation_for(clean_key)` | String | nil for root custom keys; for `a.b.custom_fields.x` the part before `.custom_fields.`; else today's rule | — | — | Yes |
| `#base_type(clean_key)` | String | custom → `field.base_type`, or `:unknown` when the field is gone; else today | — | — | Yes |

**`ReportBuilderColumnCatalog`** (class methods)

| Method | Arguments | Returns | Change |
|---|---|---|---|
| `.columns_for(klass, custom_fields: nil)` | | entries | + custom entries `{key:, raw_key:, label:, raw_label:, custom: true, field_type:}` |
| `.related_columns_for(klass, custom_fields: nil, one_per_row: false)` | | entries | + custom entries only when `one_per_row` |
| `.grouped_for(config, relation = nil)` | | groups | passes `config.custom_fields` and `one_per_row` from `config.column_type.strategy_for(relation) == :anchored_one`; keeps custom keys ending `_id`/`_cents`; entries gain `custom:` |
| `.label_for(config, key)` | | String | finds custom labels the same way |
| `.read_custom(record, field)` | record, `Field` | typed value | `field.cast(record.json_fields&.[](field.name))`; rescue → nil + warn (as `read`) |

**`ReportBuilderChildAggregator`** (Service)

| Method | Change |
|---|---|
| `#initialize(..., custom_fields: nil)` | stores the instance |
| `#column_path_valid?(col)` | when a segment is `custom_fields`: walk the associations before it, then require `custom_fields.field(klass, name)` |
| `#db_col(col)` | custom → `WithCustomField.json_value_node(Arel::Table.new(klass.table_name), name, as: :text).to_sql` — typed afterwards by `Field#cast` (E21) |
| `#read_value(col, raw, agg)` | custom → `field.cast(raw)` (MySQL returns strings; SQLite may return numerics) |

**`ReportBuilderQueryEngine`** (Service)

| Method | Change |
|---|---|
| `#initialize(..., custom_fields: nil)` | config built with `entity:` and `custom_fields:`; passes the instance to every `ReportBuilderChildAggregator` |
| `#merge` | branch order: related standard/custom (not `root_key?`) → today; root custom → `read_custom`; root standard → `read` |
| `#root_column_keys` | `select { root_key? }` minus custom keys (no preloads for them) |
| `#sort_rows` | sort value: custom `:number` / `:date` — an unreadable value counts as nil; check box → 0/1 (E22); Calculation → numbers numerically, then text (E23) |

**`ReportBuilderHealthCheck`** (Model) — `#initialize(report:, entity:, user:, custom_fields: nil)`; see [call sites](#root-key-rule-every-call-site).

**Reviewer checks**
- [ ] Every raised error is handled by a caller or listed in Error Mapping
- [ ] `ReportBuilderCustomFields` never stores state on the class (no class ivars, no `class_attribute`)
- [ ] `Field#cast` never raises (unit-tested through E8, E9 scenarios)

---

## Root-key rule: every call site

Every place `custom_fields.x` or `rel.custom_fields.x` reaches today, and its change. A row marked "safe" needs no
code change but is covered by a scenario.

| File:line (main @ 1053e13df0) | Today | Change | Covered by |
|---|---|---|---|
| `report_builder_column_type.rb:54` `default_aggregate` | `unless key.include?(".")` | `if root_key?` → nil | H6 |
| `report_builder_column_type.rb:88` `totalable?` | `true unless include?(".")` | `true if root_key?` | H6 |
| `report_builder_column_type.rb:157` `resolve_type` | `base_type unless include?(".")` | `base_type if root_key?` | H5, H7 |
| `report_builder_column_type.rb` `resolve_column` | splits on dots, walks associations | custom key → `[klass, name]` via `custom_field_ref` | H4 |
| `report_builder_query_engine.rb:302` `root_column_keys` | `reject include?(".")` | `select root_key?`, drop custom | H3 |
| `report_builder_query_engine.rb:421` `merge` | `if include?(".")` | `unless root_key?` | H3, H4 |
| `report_builder_query_engine.rb` `pass2` | groups keys by `relation_for` | safe — root custom `relation_for` is nil | H4 |
| `report_builder_child_aggregator.rb:235` `db_col` | dotted → table.column | custom branch first | H4 |
| `report_builder_child_aggregator.rb:220` latest select | `c.include?('.')` | safe — one-per-row uses `"value"`, never latest (many-per-row refused) | X2 |
| `report_builder_health_check.rb:81` `blank_columns` | `next unless include?(".")` | root custom: warn when field gone; related custom: same on related class | H11, E10 |
| `report_builder_health_check.rb:135` `currencies_behind` | dotted → related | `unless root_key?` | H6 |
| `report_builder_health_check.rb:192` `default_totals` | dotted | `unless root_key?` | H6 |
| `report_spec_applier.rb:119` `aggregates_for` | dotted → default total | `next if root_key?` | H8 |
| `report_spec_validator.rb:89` | dotted → relation | `root_key? ? nil : relation_for` | H8, X4 |
| `report_builder_controller.rb:661` `column_key_allowed?` | dotted → related | ③ + ② with firm and `one_per_row` | X1, X2 |
| `report_builder_controller.rb:731` `store_default_aggregate` | dotted | `return if root_key?` | H3 |
| `report_builder_controller.rb:698` `auto_join_for` | 2-part keys only | use `relation_for`; `rel.custom_fields.x` auto-joins `rel` when one-per-row | H4 |
| `report_builder_pivot_aggregator.rb:199-255` | dotted | safe — pivots on custom fields not offered (deferred) | — |
| `wizard.rb` `wizard_type_icon_for` | `model_columns_hash` | custom key → icon from `base_type` | H1 |

**Reviewer checks**
- [ ] `grep -n 'include?("\.")' app/packs/core/base` on the branch shows only rows marked "safe" above
- [ ] Every "Change" row has its scenario passing

---

## Controllers, Params and Responses

No new actions. Changed actions:

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `ReportBuilderController#add_column` | `key`, `keys[]`, `name`, `label` (unchanged) | `update?` (unchanged) | unchanged turbo stream / redirect | refused keys → existing toast "… isn't available in this report." |
| `ReportBuilderController#wizard_step`, `#edit`, `#preview` | unchanged | `update?` / `show?` unchanged | unchanged | unchanged |
| `GridViewPreferencesController#configure_grids` | `owner_type`, `owner_id` (unchanged) | `configure_grids?` (unchanged, before redirect) | builder report → `redirect_to edit_report_builder_path(@parent, tab: "columns")`; else unchanged | other firm → `NotAuthorizedError` → Access Denied (unchanged) |
| `ReportsController#show` (view only) | — | `edit?` gates *Edit columns* | link | — |

- `report_custom_fields` is a private memo (`@report_custom_fields ||= ReportBuilderCustomFields.new(current_user.entity)`).
- Every `ReportBuilderConfig.new(@report.template)` in the controller (10 sites) becomes a private
  `builder_config(template = @report.template)` that passes `custom_fields: report_custom_fields`.

**Reviewer checks**
- [ ] No action without `authorize` / `policy_scope`
- [ ] Permitted params can't set `entity_id`, `user_id` or other ownership fields
- [ ] Redirect target built from `@parent` (a found `Report`), never from params
- [ ] No new breadcrumbs needed (no new page)

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `ReportBuilderCustomFields` (1) | `FormType.where(entity_id:).order(:id).pluck(:id, :name)` | `index_form_types_on_entity_id` | 10–60 | once per instance |
| `ReportBuilderCustomFields` (2) | `FormCustomField.where(form_type_id: ids).where.not(field_type: nil).order(:form_type_id, :position).pluck(:form_type_id, :name, :label, :field_type, :meta_data)` | `index_form_custom_fields_on_form_type_id` | 50–2,000 | once per instance; `GridColumns` / `Header` / `File` dropped in Ruby (case-insensitive) |
| Root custom values | none — `json_fields` is on the row `pass1` already loads | — | — | — |
| One-per-row related custom | existing anchored query + `MAX(NULLIF(NULLIF(investor_kycs.json_fields ->> '$.risk_rating','null'),'')) AS rb_…_value` | existing join path | root ids page | one query per relation (unchanged count) |

- `json_value_node` builds `->>` with `build_quoted("$.name")`: the name is quoted as a string literal, never an
  identifier, and is already an allowlisted field name from ①.

**Reviewer checks**
- [ ] Every query is scoped by `entity_id` (query 1) or by ids from it (query 2)
- [ ] No N+1 on list pages. No unbounded loads
- [ ] Every page / frame / job from design.md's **Query budget** has its preloads and grouped
      queries named here; nothing inside a row loop issues a query
- [ ] The phase's features run clean under Prosopite (`PROSOPITE=1 … cucumber`) for this change's code

---

## Transactions, Locking and Concurrency

N/A — no new writes. `add_column` keeps its `Report.transaction`; `auto_join_for` / `store_default_aggregate` keep
their existing `update!` calls.

**Reviewer checks**
- [ ] No new transaction or lock introduced

---

## Background Jobs

No new jobs. Existing jobs that now see custom fields:

| Job | Change | Firm source |
|---|---|---|
| `ReportBuilderExportJob` → `ReportBuilderXlsxExporter` | config with `entity: report.entity` | the report's `entity_id` |
| `ReportDraftJob` → `ReportDraftGenerator` | `own_columns` / `related_data` read ② with `ReportBuilderCustomFields.new(@entity)` | the job's entity (unchanged) |
| Scheduled delivery (report-builder-delivery) | via the exporter | the report's entity |

**Reviewer checks**
- [ ] A job that runs twice, or out of order, is harmless (read-only)
- [ ] Jobs never use a field list built for another entity

---

## External Integrations

N/A — the AI call is the existing `LlmService.ruby_llm_chat`; only prompt text grows.

**Reviewer checks**
- [ ] No new external call

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| any `StandardError` reading a root custom value | `read_custom` | rescue in `read_custom` | blank cell | `Rails.logger.warn "[ReportBuilder] could not read custom_fields.<name> <Class> id=<id>"` |
| `ArgumentError` / `Date::Error` casting | `Field#cast` | rescued inside `cast` | raw value | none (expected for legacy data) |
| `ActiveRecord::StatementInvalid` from the related query | aggregator | existing `load_preview_state` rescue | existing preview error box | existing warn |
| field deleted after column added | — | `base_type` → `:unknown`, read → nil | blank + health warning "`<column label>` will be blank — `<name>` isn't a custom field of `<table label, lower case>`" (tab Columns), same shape as today's "isn't a field of" warning | none |

**Reviewer checks**
- [ ] No bare `rescue => e` that swallows errors silently
- [ ] Log lines carry the class, record id and field name

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | No new action; existing `update?` / `configure_grids?` run before anything new |
| Tenant isolation | ① built from `current_user.entity` (requests) or `report.entity` (jobs); never class-level; ② returns only that firm's fields |
| Secrets | N/A — none stored |
| Input / output sanitisation | Field names reach SQL only as quoted literals via `json_value_node`; labels rendered via ERB escaping |
| Mass assignment | Unchanged permitted params |

**Reviewer checks**
- [ ] A user from another entity cannot reach any record through any route, job or MCP tool (X1, X3, X6)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | None — additive; invisible until a custom column is added |
| Cron / schedules | None |
| Deploy order | Code only |
| Rollback | Revert the code; saved custom columns then read blank (no data to clean) |

**Reviewer checks**
- [ ] Safe to deploy with the feature unused, and safe to roll back

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/core/report_builder/custom_fields.feature` | fake AI chat from `report_builder_assistant_steps.rb` (`LlmService.ruby_llm_chat`); prompt recorder for X5 | `:entity`, `:investor_kyc`, `:capital_commitment`, `:user` (no `form_type` / `form_custom_field` factories exist — steps create them with `FormType.create!` / `FormCustomField.create!`) | `Given Acme's KYC form has custom fields:` (table); `Given these KYC custom values:`; `Then the {string} picker lists {string} as custom`; `Then opening the report {string} runs at most {int} database queries` (new; same `sql.active_record` counter as `fund_ledger_steps.rb:1779`) |
| `features/core/grid_columns_inline_settings.feature` | — | `:report` with `report_builder: true` | `Given a Report Builder report {string}` (reuse `report_builder_steps.rb` if present) |

- Every scenario starts with a `# H1 — …` style comment naming its ID (design.md Worked examples).
- Run: `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber <file>`; one worker only.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `ReportBuilderCustomFields` | plain model (value lookup) | `core/base` | `.new(entity)`, `#fields_for`, `#field` | `GridColumnOptions` (query shape), `ReportBuilderFundTarget` (small core/base model) |
| `ReportBuilderCustomFields::Field` | value object (`Data.define`) | `core/base` | `#base_type`, `#sql_kind`, `#cast` | — |

- No controller logic added beyond passing the memo and one redirect.

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `ReportBuilderController#add_column` (custom keys) | `ReportPolicy#update?` | existing `set_report` (`Report.find`) then `authorize @report, :update?` (unchanged) | unchanged | key checked against ① for `current_user.entity` | X1, X2 |
| `GridViewPreferencesController#configure_grids` (redirect) | `GridViewPreferencePolicy#configure_grids?` | `find_parent` + `parent_in_users_firms?` | `owner_type`, `owner_id` | owner's entity in user's firms | X6 |
| `ReportDraftGenerator` AI call | job's existing checks | job's entity | — | prompt built from ① of that entity; names only | X5 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13 Stored paths | `GridViewPreference#key_is_attribute_path` → `SafeAttributePath.segments!` (accepts names after `custom_fields`); root reads `json_fields[name]`, never `send` | `grid_view_preference.rb`, `report_builder_column_catalog.rb` | X1 |
| 16 Enforce at the endpoint | *Edit columns* hidden without `edit?`; builder `edit` authorizes `update?` | `reports/show.html.erb`, `report_builder_controller.rb` | X7 |
| 21 PII and secrets | custom values shown only for rows the user's Pundit scope returns (unchanged `visible_roots` and child scope) | `report_builder_query_engine.rb`, `report_builder_child_aggregator.rb` | X3 |
| 14, 15, 17–20, 22–24 | N/A — no file names, hosts, impersonation paths, money approval, flags, security events, emails, front-end HTML or inbound changes | — | — |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | `pluck` results are arrays; no relation predicates |
| Dedup in SQL (`distinct.pluck`), batch bulk operations | Applies | dedup by name needs order-aware first-wins → done in Ruby over ≤ 2,000 plucked rows; no bulk writes |
| Select only needed columns when loading many `account_entries` | N/A | no `account_entries` loads added (AccountEntry reports read `json_fields` already loaded) |
| Screen dates via `l(...)`; email dates via `EmailDateLocalization` | Applies | custom dates go through the existing formatter `localize` |
| Date inputs use `f.date_field` | N/A | no inputs |
| Every query entity-scoped; Pundit on every action | Applies | query 1 by `entity_id`; no new action |
| MCP tool surfaces changed only via the ontology YAML | N/A | no MCP tool changes |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | two feature files above |
| `bundle exec rubocop` clean incl. `IRM/RelationBlankPresent` | Applies | run on every modified file |
| No query inside a row loop; features clean under `PROSOPITE=1` | Applies | E13 asserts constant query count for 3 vs 30 rows |
| Screens copy the reference screen; help as tooltips; no new CSS | Applies | badge `bg-info-subtle text-info` with a tooltip; no CSS |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
