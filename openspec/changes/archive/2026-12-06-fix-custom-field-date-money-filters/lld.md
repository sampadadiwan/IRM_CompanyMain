# Custom-field Date & Money Filters — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/forms/custom-field-filters/spec.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.**

---

## Contents

- [Review Summary](#review-summary)
- [File Map](#file-map)
- [Schema Detail](#schema-detail)
- [Method Contracts](#method-contracts)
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

- `NULLIF(NULLIF(->>, 'null'), '')` for **every** kind, including text — changes `not_null` / `not_eq` results for Text custom fields too, and auto-assignment Number rules. See [Method Contracts](#method-contracts) and [design D1](design.md#d1-empty-values-become-sql-null-in-one-expression).
- `SUBSTR(…, 1, 10)` instead of a DATE cast. See [design D2](design.md#d2-dates-compare-on-the-first-10-characters).
- `before_validation` normaliser added to `WithCustomField`, a concern on ~20 models. Guard and no-query rule are in [Method Contracts](#method-contracts).
- Clean-up script uses MySQL-only SQL (`JSON_TYPE`, `REGEXP`) and `update_all` by id. See [Queries and Indexes](#queries-and-indexes).
- Kind token `"number"` is not a Rails type; JS adds a branch for it only. See [design D3](design.md#d3-field-kind-token-not-rails-column-types).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① Field kinds | `app/packs/misc/form_custom_fields/models/concerns/with_custom_field.rb` | Modified | `cf_filter_kinds` class method; `CF_FILTER_KINDS` map |
| ① Field kinds | `app/packs/core/base/helpers/application_helper.rb` | Modified | `ransack_filter_attribute_types` merges kinds (own + association) |
| ② Value input | `app/packs/core/base/views/layouts/_condition_fields.html.erb` | Modified | Initial render: `type="number"` on the text input for `"number"` |
| ② Value input | `app/javascript/controllers/filter_controller.js` | Modified | `NUMBER_TYPES`; `toggleValueField` sets `textInput.type` |
| ③ Comparison builder | `with_custom_field.rb` | Modified | `define_cf_ransacker` passes `as:`; `json_field_number` passes `as: :number` |
| ④ Value reader | `with_custom_field.rb` | Modified | `json_value_node(table, key, as:)` with NULLIF / SUBSTR / CAST |
| ⑤ Date reader | `with_custom_field.rb` | Modified | `WithCustomField.normalize_date_value` |
| ⑥ Save-time normaliser | `with_custom_field.rb` | Modified | `before_validation :normalize_custom_date_fields` |
| ⑦ One-time clean-up | `docs/operations/custom_field_date_cleanup.md` | New | Console script + instructions |
| Post-deploy | `post_deploy_steps/fix-custom-field-date-money-filters.md` | New | Steps from design |
| Tests | `features/core/custom_field_filter_search.feature` | Modified | H1–H5, E1–E6, E8–E10 |
| Tests | `features/step_definitions/custom_field_filter_search_steps.rb` | Modified | New steps (see Test Plumbing) |
| Tests | `features/misc/custom_field_date_normalisation.feature` | New | H6, H7, E11, E12, E13, X1, X2 |
| Tests | `features/step_definitions/custom_field_date_normalisation_steps.rb` | New | Import-style assignment steps |
| Tests | `features/core/workflow_rule_conditions.feature` | Modified | E7 |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here, and nothing here is missing from it
- [ ] Files follow the pack layout; the helper in `core/base` calls only public class methods of `WithCustomField` (already a dependency via `register_cf_ransackers`)
- [ ] The new `.feature` / steps file names don't already exist (checked: neither does)

---

## Schema Detail

N/A — no tables or columns change.

**Reviewer checks**
- [ ] `db/schema.rb` and `db/schema_test.rb` are untouched in the diff

---

## Method Contracts

**`WithCustomField`** (Concern, class-level)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `WithCustomField.json_value_node(table, key, as: :text)` | `Arel::Table`, `String`, `:text \| :number \| :date` | Arel node | `ArgumentError` on unknown `as:` | none | Yes |
| `WithCustomField.normalize_date_value(value)` | anything | `"YYYY-MM-DD"` String, or `value` unchanged | never (rescues `Date::Error`, `ArgumentError`, `TypeError`, `RangeError`) | none | Yes — ISO in, same ISO out |
| `Model.cf_filter_kinds` | — | `Hash{String => "date" \| "number"}` for `Current.user.entity_id` | — | none | Yes |
| `Model.define_cf_ransacker(name)` | String | — | — | defines ransacker (unchanged shape) | Yes (existing guard) |
| `#normalize_custom_date_fields` (private, `before_validation`) | — | — | never | mutates `json_fields[name]` only when value changes | Yes |

**`json_value_node` shapes**

| `as:` | MySQL | SQLite |
|---|---|---|
| `:text` | `NULLIF(NULLIF(t.json_fields ->> '$.k', 'null'), '')` | same (inner already NULL for JSON null) |
| `:number` | `CAST(<text> AS DECIMAL(20,4))` | `CAST(<text> AS REAL)` |
| `:date` | `SUBSTR(<text>, 1, 10)` | same |

- Built with `Arel::Nodes::NamedFunction` (`NULLIF`, `SUBSTR`, `CAST`) and `Arel::Nodes.build_quoted` for `'null'`, `''`, `$.k`. No string SQL.
- Keyword rename `numeric:` → `as:`: only callers are `define_cf_ransacker` and `ransacker :json_field_number` (grep confirmed).

**`normalize_date_value` rules** (order matters)

| # | Input | Output |
|---|---|---|
| 1 | `nil`, `""`, whitespace | unchanged |
| 2 | `Date` | `iso8601` |
| 3 | `Time` / `DateTime` / `ActiveSupport::TimeWithZone` | `to_date.iso8601` (own zone, no conversion) |
| 4 | String matching `\A\d{4}-\d{2}-\d{2}\z` | unchanged |
| 5 | Other String / Numeric | `Date.parse(value.to_s).iso8601`, or unchanged on parse error |

- `cf_filter_kinds` map: `CF_FILTER_KINDS = { "DateField" => "date", "NumberField" => "number", "Money" => "number" }`; reuses `NUMERIC_FIELD_TYPES` for the number keys.

**`#normalize_custom_date_fields`**

- Guard: `if: -> { form_type.present? && skip_cf_before_save != true }` (same as `check_custom_field_formats`).
- Source: `form_type.form_custom_fields.select { |f| f.field_type == "DateField" }` — Ruby `select` on the association, which `required_fields_for` already loads; no `.where` / `.visible` scope (that would add a query).
- Writes only `json_fields[name] = normalized` when `normalized != json_fields[name]`.
- Calculation fields are never DateField-computed in practice; skip `field_type == "Calculation"` implicitly (filter is DateField only).

**Reviewer checks**
- [ ] Every raised error is handled by a caller or listed in Error Mapping
- [ ] `normalize_date_value("2025-03-01") == "2025-03-01"` and never touches non-String/Date input other than via `to_s`
- [ ] No `.where`/scope call inside `normalize_custom_date_fields`

---

## Controllers, Params and Responses

N/A — no controller actions added or changed. `WithCustomFieldFilter` unchanged.

**Reviewer checks**
- [ ] No controller file in the diff

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| Index page filter | `WHERE SUBSTR(NULLIF(NULLIF(cc.json_fields->>'$.kyc_date','null'),''),1,10) > '2025-01-01'` inside existing ransack query | none (as today) | as today | as today |
| ⑦ fields | `FormCustomField.joins(:form_type).where(field_type: "DateField")` (+ `form_types.entity_id` when set) `.select(:name, "form_types.id", "form_types.name", "form_types.entity_id")` | `form_custom_fields.form_type_id` | tens–hundreds | one query |
| ⑦ records | `klass.unscoped.where(form_type_id: ft_id).where("JSON_TYPE(JSON_EXTRACT(json_fields, ?)) = 'STRING'", path).where("JSON_UNQUOTE(JSON_EXTRACT(json_fields, ?)) NOT REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'", path).select(:id, :entity_id, :json_fields)` | `form_type_id` index where present | non-standard rows only | `find_each(batch_size: 500)` |

- `path` = `"$.#{name}"` passed as a bound parameter; `name` comes from `form_custom_fields.name` (validated identifier).
- `entity_id` filter in ⑦ is optional by design (support runs it across a region).

**Reviewer checks**
- [ ] Every query is scoped by `entity_id`, or explains why not (⑦: deliberate, console-only)
- [ ] No N+1 on list pages; ① reads a class attribute only
- [ ] ⑦ loads only `id, entity_id, json_fields`, in batches
- [ ] The phase's features run clean under Prosopite for this change's code

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| ⑦ apply, per record | none (single `UPDATE`) | none | — | re-run finds no non-standard value |
| ⑦ apply, value write | reload `json_fields` just before writing, change one key, `update_all(json_fields: fresh)` by primary key (works on read-only `WithSnapshot` rows) | none | Losing another key edited between batch load and write | value already ISO → skipped |

- `cf_filter_kinds` reads `_cf_filter_fields` without `CF_FILTER_LOCK` — a single read of a frozen-by-convention hash (writers replace it), same as `cf_filter_names` today.

**Reviewer checks**
- [ ] ⑦ writes the freshly reloaded hash, not the batch-loaded one
- [ ] No external call or email in any write path

---

## Background Jobs

N/A — no jobs or cron entries.

---

## External Integrations

N/A — none.

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `Date::Error`, `ArgumentError`, `TypeError`, `RangeError` | `Date.parse` in ⑤ | ⑤ rescues, returns value unchanged | then `validate_date_field`: "KYC Date must be a valid date" | none (validation error) |
| `ArgumentError` (unknown `as:`) | ④ | not rescued — programmer error | 500 in dev/test | exception notifier (existing) |
| Any error per record | ⑦ | `rescue StandardError => e` per record, prints `ERROR #id: e.message`, continues | console line | console output only |

**Reviewer checks**
- [ ] ⑤ rescues only the listed classes (no bare `rescue`)
- [ ] ⑦ prints the model, id, entity and field on every line

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | No new actions; existing index `authorize`/`policy_scope` unchanged |
| Tenant isolation | Kinds read from the current entity's registration only; ⑦ optional `entity_id` |
| Secrets | none |
| Input / output sanitisation | JS sets `input.type` / `disabled` only; no HTML built from data |
| Mass assignment | none |

**Reviewer checks**
- [ ] A user from another entity cannot see another firm's custom field kinds (existing "Another company's custom fields are not offered" scenario still passes)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | none |
| Feature flag | none — ships to all |
| Cron / schedules | none |
| Deploy order | code → post-deploy dry run → apply (per region: IN and US independently) |
| Rollback | Revert the code. Already-normalised dates stay ISO — that is the format forms always wrote, so a rollback is harmless |

**Reviewer checks**
- [ ] Safe to deploy without running ⑦ (old values behave as today)
- [ ] Safe to roll back after ⑦ ran

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/core/custom_field_filter_search.feature` | `@javascript` for H1, H2, H5, E1–E3; `@rack_test` for SQL rows | `:capital_commitment`, `:form_custom_field` (existing steps) | `the form type has a filterable money field {string} labelled {string}`; `the form type has a filterable text field … ` (exists); `there is an existing capital commitment with raw json {string} …` (writes via `update_column` so explicit `null`/`""` and non-ISO survive normalisation); `I filter capital commitments by {string} with {string} {string}` (generic predicate); `the filter value input for {string} is a date input` / `… number input`; `I pick {string} in the first filter row` |
| `features/misc/custom_field_date_normalisation.feature` | none | `:capital_commitment` | `a capital commitment is saved with {string} set to {string} as an import stores it` (value via `ImportUtil.sanitize_cell`); `… set to the date-time {string}`; `the commitment stores {string} as {string}`; `the save fails with {string}` |
| `features/core/workflow_rule_conditions.feature` | existing rule setup | existing | reuse existing rule steps; new `a record with {string} null` if not present |

- Explicit JSON nulls: seed via `update_column(:json_fields, {"kyc_date" => nil, "placement_fee" => ""})` so callbacks can't drop or rewrite them.
- Every scenario gets a `# H3 — design.md#worked-examples` comment line.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `WithCustomField` additions | Concern (class methods + callback) | `misc/form_custom_fields` | `json_value_node`, `normalize_date_value`, `cf_filter_kinds` | existing `json_value_node`, `cf_filter_names`, `check_custom_field_formats` |
| `ransack_filter_attribute_types` change | View helper | `core/base` | unchanged signature | itself |
| `filter_controller.js` change | Stimulus | app/javascript | unchanged values | `DATE_TYPES` branch |
| Clean-up script | Docs console script | `docs/operations` | `apply`, `entity_id` locals | `dashboard_widget_metadata_cleanup.md` |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| none new | — | — | — | — | existing "Another company's custom fields are not offered in my filter" |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 4 No code from data | `safe_constantize` + `klass.include?(WithCustomField)` on `form_types.name` | clean-up doc | qa-checklist |
| 5 Injection | `Arel::Nodes.build_quoted` for JSON path; bound `?` in ⑦ | `with_custom_field.rb`, clean-up doc | H3 |
| 13–24 | N/A — no stored paths, file names, hosts, credentials, money approvals, flags, security events, new PII columns, emails, `innerHTML`, inbound | — | — |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | ⑥ uses Ruby `select` on a loaded association, no relation predicates |
| Dedup in SQL, batch bulk operations | Applies | ⑦ `find_each(batch_size: 500)` |
| Select only needed columns for many `account_entries` | Applies | ⑦ `select(:id, :entity_id, :json_fields)` |
| Screen dates via `l(...)`; no human-format `strftime` | Applies | Date box reuses `ransack_date_value_field` (`l(date)`) |
| Date inputs use `f.date_field` / `date_field_tag`; JS via `locale_date_format.js` | Applies | reuses `locale-date` controller unchanged |
| Every query entity-scoped; Pundit on every action | N/A | no new action; ⑦ console-only |
| MCP tool surfaces via ontology YAML | N/A | no MCP change |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | all tests are features |
| `bundle exec rubocop` clean incl. `IRM/RelationBlankPresent` | Applies | task gate |
| No query inside a row loop; Prosopite clean | Applies | ①⑥ no queries |
| Screens copy the reference screen | Applies | same partial, no new CSS |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
