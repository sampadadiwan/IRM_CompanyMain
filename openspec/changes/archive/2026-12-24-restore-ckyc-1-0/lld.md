# Restore CKYC 1.0 — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/kyc/ckyc-1-0-lookup/spec.md) ·
> [Business rules](business-rules.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This document records the implementation-level decisions
> a reviewing developer must check. It adds to [design.md](design.md): link to its diagrams and
> worked examples rather than repeating them.

> **Reviewable, not descriptive.** Every section states concrete decisions and ends with **Reviewer checks**.

---

## Contents

- [Review Summary](#review-summary)
- [File Map](#file-map)
- [Restore Map](#restore-map)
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

Start here. The decisions most likely to be wrong:

- **get_otp sends `ckyc_id`, not `ckyc_no`.** The document's sample and field table disagree; we follow the sample
  (user decision). → [External Integrations](#external-integrations)
- **`fi_code` on all three calls**, beyond the samples (only search has it). Each fund has its own FI code on one
  fund's service (user decision). → [External Integrations](#external-integrations)
- **Calls go to the fund's DigiCKYC service** through its `CkycConnection` (D17). → [External Integrations](#external-integrations)
- **A resend is recognised by its text.** Digio answers `success: false` + "OTP re-sent successfully".
  → [Error Mapping](#error-mapping-and-logging)
- **`Ckyc::Record` loses its `download_response` reader in phase 2.** Safe: no 1.0 download was ever stored on
  production (user, 7 Dec 2026). → [Method Contracts](#method-contracts)
- **A cancelled OTP is a log marker, not `clear_otp_state!`.** Keeps the 3-per-30-minutes cap.
  → [Transactions](#transactions-locking-and-concurrency)
- **Cron entries are destroyed at boot unless `CKYC_VERSION=2`**, except certificate expiry (India, both versions; D18). → [Background Jobs](#background-jobs)

---

## File Map

Paths under `app/packs/core/` unless they start with another top folder. Phase: **1** restore, **2** align,
**3** robustness.

| Box | File | New / Mod | Phase | Responsibility |
|---|---|---|---|---|
| ① | `investor_kycs/services/ckyc.rb` | New | 1 | `Ckyc.v2?` |
| ① ⑦ | `config/initializers/sidekiq.rb` | Mod | 1 | 2.0 cron: create if v2, else destroy |
| ② | `investor_kycs/views/investor_kycs/_initial_form.html.erb` | Mod | 1, 3 | mobile field; P3 guards with CKYC on |
| ② ③ | `investor_kycs/controllers/investor_kycs_controller.rb` | Mod | 1, 3 | phone check; 1.0 `fetch_ckyc_data`; `ckyc_districts` authorize; P3 phone on row |
| ② | `investor_kycs/views/investor_kycs/fetch_kra_data.html.erb` | Mod | 1, 3 | Continue to CKYC (phone, then none) |
| ② | `investor_kycs/views/kyc_datas/_form.html.erb` | Mod | 1, 3 | mobile field; P3 `submit-once` |
| ② | `investor_kycs/views/kyc_datas/compare_ckyc_kra.html.erb` | Mod | 3 | guards with CKYC on |
| ③ | `investor_kycs/services/ckyc_kra_service.rb` | Mod | 1, 2 | `*_v1` bodies, messages, switch to v1 |
| ③ ⑥ | `investor_kycs/services/kyc_verify.rb` | Mod | 1, 2 | 1.0 calls; P2 document requests, resend |
| ④ | `investor_kycs/models/kyc_data.rb` | Mod | 2 | candidates by reference id; cancel marker |
| ④ | `investor_kycs/services/ckyc/record.rb` | Mod | 2 | one download shape |
| ⑤ | `investor_kycs/controllers/kyc_datas_controller.rb` | Mod | 1, 2 | `api_version 2` only if v2; P2 resend flash, `ckyc_reference_id` param |
| ⑤ | `investor_kycs/views/kyc_datas/enter_ckyc_otp.html.erb` | Mod | 1, 3 | 1.0 wording; P3 `submit-once` |
| ⑤ | `investor_kycs/views/kyc_datas/choose_ckyc_record.html.erb` | Mod | 1, 2, 3 | 1.0 wording; P2 radio value + mobile hint; P3 `submit-once` |
| ⑦ | `investor_kycs/policies/investor_kyc_policy.rb` | Mod | 1 | 2.0 predicates + new `ckyc_districts?` |
| ⑦ | `investor_kycs/policies/kyc_data_policy.rb` | Mod | 1 | consent / face predicates |
| ⑦ | `investor_kycs/policies/ckyc_submission_policy.rb` | Mod | 1 | all predicates |
| ⑦ | `investor_kycs/policies/ckyc_connection_policy.rb` | Mod | 1 | all predicates |
| ⑦ | `investor_kycs/views/investor_kycs/_show.html.erb` | Mod | 1 | panel only if v2 |
| ⑦ | `investor_kycs/views/investor_kycs/_index.html.erb` | Mod | 1 | column + filter only if v2 |
| ⑦ | `investor_kycs/views/kyc_datas/_show.html.erb` | Mod | 1 | badge only if v2 |
| ⑦ | `investor_kycs/services/investor_kyc_list.rb` | Mod | 1 | `ckyc_identity` preload only if v2 |
| ⑦ | `investor_kycs/models/investor_kyc.rb` | Mod | 1 | identity hooks + ransack scope only if v2 |
| ⑦ | `base/helpers/admin_navigation_helper.rb` | Mod | 1 | menu entry only if v2 |
| ⑦ | `users/views/users/_form.html.erb`, `users/models/user.rb`, `users/controllers/users_controller.rb` | Mod | 1 | officer fields, tag, params only if v2 |
| ⑦ | `entities/models/concerns/entity_enabled.rb` | Mod | 1 | connection check + event only if v2 |
| ⑦ | `documents/models/concerns/with_e_signatures.rb` | Mod | 1 | consent hook only if v2 |
| ⑦ | `investor_kycs/jobs/ckyc_{status_poll,certificate_expiry,decision_expiry,submit,consent_download}_job.rb` | Mod | 1 | `perform` returns unless v2 |
| ④ | `base/services/dev_pii_scrubber.rb` | Mod | 3 | `"phone" => :digits` on `kyc_data` |
| Tests | see [Test Plumbing](#test-plumbing) | | 1–3 | |
| Ops | `post_deploy_steps/restore-ckyc-1-0.md` | New | 1 | design's post-deploy table |
| Docs | `openspec/changes/archive/2026-12-24-ckyc-2-0-digio/proposal.md` | Mod | 1 | note: 2.0 parked behind `CKYC_VERSION` |

**Reviewer checks**
- [ ] Every class in design's class diagram has a row here
- [ ] No file outside `app/packs/core/**`, `config/`, `features/`, `post_deploy_steps/`, `openspec/`
- [ ] The two jobs not in design ⑦ (`CkycSubmitJob`, `CkycConsentDownloadJob`) are guarded too

---

## Restore Map

Source: `git show e430d8ae01^:<path>`. Re-apply each hunk onto today's file by hand (D3). KRA phase 1 (#1975)
hunks stay.

```mermaid
flowchart LR
    A["e430d8ae01^<br/>1.0 as it was"] -- "hunks #1980 removed" --> R["re-apply by hand"]
    T["today<br/>#1980 + KRA phase 1"] --> R
    R --> P1["phase 1 file"]
    P1 -- "D10, D12–D16" --> P2["phase 2"]
    P2 -- "D7, D8" --> P3["phase 3"]
```

**`investor_kycs_controller.rb`** (#1980 hunks by `e430d8ae01^` line)

| Old lines | What comes back | Keep from today |
|---|---|---|
| 381, 383 | `phone: investor_kyc_params[:phone]` on both redirects (P3 removes it again) | KRA phase 1's `back_to` |
| 441–484 | 1.0 `fetch_ckyc_data` body: phone check, `fetch_ckyc_data(create: true, phone:)`, pending-OTP re-render, search + OTP, Multiple Found redirect, OTP render | 2.0 body, moved under `if Ckyc.v2?` |
| 967–971 | `compare_kyc_datas` phone check ("must be a 10-digit mobile number") | KRA phase 1's DOB checks |
| 20 | — (2.0 actions in `before_action`; keep) | as today |

**`kyc_datas_controller.rb`**

| Old lines | What comes back | Keep from today |
|---|---|---|
| 48, 74 (new/create) | `api_version = 2` only `if Ckyc.v2?` | — |
| 199–276 | 1.0 flash texts in `send_ckyc_otp`, `choose_ckyc_record`, `select_ckyc_record` | `safe_back_to`, 2.0 branches (`CONSENT_NEEDED`) |
| 2, 273+, 305+ | — (2.0 consent / face actions; dark by policy) | as today |

**`ckyc_kra_service.rb`**

| Old lines | What comes back | Keep from today |
|---|---|---|
| 28–45, 53–69, 76–86 | 1.0 bodies of the four public methods, as private `*_v1` | 2.0 bodies, under `Ckyc.v2?` |
| 165–192 | `ckyc_failure_message` | `REGISTRY_DOWN_MESSAGE`, `unexpected_failure` |
| 211–218 | `log_ckyc_failure` (sets status) | `switch_to_ckyc_v2` |
| — (new) | `switch_to_ckyc_v1` (D6); `find_or_prepare` calls `Ckyc.v2? ? switch_to_ckyc_v2 : switch_to_ckyc_v1` (today it always calls v2) | — |

**`kyc_verify.rb`**: old `search_ckyc`, `send_otp`, `download_ckyc_response`, `api_search_ckyc`, `api_send_otp`,
`api_download_ckyc_response` (69 lines) come back verbatim in phase 1. Keep KRA's methods.

**Views**

| File | Old lines | What comes back |
|---|---|---|
| `_initial_form` | 16, 18, 75–90 | 1.0 intro text; mobile field (+91, tooltip) when CKYC on and `!Ckyc.v2?` |
| `fetch_kra_data` | 1–4, 55, 64–67 | `phone` local; Continue to CKYC carrying `phone`, disabled + tooltip when invalid |
| `kyc_datas/_form` | 80–92 | mobile field for `source == ckyc` and v1 rows |
| `enter_ckyc_otp` | 3–68 | v1 branch: "registered mobile ••••••2345" alert, button texts; v2 branch kept |
| `choose_ckyc_record` | 1–42 | v1 texts: "Send OTP to this record", "the mobile registered on that record" |

**Features** (restore from `e430d8ae01^`, then KRA phase 1's later edits on top)

| File | Action |
|---|---|
| `features/kyc/ckyc_kra.feature` | restore 1.0 `@ckyc` scenarios; #1980 versions tagged `@ckyc-v2` and commented beside them; keep "Edit and Refetch KRA data with new DOB" as #1975 left it |
| `features/kyc/ckyc_kra_errors.feature` | restore the 8 `@ckyc` scenarios; KRA scenarios as today |
| `features/kyc/ckyc_kra_followups.feature` | restore 3 `@ckyc` scenarios |
| `features/kyc/ckyc_kra_review.feature` | drop #1980's one-line change |
| `features/step_definitions/kyc/ckyc_kra_errors_steps.rb`, `ckyc_kra_followups_steps.rb`, `kyc_data.rb`, `investor.rb` | restore 1.0 step bodies + `fake_registry` + `sample_*` fixtures; #1980 bodies of same-text steps → `ckyc_2_shared_steps.rb`, commented |

**Reviewer checks**
- [ ] `git diff e430d8ae01^ -- <file>` after phase 1 shows only KRA phase 1 hunks, 2.0 code under `Ckyc.v2?`, and
      the ID comments
- [ ] The restored scenarios pass unchanged at the end of phase 1 (one worker, chunked)
- [ ] No 2.0 method body was deleted, only wrapped

---

## Schema Detail

N/A — no table or column changes (design D11). `kyc_data.phone` is `string(10)`; `api_version` default 1.

**Reviewer checks**
- [ ] `db/schema.rb` and `db/schema_test.rb` are not in the PR (they carry unrelated local changes)

---

## Method Contracts

**`Ckyc`** (module, `services/ckyc.rb`)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.v2?` | — | `ENV["CKYC_VERSION"].to_s.strip == "2"` | — | none | Yes (read per call, no memo) |

**`CkycKraService`** (Service): public signatures unchanged; each does `return <2.0 body> if Ckyc.v2?`.

| Method | Arguments | Returns | Side effects (1.0) | Idempotent? |
|---|---|---|---|---|
| `search_ckyc_data_and_send_otp` | row | `[ok, msg, request_id]` | P2: company → no call; search; status; OTP via `send_ckyc_otp` | No (paid); guarded by `otp_block_reason` |
| `send_ckyc_otp` | row | `[ok, msg, request_id]` | P2: pending → `resend_ckyc_otp`, else get_otp; `record_otp_sent!` | No; guarded |
| `get_ckyc_data` | otp, row, request_id, `channel:` (ignored) | `[ok, msg]` | download; Success → `response`, `clear_otp_state!`; P2 cancel marker | No |
| `choose_ckyc_record_and_send_otp` | row, reference id (P1: CKYC number) | `[ok, msg, request_id]` | must be in `ckyc_search_candidates`; sets `external_identifier`; OTP | No; guarded |
| `switch_to_ckyc_v1` (private) | row | row | `api_version 1`, `external_identifier nil` | Yes |

- All four keep `rescue StandardError => e` → `unexpected_failure(row, e, step)`.
- Phase 2 private helpers: `ckyc_customer_id(row)` → `"KYC-#{row.investor_kyc_id}"`;
  `remaining_attempts(text)` → `text[/Remaining attempts\s*[:=]\s*(\d+)/i, 1]`.

**`KycVerify`** (Service)

| Method | Phase 2 body | Returns | Raises |
|---|---|---|---|
| `search_ckyc(row)` | `{customer_id, fi_code, id_values: [{id_no: row.PAN, id_type: "PAN"}]}` | parsed Hash | `RegistryUnavailable` |
| `send_otp(row)` | `{customer_id, fi_code, ckyc_id: row.external_identifier, customer_type: "INDIVIDUAL", auth_values: [{auth_factor_type: "MOBILE_NO", auth_factor_value: row.phone}]}` | Hash | same |
| `download_ckyc_response(otp, row, request_id)` | `{customer_id, fi_code, otp:, request_id:, validate: "Y"}` | Hash | same |
| `resend_ckyc_otp(row, request_id)` (new) | `download_ckyc_response("", row, request_id)` | Hash | same |

- Each stores request and answer with `store_kyc_data(row, response, request: body)`.
- `parse_registry_response` is unchanged: it already returns a 4xx JSON body as a Hash (a refusal, X12) and raises
  `RegistryUnavailable` only for 5xx, non-JSON and network errors. KRA is unaffected.

**`KycData`** (Model), phase 2

| Method | Change |
|---|---|
| `ckyc_search_candidates` | key = `ckyc_reference_id` when present (always under the document); `ckyc_number` stays for display. Reads `search_results`, else `[search_response]` |
| `pending_otp_request_id` | nil when the newest `{"step" => "otp_cancelled"}` entry is newer than the newest entry with a `request_id` |

**`Ckyc::Record`**, phase 2: `@version` fixed to the document reader (today's v2 branch). `v2?` stays
(callers: the "Fetched from CKYC 1.0" badge, dark under 1.0). `download_response` / `images` / `mob_code` branch
removed.

**Reviewer checks**
- [ ] `Ckyc.v2?` is the only reader of `CKYC_VERSION` (the Sidekiq initializer repeats the rule with a comment)
- [ ] Every `RegistryUnavailable` reaches `unexpected_failure`
- [ ] `customer_id` carries no PAN, name or phone

---

## Controllers, Params and Responses

| Action | Permitted params | Policy | Success | Failure |
|---|---|---|---|---|
| `InvestorKycsController#compare_kyc_datas` | `investor_kyc: [... :phone]` (as today) | `compare_kyc_datas?` | P1 redirect with `phone:`; P3 without, row prepared | re-render, "Mobile number must be a 10-digit mobile number" |
| `#download_kra_data` | `phone` (P1 only), `back_to` | `download_kra_data?` | KRA result page | as today |
| `#fetch_ckyc_data` | `phone` (P1 only), `back_to` | `fetch_ckyc_data?` | OTP screen / choose page | redirect to compare with alert |
| `#ckyc_districts` | `state` | new `ckyc_districts?` | JSON | 403-style refusal |
| `KycDatasController#send_ckyc_otp` | — | `send_ckyc_otp?` | OTP screen + flash | redirect + alert |
| `#download_ckyc_with_otp` | `otp`, `request_id` | `download_ckyc_with_otp?` | redirect compare | 422 OTP screen (wrong OTP) / redirect (cancelled) |
| `#choose_ckyc_record` | — | `choose_ckyc_record?` | page | redirect |
| `#select_ckyc_record` | `ckyc_number` (P1), `ckyc_reference_id` (P2) | `select_ckyc_record?` | OTP screen | redirect + "Please choose one of the CKYC records…" |
| `KycDatasController#new/#create/#update` | `kyc_data: [... :phone]` (as today) | as today | OTP screen | form errors |

- No new route. No action loses `authorize`.
- `ckyc_districts` today authorizes `index?`; it moves to its own predicate so it is dark (design ⑦).

**Reviewer checks**
- [ ] `verify_authorized` still passes on every action
- [ ] P3: `grep -n "phone:" ` shows no `phone` in any `_path(` call in the CKYC flow
- [ ] `select_ckyc_record` only accepts a value from `ckyc_search_candidates`

---

## Queries and Indexes

| Where | Query shape | Index | Rows | Preload |
|---|---|---|---|---|
| `find_or_prepare` | `investor_kyc.kyc_datas.where(source:, PAN:).last` | `index_kyc_data_on_investor_kyc_id` | 1–3 | — |
| KYC list (1.0) | as today, no `ckyc_identity` include | existing | 25–500 | existing |
| candidates | none (JSON in `response_data`) | — | 2–10 | — |

**Reviewer checks**
- [ ] `PROSOPITE=1` on the CKYC features is clean
- [ ] KYC list issues no `ckyc_identities` query under 1.0

---

## Transactions, Locking and Concurrency

| Operation | Scope | Lock | Race it prevents | Key |
|---|---|---|---|---|
| OTP send | `record_otp_sent!` after the call | none | two sends → both counted; `otp_block_reason` then refuses the 4th | `otp_sent_at` |
| Cancel marker | `log_registry_event` + `persist_call_log!` | none | — | — |
| Double-click Next (P3) | lookup token + `submit-once` | none | second KYC | session `kyc_lookup_tokens` |

- No HTTP inside a DB transaction (unchanged).
- Two tabs can still each send an OTP 90 s apart; the cap of 3 per 30 minutes bounds cost.

**Reviewer checks**
- [ ] The cancel path never calls `clear_otp_state!`
- [ ] `record_otp_sent!` runs only after a successful get_otp or resend

---

## Background Jobs

| Job | Under 1.0 | Under 2.0 |
|---|---|---|
| `CkycStatusPollJob`, `CkycDecisionExpiryJob` | `perform` returns first line; cron entries destroyed at boot | as today |
| `CkycCertificateExpiryJob` | runs; scheduled in India; 1.0 renewal text in the email (D18) | as today |
| `CkycSubmitJob`, `CkycConsentDownloadJob` | `perform` returns (only enqueued by dark actions) | as today |

```ruby
# config/initializers/sidekiq.rb (shape)
ckyc_v2 = ENV["CKYC_VERSION"].to_s.strip == "2" # same rule as Ckyc.v2?
%w[CkycStatusPollJob CkycDecisionExpiryJob].each do |name|
  in_region && ckyc_v2 ? Sidekiq::Cron::Job.create(...) : Sidekiq::Cron::Job.destroy(name)
end
in_region ? Sidekiq::Cron::Job.create(name: "CkycCertificateExpiryJob", ...) : Sidekiq::Cron::Job.destroy("CkycCertificateExpiryJob")
```

**Reviewer checks**
- [ ] A job already enqueued before deploy does nothing
- [ ] `Sidekiq::Cron::Job.destroy` on a missing name is a no-op (no boot error)

---

## External Integrations

| Call | Method + path (phase 2) | Auth | Timeouts | Error → handling |
|---|---|---|---|---|
| Search | `POST {base}/digio-ckyc/v4/client/kyc/ckyc/search` | Basic (connection's API client) | `KycVerify::TIMEOUTS` | 5xx/non-JSON/network → `RegistryUnavailable`; 4xx JSON → refusal (today's `parse_registry_response`) |
| Get OTP | `POST {base}/digio-ckyc/v4/client/kyc/ckyc/get_otp` | same | same | same |
| Download / resend | `POST {base}/digio-ckyc/v4/client/kyc/ckyc/download` | same | same | same |

- `{base}`: the fund's `CkycConnection#service_url`; no usable connection → `KycVerify::CkycNotSetUp`, no call (D17).
- Phase 1 keeps the restored `/v3/client/kyc/ckyc/*` paths; phase 2 switches. Only phase 2 ships to staging.
- Document conflicts, resolved for the sample:
  - get_otp `ckyc_id` (sample) vs `ckyc_no` (table). Fallback if refused live: `ckyc_no`.
  - `fi_code` on all three (beyond the samples; the field tables allow it). `fi_code` = `row.entity.entity_setting.fi_code`.
- No retry: each call is paid; the user retries.

**Reviewer checks**
- [ ] The Basic auth header is not in the call log (`store_kyc_data` stores bodies only)
- [ ] No call uses the `BASE_URL` constant of `DigioEsignHelper`
- [ ] Only these three paths exist in 1.0 code (`grep digio-ckyc`)

---

## Error Mapping and Logging

Messages: design ③ table. Matching rules (phase 2):

| Registry answer | Detected by | Handling |
|---|---|---|
| search ok | `success == true` | `search_results.size > 1` → Multiple Found; else `search_response.ckyc_reference_id` |
| search refused | `success != true` | Not Found + message |
| get_otp ok | `success == true` and `request_id` | `record_otp_sent!` |
| download ok | `personal_details` is a Hash | Success, `response`, `clear_otp_state!` |
| resend ok | `error_message =~ /re-sent successfully/i` | `record_otp_sent!`; same request id |
| wrong OTP | `/invalid otp/i` | Failed; attempts parsed; 422 OTP screen |
| cancelled | `/validation was unsuccessful/i` or `/resend otp exceeded/i` | Failed; `otp_cancelled` marker |
| Digio 90 s | `/after 90s/i` | our wait message; no `record_otp_sent!` |
| `RegistryUnavailable` | exception | status Unavailable; `Rails.logger.warn` |
| other exception | `StandardError` | `Rails.logger.error` + backtrace; generic message; call log persisted |

**Reviewer checks**
- [ ] No message shows exception text
- [ ] Log lines name `kyc_data.id` and the step
- [ ] An unrecognised download refusal falls to "could not be downloaded", never to Success

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | existing 1.0 predicates; every 2.0 predicate `Ckyc.v2? && …` |
| Tenant isolation | `KycDataPolicy` scope by entity, unchanged |
| Secrets | The connection's API client secret (encrypted column); never logged |
| PII | phone in row only (P3), not URLs; `DevPiiScrubber` scrubs it (P3); search photos stay in the call log as before |
| Mass assignment | `phone` already permitted; officer keys only under v2 |

**Reviewer checks**
- [ ] A Beta Capital user cannot open Acme's OTP or choose page (X11)
- [ ] Every 2.0 route returns the standard refusal under 1.0 (X10)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Env var | `CKYC_VERSION`: unset on production_in, staging_in, production_us |
| Feature flag | entity `enable_ckyc` (unchanged) |
| Cron | 2.0 entries destroyed at boot unless v2 |
| Deploy order | code → restart app and Sidekiq → live check on staging → production |
| Rollback | redeploy V9.3.18 (CKYC "not available" again); no data to clean |

**Reviewer checks**
- [ ] Deploying with CKYC unused anywhere changes nothing visible except hidden 2.0 parts
- [ ] Rollback leaves rows usable by 2.0 (`api_version` is set again at its next lookup)

---

## Test Plumbing

| Feature file | Stubs / fixtures | New step definitions |
|---|---|---|
| `features/kyc/ckyc_kra*.feature` (restored) | `fake_registry` at `KycVerify#api_*`; `sample_*` in `kyc_data.rb` (P2: document examples) | restored 1.0 steps |
| `features/kyc/ckyc_1_0_lookup.feature` (new) | `fake_registry`; `@ckyc-http` rows: WebMock on `{base}/digio-ckyc/v4/client/kyc/ckyc/*`, asserting bodies | `features/step_definitions/shared/ckyc_1_0_steps.rb` (new) |
| `features/kyc/ckyc_1_0_robustness.feature` (new) | `fake_registry`; request paths recorded by an `ActiveSupport::Notifications.subscribe("start_processing.action_controller")` hook for that scenario | same file |
| `features/security/ckyc_2_0_dark.feature` (new) | `CKYC_VERSION` via `features/support/ckyc_version.rb` | same file |
| 2.0 features (8 files) | first line `@ckyc-v2`, every line commented | none |

- `features/support/ckyc_version.rb`: `Around('@ckyc-v2')` sets `CKYC_VERSION=2`, restores after; a step
  "Given the CKYC version setting is {string}" sets it for one scenario (restored in an `After`).
- `features/step_definitions/kyc/ckyc_2_shared_steps.rb`: #1980 bodies of steps whose text 1.0 restores, commented.
- Phase 2: "the CKYC registry was asked for N OTPs" counts get_otp calls **and** empty-OTP downloads.
- Runs: `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber <files>`, one worker, chunks of ≤ 40 scenarios.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `Ckyc` (module method) | config predicate | `core/investor_kycs` | `v2?` | `ENV.fetch("SMS_OTP_ENABLED")` checks |
| `CkycKraService` | service | same | unchanged 4 methods | itself before #1980 |
| `KycVerify` | service | same | + `resend_ckyc_otp` | its KRA calls |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `fetch_ckyc_data` | `InvestorKycPolicy#fetch_ckyc_data?` | `set_investor_kyc` | `back_to` (+ `phone` P1) | entity via policy | X11 |
| `send_ckyc_otp` / `download_ckyc_with_otp` / `choose_ckyc_record` / `select_ckyc_record` | `KycDataPolicy#…?` | `set_kyc_data` | `otp`, `request_id`, `ckyc_reference_id` | entity via policy | X11 |
| `ckyc_districts` | new `InvestorKycPolicy#ckyc_districts?` | class-level | `state` | — | X10 |
| 2.0 actions | `Ckyc.v2? && …` | as today | as today | as today | X10 |
| 2.0 jobs | `perform` guard | — | — | — | E19 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 15 Hosts and URLs | The connection's URL, within `CKYC_ALLOWED_HOSTS` | `kyc_verify.rb`, `ckyc_connection.rb` | E32, E33 |
| 16 Enforce at the endpoint | `Ckyc.v2? &&` in each 2.0 predicate | 4 policies | X10 |
| 20 Security events | `ckyc_connection.changed` only under v2 (`EntityEnabled#record_ckyc_enabled`) | `entity_enabled.rb` | E16 |
| 21 PII and secrets | `DevPiiScrubber` `kyc_data` → `"phone" => :digits`; no `phone` in URLs | `dev_pii_scrubber.rb`, controllers | E21, E23 |
| 25 Writes to outside registries | none: three read calls only | `kyc_verify.rb` | X13 |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Yes | no relation checks added; `@kyc_data` is a record |
| Dedup in SQL, batch bulk operations | N/A | no bulk work |
| Select only needed columns for `account_entries` | N/A | not touched |
| Screen dates via `l(...)` | Yes | KYC date on the choose page uses `l(Date)` if parsed, else the registry text |
| Date inputs use `f.date_field` | N/A | no new date input |
| Entity-scoped; `authorize` on every action | Yes | unchanged; `ckyc_districts` gets its predicate |
| MCP ontology | N/A | no MCP surface |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Yes | Test Plumbing |
| RuboCop incl. `IRM/RelationBlankPresent` | Yes | run on every modified Ruby file |
| No query inside a row loop; Prosopite | Yes | candidates from JSON; KYC list preload dropped |
| Screens copy the reference screen | Yes | restored markup; no new CSS |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
