# CKYC 2.0 (via Digio) — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Business rules](business-rules.md) · [Tasks](tasks.md)

> Adds to [design.md](design.md); does not repeat it. Every section ends with **Reviewer checks**.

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
- [Project Rules Checklist](#project-rules-checklist)
- [Sign-off](#sign-off)

---

## Review Summary

- Identity assignment in an `InvestorKyc` `before_save` touches a hot model — see [Method Contracts](#method-contracts).
- OTP limits move from `KycData` to `CkycIdentity`; old `KycData` OTP columns stay but are unused — see [Schema Detail](#schema-detail).
- 1.0 removal breaks four existing Cucumber features; they are rewritten to v4 fixtures in phase 3 — see [Test Plumbing](#test-plumbing).
- One-in-progress per identity uses `with_lock` on `ckyc_identities`, not a DB constraint — see [Transactions](#transactions-locking-and-concurrency).
- `service_url` allowlist via `CKYC_ALLOWED_HOSTS` env (comma list); dev/test allow `localhost` and `*.test` — see [Security Review](#security-review).

---

> **Status:** built (phases 2–9). This file was updated after the build to match the code; the code wins where they differ.

## File Map

Pack root `P` = `app/packs/core/investor_kycs`.

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `P/models/ckyc_connection.rb` | New | connection, `usable?`, `client`, status reset |
| ① | `P/services/ckyc/connection_test.rb` | New | runs test search, maps failure messages |
| ① | `app/packs/core/base/controllers/admin/ckyc_connections_controller.rb` | New | Administrate CRUD + `test_connection` |
| ① | `app/packs/core/dashboards/ckyc_connection_dashboard.rb` | New | Administrate fields |
| ① | `app/packs/core/base/views/admin/ckyc_connections/{show,new}.html.erb` | New | Test button, cert downloads |
| ① | `P/policies/ckyc_connection_policy.rb`, `P/services/ckyc/not_usable.rb` | New | admin-only access; the "not usable" error |
| ① | `P/jobs/ckyc_certificate_expiry_job.rb` | New | nightly 30-day alert |
| ① | `app/packs/core/entities/models/concerns/entity_enabled.rb` | Modified | gate `enable_ckyc` |
| ① | `config/routes/admin.rb` | Modified | `resources :ckyc_connections` |
| ③ | `P/services/ckyc/client.rb` | New | v4 HTTP methods, errors, redaction |
| ④ | `P/models/ckyc_identity.rb` | New | identity, consent, OTP limits, status |
| ④ | `P/models/investor_kyc.rb` | Modified | `belongs_to :ckyc_identity`, `assign_ckyc_identity` |
| ⑤ | `P/services/ckyc/record.rb` | New | v1/v2 response reader |
| ⑤ | `P/services/ckyc/lookup.rb` | New | the v2 lookup: search, initiate, OTP, consent fallbacks, download |
| ⑤ | `P/services/ckyc_kra_service.rb` | Modified | entry points; hands CKYC to `Ckyc::Lookup` |
| ⑤ | `P/services/kyc_verify.rb` | Modified | remove 1.0 CKYC methods |
| ⑤ | `P/models/kyc_data.rb` | Modified | `api_version`, readers via `Ckyc::Record`, drop phone requirement |
| ⑤ | `P/controllers/kyc_datas_controller.rb` | Modified | v2 actions, `otp_channel` |
| ⑤ | `P/views/kyc_datas/*` (OTP, choose, compare, `ckyc_consent`) | Modified / New | masked contacts, channel, notes, consent options |
| ⑥ | `P/services/ckyc/consent_documents.rb` | New | consent form generate + e-sign |
| ⑥ | `P/jobs/ckyc_consent_download_job.rb` | New | download on signature |
| ⑥ | `app/javascript/controllers/ckyc_face_capture_controller.js` | New | camera capture |
| ⑦ | `P/models/ckyc_district.rb` | New | masters |
| ⑦ | `P/services/ckyc/registration_details.rb` | New | form object |
| ⑦ | `P/views/investor_kycs/ckyc_details` + `_ckyc_address_fields`, `app/javascript/controllers/ckyc_district_controller.js` | New | details form; district list narrowed by pincode |
| ⑦ | `lib/tasks/ckyc.rake` | New | `ckyc:import_districts` |
| ⑧ | `P/models/ckyc_submission.rb` | New | lifecycle, `apply_digio_status!` |
| ⑧ | `P/services/ckyc/submit.rb`, `registration_payload.rb`, `decide_match.rb`, `kyc_diff.rb` | New | submit, payload, decisions, diffs |
| ⑧ | `P/jobs/ckyc_submit_job.rb`, `ckyc_status_poll_job.rb`, `ckyc_decision_expiry_job.rb` | New | async work |
| ⑨ | `P/views/investor_kycs/_ckyc_panel.html.erb`, `P/services/ckyc/panel.rb`, `ckyc_update_confirm.html.erb` | New | panel, its states, update confirmation |
| ⑨ | `P/controllers/ckyc_submissions_controller.rb`, `P/policies/ckyc_submission_policy.rb` | New | matches, decide |
| ⑨ | `P/mailers/ckyc_submission_notifier.rb`, `ckyc_submission_mailer.rb`, `ckyc_ops_mailer.rb` | New | bell + email to the submitter; ops emails |
| all | `db/migrate/*_ckyc_2_0.rb` | New | tables + columns |

**Reviewer checks**
- [ ] Every class in design's class diagram has a file here
- [ ] Nothing outside `investor_kycs` pack except admin controller/dashboard, routes, entity concern, JS controller, rake

---

## Schema Detail

Columns are in [design › Data model](design.md#data-model-and-schema-changes). Decisions the ER diagram omits:

| Table | Column | Type / limit | Null / default | Note |
|---|---|---|---|---|
| ckyc_connections | `environment`, `status` | string(10) / string(20) | not null, `uat` / `not_tested` | inclusion validations (not Rails enums) |
| ckyc_connections | `api_client_secret` | text | null | `encrypts` |
| ckyc_connections | `expiry_alerts` | json | null | `{ "signing" => "2027-11-02" }` |
| ckyc_identities | `pan` | string(10) | not null | upper, no spaces |
| ckyc_identities | `customer_type` | string(15) | not null `individual` | |
| ckyc_identities | `customer_ref` | string(40) | null until create callback | set after id known |
| ckyc_identities | `ckyc_status` | string(20) | not null `not_registered` | |
| ckyc_identities | `otp_send_count` | int | 0 | |
| ckyc_submissions | `status`, `kind` | string(20) | not null | |
| ckyc_submissions | `request_snapshot`, `response_log`, `matches` | json | null | redacted |
| ckyc_submissions | `attempts` | int | 0 | |
| investor_kycs | `ckyc_identity_id` | bigint FK | null | index |
| investor_kycs | `ckyc_details` | json | null | |
| kyc_datas | `api_version` | int | not null 1 | |
| users | `json_fields` keys `ckyc_officer_designation`, `ckyc_officer_emp_code`, `ckyc_officer_ckyc_id` | json (existing) | — | set only for users tagged `CkycOfficer` (`entity_settings.ckyc_officers` removed 2026-12-03) |
| ckyc_districts | `pincode` | string(6) | not null | index |

- FKs: `ckyc_identities.entity_id`, `ckyc_submissions.*_id` with `on_delete: :restrict`; `investor_kycs.ckyc_identity_id` `on_delete: :nullify`.
- `investor_kycs` is large: add column + index in one `change_table` with `bulk: true`.

**Reviewer checks**
- [ ] Unique indexes: `ckyc_connections.entity_id`, `ckyc_identities(entity_id, pan)`, `ckyc_identities.customer_ref`
- [ ] `api_version` default 1 backfills old rows without an update

---

## Method Contracts

| Method | Signature | Returns / raises |
|---|---|---|
| `CkycConnection#usable?` | `()` | `(live? \|\| uat_allowed?) && connected? && india_region?`; `uat_allowed?` = `CKYC_ALLOW_UAT=1` outside production (A53) |
| `CkycConnection#client` | `(allow_unusable: false)` | `Ckyc::Client`; raises `Ckyc::NotUsable` |
| `Ckyc::Client#search` | `(customer_ref:, customer_type:, pan:)` | Hash; raises `Unavailable`/`Refused` |
| `Ckyc::Client#initiate` | `(customer_ref:, ckyc_id:, customer_type:, consent_type: nil, auth_values: nil)` | Hash |
| `Ckyc::Client#download` | `(customer_ref:, request_id:, otp: nil, otp_channel: nil, b64_photo: nil, base64_file: nil)` | Hash |
| `Ckyc::Client#register` | `(customer_ref:, payload:, files:)` | Hash |
| `Ckyc::Client#customer_status` | `(customer_ref)` | Hash |
| `Ckyc::Client#probable_matches` | `(customer_ref)` | Hash |
| `Ckyc::Client#decide` | `(customer_ref:, response:, ckyc_number: nil, remarks: nil)` | Hash |
| `CkycIdentity.for` | `(investor_kyc)` | identity or nil (no PAN) |
| `CkycIdentity#otp_block_reason` | `(now = Time.current)` | String or nil |
| `CkycIdentity#record_download!` | `(ckyc_number:, reference_id:)` | true |
| `InvestorKyc#assign_ckyc_identity` | before_save when `pan`/`type` changed | sets `ckyc_identity` |
| `Ckyc::Submit.new(investor_kyc, user, kind:).call` | — | `Result(ok?, message, submission)` |
| `CkycSubmission#apply_digio_status!` | `(body)` | updates self + identity in one transaction |

- `assign_ckyc_identity` skips when entity lacks India region (no identities for US).

**Reviewer checks**
- [ ] `Ckyc::Client` methods never take an `InvestorKyc` (decoupled)
- [ ] `apply_digio_status!` is the only writer of `ckyc_identities.ckyc_status` besides `Ckyc::Submit`

---

## Controllers, Params and Responses

| Action | Policy | Load scope | Permitted params | Response |
|---|---|---|---|---|
| `Admin::CkycConnectionsController#*` | Administrate super user | `CkycConnection` | dashboard attributes (no status) | HTML |
| `#test_connection` | same | same | — | redirect + flash |
| `KycDatasController#send_ckyc_otp` | `KycDataPolicy#send_ckyc_otp?` | `policy_scope(KycData)` | — | HTML |
| `#download_ckyc_with_otp` | `#download_ckyc_with_otp?` | same | `otp`, `otp_channel` (MOBILE/EMAIL) | redirect |
| `#ckyc_face_auth` | `#ckyc_face_auth?` (investor, not impersonated) | same | `photo` (data URL) | redirect |
| `#send_ckyc_consent_form` | `#send_ckyc_consent_form?` | same | — | redirect |
| `#ckyc_consent` / `#use_ckyc_uploaded_form` | `#ckyc_consent?` / `#use_ckyc_uploaded_form?` | same | — | HTML / redirect |
| `InvestorKycsController#ckyc_districts` | `InvestorKycPolicy#index?` | `CkycDistrict` | `pincode` or `state` | JSON |
| `InvestorKycsController#ckyc_details` / `#update_ckyc_details` | `InvestorKycPolicy#update?` | `policy_scope` | `ckyc_details: RegistrationDetails::FIELDS` | HTML / redirect |
| `#ckyc_register` / `#ckyc_update` | `#ckyc_register?` (`kyc_approver?`, not an investor, CKYC enabled; `Ckyc::Submit` checks usable) | `policy_scope` | — | redirect to the CKYC card |
| `CkycSubmissionsController#matches` | `CkycSubmissionPolicy#matches?` | `policy_scope` | — | HTML |
| `#decide` | `#decide?` | `policy_scope` | `decision` (CM/NM), `ckyc_number` | redirect |

**Reviewer checks**
- [ ] No action reads `params[:entity_id]`
- [ ] `otp_channel` and `decision` validated against fixed lists

---

## Queries and Indexes

| Query | Shape | Index |
|---|---|---|
| Identity lookup | `where(entity_id:, pan:)` | `(entity_id, pan)` unique |
| Poll | `where(status: %w[submitted waiting_to_send]).where(next_poll_at: ..now).find_each` | `(status, next_poll_at)` |
| List filter | `joins(:ckyc_identity).where(ckyc_identities: {ckyc_status:})` | `(entity_id, ckyc_status)` |
| District by pincode | `where(pincode:)` | `pincode` |

**Reviewer checks**
- [ ] KYC index adds exactly one query for identities

---

## Transactions, Locking and Concurrency

- `Ckyc::Submit`: `identity.with_lock` → check `current_submission&.in_progress?` → create → update identity → `after_commit` enqueue.
- Poll and submit jobs reload the submission and `with_lock` before applying status.
- Identity creation race: `find_or_create_by!` rescues `ActiveRecord::RecordNotUnique` and retries once.

**Reviewer checks**
- [ ] Jobs enqueued after commit, not inside the lock

---

## Background Jobs

| Job | Queue | Schedule | Retries | Idempotent by |
|---|---|---|---|---|
| `CkycSubmitJob` | default | on submit, then re-sent by the poll tick | 5 attempts (5 → 10 → 20 → 40 min) then Failed; any error counts (A35, X30) | `waiting_to_send?` check |
| `CkycStatusPollJob` | default | every 5 min (sidekiq-cron, India only) | none (next tick) | `next_poll_at` |
| `CkycDecisionExpiryJob` | default | daily 03:15 IST | none | status check |
| `CkycCertificateExpiryJob` | low | daily 03:00 IST | none | `expiry_alerts` |
| `CkycConsentDownloadJob` | default | on signature | none (re-initiates once if the request expired, A30) | identity consent check |

- Poll backoff by age of the submission (`CkycSubmission#next_poll_time`): every 5 min for the first hour, every 30 min up to a day, then every 2 hours. No cap (open item).

**Reviewer checks**
- [ ] Every job takes ids, not objects

---

## External Integrations

- Base URL: `ckyc_connections.service_url`; paths `/digio-ckyc/v4/client/kyc/ckyc/{search,download/initiate,download,register}`, `/digio-ckyc/v4/client/kyc/ckyc/customer/{id}`, `/digio-ckyc/v4/client/kyc/ckyc/ckyc_upload/probable_match/{id}`, `/digio-ckyc/v4/client/kyc/ckyc/ckyc_upload/probable_match/submit_decision`.
- Auth: `Authorization: Basic base64(client_id:client_secret)`.
- Timeouts: open 10 s, read 30 s (register 60 s).
- HTTP library: `HTTParty` (already used by `KycVerify`).

**Reviewer checks**
- [ ] All paths in one constant hash in `Ckyc::Client`

---

## Error Mapping and Logging

| Condition | Raised / returned | User message |
|---|---|---|
| Timeout, connection refused, 5xx, non-JSON | `Ckyc::Client::Unavailable` | `Ckyc::Lookup::REGISTRY_DOWN_MESSAGE` |
| 401/403 | `Ckyc::Client::Refused` | "CKYC is not available for this fund right now. Please contact support." |
| 495/496 or body mentions SSL/mTLS | `Unavailable(reason: :mtls)` | connection test only: "Waiting for CERSAI to approve the mTLS certificate" |
| 4xx with JSON | returned Hash with `"error"`/`"message"` | registry message |

- Redaction (`Ckyc::Client.redact`): `otp b64_photo base64_file photo data image_data file` → `"[FILTERED]"`; `pan id_no id_value matched_ovd_number dob mobile_no mobile_number email` → last 4; any PAN-shaped value under any key is masked too.

**Reviewer checks**
- [ ] No raw response stored without redaction

---

## Security Review

| Item | Detail |
|---|---|
| Policies | `KycDataPolicy#ckyc_face_auth?`, `#send_ckyc_consent_form?`, `#ckyc_consent?`, `#use_ckyc_uploaded_form?`; `InvestorKycPolicy#ckyc_register?`, `#ckyc_update?`; `CkycSubmissionPolicy` (delegates to KYC) |
| Scopes | `policy_scope(InvestorKyc)`, `policy_scope(KycData)`, `CkycSubmissionPolicy::Scope` via KYC scope |
| `filter_parameters` | `otp`, `photo`, `b64_photo`, `base64_file`, `api_client_secret`, `ckyc_details` |
| Security event | `SecurityEvents.record("ckyc_connection.changed", …)` on create, secret change, service address or environment change, enable toggle |
| Host allowlist | `CkycConnection#service_url` host ∈ `ENV.fetch("CKYC_ALLOWED_HOSTS", "")` (+ `localhost`, `127.0.0.1`, `*.test` outside production) |
| Impersonation | `ckyc_face_auth?` false when `user.impersonated?` / `true_user != user` |
| Encryption | `encrypts :api_client_secret`; display via existing `EncryptedSecretField` |
| Scenarios | X23–X28 in `features/security/ckyc_access.feature` |

**Reviewer checks**
- [ ] Every new action has `authorize`
- [ ] Brakeman clean

---

## Configuration and Rollout

- ENV: `CKYC_ALLOWED_HOSTS` (service URL allowlist); `CKYC_ALLOW_UAT=1` on staging only (A53); `CKYC_TEST_PAN` (connection test, optional); `AWS_REGION` must start with `ap-south`.
- `config/initializers/sidekiq.rb` (sidekiq-cron, India only): poll every 5 min, certificate expiry 03:00 IST, decision expiry 03:15 IST.
- Rollout per entity: connection + `enable_ckyc`. No global flag.
- Post-deploy steps in design › Post-deploy steps.

**Reviewer checks**
- [ ] Nothing runs for entities without a connection

---

## Test Plumbing

- WebMock stubs on `service_url` paths; fixtures in `features/support/ckyc/*.json`.
- `CkycFake` (`features/support/ckyc_fake.rb`) is a stateful fake of Digio's service: `add_person`, `add_duplicate`, `queue_status`, `set_matches`, `refuse(op, status:, message:, timeout:, ssl:, error:)`, `heal`, and `calls_to(op)` for assertions.
- Existing 1.0 features (`ckyc_kra*.feature`) rewritten to use `CkycFake` in phase 3; KRA steps unchanged.
- `Given Acme has a Live CKYC connection` step creates the connection directly.

**Reviewer checks**
- [ ] No real HTTP in tests (WebMock `disable_net_connect!` already on)

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `exists?` for identity KYCs |
| Dedup in SQL, batch bulk ops | Applies | poll `find_each`; district import `insert_all` in 5k batches |
| Select only needed columns for `account_entries` | N/A | not touched |
| Screen dates via `l(...)`; emails `EmailDateLocalization` | Applies | panel times, deadlines, notifications |
| Date inputs `f.date_field` | Applies | declaration date |
| Entity-scoped queries; Pundit everywhere | Applies | see Controllers |
| MCP ontology | N/A | no MCP surfaces |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | all phases |
| Rubocop clean incl. `IRM/RelationBlankPresent` | Applies | each phase |
| No query in row loops; Prosopite clean | Applies | list `includes(:ckyc_identity)` |
| Screens copy reference screens | Applies | design › Screen standards |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
