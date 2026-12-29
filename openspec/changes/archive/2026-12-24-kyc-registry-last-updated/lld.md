# KYC registry "last updated" dates — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/kyc/registry-last-updated/spec.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This document records the implementation-level decisions
> a reviewing developer must check. It adds to [design.md](design.md): link to its diagrams and
> worked examples rather than repeating them.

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

- **Callback order and condition**: `copy_registry_dates` must be declared after `reset_fetched_data` and run only when `response` changes. See [Method Contracts](#method-contracts).
- **Success-only rule**: the reader returns `{}` unless `status == "Success"`, so a KRA refusal can't borrow an older inquiry. See [design D3](design.md#d3-only-a-success-save-gets-dates).
- **Which log entry**: the newest `response_data` entry whose `resdtls` is a Hash holding `APP_PAN_INQ` (KRA); `ckyc_search_candidates` + `external_identifier` (CKYC). See [Method Contracts](#method-contracts).
- **Excel picks the current lookup in Ruby**: newest `kyc_data.id` per (KYC, source) with the KYC's normalised PAN, so it agrees with `InvestorKyc#kra_data`. See [Queries and Indexes](#queries-and-indexes).
- **Date parsing**: one regex, both separators, `year <= 1900` → nil, invalid dates → nil. See [Method Contracts](#method-contracts).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ④ Saved dates | `db/migrate/<timestamp>_add_registry_dates_to_kyc_data.rb` | New | Two `date` columns, `change_table ... bulk: true` |
| ④ Saved dates | `db/schema.rb`, `db/schema_test.rb` | Modified | Version bump + two columns, by hand (a local `db:migrate` re-dumps both from the drifted dev DB) |
| ③ ④ | `app/packs/core/investor_kycs/models/kyc_data.rb` | Modified | `registry_dates_from_log`, `.registry_date`, `copy_registry_dates`, `latest_kra_inquiry`, `before_save` |
| ⑥ Excel | `app/packs/core/investor_kycs/models/investor_kyc.rb` | Modified | `.registry_updated_on(kyc_scope, sources)` |
| ⑥ Excel | `app/packs/core/investor_kycs/views/investor_kycs/index.xlsx.axlsx` | Modified | Headers and cells appended after the custom fields, `dd-mmm-yyyy` style, both sheets |
| ⑤ Page | `app/packs/core/investor_kycs/views/kyc_datas/_show.html.erb` | Modified | Two rows with ⓘ tooltip |
| ⑦ Backfill | `docs/operations/kyc_registry_dates_backfill.md` | New | Dry run + `EXECUTE=1` script |
| Rollout | `post_deploy_steps/kyc-registry-last-updated.md` | New | Steps from design's Post-deploy table |
| Tests | `features/kyc/kyc_registry_dates.feature` | New | Feature A (design Worked examples) |
| Tests | `features/step_definitions/kyc/kyc_registry_dates_steps.rb` | New | Steps for A |
| Tests | `features/kyc/investor_kyc_xlsx_export.feature` | Modified | Feature B scenarios |
| Tests | `features/step_definitions/kyc/investor_kyc_xlsx_export_steps.rb` | Modified | Export column / placement / query-count steps |
| Tests | `features/support/cvl_kra_fake.rb` | Modified | Settable extra `APP_PAN_INQ` fields |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here, and nothing here is missing from it
- [ ] Files follow the pack layout (`app/packs/core/investor_kycs/...`); no new pack dependency
- [ ] `git diff db/` shows only the version bump and the two columns in each schema file

---

## Schema Detail

**`kyc_data`** (existing): stores the fetched record's registry dates next to the record.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `registry_updated_on` | Added | date | — | yes | none | none | Nil is meaningful (never modified / no answer); date because CKYC gives no time ([D7](design.md#d7-date-columns)) |
| `registry_created_on` | Added | date | — | yes | none | none | Same |

**Migration safety:** `kyc_data` has 27 rows on production IN (24 Dec 2026); one `ALTER TABLE ... ADD COLUMN` x2 (bulk), instant on MySQL 8. Reversible (`change`). No backfill in the migration ([D9](design.md#d9-backfill-as-a-hand-run-doc-script)).

**Reviewer checks**
- [ ] Both columns nullable, no default
- [ ] No index added (no query filters or sorts on them)
- [ ] Migration reversible; `schema_test.rb` loads (`RAILS_ENV=test bin/rails db:test:load_schema`)

---

## Method Contracts

**`KycData`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#registry_dates_from_log` | — | `{}` unless Success with an answer; else `{ updated: Date?, created: Date? }` | nothing | none | Yes, pure read |
| `.registry_date(text)` | String / nil | `Date` or nil | nothing (`Date::Error` rescued) | none | Yes |
| `#copy_registry_dates` (private, `before_save`) | — | — | nothing | assigns both columns | Yes |
| `#latest_kra_inquiry` (private) | — | `APP_PAN_INQ` Hash or nil | nothing | none | Yes |

- Callback line: `before_save :copy_registry_dates, if: :registry_answer_changed?`, placed directly under `before_save :reset_fetched_data, if: :fetch_inputs_changed?`. Private `registry_answer_changed?` = `will_save_change_to_response? || (kra? && will_save_change_to_response_data?)` (D2, E6).
- `copy_registry_dates` always assigns both keys (`dates[:updated]`, `dates[:created]`), so `{}` clears both.
- Status guard: `return {} unless status == "Success" && response.present?`.
- KRA: iterate `response_data.sort_by { |at, _| at.to_s }.reverse_each`; take the first `logged["resdtls"]` that is a Hash with a Hash `APP_PAN_INQ`. Keys: `APP_MODDT`, `APP_ENTRYDT`.
- CKYC: only when `ckyc_v1?`; `ckyc_search_candidates.find { ckyc_reference_id == external_identifier }`, else the single candidate; keys `updated_date`, `kyc_date`.
- `registry_date`: `/\A\s*(\d{2})[-\/](\d{2})[-\/](\d{4})/`, `Date.new(y, m, d)`; nil when no match, `y <= 1900`, or `Date::Error`.

**`InvestorKyc`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.registry_updated_on(kyc_scope, sources)` | relation; `["ckyc", "kra"]` subset | `{ "ckyc" => { kyc_id => Date? }, "kra" => {...} }` with a key per source | nothing | 2 queries | Yes |

**Reviewer checks**
- [ ] `copy_registry_dates` is after `reset_fetched_data` in the file (Rails runs `before_save` in declaration order)
- [ ] No caller passes the dates through `update` / strong params
- [ ] `registry_date("********")`, `("")`, `(nil)`, `("31-02-2025")`, `("01/01/1900")` all return nil

---

## Controllers, Params and Responses

N/A — no action added or changed. `KycDatasController#kyc_data_params` stays `:investor_kyc_id, :entity_id, :source, :PAN, :birth_date, :phone`; the update params stay `:PAN, :birth_date, :phone`.

**Reviewer checks**
- [ ] Neither permit list gains `registry_updated_on` / `registry_created_on`

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `.registry_updated_on` 1 | `kyc_scope.unscope(:order).pluck(:id, :PAN)` | as the list's own query | KYCs on the sheet | none |
| `.registry_updated_on` 2 | `KycData.where(investor_kyc_id: ids, source: sources).order(:id).pluck(:investor_kyc_id, :source, :PAN, :registry_updated_on)` | `index_kyc_data_on_investor_kyc_id` | ≤ ~3 per KYC | none |
| Backfill | `KycData.where.not(response: nil).find_each` | PK | all fetched rows | batches of 1,000 |
| Page | none (columns on the loaded row) | — | 1 | — |

- `unscope(:order)`: the list relation can be `DISTINCT`; MySQL refuses an `ORDER BY` outside the select list (same reason as `last_aml_report_generated_at`).
- PAN match in Ruby with `KycData.normalize_value_for(:PAN, kyc_pan)`; newest id wins because rows are iterated in id order and overwrite.
- Tenant scope: `kyc_scope` is already policy-scoped; `kyc_data` rows are reached only through its ids.

**Reviewer checks**
- [ ] The Excel never selects `response` or `response_data`
- [ ] The query count of the Excel does not grow with the number of KYCs (E15)
- [ ] Feature B runs clean under `PROSOPITE=1`

---

## Transactions, Locking and Concurrency

N/A — the dates are written in the same `UPDATE` as the answer; the backfill writes one row at a time with `update_columns`. Two concurrent fetches of one row already race on `response`; the dates follow whichever save wins.

**Reviewer checks**
- [ ] No new transaction or lock

---

## Background Jobs

N/A — no jobs or cron.

---

## External Integrations

N/A — no new calls. The CVL and CERSAI answers are read from the existing call log.

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `Date::Error` | `.registry_date` | rescued in place | Not available | none |
| any error in a backfill row | backfill script | rescued per row | — | counted as `failed`, `kyc_data_id` + class printed |

**Reviewer checks**
- [ ] The reader never raises on a malformed log (Strings, Arrays, nil where a Hash is expected)
- [ ] The backfill's rescue logs the row id and error class, never the answer

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Unchanged `KycDataPolicy#show?` and `InvestorKycPolicy#index?` |
| Tenant isolation | Excel reads only rows of the policy-scoped list |
| Secrets | None added |
| Input / output sanitisation | Dates rendered by `l()` in ERB (escaped); Excel cells are Date objects |
| Mass assignment | Dates not permitted anywhere |

**Reviewer checks**
- [ ] A user from another entity cannot see another entity's dates through the Excel (the scope is the list's)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | None; columns follow `enable_ckyc` / `enable_kra` |
| Cron / schedules | None |
| Deploy order | Migration → code; then the backfill per production region |
| Rollback | Code rollback leaves two unused columns; migration `down` drops them, no data lost elsewhere |

- `DevPiiScrubber` empties `response` and `response_data` on dev copies; the two dates are not personal data and are left as they are.

**Reviewer checks**
- [ ] Safe to deploy before the backfill runs (older rows show Not available)

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/kyc/kyc_registry_dates.feature` (`@kyc`; `@kra-http` / `@ckyc-http`; `@rack_test`) | `CvlKraFake` (+ inquiry fields), `CersaiCkycFake` (`search_record` with dates, `finds`) | `:investor_kyc`, `:kra_connection` | "CVL's inquiry says the record was created {string} and last modified {string}", "the KRA record was last updated on {string} and created on {string}", "the KRA data page shows last updated {string} and created {string}", "CERSAI's search finds the record created {string} and last updated {string}", "the CKYC record of the KYC is downloaded", "the registry dates backfill is run as a dry run / for real", "the backfill reports {int} row(s) that would change / changed" (evals the doc's ruby block, as `registry_status_filters_steps.rb#run_backfill`) |
| `features/kyc/investor_kyc_xlsx_export.feature` (`@rack_test`) | none | `:investor_kyc`; `KycData` rows created directly | "the KYC has a {word} lookup last updated on {string}", "the exported xlsx ends with the columns {string}", "the exported xlsx column {string} should be the date {string}", "the exported xlsx column {string} should be empty", "the KYC xlsx export runs at most {int} database queries" |

- Reused: "an entity with a fund and an investor exists", "only KRA is enabled for the entity", "the investor has an unverified KYC with PAN {string} born on {string}", "the fund has a tested KRA connection", "CVL holds the record with status {string}", "I open the KRA step for the KYC", "I open the KRA data page", "CKYC is enabled for the entity with a valid FI code", "CERSAI's CKYC service is faked", "I download the {string} xlsx export", "the entity has aml enabled {string}".
- `CvlKraFake`: add `attr_accessor :inquiry_fields` (default `{}`), merged into `APP_PAN_INQ`.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `KycData` (changed) | Model reader + callback | `core/investor_kycs` | `#registry_dates_from_log`, `.registry_date` | `#ckyc_search_candidates`, `#pending_otp_request_id` |
| `InvestorKyc` (changed) | Model class query | `core/investor_kycs` | `.registry_updated_on` | `.last_aml_report_generated_at` |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `KycDatasController#show` (unchanged) | `KycDataPolicy#show?` | existing | none | existing | existing |
| `InvestorKycsController#index` xlsx (unchanged) | `InvestorKycPolicy#index?` | `InvestorKycList` + `policy_scope` | none | ids from the scoped list | existing |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13-24 | N/A — no stored paths, file names, hosts, impersonation, money, flags, security events, PII/secrets, emails, front-end HTML injection or switch-on | — | — |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | `present?` only on the JSON `response`, not a relation |
| Dedup in SQL, batch bulk operations | Applies | Backfill `find_each` |
| Select only needed columns when loading many rows | Applies | `pluck` of four columns; never `response` |
| Screen dates via `l(...)` | Applies | `l(date)` on the page |
| Date inputs use `f.date_field` | N/A | No input |
| Every query entity-scoped; Pundit on every action | Applies | Scoped list ids; no new action |
| MCP tool surfaces via the ontology YAML | N/A | No MCP change |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | Features A and B |
| `bundle exec rubocop` clean | Applies | Changed Ruby files |
| No query inside a row loop; `PROSOPITE=1` clean | Applies | Hash lookups per row; E15 |
| Screens copy the reference screen | Applies | Rows copy the page's own rows and its Phone ⓘ tooltip |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
