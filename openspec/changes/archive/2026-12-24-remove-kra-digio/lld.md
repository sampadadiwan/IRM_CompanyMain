# Remove KRA lookups via Digio — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This adds to [design.md](design.md).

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

- The gate moves from before the reuse rule to after it — [Method Contracts](#method-contracts), design [D1](design.md#d1-gate-in-kycverify-after-the-reuse-rule).
- A refusal writes a call-log entry and nothing else; `status` and `response` must not change — [Error Mapping](#error-mapping-and-logging).
- What is deliberately **not** deleted: readers of saved Digio answers, `RegistryUnavailable#reply`, the Digio auth for PAN and bank — [File Map](#file-map).
- Phase 1 must be a diff of test files only — [Test Plumbing](#test-plumbing).
- No migration; the column stays — [Schema Detail](#schema-detail).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `app/packs/core/investor_kycs/services/kyc_verify.rb` | Modified | Add `KraNotSetUp`; delete `KRA_FETCH_PATH`, `api_get_kra_pan_response`, `digio_credentials`, `parse_registry_response`, `json_reply` |
| ② | `app/packs/core/investor_kycs/services/ckyc_kra_service.rb` | Modified | Add `KRA_NOT_SET_UP` and its branch; delete `kra_setup_missing_reason`, `KRA_ACCOUNT_ERRORS`, `kra_account_failure` |
| ② | `app/packs/core/investor_kycs/views/investor_kycs/fetch_kra_data.html.erb` | Modified | `can_retry` also needs a usable connection |
| ② | `app/packs/core/investor_kycs/models/kyc_data.rb` | Modified | `persist_call_log!(touch:)` so a refusal doesn't reset the reuse window; `kra_lookup_refused` so a saved Registered record isn't announced after one |
| ⑤ | `app/packs/core/entities/models/entity_setting.rb` | Modified | Delete provider constant, normaliser, validation |
| ⑤ | `app/packs/core/entities/models/concerns/entity_enabled.rb` | Modified | Delete "provider required to enable KRA" |
| ⑤ | `app/packs/core/dashboards/entity_setting_dashboard.rb` | Modified | Remove the field from attributes, show and form |
| ⑤ | `app/packs/core/fields/hinted_select_field.rb` and its three views | Deleted | Existed only for the provider field |
| Tests | `features/kyc/kra_direct_only.feature` | New | H1, H2, E1–E8, X1–X3 |
| Tests | `features/step_definitions/kyc/kra_direct_only_steps.rb` | New | Steps only this feature needs |
| Tests | `features/step_definitions/kyc/*.rb`, `features/kyc/*.feature` | Modified | Listed in [Test Plumbing](#test-plumbing) |
| Docs | `docs/user_guides/ckyc_kra_user_guide.md` | Modified | The not-set-up message and who fixes it |
| Docs | `docs/operations/kra_direct_setup.md` | Modified | Drop "until then they go through Digio"; state the outage on a password change |
| Docs | `docs/modules/investors/kra.md`, `ckyc_kra_explained.md` | Modified | Both described the Digio KRA call and the provider |
| Docs | `post_deploy_steps/remove-kra-digio.md` | New | From design's Post-deploy steps |

Stays as is:

- `KycData` readers, `kra_verified?`, `ERR-*` wording lists, `KRA_NOT_CONFIGURED` (CVL setup refusals use it), `_status_badge`.
- `RegistryUnavailable#reply` (`cersai/translator.rb`, `ckyc/connection_test.rb`).
- `BASE_URL`, `AUTH_TOKEN` and both `auth_headers_*` (PAN and bank verification).

**Reviewer checks**
- [ ] `grep -rn "api_get_kra_pan_response\|KRA_FETCH_PATH\|DIGIO_.*_PROD\|kra_service_provider" app config lib` finds nothing outside `db/`
- [ ] Every helper deleted from `KycVerify` has no other caller
- [ ] No file under `services/kra/cvl/` is in the diff

---

## Schema Detail

N/A — no migration. `entity_settings.kra_service_provider` stays, unread, so a revert finds its values.

**Reviewer checks**
- [ ] `db/schema.rb` and `db/schema_test.rb` are not in the diff

---

## Method Contracts

```mermaid
flowchart TD
    A["get_kra_data(row, force:)"] --> B{"not_fetchable_reason?"}
    B -- "yes" --> R1["false, reason"]
    B -- "no" --> C{"not force and<br/>kra_reuse_answer?"}
    C -- "yes" --> R2["stored_kra_result"]
    C -- "no" --> D{"connection usable?"}
    D -- "yes" --> E["cvl_kra_lookup"]
    D -- "no" --> F["raise KraNotSetUp"]
    F --> G["kra_not_set_up_failure<br/>KRA_NOT_SET_UP"]
```

**`KycVerify`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#get_kra_pan_response(kra_data)` | `KycData` | CVL answer hash | `KraNotSetUp`, `KraSetupRefused`, `RegistryUnavailable` | None when it raises `KraNotSetUp` | Yes when refused |

**`CkycKraService`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#get_kra_data(kra_data, force:)` | unchanged | `[Boolean, String]` | Nothing new | On refusal: one call-log entry, one warn line | Yes: no status or response write |

**Reviewer checks**
- [ ] `KraNotSetUp` is rescued before `StandardError` turns it into the generic message
- [ ] `persist_call_log!` on a refusal does not move the timestamp the reuse window is measured from
- [ ] `force: true` without a connection is refused and leaves the saved answer as it was (X3)

---

## Controllers, Params and Responses

No action is added. Existing actions change only in what the service returns.

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| KRA step, `download_kra_data` | Unchanged | Unchanged | Unchanged | Existing failure state, new message |
| `KycDatasController` lookup, re-fetch | Unchanged | Unchanged | Unchanged | Existing flash / JSON 422 `kra_failed`, new message |

**Reviewer checks**
- [ ] No controller file is in the diff
- [ ] JSON and HTML callers both get the same message (X1, X2)

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `fetch_kra_data` view | `entity.kra_connection` | `kra_connections.entity_id`, existing | ≤ 1 | Read once into a local |

**Reviewer checks**
- [ ] The retry-form check reads the connection once, outside any loop

---

## Transactions, Locking and Concurrency

N/A — no multi-row writes added; a refused lookup writes only the call log.

**Reviewer checks**
- [ ] No transaction is opened around the lookup

---

## Background Jobs

N/A — no jobs or cron entries added or changed.

**Reviewer checks**
- [ ] No job calls `get_kra_pan_response` directly

---

## External Integrations

| Call | Before | After |
|---|---|---|
| Digio `POST /v3/client/kyc/kra/download_pan` | Funds with no usable connection | Never |
| CVL inquiry and fetch | Funds with a usable connection | Same |
| Digio PAN verify, bank verify, e-sign | As today | Same |

**Reviewer checks**
- [ ] WebMock sees no request to a Digio KRA path in any scenario of `kra_direct_only.feature`
- [ ] PAN and bank verification still build their requests from `BASE_URL` and `AUTH_TOKEN` (E7)

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `KycVerify::KraNotSetUp` | `get_kra_pan_response` | `unexpected_failure` | `KRA_NOT_SET_UP` | Warn with `KycData` id; call-log entry; no email |
| `KycVerify::KraSetupRefused` | Unchanged | Unchanged | Unchanged | `KraOpsMailer`, unchanged |
| `KycVerify::RegistryUnavailable` | CVL only now | `unexpected_failure` | Unchanged | Unchanged |

`KRA_NOT_SET_UP` = "KRA isn't set up for this fund yet. Fill the KYC by hand, and ask CapHive support to connect the fund's KRA account."

**Reviewer checks**
- [ ] The warn line and call-log entry carry no PAN or date of birth
- [ ] `status` and `response` are identical before and after a refusal (X1, X3)

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Unchanged policies |
| Tenant isolation | Connection read through `kra_data.entity` |
| Secrets | None added; CVL credentials untouched |
| Input / output sanitisation | A constant message, escaped by ERB as before |
| Mass assignment | One attribute fewer in the admin dashboard |

**Reviewer checks**
- [ ] A user from another entity cannot cause a lookup on this fund's connection (existing `kyc_data_access.feature`)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None added. `DIGIO_*_PROD` become unread and are left in place |
| Feature flag | None |
| Cron / schedules | None |
| Deploy order | Check funds with KRA on are connected → deploy code → one KRA lookup |
| Rollback | Revert the release. No data to clean up |

**Reviewer checks**
- [ ] Safe to deploy with no fund using KRA, and safe to revert

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/kyc/kra_direct_only.feature` | `features/support/cvl_kra_fake.rb` | `:kra_connection` in each state | Connection state, production env, old Digio-shaped row |

Phase 1 — same scenarios, answered by CVL, no app code in the diff:

| File | Change |
|---|---|
| `kra_lookup_steps.rb` | `fake_kra` gives the entity a usable connection and stubs `Kra::Cvl::Gateway#lookup`; call counter counts that |
| `ckyc_kra_errors_steps.rb` | `fake_registry` for KRA targets `Kra::Cvl::Gateway#lookup`; "not called" and "called N times" count that |
| `kyc_data.rb` | Keep the `get_kra_pan_response` stub; drop nothing yet |
| `kra_direct_lookup_steps.rb` | "Digio was not called" asserts no WebMock request to Digio, not a stub count |

Phase 2 — behaviour that ends:

| File | Scenario | Action |
|---|---|---|
| `kra_lookup_setup_and_errors.feature` | E19 live Digio keys | Delete |
| same | X10 Digio account not set up; CVL refuses the login in Digio's KRA Hub | Delete |
| same | X4 `REQUEST_VALIDATION_FAILED` | Delete |
| same | X2 `ERR-90013` | Converted to a saved Digio row: same wording, no live call |
| same | E23 no provider set, no call | Delete (the provider no longer gates a lookup) |
| `ckyc_kra_errors.feature` | Two outline rows: HTTP 500 with Digio's message "Upstream busy" | Delete (only Digio's 5xx carried a message to show) |
| `kra_direct_lookup.feature` | E4 not connected, E5 UAT in production | Flip to: refused, no request |
| `ckyc_server_per_client.feature` | X8 | Flip KRA half to: refused, no request |

Phase 3 — the setting goes:

| File | Scenario | Action |
|---|---|---|
| `kra_lookup_setup_and_errors.feature` | E22 provider | Delete (H2 replaces it) |
| `kra_lookup_lookup.feature` | Provider assertion on the request | Delete the assertion, keep PAN and date |
| `kra_direct_lookup.feature` | E6 no provider needed | Delete (H2 replaces it) |
| Step files | Every `kra_service_provider` write | Delete |

**Reviewer checks**
- [ ] Phase 1's diff contains only files under `features/`
- [ ] Every deleted scenario is in the Phase 2 or 3 tables; anything else that fails is investigated, not deleted

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `KycVerify::KraNotSetUp` | Exception | `core/investor_kycs` | `StandardError` subclass | `KycVerify::CkycNotSetUp` |

**Reviewer checks**
- [ ] No new class besides the exception

---

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| None new | Existing | Existing | Existing | Existing | `features/security/kyc_data_access.feature` |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 15 Hosts and URLs | Outbound Digio KRA path deleted | `kyc_verify.rb` | X1 |
| 16 Enforce at the endpoint | Gate inside `KycVerify`, not in the view | `kyc_verify.rb` | X2, X3 |
| 21 PII and secrets | No new columns; no PAN in the refusal log | `ckyc_kra_service.rb` | X1 |

**Reviewer checks**
- [ ] Hiding the retry form is cosmetic: the request is refused even if posted by hand

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | N/A | No relations touched |
| Dedup in SQL, batch bulk operations | N/A | No bulk work |
| Select only needed `account_entries` columns | N/A | Not touched |
| Screen and email dates | N/A | No dates rendered anew |
| Date inputs | N/A | None added |
| Entity-scoped queries, Pundit | Applies | Existing actions and policies |
| MCP surfaces via ontology YAML | N/A | No MCP change; grep the ontology for `kra_service_provider` in phase 3 |
| Cucumber only, random `TEST_ENV_NUMBER` | Applies | All phases |
| RuboCop clean | Applies | Run on changed files |
| No query in a row loop | Applies | One connection read; Prosopite per phase |
| Screens copy the reference screen | Applies | Existing failure state, fewer controls |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
