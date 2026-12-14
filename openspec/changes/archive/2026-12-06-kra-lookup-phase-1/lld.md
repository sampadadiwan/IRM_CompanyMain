# KRA Lookup — Phase 1 — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/kyc/kra-lookup/spec.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Adds to [design.md](design.md); links to its picture (①–⑧),
> decisions (D1–D9) and worked examples (H/E/X) rather than repeating them.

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

- **Reuse rule placement** — `CkycKraService#get_kra_data` returns the stored outcome when `KycData#kra_reuse_answer?`; every KRA entry point goes through it. Check no caller reaches `KycVerify#get_kra_pan_response` directly. See [Method Contracts](#method-contracts).
- **Failure `response` now saved** — failed lookups write the error body to `kyc_datas.response` so a reused failure can re-render its message. Check readers stay nil for non-Validated bodies (`usable_response?`). See [Method Contracts](#method-contracts).
- **Request format** — `dob` `%d/%m/%Y`, `fetch_type: "E"`, `?deserialize_codes=true`; endpoint `download_pan`; live Digio on staging (design D8). See [External Integrations](#external-integrations).
- **Session token** — `session[:kyc_lookup_tokens]` (Hash, ≤ 5 entries) resolved through `policy_scope(InvestorKyc)`. See [Controllers](#controllers-params-and-responses).
- **Error-code mapping** — order of precedence in `kra_failure_message`. See [Error Mapping](#error-mapping-and-logging).
- **Submit-once re-enable on `pageshow`** — otherwise Back from bfcache leaves dead buttons. See [Test Plumbing](#test-plumbing).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① Lookup form | `app/packs/core/investor_kycs/views/investor_kycs/_initial_form.html.erb` | Modified | DOB `required` with KRA; skip label by enabled registries; `lookup_token`; `submit-once` |
| ① Lookup form | `app/javascript/controllers/submit_once_controller.js` | New | Disable submit buttons on submit; re-enable on `pageshow` |
| ② Save and route | `app/packs/core/investor_kycs/controllers/investor_kycs_controller.rb` | Modified | DOB required in `registry_input_errors`; token resolve/remember; `edit?lookup=1`; drop `KRA_REUSE_FOR` |
| ③ Reuse rule | `app/packs/core/investor_kycs/models/kyc_data.rb` | Modified | `KRA_REUSE_WINDOWS`, `kra_reuse_answer?`, `kra_refetch_block_reason` |
| ③ Reuse rule | `app/packs/core/investor_kycs/services/ckyc_kra_service.rb` | Modified | Reuse check in `get_kra_data`; save failure `response`; new error mapping |
| ④ KRA call | `app/packs/core/investor_kycs/services/kyc_verify.rb` | Modified | Day-first DOB, `fetch_type`, `deserialize_codes`, `KRA_FETCH_PATH` (`download_pan`); KRA uses `digio_credentials` (live keys on staging) |
| ⑥ Reading it | `app/packs/core/investor_kycs/models/kyc_data.rb` | Modified | `ADDRESS_FIELDS[:kra]` with `address_line3`, `pin_code` (fallback `pincode`) |
| ⑦ KRA step | `app/packs/core/investor_kycs/views/investor_kycs/fetch_kra_data.html.erb` | Modified | Field review when CKYC off; retry form; button row; Back |
| ⑦ KRA step | `app/packs/core/investor_kycs/views/investor_kycs/_kra_retry_form.html.erb` | New | Editable PAN/DOB + gated Try again |
| ⑦ KRA step | `app/javascript/controllers/kra_retry_controller.js` | New | Enable Try again when PAN/DOB differ from initial values (UX only) |
| ⑦ KRA step | `app/packs/core/investor_kycs/views/kyc_datas/show.html.erb` | Modified | One button row; Review & use; Back to KYC; Re-fetch disabled with reason |
| ⑦ KRA step | `app/packs/core/investor_kycs/views/kyc_datas/_form.html.erb` | Modified | "Fetch KRA data", Cancel, DOB required, inline errors, `submit-once` |
| ⑦ KRA step | `app/packs/core/investor_kycs/views/kyc_datas/compare_ckyc_kra.html.erb` | Modified | Intro names enabled registries; `disabled` from `registry_fill_locked_for?` |
| ⑦ KRA step | `app/packs/core/investor_kycs/views/kyc_datas/_field_review.html.erb` | Modified | `submit-once` on its form; nothing else |
| ⑦ KRA step | `app/packs/core/investor_kycs/views/investor_kycs/show.html.erb` | Modified | "Review KRA data" menu item when KRA on and answer exists |
| ⑦ KRA step | `app/packs/core/investor_kycs/controllers/kyc_datas_controller.rb` | Modified | `refresh`: flash the block reason when reused; `force` via policy |
| ③ Reuse rule | `app/packs/core/investor_kycs/policies/kyc_data_policy.rb` | Modified | `force_refetch?` (support only) |
| ⑧ Apply picks | `app/packs/core/investor_kycs/controllers/investor_kycs_controller.rb` | Unchanged logic | `assign_kyc_data` already enforces the fill lock |
| Docs | `docs/modules/investors/ckyc_kra_explained.md` | Modified | Phase 1 changes, staff override rule, Phase 2 CKYC plan, multi-client checklist |
| Tests | `features/misc/kra_lookup.feature`, `features/misc/kra_lookup_screens.feature` | New | H/E/X rows |
| Tests | `features/step_definitions/kra_lookup_steps.rb` | New | Steps for the two features |
| Tests | `features/step_definitions/ckyc_kra_errors_steps.rb`, `kyc_data.rb` | Modified | Spec sample bodies (`pin_code`); 10 min / 6 h reuse |
| Tests | `features/misc/ckyc_kra_errors.feature` | Modified | KRA refresh scenario → 10 min / 6 h rule |
| Post-deploy | `post_deploy_steps/kra-lookup-phase-1.md` | New | Smoke-test steps |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here, and nothing here is missing from it
- [ ] Files follow the pack layout (`app/packs/core/investor_kycs/...`) and Packwerk boundaries
- [ ] No CKYC method (`search_ckyc`, `send_otp`, `download_ckyc_response`) is touched

---

## Schema Detail

N/A — no tables or columns change. `kyc_datas.response` (existing `json`/`text` column) now also holds failure bodies for KRA rows.

**Reviewer checks**
- [ ] No migration in the diff; `db/schema.rb` and `db/schema_test.rb` unchanged

---

## Method Contracts

**`KycData`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `KRA_REUSE_WINDOWS` | — | `{ "Success" => 10.minutes, "Failed" => 6.hours }` | — | — | — |
| `#kra_reuse_answer?` | — | `true` when `kra?`, `persisted?`, `!changed?`, window = `KRA_REUSE_WINDOWS[status]` present and `updated_at > window.ago` | — | none | Yes |
| `#kra_refetch_block_reason` | — | `nil`, or "KRA was checked less than 10 minutes ago…" (Success) / "Change the PAN or date of birth to try again…" (Failed) | — | none | Yes |
| `#perm_address` / `#corr_address` (KRA) | — | String: line1..3, city, state, country, `pin_code \|\| pincode` | — | none | Yes |

- `status` values stay `"Success"`, `"Failed"`, `"Unavailable"`, `nil` (≤ 20 chars, existing validation).
- `reset_fetched_data` (existing) sets `status = nil` on PAN/DOB change → `kra_reuse_answer?` false.

**`CkycKraService`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#get_kra_data(kra_data, force: false)` | `KycData` (kra); `force` true only when the caller checked `KycDataPolicy#force_refetch?` | `[Boolean, String]` | never (rescues → message) | When reused: none. Otherwise: one Digio call, `update(status:, response:)` for both success and failure; a forced call logs `{"step"=>"force_refetch"}` in the call log | Yes within window |
| `#kra_failure_message(kra_data, response)` (private) | row, Hash | String | — | none | Yes |

- Reused Success → `[true, "KRA Data found for PAN: …"]`; reused Failed → `[false, kra_failure_message(row, row.response)]`.
- Failure path: `kra_data.update(status: "Failed", response: response)` (today only `status`).

**`KycVerify`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#get_kra_pan_response(kra_data)` | `KycData` | Hash (parsed body; 4xx JSON included) | `RegistryUnavailable` | Appends request/response to the row's log (in memory) | No (paid call) — guarded by ③ |

**Reviewer checks**
- [ ] Every raised error is handled by a caller or listed in Error Mapping
- [ ] `get_kra_pan_response` is only called from `CkycKraService#get_kra_data`
- [ ] `usable_response?` / `kra_success` stay false for a stored failure body

---

## Controllers, Params and Responses

No new actions. Changed behaviour:

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `InvestorKycsController#compare_kyc_datas` | `investor_kyc` permit list unchanged; `params[:lookup_token]` read separately (String, ≤ 64 chars) | `compare_kyc_datas?` | redirect `download_kra_data` / edit | 422 `edit`/`new` with `initial_form` + field errors |
| `InvestorKycsController#download_kra_data` | `id`, `back_to` | `download_kra_data?` (existing) | 200 `fetch_kra_data` | 200 `fetch_kra_data` with failure panel |
| `InvestorKycsController#edit` | `lookup=1` | `edit?` | `edit` with `initial_form` when `ckyc_or_kra_enabled?` and `update?` | as today |
| `KycDatasController#refresh` | `id`, `back_to`, `force` | `refresh?`; `force` honoured only if `force_refetch?` | redirect + notice | redirect + alert with block reason |
| `InvestorKycsController#assign_kyc_data` | unchanged | `assign_kyc_data?` | redirect edit | redirect edit + "already filled in" alert |

Token handling (private helpers in `InvestorKycsController`):

| Step | Detail |
|---|---|
| Render | `_initial_form` renders `hidden_field_tag :lookup_token, SecureRandom.urlsafe_base64(16)` only when `!@investor_kyc.persisted?` |
| Resolve | Before building `@investor_kyc`: if `investor_kyc_params[:id]` blank and `session[:kyc_lookup_tokens]&.dig(token)` → `policy_scope(InvestorKyc).find_by(id:)`; if found, treat as `id` |
| Remember | After `InvestorKycUpserter` success on create: `session[:kyc_lookup_tokens] = (map.to_a.last(4) + [[token, id]]).to_h` |

**Reviewer checks**
- [ ] No action without `authorize` / `policy_scope`
- [ ] `lookup_token` is never passed to `InvestorKycUpserter` or mass assignment
- [ ] A token mapping to an out-of-scope KYC falls back to create (X8)
- [ ] No action here answers `turbo_stream`: each one ends in a full redirect or render, because it calls KRA or leaves the step (design *Screen standards*)
- [ ] Breadcrumbs unchanged on `fetch_kra_data` and `kyc_datas#show`

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `CkycKraService#find_or_prepare` | `investor_kyc.kyc_datas.where(source: "kra", PAN:).last` | `kyc_datas.investor_kyc_id` | ≤ 2 | — |
| Token resolve | `policy_scope(InvestorKyc).find_by(id:)` | PK | 1 | — |
| `show.html.erb` menu | `kra_data` (existing call) | as above | 1 | already loaded once |

**Reviewer checks**
- [ ] Every query is scoped by `entity_id` / parent KYC
- [ ] No N+1 on list pages (none changed)
- [ ] Query budgets in design hold under `PROSOPITE=1`

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Double-click Next | none | none | two KYCs / two calls | `submit-once` (client) + session token (server, on Back) |
| Two tabs both open KRA step at the same second | none | none | two paid calls | accepted: rare; second sees `kra_reuse_answer?` once the first saved |

- The Digio call stays outside any transaction (existing).

**Reviewer checks**
- [ ] No external HTTP call or email inside a transaction
- [ ] No new locks

---

## Background Jobs

N/A — the lookup stays synchronous (10 s open / 30 s read timeouts, existing).

**Reviewer checks**
- [ ] No job added

---

## External Integrations

| Call | Method + path | Auth | Timeouts | Rate limit handling | Error → exception |
|---|---|---|---|---|---|
| KRA fetch | `POST {base}/v3/client/kyc/kra/download_pan?deserialize_codes=true`; `{base}` from `digio_credentials`: `DIGIO_BASE_URL_PROD` where the live keys are set (staging), else `DIGIO_BASE_URL` | Basic (live `DIGIO_CLIENT_ID_PROD:DIGIO_SECRET_PROD` on staging, else `DIGIO_CLIENT_ID:DIGIO_SECRET`) | 10 s / 30 s | none from Digio; ③ caps repeats | ≥ 500, non-JSON, network → `KycVerify::RegistryUnavailable`; 4xx JSON → returned |

Request body:

| Field | Value | Source |
|---|---|---|
| `pan_no` | `"ABCDE1234F"` | `kyc_data.PAN` (normalised) |
| `dob` | `"16/08/1985"` (`%d/%m/%Y`) | `kyc_data.birth_date` |
| `fetch_type` | `"E"` | constant |
| `unique_request_id` | `SecureRandom.hex(10)` | existing |

**Reviewer checks**
- [ ] Secrets never logged; request log in `request_data` has no auth header
- [ ] Every non-2xx status maps to `RegistryUnavailable` or a returned body handled by `kra_failure_message`

---

## Error Mapping and Logging

| Exception / answer | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `RegistryUnavailable` | `KycVerify#parse_registry_response` | `CkycKraService#unexpected_failure` | "The KRA registry isn't responding…" | warn log; status `Unavailable` |
| Other `StandardError` | anywhere in the call | `unexpected_failure` | "Something went wrong while contacting KRA…" | error log + backtrace |
| `error_details.error_description` ERR-90013 / WEBERR-012 / dob text | body | `kra_failure_message` | DOB doesn't match | error log (existing `log_kra_failure`) |
| WEBERR-027 / WEBERR-999 / ERR-90021 / ERR-00009 | body | `kra_failure_message` | Invalid PAN | same |
| ERR-90136 / ERR-90144 / WEBERR-013 / ERR-90085 | body | `kra_failure_message` | Record not shareable | same |
| `kyc_information.status*` present, not 007 | body | `kra_failure_message` | Status explained | same |
| HTTP 400 `code` (e.g. `REQUEST_VALIDATION_FAILED`) | body | `kra_failure_message` | Details rejected | same |
| none of the above | body | `kra_failure_message` | Not found | same |

- Precedence: error code match → status → 400 `code` → not found.
- `ERR-00000` in `error_details` means success and is ignored.
- KRA's raw text always appended as "(KRA said: …)".

**Reviewer checks**
- [ ] No bare `rescue => e` added
- [ ] Log lines carry the `KycData` id (existing)

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Existing per-action policies; token-resolved KYC goes through `policy_scope` then `authorize` |
| Tenant isolation | KRA rows read only via `@investor_kyc.kyc_datas` |
| Secrets | none new; Digio credentials unchanged |
| Input / output sanitisation | KRA text rendered with ERB escaping; no `html_safe` |
| Mass assignment | permit list unchanged; `lookup_token` outside strong params |

**Reviewer checks**
- [ ] A user from another entity cannot reach any KYC or KRA row through the token, the retry form or `edit?lookup=1`

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | no new ones. KRA now reads the live Digio keys on staging (`DIGIO_BASE_URL_PROD`, `DIGIO_CLIENT_ID_PROD`, `DIGIO_SECRET_PROD`); without them, `DIGIO_BASE_URL`, `DIGIO_CLIENT_ID`, `DIGIO_SECRET` |
| Feature flag | none — applies wherever `enable_kra` is on |
| Cron / schedules | none |
| Deploy order | code only |
| Rollback | revert the release; stored failure `response` bodies are harmless to older code |

**Reviewer checks**
- [ ] Safe to deploy with KRA unused, and safe to roll back

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/misc/kra_lookup.feature` | `fake_registry(:get_kra_pan_response, :api_get_kra_pan_response, …)` with Digio spec sample (`pin_code`, deserialized names) and error bodies; record request body for assertions | `:investor_kyc`, `:entity` | `Then the KRA request date of birth is {string}`; `Given the KRA answer is {int} hours old`; `Then the KRA registry was called {int} time(s)` (reuse) |
| `features/misc/kra_lookup_screens.feature` (`@javascript`) | same fakes | same | `When I double-click {string}`; `When I go back and click {string}`; `Then the investor has {int} KYC(s)` |

- Spec sample bodies live in one helper (`kra_spec_sample_answer`) used by both features and by `kyc_data.rb`'s `sample_kra_response`.
- `submit_once_controller` re-enables on `pageshow` with `event.persisted`; the Back scenario asserts Next is enabled after Back.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `KycData#kra_reuse_answer?` | model predicate | core/investor_kycs | `kra_reuse_answer?`, `kra_refetch_block_reason` | `KycData#otp_block_reason` |
| `submit_once_controller.js` | Stimulus | app/javascript | `data-controller="submit-once"` on a form | `kyc_rerun_disable_controller.js` |
| `kra_retry_controller.js` | Stimulus | app/javascript | targets `pan`, `dob`, `submit` | — |
| `_kra_retry_form` | partial | core/investor_kycs | locals `investor_kyc`, `block_reason` | `_initial_form` |

---

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `compare_kyc_datas` (token path) | `compare_kyc_datas?` | `policy_scope(InvestorKyc).find_by(id: session map)` | existing permit list | scope returns only the user's entity KYCs | X8 |
| `edit?lookup=1` | `edit?` + `update?` for the lookup form | `set_investor_kyc` | `lookup` flag only | existing | E14 |
| `assign_kyc_data` (investor, filled) | `assign_kyc_data?` + `registry_fill_locked_for?` | `set_investor_kyc` | `review[...]`, `kyc_data_id` | rows via `@investor_kyc.kyc_datas` | X7 |
| `kyc_datas#refresh` | `refresh?` | `set_kyc_data` (existing) | — | existing | X3 |
| `kyc_datas#refresh?force=1` | `force_refetch?` = `refresh?` and `user.support?` | `set_kyc_data` | `force` flag only | existing | H7, X9 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13–15, 17–22, 24 | N/A — no stored paths, file names, hosts, impersonation, money, flags, security events, PII columns, emails, inbound | — | — |
| 16 Enforce at the endpoint | Fill lock in `assign_kyc_data`; reuse rule in `CkycKraService`, not in views | controller, service | X3, X7 |
| 23 Front end | Stimulus toggles `disabled` and a spinner class; no `innerHTML` with data | `submit_once_controller.js` | E9 |

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | Menu check uses the loaded `kra_data` record, not a relation |
| Dedup in SQL, batch bulk operations | N/A | no bulk work |
| Select only needed columns on `account_entries` | N/A | not touched |
| Screen dates via `l(...)` | Applies | DOB shown with `l`; request uses `strftime("%d/%m/%Y")` (wire format, not display) |
| Date inputs use `f.date_field` / `date_field_tag` | Applies | retry form uses `date_field` |
| Every query entity-scoped; Pundit on every action | Applies | see Security Detail |
| MCP tool surfaces via ontology YAML | N/A | no MCP change |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | two new features, one worker |
| `bundle exec rubocop` clean incl. `IRM/RelationBlankPresent` | Applies | run on changed files |
| No query inside a row loop; `PROSOPITE=1` clean | Applies | single-record pages |
| Screens copy the reference screen; `FormCard` for forms; tooltips for help; no new CSS | Applies | design *Screen standards* |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
