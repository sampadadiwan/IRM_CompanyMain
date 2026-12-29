# KYC registry status filters — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/kyc/registry-status-filters/spec.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Adds to [design.md](design.md); links to its diagrams and worked examples.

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

- **`update_columns` with a merged hash** is the write; it skips validations, callbacks and audit on purpose ([D3](design.md#d3--write-with-update_columns)). See [Method Contracts](#method-contracts).
- **Callbacks skipped by `update_columns` on `KycData`** (two in `Ckyc::Lookup`: `Unavailable`, `Failed`) must call the sync by hand. See [File Map](#file-map).
- **Pass-through readers** must not use the gated `KycData#kra_status`; check no caller of the old reader changes ([D4](design.md#d4--new-readers-not-kra_status)).
- **Removing the CKYC 2.0 filter** touches the list preload (`investor_kyc_list.rb:27`), the view, the helper icon and one step. See [File Map](#file-map).
- **Shortcuts are scopes** (`ckyc_state`, `kra_state`), not text conditions, so Not done includes blank statuses ([D10](design.md#d10--shortcuts-use-named-scopes-not-text-conditions)). See [Method Contracts](#method-contracts) and [Queries and Indexes](#queries-and-indexes).
- **One bucket list** in constants, read by the scopes and the tests ([D11](design.md#d11--one-definition-of-the-buckets)).
- **Rescue in the callback** is the one deliberate broad rescue ([D9](design.md#d9--errors-are-swallowed-and-logged)). See [Error Mapping and Logging](#error-mapping-and-logging).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `app/packs/core/investor_kycs/models/kyc_data.rb` | Modified | `registry_status`, `registry_number`; after_save / after_destroy → sync (rescued) |
| ① | `app/packs/core/investor_kycs/services/ckyc/lookup.rb` | Modified | After the two `update_columns(status: ...)` lines (Unavailable, Failed), call `kyc_data.sync_investor_kyc_registry_fields` (D1 note) |
| ② | `app/packs/core/investor_kycs/models/kyc_data.rb` | Modified | Readers (same file) |
| ③ | `app/packs/core/investor_kycs/models/investor_kyc.rb` | Modified | `sync_registry_fields`; `after_save` when `saved_change_to_PAN?`; remove `ckyc_status_eq` scope, `ckyc_status_label`; `ransackable_scopes` becomes `verified expired not_expired due ckyc_state kra_state` (no `Ckyc.v2?` branch); bucket constants and the two scopes (⑤) |
| ④ | `app/packs/core/investor_kycs/models/investor_kyc.rb` | Modified | `ensure_registry_custom_field` options; default form type |
| ⑤ | `app/packs/core/investor_kycs/views/investor_kycs/_index.html.erb` | Modified | Remove "CKYC: Not registered" link (lines ~146–151) and the CKYC column (~260–263); add the CKYC and KRA submenus (`dropdown-submenu dropend`, six `link_to`s) in the team-only block, after the Send Status links and before the Onboarding Agent links, each gated by `enable_ckyc?` / `enable_kra?` |
| ⑤ | `app/packs/core/investor_kycs/helpers/investor_kycs_helper.rb` | Modified | Remove `ckyc_status_label` icon entry |
| ⑤ | `app/packs/core/investor_kycs/services/investor_kyc_list.rb` | Modified | Remove the `includes(:ckyc_identity)` line (27) |
| ⑥ | `docs/operations/kyc_registry_status_backfill.md` | New | Script, dry run and run steps |
| tests | `features/kyc/registry_status_filters.feature` | New | H1–H14, E1–E20, X1–X2 |
| tests | `features/security/registry_status_filters_isolation.feature` | New | X3, X4, X5 |
| tests | `features/step_definitions/kyc/registry_status_filters_steps.rb` | New | New steps only |
| tests | `features/step_definitions/shared/ckyc_1_0_steps.rb` | Modified | Remove "I open the KYC list filtered to"; reuse generic filter step instead |
| docs | `post_deploy_steps/kyc-registry-status-filters.md` | New | From design Post-deploy steps |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a row and nothing here is missing from it
- [ ] All files are inside `app/packs/core/investor_kycs`, so no Packwerk boundary is crossed

---

## Schema Detail

N/A — no table or column changes. Values: `investor_kycs.json_fields` (JSON, existing). Fields: `form_custom_fields` rows with `field_type: "TextField"`, `read_only: true`, `filter_in_search: true`.

**Reviewer checks**
- [ ] No migration, no `schema.rb` / `schema_test.rb` change

---

## Method Contracts

**`KycData`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `registry_status` | none | String or nil | never | none | Yes |
| `registry_number` | none | String or nil | never | none | Yes |
| `sync_investor_kyc_registry_fields` (callback target) | none | nil | never (rescues `StandardError`, logs) | calls `investor_kyc.sync_registry_fields` | Yes |

- `registry_status`: kra → `response.dig("kyc_information", "status").presence || status.presence`; ckyc → `status.presence`.
- `registry_number`: kra → `response.dig("other_details", "APP_NO").presence` (when `response` is a Hash); ckyc → `ckyc_record.ckyc_number` only when `ckyc_record.usable?`.
- `response` guarded with `is_a?(Hash)` (a stored response can be `{}` or nil).
- Callbacks: `after_save :sync_investor_kyc_registry_fields`, `after_destroy :sync_investor_kyc_registry_fields`; skipped when `investor_kyc` is nil or not persisted.

**`InvestorKyc`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `sync_registry_fields` | none | nil | none (callers rescue) | may create `FormType` + 4 `FormCustomField`; `update_columns(json_fields:)` | Yes |
| `ensure_registry_custom_field` | `name, label, registry, filter: false, read_only: false, help_text: nil` | nil | none | creates field if missing | Yes |

| `ckyc_state` / `kra_state` (scopes) | `group` String | relation | never (unknown group → `none`) | none | Yes |

- Scope shape (not code): `v` = `WithCustomField.json_value_node(arel_table, "kra_status")`; done / failed from the constants; not_done = `v IS NULL OR NOT (done)`. Values are bound, never interpolated.
- Constants (one place, [D11](design.md#d11--one-definition-of-the-buckets)): `CKYC_DONE`, `CKYC_FAILED`, `KRA_DONE_PREFIX`, `KRA_FAILED` on `InvestorKyc`.
- Ransack passes a scope's argument through its sanitiser; the values `done`, `not_done`, `failed` are not boolean-like, so no `ransackable_scopes_skip_sanitize_args` entry is needed.
- Keys written (always all four): `ckyc_status`, `ckyc_number`, `kra_status`, `kra_app_no`; blank source → `nil` values (key kept).
- Uses `ckyc_data` and `kra_data` (current-PAN latest rows), not the saved row.
- Writes only when the merged hash differs from `json_fields` (skip the `UPDATE` when unchanged; this keeps the script idempotent and cheap).
- Default form type: `entity.form_types.create(name: self.class.name)` when `form_type` and `entity.form_types.where(name: self.class.name).last` are both nil; the form type is then assigned with `update_columns(form_type_id:)` if the KYC has none (so later reads find it without a full save).
- Existing callers of `ensure_registry_custom_field` (contacts) keep default args, so their fields stay as they are.

**Reviewer checks**
- [ ] `registry_status`/`registry_number` never raise on `response` of nil, `{}`, a non-Hash or a Digio-era answer
- [ ] No caller of the strict `kra_status` changed
- [ ] The merged write keeps every other `json_fields` key (extraction results, contact fields)
- [ ] `NULL`, `''` and the text `'null'` all count as blank in Not done (the JSON node already maps them to NULL)
- [ ] Each scope is `none` for an unknown group, and Failed ⊂ Not done holds for both registries

---

## Controllers, Params and Responses

N/A — no controller action added or changed. The four names are not added to `permitted_attributes`, so a posted value is dropped by strong params (X3).

**Reviewer checks**
- [ ] `InvestorKycPolicy#permitted_attributes` contains no `json_fields` wildcard that would let these keys through; if it does, they are stripped (task 1.4)

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| Sync | `kyc_datas.ckyc.where(PAN:).last`, `.kra...last` | `kyc_datas` investor_kyc_id | 1 each | none needed |
| Sync | `form_custom_fields.where(name: [4 names])` pluck names | `form_type_id` | ≤ 4 | one grouped read, not four `exists?` |
| Sync | `entity.form_types.where(name:).last` | `entity_id` | 1 | `UnitOfWorkCache.memo(:form_type, ...)` (as `setup_form_type`) |
| KYC list filter | `json_fields ->> '$.kra_status' LIKE ...` | none (table scan on the entity's rows) | entity's KYCs | existing ransacker |
| Shortcut list | `json_fields ->> '$.kra_status' LIKE 'Validated%'` (or `IN`, or `IS NULL OR NOT ...`) on `investor_kycs` | none (entity-scoped scan) | entity's KYCs | none; list's existing includes |
| Backfill | `InvestorKyc.where(id: KycData.select(:investor_kyc_id)).find_each` | PK | all looked-up KYCs | `find_each` batch 1000 |

- `ensure_registry_custom_field` today runs `exists?` per name; for four names the sync loads the existing names once and creates only the missing.

**Reviewer checks**
- [ ] Every query is scoped through the KYC (and so `entity_id`)
- [ ] The sync issues ≤ 8 queries on a KYC with 20 lookup rows (budget scenario)
- [ ] Removing `includes(:ckyc_identity)` leaves no N+1 on the KYC list

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Sync | the lookup's save transaction (`after_save`) | none | none: last write wins | recompute from lookups |
| Default form type | same | none | two lookups creating two form types at once | `FormType` uniqueness is not enforced for KYC names (multiple allowed); rescue and reuse `.last` |

- Two lookups saving at the same time both recompute from the database and write the same result; the later write is never older than its own read.
- No external call inside the callback.

**Reviewer checks**
- [ ] No HTTP or email in the callback
- [ ] A rolled-back lookup also rolls back its copy

---

## Background Jobs

N/A — the sync runs inline; the backfill is a console script, not a job.

---

## External Integrations

N/A — no new calls. The readers read what the registries already returned.

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| any `StandardError` | `sync_registry_fields` | `KycData#sync_investor_kyc_registry_fields` rescue | normal lookup result | `Rails.logger.error` with `kyc_data_id`, `investor_kyc_id`, error class and message; no PAN, no response |
| `ActiveRecord::RecordInvalid` (form type / field create) | ④ | same rescue | normal | same |

- One broad rescue, with a comment naming X2 ([design D9](design.md#d9--errors-are-swallowed-and-logged)); the log line carries no PII.

**Reviewer checks**
- [ ] The rescue wraps only the sync, not the lookup's own save
- [ ] The log line has the ids and class, never the PAN or the response

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | No action added; list and page keep their policies |
| Tenant isolation | Values live on the fund's own KYC; filter registration is per `current_user.entity_id` |
| Secrets | None; CKYC and KRA numbers are identifiers (see Security Detail, item 21) |
| Input / output sanitisation | Registry text is stored in JSON and rendered escaped by the form/page |
| Mass assignment | Names not permitted; read-only fields |

**Reviewer checks**
- [ ] A user from another entity cannot see these values through the list, the filter, the API or MCP

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | none |
| Feature flag | none; on for every fund on deploy |
| Cron / schedules | none |
| Deploy order | code → run backfill (post-deploy steps) |
| Rollback | revert the code; the four fields and values stay (harmless read-only fields); nothing to clean up |

**Reviewer checks**
- [ ] Safe to deploy with the script not yet run, and safe to roll back

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/kyc/registry_status_filters.feature` | stored KRA/CKYC responses built from the shapes in design D4 (APP_NO, kyc_information) | `:investor_kyc`, `:kyc_data`, `:entity`, `:form_type` | Given a KRA lookup with status "..." and app number "..."; Then the KYC shows "KRA Status" "..."; filter steps reuse the datatable filter steps |
| `features/security/registry_status_filters_isolation.feature` | second entity user | `:user` | reuse tenant isolation steps |

- CKYC 2.0 on for E9 via the existing `Ckyc.v2?` helper steps.
- Shortcut steps: "When I open New KYC › KRA › Done" requests the URL the menu's link carries, and a separate scenario step asserts the menu HTML has the six links and their order (E18, E19) using the rendered list page; links are read from the page, not rebuilt in the step.
- Bucket examples reuse `InvestorKyc` constants for the expected lists, so the test and the scopes cannot drift apart; expected rows are still named explicitly in each scenario.
- Query budget scenario ("runs at most N database queries") for the sync, using the existing query-count step if present, else a new one in the new steps file.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `KycData` (additions) | Model readers + callbacks | `core/investor_kycs` | `registry_status`, `registry_number` | `kra_status`, `ckyc_number` |
| `InvestorKyc` (additions) | Model method | `core/investor_kycs` | `sync_registry_fields` | `copy_registry_contacts`, `ckyc_identity!` |

---

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| none added (the six shortcut links are `GET /investor_kycs` with `q[ckyc_state\|kra_state]`) | existing `InvestorKycPolicy#index?` | `policy_scope(InvestorKyc)` then the scopes | the four names are not permitted; `q` scope values allowlisted by the scope | filter registered per entity; scopes run on the scoped relation | X3, X4, X5 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13–18, 20, 22–24 | N/A — not applicable to this change | — | — |
| 19 Verification flags | the sync never writes `verified` | `investor_kyc.rb` | E6 |
| 21 PII and secrets | Check `Rails.application.config.filter_parameters` and `DevPiiScrubber` for the CKYC number: add `ckyc_number` if the scrubber lists PII fields by name; KRA application number likewise | `config/initializers/filter_parameter_logging.rb`, `DevPiiScrubber` | task 1.7 |

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | the sync uses `exists?`/`pluck`; the readers use strings only |
| Dedup in SQL, batch bulk operations | Applies | backfill uses `find_each` |
| Select only needed columns for many `account_entries` | N/A | no `account_entries` |
| Screen dates via `l(...)` | N/A | no dates |
| Date inputs | N/A | none |
| Every query entity-scoped; `authorize`/`policy_scope` on every action | Applies | via the KYC; no action added |
| MCP ontology | Applies | check whether the KYC ontology lists custom fields; if the new keys appear in `json_fields` output, run the ontology drift feature |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | tasks |
| Rubocop clean incl. `IRM/RelationBlankPresent` | Applies | final task |
| No query inside a row loop; Prosopite clean | Applies | sync budget; list loses a preload |
| Screens copy the reference screen | N/A | no new screens |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
