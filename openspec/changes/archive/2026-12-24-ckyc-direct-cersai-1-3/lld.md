# CKYC Lookups Direct to CERSAI (API v1.3) — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Business rules](business-rules.md) · [Spec](specs/) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This adds to [design.md](design.md). It links to the
> design's diagrams instead of repeating them.

> **Reviewable, not descriptive.** Every section states concrete decisions and ends with
> **Reviewer checks**.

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

- **Direct only.** `KycVerify`'s five CKYC 1.0 methods always call `Ckyc::Cersai::Gateway`. There is
  no route column or switch. The Digio request helpers stay in the file, uncalled. See
  [design D1](design.md#d1-direct-only-no-route-field-digio-code-kept-but-unused).
- **The XML signature profile is hand-built** on Nokogiri C14N 1.0 (inclusive) and OpenSSL. The
  golden vector from `xmlsec1` is the regression guard. See [External Integrations](#external-integrations)
  and [design D4](design.md#d4-our-own-small-xml-signer-proven-by-a-golden-vector).
- **The AES mode is a guess** (`aes-256-ecb`, PKCS#7), held in one constant. Phase 5 settles it on
  the testbed. See [design D10](design.md#d10-the-envelopes-aes-mode-lives-in-one-constant-settled-on-the-testbed).
- **Request numbers come from one counter per connection that only goes up.** It is taken under a
  row lock in its own short transaction before the HTTP call, never resets, and wraps after
  99,999,999. See [Transactions](#transactions-locking-and-concurrency).
- **Unsigned CERSAI errors are trusted for the message text only.** See
  [Error Mapping](#error-mapping-and-logging) and [design D8](design.md#d8-records-need-cersais-verified-signature-unsigned-errors-only-pick-the-message).
- **`service_url` / `api_client_id` become nullable and are no longer required.** The migration
  changes NOT NULL on a table of a few rows. See [Schema Detail](#schema-detail).
- **Existing connections lose `usable?` until a key is added**, because `usable?` now requires a
  signing key (E9, post-deploy `connect-fund`).
- **The existing CKYC 1.0 features move onto the CERSAI fake.** They stub Digio's HTTP today. See
  [Test Plumbing](#test-plumbing).
- **No retries** on any direct call. A repeated download could burn a request number or an OTP
  attempt.

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① Connection | `app/packs/core/investor_kycs/models/ckyc_connection.rb` | Modified | `encrypts :signing_private_key`, `signing_key`, `next_request_number!`, `claim_setup_alert!`; `usable?` needs a key; validations (key/cert presence, readable, in date, matching; Digio fields no longer required); reset triggers |
| ① Connection | `db/migrate/<ts>_add_cersai_direct_to_ckyc_connections.rb` | New | Columns + nullability ([Schema Detail](#schema-detail)) |
| ① Connection | `db/schema.rb`, `db/schema_test.rb` | Modified | Regenerated |
| ① Connection | `app/packs/core/dashboards/ckyc_connection_dashboard.rb` | Modified | `signing_private_key` as `WriteOnlySecretField` on form and show; the Digio fields stay |
| ① Connection | `app/packs/core/investor_kycs/services/ckyc/connection_test.rb` | Modified | Search through `Ckyc::Cersai::Gateway` in place of `Ckyc::Client`; messages per refusal kind |
| ① Connection | `app/packs/core/investor_kycs/jobs/ckyc_certificate_expiry_job.rb` | Modified | CERSAI certificate check once per platform |
| ① / ② | `app/packs/core/investor_kycs/mailers/ckyc_ops_mailer.rb` + `views/ckyc_ops_mailer/setup_refused.html.erb`, `cersai_certificate_expiring.html.erb` | Modified / New | Two ops emails |
| ① | `app/packs/core/security_events/services/security_event_catalogue.rb` | Modified | `ckyc_connection.changed` detail `change` gains `signing_key` (label text only) |
| ② Lookup | `app/packs/core/investor_kycs/services/ckyc_kra_service.rb` | Modified | `CKYC_SETUP_REFUSED`, branch in `unexpected_failure`, alert claim |
| ③ Gateway | `app/packs/core/investor_kycs/services/kyc_verify.rb` | Modified | `CkycSetupRefused` error; the 5 CKYC 1.0 methods call the gateway; Digio helpers kept, uncalled |
| ③ Gateway | `…/ckyc/cersai/gateway.rb` | New | Runs ④–⑧ per operation |
| ④ Sealer | `…/ckyc/cersai/registry.rb` | New | Base URL + CERSAI certificate per environment |
| ④ Sealer | `…/ckyc/cersai/request.rb` | New | Builds the v1.3 XML per operation |
| ④ Sealer | `…/ckyc/cersai/envelope.rb` | New | `seal` / `open` (AES-256 + RSA-OAEP-SHA256) |
| ④ / ⑦ | `…/ckyc/cersai/xml_signature.rb` | New | `sign` / `verify` for the one profile |
| ④ Sealer | `config/ckyc/cersai_uat.cer`, `config/ckyc/cersai_live.cer` | New | CERSAI public certificates (copied from `docs/operations/ckyc_1_3_digio/Cersai_pub_{uat,prod}.cer`) |
| ⑤ Tunnel | `…/ckyc/cersai/transport.rb` | New | Net::HTTP via proxy, TLS 1.3, timeouts |
| ⑦ Opener | `…/ckyc/cersai/response.rb` | New | Trust decision + decrypt |
| ⑧ Translator | `…/ckyc/cersai/translator.rb` | New | CERSAI → v1 hashes |
| ⑧ Translator | `…/ckyc/cersai/refusal.rb` | New | Text → setup kind |
| Secrets | `config/initializers/filter_parameter_logging.rb` | Modified | + `signing_private_key` |
| Secrets | `app/packs/core/base/services/dev_pii_scrubber.rb` | Modified | `ckyc_connections.signing_private_key => :empty` |
| Tests | `features/support/cersai_ckyc_fake.rb` | New | WebMock CERSAI with test keys |
| Tests | `features/support/cersai_ckyc_fixtures/` (test keys, golden vector) | New | Test-only keys and the `xmlsec1` golden `SignatureValue` |
| Tests | `features/step_definitions/kyc/ckyc_direct_steps.rb` | New | Steps for the new features |
| Tests | `features/kyc/ckyc_direct_envelope.feature`, `ckyc_direct_connection.feature`, `ckyc_direct_lookup.feature`, `ckyc_direct_transport.feature`; `features/security/ckyc_connection_access.feature` | New | Business-rules § 1–3, 5, 6 |
| Tests | `features/kyc/ckyc_1_0_certificate_expiry.feature` | Modified | § 4 |
| Tests | `features/kyc/ckyc_1_0_lookup.feature`, `ckyc_1_0_robustness.feature`, `ckyc_kra_errors.feature` and their steps | Modified | Moved onto `CersaiCkycFake`; 4 Digio-wire scenarios removed ([business-rules › Existing CKYC 1.0 scenarios](business-rules.md#existing-ckyc-10-scenarios)) |
| Tests | `features/support/digio_ckyc_v1.rb` | Unchanged | Kept, no longer used by CKYC 1.0 lookup features |
| Ops | `post_deploy_steps/ckyc-direct-cersai-1-3.md` | New | From design › Post-deploy steps |

(`…` = `app/packs/core/investor_kycs/services`)

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here, and nothing here is missing from it
- [ ] All new code is under `app/packs/core/investor_kycs/`; no new pack dependency
- [ ] Nothing under `config/ckyc/<client>/` is added to git (client registration details stay out)
- [ ] No Digio code is deleted

---

## Schema Detail

**`ckyc_connections`** (existing): a connection must hold the fund's key, the request counter and
the alert memo, and no longer needs the Digio service's address and login.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `signing_private_key` | Added | text | — | yes | — | — | PEM (~1.7 KB) encrypted by Active Record encryption (~2.5 KB ciphertext), so text rather than string. Null only on connections saved before this change (E9) |
| `request_number` | Added | integer | — | no | 0 | — | Last number used; never reset; integer holds 99,999,999 |
| `setup_alerted_on` | Added | date | — | yes | — | — | IST day of the last setup-refusal alert; atomic claim |
| `service_url` | Changed from NOT NULL | string | (as is) | yes | — | — | No Digio service needed; kept for existing rows |
| `api_client_id` | Changed from NOT NULL | string | (as is) | yes | — | — | Same |

**Migration safety:**
- The table has one row per CKYC fund (a few rows in production), so DDL locks are negligible.
- No backfill: existing rows get `request_number = 0` from the default and no key.
- Reversible:
  - Columns are dropped on `down`.
  - `change_column_null … false` on `down` works only while no row has a null `service_url` /
    `api_client_id`, so the `down` refuses with a clear error if such a row exists.
- `db/schema.rb` and `db/schema_test.rb` are both updated, with the test schema preloaded as the
  memory note says.

**Reviewer checks**
- [ ] Every new or changed column has a "why", and none is unjustified
- [ ] Migration is reversible and safe on the production table size
- [ ] No index added: nothing filters by the new columns

---

## Method Contracts

**`CkycConnection`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `usable?` | — | Boolean: existing rules **and** `signing_private_key.present?` | — | — | Yes |
| `signing_key` | — | `OpenSSL::PKey::RSA` (memoised) | `OpenSSL::PKey::PKeyError` (caught by validation on save) | — | Yes |
| `signing_private_key=(value)` | String | — | — | Blank keeps the saved key (as `api_client_secret=`); normalises CRLF → LF | Yes |
| `next_request_number!` | — | `"%08d"` String | `ActiveRecord::RecordNotFound` | Row lock; `request_number = request_number >= 99_999_999 ? 1 : request_number + 1` | No: each call is a new number |
| `claim_setup_alert!(today: Ckyc::Cersai::Registry.today)` | Date | Boolean | — | One conditional UPDATE | Yes: the second call the same day returns false |

**`Ckyc::Cersai::Gateway`** (Service; `new(connection)`)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `search(pan:)` | String | v1 search hash | `KycVerify::RegistryUnavailable`, `KycVerify::CkycSetupRefused` | Takes 1 number; 1 HTTP call | No (number) |
| `request_otp(reference_id:, mobile:)` | String, String | `{success:, request_id:, message:}` or refusal hash | same | 1 number; 1 HTTP; CERSAI SMS | No |
| `validate_otp(request_id:, otp:)` | String(8), String | v1 download hash or refusal hash | same | 1 HTTP; uses a CERSAI attempt | No |
| `resend_otp(request_id:)` | String(8) | refusal hash carrying CERSAI's text (resent / exceeded / 90 s) | same | 1 HTTP; CERSAI SMS | No |
| `download_business(reference_id:, incorporated_on:)` | String, Date | v1 download hash or refusal hash | same | 1 number; 1 HTTP | No |
| `last_exchange` | — | `{step:, request_number:, answer:}` for the call log | — | — | Yes |

**`Ckyc::Cersai::Request`** (Service, pure)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.build(operation:, fi_code:, number:, pid:, signing_key:, cersai_cert:, at: Time.current)` | Symbol in `OPERATIONS`, String, String(8), Hash, PKey, X509 | Signed XML String | `ArgumentError` on unknown operation | None | No: a fresh session key each time (by design) |

**`Ckyc::Cersai::Envelope`** (Service, pure)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.seal(pid_xml, cersai_cert)` | String, X509 | `{pid: base64, session_key: base64}` | `OpenSSL::Cipher::CipherError` | None | No (random key) |
| `.open(pid_b64, session_key_b64, private_key)` | String, String, PKey | String (PID XML) | `Ckyc::Cersai::Envelope::Unreadable` | None | Yes |

**`Ckyc::Cersai::XmlSignature`** (Service, pure)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.sign(document, private_key)` | `Nokogiri::XML::Document` | Same document with `ds:Signature` appended to the root | — | Mutates the document | Yes (deterministic PKCS#1 v1.5) |
| `.verify(document, certificate)` | Document, X509 | Boolean | — (any parse error → false) | None | Yes |

**`Ckyc::Cersai::Transport`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.post(url, body)` | URI from `Registry`, String | Body String (2xx only) | `KycVerify::RegistryUnavailable` (timeout, refused, TLS, non-2xx) | 1 HTTPS call | No |

**`Ckyc::Cersai::Response`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.read(body, cersai_cert:, private_key:)` | String | `Result(pid_doc:, error_text:, signed:)` | `KycVerify::RegistryUnavailable` (bad XML, bad signature, unsigned data, undecryptable) | None | Yes |

**`Ckyc::Cersai::Translator`** / **`Ckyc::Cersai::Refusal`** (Services, pure)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `Translator.search(result)` | `Response::Result` | v1 search hash | `CkycSetupRefused` | None | Yes |
| `Translator.otp(result, number)` | Result, String | OTP hash | `CkycSetupRefused` | None | Yes |
| `Translator.download(result)` | Result | v1 download hash | `CkycSetupRefused` | None | Yes |
| `Refusal.kind(text)` | String | `:ip`, `:signature`, `:fi_code`, `:clock` or nil | — | None | Yes |

**`Ckyc::Cersai::Registry`** (Value)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.for(environment)` | `"uat"`/`"live"` | Registry instance | `KeyError` on other values | Reads the `.cer` once (memoised) | Yes |
| `#url(operation)` | Symbol | `URI` | `KeyError` | — | Yes |
| `#certificate` | — | `OpenSSL::X509::Certificate` | `OpenSSL::X509::CertificateError` | — | Yes |
| `.today` | — | `Date` in Asia/Kolkata (alert day only) | — | — | Yes |

**`KycVerify`** (Service, modified)

| Method | Change |
|---|---|
| `search_ckyc`, `send_otp`, `download_ckyc_response`, `resend_ckyc_otp`, `download_business_ckyc` | After `ckyc_service`'s usable check, call the matching gateway method, then `store_kyc_data` with `gateway.last_exchange`. No Digio call |
| `api_search_ckyc`, `api_send_otp`, `api_download_ckyc_response` | Unchanged, no longer called by the methods above |
| New error | `class CkycSetupRefused < StandardError; attr_reader :kind, :registry_text` |

**Reviewer checks**
- [ ] Every raised error is handled by a caller or listed in Error Mapping
- [ ] Nothing a user can trigger twice retries a direct call by itself
- [ ] `Envelope`, `Request`, `XmlSignature`, `Translator`, `Refusal` do no I/O (pure, easy to test)
- [ ] No CKYC 1.0 code path still reaches a Digio URL

---

## Controllers, Params and Responses

No new actions. The existing actions change only in what they permit and render.

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `Admin::CkycConnectionsController#create` / `#update` (Administrate) | dashboard `permitted_attributes`: existing + `signing_private_key` | `create?` / `update?` (super user) | Redirect to show, flash | Form re-rendered with errors (422) |
| `#test_connection` | `id` | `require_super_user` + `update?` (existing) | Redirect to show with the test message | Same redirect; status Failed + message |
| `#certificate` | `id`, `name` in `CkycConnection.used_certificates` | existing | `.cer` download | 404 for `signing_private_key` or any non-certificate name |

**Reviewer checks**
- [ ] No action without `authorize` / `require_super_user`
- [ ] Permitted params can't set `entity_id` on update, `status`, `last_tested_at`, `request_number`, `setup_alerted_on`, `expiry_alerts`
- [ ] Administrate show never renders `signing_private_key` (field's `show` partial prints the mask)
- [ ] Breadcrumbs / turbo standards: N/A — Administrate pages, unchanged layout

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `KycVerify#ckyc_service` | `CkycConnection.find_by(entity_id: kyc_data.entity_id)` (existing) | unique `entity_id` | 1 | Memoised per `KycVerify` instance |
| `next_request_number!` | `SELECT … FOR UPDATE WHERE id = ?`; `UPDATE … WHERE id = ?` | PK | 1 | — |
| `claim_setup_alert!` | `UPDATE ckyc_connections SET setup_alerted_on = ? WHERE id = ? AND (setup_alerted_on IS NULL OR setup_alerted_on < ?)` | PK | 1 | — |
| `CkycCertificateExpiryJob` (CERSAI part) | `CkycConnection.includes(:entity)` | none (table of tens) | ≤ 50 | `includes(:entity)` |

**Reviewer checks**
- [ ] Lookups reach the connection only through `kyc_data.entity_id`
- [ ] No N+1 in the nightly job: entity names come from the preload
- [ ] E41 / E42 budgets asserted; phase features clean under `PROSOPITE=1`

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Take a request number | `with_lock` on the connection row only | Row lock (MySQL `FOR UPDATE`; SQLite serialises writers) | Two lookups taking the same number | — (each call must differ) |
| Claim the daily alert | Single UPDATE, autocommit | Implicit row lock of the UPDATE | Two refusals both emailing | `setup_alerted_on` date |
| Save connection | Administrate save (existing) | — | — | — |

```mermaid
sequenceDiagram
    participant A as Lookup A
    participant B as Lookup B
    participant DB as ckyc_connections row
    A->>DB: BEGIN, SELECT FOR UPDATE
    B->>DB: BEGIN, SELECT FOR UPDATE (waits)
    A->>DB: UPDATE number = 42, COMMIT
    DB-->>B: row (42)
    B->>DB: UPDATE number = 43, COMMIT
    A->>A: HTTP with 00000042 (outside transaction)
    B->>B: HTTP with 00000043
```

- A number taken but never sent (crash before the HTTP call) is simply skipped. CERSAI needs
  uniqueness within a day, not continuity.
- No date is involved: a number that never repeats can't repeat within a day. The wrap after
  99,999,999 is decades away at real volume, and even then the number repeats only after 100
  million calls.
- The lock is never held across HTTP or email.

**Reviewer checks**
- [ ] No external HTTP call or email inside a transaction
- [ ] Only one row is ever locked, so there is no lock-order question
- [ ] Not called inside an outer transaction that holds other locks (the CKYC flows don't open one)

---

## Background Jobs

| Job | Queue | Trigger | Retry / backoff | Discard on | Concurrency guard | Timeout |
|---|---|---|---|---|---|---|
| `CkycCertificateExpiryJob` (modified) | existing | existing nightly schedule | existing | — | Memo per connection (`expiry_alerts`) | — |
| `CkycOpsMailer#setup_refused.deliver_later` | `mailers` | First refusal of the IST day | ActionMailer default | `ActiveJob::DeserializationError` | `claim_setup_alert!` before enqueue | — |

- CERSAI memo: `expiry_alerts["cersai"] = "2027-09-24"` on every connection. The email is sent when
  **no** connection has the memo for the current CERSAI expiry, and the memo is then written to all
  that lack it, so a fund added after the alert gets the memo and no email (H22, E35, E36).

**Reviewer checks**
- [ ] A job that runs twice sends no second email (memo / claim)
- [ ] No new cron entry (the existing nightly job is extended)

---

## External Integrations

| Call | Method + path | Auth | Timeouts | Rate limit handling | Error → exception |
|---|---|---|---|---|---|
| Search | `POST {base}/Search/ckycverificationservice/verify` | XML signature (fund key); IP allow-list | open 10 s / read 30 s | Our OTP limits upstream; CERSAI has no documented 429 | non-2xx, timeout, TLS, proxy → `RegistryUnavailable`; setup text → `CkycSetupRefused` |
| Download (OTP / DOI) | `POST {base}/Search/ckycverificationservice/download` | same | same | same | same |
| Validate / resend OTP | `POST {base}/Search/ckycverificationservice/ValidateOTP` | same; header repeats the download's | same | CERSAI: 3 invalid, 3 resends, 90 s | same |

- `base`: `https://testbed.ckycindia.in` (uat) or `https://www.ckycindia.in` (live), fixed in
  `Ckyc::Cersai::Registry`. Exact paths are confirmed against CERSAI's v1.3 PDFs in task 1.1.
- **Signature profile** (`XmlSignature`):
  - `SignedInfo` canonicalisation `http://www.w3.org/TR/2001/REC-xml-c14n-20010315`.
  - `SignatureMethod` `http://www.w3.org/2001/04/xmldsig-more#rsa-sha256`.
  - One `Reference URI=""` with transform `…#enveloped-signature`.
  - `DigestMethod` `http://www.w3.org/2001/04/xmlenc#sha256`.
  - No `KeyInfo`.
  - Digest = SHA-256 of the C14N of the document without the `Signature` element.
- **Envelope:**
  - `session_key = SecureRandom.bytes(32)`.
  - PID cipher `CIPHER = "aes-256-ecb"` (D10).
  - Key wrap `RSA-OAEP`, SHA-256 + MGF1-SHA-256, via `OpenSSL::PKey::RSA#encrypt` with
    `rsa_padding_mode: "oaep", rsa_oaep_md: "sha256", rsa_mgf1_md: "sha256"`.
  - All base64 strict.
- **Transport:**
  - `Net::HTTP.new(host, 443, proxy_host, proxy_port)` from `CKYC_EGRESS_PROXY`.
  - `use_ssl`, `min_version = :TLS1_3`, `verify_mode = VERIFY_PEER`.
  - `Content-Type: application/xml`.
- **Logging:** request XML, session keys, signatures and encrypted payloads are never logged. Only
  the step, the request number, the HTTP status and, after decryption, the plain answer with
  `IMAGE_DATA` removed (as today's call log drops photo data).

### Changed during the build

The v1.3 wire format, pinned from CERSAI's *Secured Search API v1.3* and *Secured Download API v1.3*
documents (task 1.1). `Request` writes these tags and `Response` / `Translator` read them.

| What | Search (`/verify`) | Download (`/download`) | OTP validation and resend (`/ValidateOTP`) |
|---|---|---|---|
| Request root | `REQ_ROOT` | `CKYC_DOWNLOAD_REQUEST` | `CKYC_DOWNLOAD_REQUEST` |
| `HEADER` (clear) | `FI_CODE`, `REQUEST_ID`, `VERSION` = `1.3` | same | same, repeating the download's `REQUEST_ID` |
| `CKYC_INQ` | `PID`, `SESSION_KEY` | `SESSION_KEY`, `PID` | `SESSION_KEY`, `PID` |
| `PID_DATA` (encrypted) | `DATE_TIME`, `ID_TYPE` = `C` (PAN), `ID_NO` | `DATE_TIME`, `CKYC_NO` (reference id without its `S`/`L`/`O`/`M` prefix), `AUTH_FACTOR_TYPE`, `AUTH_FACTOR` | `DATE_TIME`, `OTP` (6 digits; empty = resend), `VALIDATE` = `Y` |
| Auth factor | — | `03` 10-digit mobile (individual), `01` `DD-MM-YYYY` (legal entity) | — |
| Answer root | `REQ_ROOT` | `CKYC_DOWNLOAD_RESPONSE` | `CKYC_DOWNLOAD_RESPONSE` |
| Answer data | `PID_DATA/SearchResponsePID` per record: `CKYC_NO` (masked), `CKYC_REFERENCE_ID`, `NAME`, `FATHERS_NAME`, `AGE`, `IMAGE_TYPE`, `PHOTO`, `KYC_DATE`, `UPDATED_DATE`, `REMARKS` | an error text only (below) | `PID_DATA` with `PERSONAL_DETAILS`, `IDENTITY_DETAILS/IDENTITY`, `IMAGE_DETAILS/IMAGE` (`IMAGE_TYPE` = extension, `IMAGE_CODE` `02` = photograph, `IMAGE_DATA`). A legal-entity `/download` answers with this shape directly |
| Answer text | `CKYC_INQ/ERROR` | `CKYC_INQ/ERROR`, **including the success text** "OTP has been sent to the registered mobile number XXXXXX6045" | `CKYC_INQ/ERROR`, including "OTP re-sent successfully …" |

- Time format: `DD-MM-YYYY HH:MM:SS`, Asia/Kolkata. **It is the `DATE_TIME` inside the encrypted PID;
  the header carries no time** (design and business rules said "header time").
- State fields are the 2-letter codes of CERSAI's state master (`KL`, `MH`), not numeric codes.
- Signature: last child of the root, profile as listed above.
- A search answered with an error text that is neither "No records found" nor a setup refusal
  (for example "PID Data Decoding error") raises `RegistryUnavailable(reason: :error_answer)` with the
  text as `reply`, so the user sees "The CKYC registry returned an error. … (CKYC said: …)" and never
  "No CKYC record was found".

**Reviewer checks**
- [ ] The posted bytes are exactly `doc.to_xml(save_with: …)` produced **after** signing, with no re-serialisation in between
- [ ] Golden vector test (H18) pins C14N + digest + signature
- [ ] Secrets never logged; `filter_parameters` covers `signing_private_key`
- [ ] Every non-2xx status and every transport error maps to `RegistryUnavailable`

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `KycVerify::CkycNotSetUp` (no connection, not Connected, or no signing key) | `KycVerify#ckyc_service` (existing) | `unexpected_failure` (existing) | "CKYC isn't set up for this fund yet." | warn (existing) |
| `KycVerify::RegistryUnavailable` (timeout, proxy, TLS, non-2xx, bad XML, unverified, unsigned data, undecryptable) | Transport, Response | `unexpected_failure` (existing) → `REGISTRY_DOWN_MESSAGE` (no `reply` hash, so never the "registry said" variant) | "The CKYC registry isn't responding right now…" | warn with KycData id, connection id, reason symbol |
| `KycVerify::CkycSetupRefused(kind, text)` | Translator | `unexpected_failure` new branch → `CKYC_SETUP_REFUSED` + `registry_detail(text)`; `claim_setup_alert!` → `CkycOpsMailer#setup_refused` | Setup message (spec) | warn; one email per fund per IST day |
| `CkycSetupRefused` in Test connection | Translator | `Ckyc::ConnectionTest` | Status Failed + kind message + `[text]` | none (Priya is looking) |
| `RegistryUnavailable` in Test connection | Transport / Response | `Ckyc::ConnectionTest` | "CERSAI is not responding. Please try again later." or, for verification failures, "The answer could not be verified as coming from CERSAI" | none |
| Investor refusals (wrong OTP, mismatch, no record) | — (hash, not raised) | existing `ckyc_failure_message` | Existing messages | call log (existing) |
| Any other `StandardError` | anywhere | `unexpected_failure` (existing) | "Something went wrong while contacting CKYC…" | error + backtrace (existing) |

- `RegistryUnavailable` gains a `reason` symbol (`:timeout`, `:unverified`, …). `ConnectionTest`
  uses it to pick its two messages; `unexpected_failure` ignores it.

**Reviewer checks**
- [ ] No bare `rescue => e` added; new rescues name their classes
- [ ] Log lines carry KycData id, connection id, step, request number; never PAN in clear, never XML

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | `CkycConnectionPolicy` (super user) for all connection actions; lookups use the existing KYC policies |
| Tenant isolation | Connection chosen by `kyc_data.entity_id`; counters and memos per connection row |
| Secrets | `encrypts :signing_private_key`; `WriteOnlySecretField`; `filter_parameters`; `DevPiiScrubber`; excluded from `audited` |
| Input / output sanitisation | Key and cert parsed by OpenSSL only; XML built by Nokogiri builder; Administrate escapes output |
| Mass assignment | Dashboard permits `signing_private_key` in addition to today's fields; nothing else new |

**Reviewer checks**
- [ ] A user from another entity cannot reach a connection, a counter or another fund's key through any route, job or MCP tool (connections have no MCP surface)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | `CKYC_EGRESS_PROXY` (production_in / staging_in only; unset elsewhere = no proxy, used only by tests with WebMock). Active Record encryption keys already in credentials |
| Feature flag | None. Every CKYC 1.0 lookup goes direct with the release; a fund's lookups work once ops add its key and test |
| Cron / schedules | None new |
| Deploy order | Migration → code → post-deploy proxy steps → per-fund `connect-fund` |
| Rollback | Code rollback returns lookups to the Digio path (not working today). The migration `down` refuses while a connection has no service URL or API login |

**Reviewer checks**
- [ ] After deploy and before `connect-fund`, every lookup shows "CKYC isn't set up for this fund yet." and calls nobody (E9)
- [ ] US region untouched (`india_region_only`)

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/kyc/ckyc_direct_envelope.feature` | `CersaiCkycFake` keys; golden vector file | — | `Given a CERSAI v1.3 search request for …`, `Then its SignatureValue matches the golden vector` |
| `features/kyc/ckyc_direct_connection.feature` | `CersaiCkycFake` (answers per text) | `:ckyc_connection` (factory gains the test key and cert) | `Given a CKYC connection for … with the signing key …`, `When CERSAI answers the test with "…"` |
| `features/kyc/ckyc_direct_lookup.feature` | `CersaiCkycFake` | existing KYC factories, `:ckyc_connection` | `Given CERSAI holds Rahul's record`, `Then the CERSAI calls were …`, `Then the request numbers were …` |
| `features/kyc/ckyc_direct_transport.feature` | WebMock timeouts / 500 / HTML; ENV proxy | `:ckyc_connection` | `Given the egress proxy is "…"` |
| `features/security/ckyc_connection_access.feature` | — | users per role | reuse security steps |
| `features/kyc/ckyc_1_0_certificate_expiry.feature` | travel_to | `:ckyc_connection` | `Given CERSAI's certificate expires on …` |
| `features/kyc/ckyc_1_0_lookup.feature`, `ckyc_1_0_robustness.feature`, `ckyc_kra_errors.feature` (ported) | `CersaiCkycFake` in place of `DigioCkycV1Fake` and the `allow_any_instance_of(KycVerify)` stubs | existing | The existing "CKYC answers …" steps re-pointed at the CERSAI fake; scenario text unchanged except the 4 removed Digio-wire scenarios |

- `CersaiCkycFake` works in four stages:
  1. Parses our XML.
  2. Verifies our signature with the fund's test certificate (or refuses with "Digital signature
     cannot be verified").
  3. Decrypts the PID with the cersai-test key.
  4. Answers in v1.3 XML, signed with cersai-test and encrypted to the fund's test key. A per-test
     switch can answer unsigned, signed with the wrong key, or encrypted to the wrong key.
- The fake offers the same scripted answers `DigioCkycV1Fake` offers today (one record, several,
  none, wrong OTP with attempts left, expired, resend limits, mobile mismatch). The ported steps
  keep their wording.
- In tests, `Ckyc::Cersai::Registry` reads cersai-test's certificate (stubbed via
  `Registry.certificate_override` in `features/support`, not in app code).
- The golden vector is created once with `xmlsec1 --sign` over the fixed request and stored with
  the command that made it. Task 1.3 records the exact command.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `Ckyc::Cersai::Gateway` | Service (facade) | core/investor_kycs | 5 operations + `last_exchange` | `Ckyc::Client` |
| `Ckyc::Cersai::Request` | Service (pure builder) | core/investor_kycs | `.build` | `Ckyc::RegistrationPayload` |
| `Ckyc::Cersai::Envelope` | Service (pure) | core/investor_kycs | `.seal`, `.open` | — |
| `Ckyc::Cersai::XmlSignature` | Service (pure) | core/investor_kycs | `.sign`, `.verify` | — |
| `Ckyc::Cersai::Transport` | Service (I/O) | core/investor_kycs | `.post` | `KycVerify` HTTParty calls |
| `Ckyc::Cersai::Response` | Service (pure) | core/investor_kycs | `.read` | `KycVerify#parse_registry_response` |
| `Ckyc::Cersai::Translator` | Service (pure mapper) | core/investor_kycs | `.search`, `.otp`, `.download` | `Ckyc::Record` |
| `Ckyc::Cersai::Refusal` | Value / classifier | core/investor_kycs | `.kind` | `ckyc_failure_message` regexes |
| `Ckyc::Cersai::Registry` | Value | core/investor_kycs | `.for`, `#url`, `#certificate`, `.today` | — |

**Reviewer checks**
- [ ] Each class sits in its stated pack and matches the stated pattern

---

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| Admin connection create / update | `CkycConnectionPolicy#create?` / `#update?` | Administrate `requested_resource` (super user only) | existing + `signing_private_key` | `entity_id` not changeable on update | X36, X38, X40 |
| `test_connection` | `require_super_user` + policy | `requested_resource` | `id` | — | X36 |
| `certificate` download | existing | `requested_resource` | `name` ∈ `used_certificates` | — | E34 |
| Lookup steps | existing KYC policies | `kyc_data` → `entity_id` → connection | existing | connection by `kyc_data.entity_id` | X37 |
| `CkycOpsMailer#setup_refused` | — (internal) | `CkycConnection.find(id)` | — | — | H13 |
| `CkycCertificateExpiryJob` | — (system) | all connections | — | — | H22 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 15 Hosts and URLs | `Ckyc::Cersai::Registry.for(environment).url(op)`; `service_url` never read by lookups | `ckyc/cersai/registry.rb` | H7, E3 |
| 16 Endpoint, not button | Model validations decide; Administrate permits only the listed attributes | `ckyc_connection.rb`, dashboard | X38 |
| 17 Impersonation | Super-user checks use the real user (`require_super_user` existing) | admin controller | X40 |
| 19 Verification flags | `status`, `last_tested_at` written only by `record_test!` | `ckyc_connection.rb` | X38 |
| 20 Security events | `SecurityEvents.record("ckyc_connection.changed", details: { change: "signing_key" })` via the existing `record_security_event` | `ckyc_connection.rb`, catalogue | H4 |
| 21 PII and secrets | `filter_parameters += [/signing_private_key/i]`; `DevPiiScrubber` `"ckyc_connections" => { "api_client_secret" => :empty, "signing_private_key" => :empty }`; `encrypts` | initializer, scrubber, model | X39, E7 |
| 13, 14, 18, 22–24 | N/A, as in design › Security | — | — |

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | The job uses `exists?` for "any connection" |
| Dedup in SQL (`distinct.pluck`), batch bulk operations (`find_each`/`in_batches`) | N/A | No bulk operations; ≤ 50 connections |
| Select only needed columns when loading many `account_entries`; no speculative `includes` of big associations | N/A | No account entries |
| Screen dates via `l(...)`; emails render `Mon dd, yyyy` via `EmailDateLocalization`; no human-format `strftime` | Applies | Emails use `I18n.l(date, format: :email)` as `certificate_expiring` does. CERSAI's `DD-MM-YYYY` and time strings are wire formats built in `Request` (not human display) |
| Date inputs use `f.date_field` / `date_field_tag`; JS dates via `locale_date_format.js` | N/A | No date inputs |
| Every query entity-scoped; Pundit `authorize`/`policy_scope` on every action | Applies | Connection by `kyc_data.entity_id`; admin actions super-user policy |
| MCP tool surfaces changed only via the ontology YAML (run the ontology drift feature) | N/A | No MCP surface for connections |
| Cucumber only (no RSpec); `TEST_ENV_NUMBER=$RANDOM` on every run | Applies | All tests are features |
| `bundle exec rubocop` clean, including the `IRM/RelationBlankPresent` cop | Applies | Per phase |
| No query inside a row loop; access checks and counts once per request; features clean under `PROSOPITE=1` | Applies | Job preloads entities; E41/E42 budgets |
| Screens copy the reference screen in design.md *Screen standards* | Applies | Administrate form/show only; one new field |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
