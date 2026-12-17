# Use Registered KRA records to fill a KYC — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/kyc/kra-lookup/spec.md) · [Tasks](tasks.md)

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

- `usable_response?` is widened, so every current caller changes meaning. The one that must not follow is `Ckyc::RegistrationDetails#kra_values` — see [Method Contracts](#method-contracts).
- Registered is detected from `cvl_status_code` only, never from the status text ([D3](design.md#d3-cvl-answers-only)).
- The stored `status` stays `Failed`; no new value, no backfill ([D1](design.md#d1-derive-registered-from-the-saved-answer)).
- Screens and controllers branch on `kra_registered_result?` (status Failed **and** Registered), so an Unavailable re-fetch isn't announced as "found".

---

## File Map

All view and code paths are under `app/packs/core/investor_kycs/`.

| Box | File | New / Modified | Responsibility |
|---|---|---|---|
| ② | `models/kyc_data.rb` | Modified | `kra_registered?`, `kra_registered_result?`, widened `usable_response?`, `kra_status` |
| ③ | `views/kyc_datas/_registered_badge.html.erb` | New | Badge text and tooltip |
| ③ | `views/kyc_datas/_status_badge.html.erb` | Modified | Registered badge instead of Failed |
| ③ | `views/kyc_datas/_field_review.html.erb` | Modified | Badge in the KRA column header |
| ③ | `views/investor_kycs/fetch_kra_data.html.erb` | Modified | Banner, review, no retry form |
| ④ | `services/ckyc_kra_service.rb` | Modified | Registered message, status log line |
| ④ | `controllers/investor_kycs_controller.rb` | Modified | No form error for a Registered result |
| ④ | `controllers/kyc_datas_controller.rb` | Modified | HTML redirects and flashes for a Registered result |
| ⑤ | `services/ckyc/registration_details.rb` | Modified | `kra_values` gated on `kra_success` |
| Tests | `features/kyc/kra_registered_prefill.feature` | New | H1–H4, E1–E5, X1, X2 |
| Tests | `features/step_definitions/kyc/kra_registered_prefill_steps.rb` | New | New steps only |
| Docs | `docs/user_guides/ckyc_kra_user_guide.md` | Modified | Registered records, badge, FAQ |
| Deploy | `post_deploy_steps/kra-registered-prefill.md` | New | `None — …` |

**Reviewer checks**
- [ ] No migration or schema file is in the diff
- [ ] No file under `services/kra/cvl/` changes

---

## Schema Detail

N/A — no table or column changes.

**Reviewer checks**
- [ ] `db/schema.rb` and `db/schema_test.rb` are untouched

---

## Method Contracts

**`KycData`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.kra_registered?(response)` | Hash or nil | true when `kyc_information.cvl_status_code` matches `/\A[01346]02\z/` | Nothing | None | Yes |
| `#kra_registered_result?` | — | `kra?` && `status == "Failed"` && `.kra_registered?(response)` | Nothing | None | Yes |
| `#usable_response?` | — | CKYC unchanged; KRA: `kra_success` or `.kra_registered?(response)` | Nothing | None | Yes |
| `#kra_status` | — | Status name for Validated and Registered, else nil | Nothing | None | Yes |
| `#kra_success` | — | Unchanged: Validated only | Nothing | None | Yes |

**`Ckyc::RegistrationDetails`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#kra_values` (private) | — | `{}` unless the KRA row's `kra_success` | Nothing | None | Yes |

**`CkycKraService`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#get_kra_data` | Unchanged | Registered → `[false, registered message]` | Unchanged | Unchanged (saves `Failed` + answer) | As today |

**Reviewer checks**
- [ ] `grep usable_response?` shows no caller that uses it to mean "validated" for a KRA row
- [ ] `KycData.kra_verified?` is byte-for-byte unchanged

---

## Controllers, Params and Responses

No actions or params are added. Changed responses, HTML only:

| Action | Policy method | Registered result, today | Registered result, after |
|---|---|---|---|
| `InvestorKycsController#download_kra_data` | Unchanged | Message added to form errors | Rendered in the banner only |
| `KycDatasController#create` | Unchanged | Data page, "Failed to fetch KRA Data. …" | Data page, the Registered message alone |
| `KycDatasController#update` | Unchanged | Back to the edit form with an alert | `after_fetch_path` with the message |
| `KycDatasController#refresh` | Unchanged | Danger alert | Warning alert with the message |

- API requests to `create` / `update` keep `422` + `kra_failed`.

**Reviewer checks**
- [ ] `api_request?` branches return before any Registered branch

---

## Queries and Indexes

N/A — no new reads. Predicates read `status` and `response` on an already loaded row.

**Reviewer checks**
- [ ] No query added inside a view loop

---

## Transactions, Locking and Concurrency

N/A — no new writes.

**Reviewer checks**
- [ ] No new `update` or `save` in the diff

---

## Background Jobs

N/A — no jobs.

**Reviewer checks**
- [ ] No job or cron entry in the diff

---

## External Integrations

N/A — the calls to CVL and Digio are unchanged.

**Reviewer checks**
- [ ] No request to CVL or Digio is added

---

## Error Mapping and Logging

| Answer | Handled in | User sees | Logged |
|---|---|---|---|
| Registered | `kra_failure_reason`, branch before the generic status branch | Registered message | info: `KRA record not validated: kyc_data_id=… status=… code=…` |
| Other non-Validated status, no error text | As today | As today | Same info line |
| Answer with error text | As today | As today | As today: `KRA Error: <text>` |
| Answer with neither text nor status | As today | As today | As today: `KRA Error: Unknown error` |

- The Registered message keeps no `(KRA said: …)` suffix: there is no KRA text.

**Reviewer checks**
- [ ] The info line contains no PAN, name or date of birth
- [ ] A real error is still logged at error level

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Unchanged policies; copying still goes through `assign_kyc_data?` and `registry_fill_locked_for?` |
| Tenant isolation | No new loading |
| Secrets | None touched |
| Input / output sanitisation | KRA values rendered through existing escaped ERB |
| Mass assignment | No params added |

**Reviewer checks**
- [ ] A user from another entity still cannot open the review screen (existing `features/security/kyc_data_access.feature`)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | None |
| Cron / schedules | None |
| Deploy order | Code only |
| Rollback | Revert; no data to clean up |

**Reviewer checks**
- [ ] Safe to roll back: rows written after the deploy read correctly on the old code

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/kyc/kra_registered_prefill.feature` | `features/support/cvl_kra_fake.rb` (`holds "102", APP_STATUS: "02"`) | Existing KYC and `kyc_data` setup | Badge assertions, a stored Registered row, direct assign request, registration defaults, log capture |

- The fake's record defaults to `APP_STATUS` `07`: every Registered step must pass the state explicitly.
- Fixture PANs, names and numbers are made up. Nothing from production logs.

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `KycData` | Model predicate | `core/investor_kycs` | `kra_registered?`, `kra_registered_result?` | `kra_verified?` |
| `_registered_badge` | Partial | `core/investor_kycs` | No locals | `_match_badge` |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| None new | — | — | — | — | E4 covers the direct assign request |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 16 Enforce at the endpoint | `registry_fill_locked_for?`, unchanged | `investor_kycs_controller.rb` | E4 |
| 19 Verification flags | `kra_success` stays Validated only | `kyc_data.rb` | H4, E5 |
| 21 PII and secrets | Log line built from id, status, code | `ckyc_kra_service.rb` | X1 |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | N/A | No relations touched |
| Dedup in SQL, batch bulk operations | N/A | No bulk work |
| Select only needed columns for `account_entries` | N/A | Not touched |
| Screen dates via `l(...)` | N/A | No dates added |
| Date inputs use `f.date_field` | N/A | No inputs added |
| Every query entity-scoped; Pundit on every action | Applies | No new queries or actions |
| MCP tool surfaces only via ontology YAML | N/A | No MCP change |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | One new feature file |
| `bundle exec rubocop` clean | Applies | Task 2.2 |
| No query inside a row loop | Applies | No queries added |
| Screens copy the reference screen; no new CSS | Applies | Existing badge classes only |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
