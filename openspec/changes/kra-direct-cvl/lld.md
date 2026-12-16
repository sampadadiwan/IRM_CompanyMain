# KRA Lookups Direct to CVL — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Diagrams and worked examples live in [design.md](design.md) and are linked, not repeated.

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

- **A record is only read through the fetch**, which checks the date of birth. The inquiry's name is saved for support and shown to nobody else — [Method Contracts](#method-contracts), [D5](design.md#d5-inquiry-then-fetch-never-inquiry-alone).
- **`WEBERR-013` changes meaning by route**: "not shareable" from Digio, "the fund's account" from CVL. The direct route raises before `KRA_NOT_SHAREABLE_ERRORS` is read — [Error Mapping](#error-mapping-and-logging).
- **Failures are returned in Digio's failure shape**, because a stored failure is re-explained for 6 hours by `stored_kra_result` without another call — [Error Mapping](#error-mapping-and-logging).
- **TLS minimum is 1.2, no maximum.** A 1.2 pin fails on CVL's UAT host — [External Integrations](#external-integrations).
- **Two wire details are unconfirmed by CVL's doc** (body wrapping, date separator) and are each held in one place — [External Integrations](#external-integrations).

**Reviewer checks**
- [ ] Agree that a fund with a Connected connection never falls back to Digio on failure

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `db/migrate/*_create_kra_connections.rb` | New | Table and unique index |
| ① | `app/packs/core/investor_kycs/models/kra_connection.rb` | New | Credentials, status, `usable?`, alert claim |
| ① | `app/packs/core/investor_kycs/policies/kra_connection_policy.rb` | New | Super users only |
| ① | `app/packs/core/base/controllers/admin/kra_connections_controller.rb` | New | CRUD and Test connection |
| ① | `app/packs/core/base/views/admin/kra_connections/{new,show}.html.erb` | New | Copied from the CKYC connection views |
| ① | `app/packs/core/dashboards/kra_connection_dashboard.rb` | New | Administrate fields, write-only secrets |
| ① | `app/packs/core/investor_kycs/services/kra/cvl/connection_test.rb` | New | One login, result recorded on the row |
| ① | `config/routes/admin.rb` | Modified | `resources :kra_connections` + member `test_connection` |
| ① | `app/packs/core/base/helpers/admin_navigation_helper.rb` | Modified | Menu entry beside CKYC connections |
| ① | `app/packs/core/entities/models/entity.rb` | Modified | `has_one :kra_connection` |
| ① | `app/packs/core/entities/models/concerns/entity_enabled.rb` | Modified | Provider rule skipped for a usable connection |
| ① | `app/packs/core/security_events/services/security_event_catalogue.rb` | Modified | `kra_connection.changed` entry and guidance |
| ① | `app/packs/core/base/services/dev_pii_scrubber.rb` | Modified | Empty the four secret columns |
| ① | `config/initializers/filter_parameter_logging.rb` | Modified | Name `aes_key`, `api_key` explicitly |
| ② | `app/packs/core/investor_kycs/services/kyc_verify.rb` | Modified | Route; `KraSetupRefused` class |
| ③ | `app/packs/core/investor_kycs/services/kra/cvl/session.rb` | New | Token reuse and renewal |
| ④ | `app/packs/core/investor_kycs/services/kra/cvl/cipher.rb` | New | AES seal / open |
| ④ | `app/packs/core/investor_kycs/services/kra/cvl/transport.rb` | New | HTTPS POST via proxy |
| ④ | `app/packs/core/investor_kycs/services/kra/cvl/exchange_log.rb` | New | Temporary masked call logging |
| ④ | `config/ckyc/tinyproxy_setup.sh` | Modified | Allow and check the two CVL hosts |
| ⑤ | `app/packs/core/investor_kycs/services/kra/cvl/gateway.rb` | New | Inquiry, then fetch |
| ⑥ | `app/packs/core/investor_kycs/services/kra/cvl/translator.rb` | New | Field, status and code mapping |
| ⑥ | `config/kra/cvl_codes.yml` | New | State and country names by CVL code |
| ⑦ | `app/packs/core/investor_kycs/services/ckyc_kra_service.rb` | Modified | Rescue `KraSetupRefused`; skip provider check |
| ⑦ | `app/packs/core/investor_kycs/mailers/kra_ops_mailer.rb` + view | New | Account-refused email |
| ⑦ | `app/packs/core/investor_kycs/views/kyc_datas/_show.html.erb` | Modified | Debug rows for support users only |
| ⑦ | `app/packs/core/investor_kycs/controllers/kyc_datas_controller.rb` | Modified | `show.json` leaves out the call log for non-support users |
| — | `db/schema.rb`, `db/schema_test.rb` | Modified | New table only, no unrelated local diffs |
| — | `features/kyc/kra_direct_{connection,lookup}.feature` | New | [Worked examples](design.md#worked-examples) |
| — | `features/step_definitions/kyc/kra_direct_*_steps.rb` | New | Steps |
| — | `features/support/cvl_kra_fake.rb` | New | Fake CVL |
| — | `docs/operations/kra_direct_setup.md` | Modified | Status and laptop test, once built |

**Reviewer checks**
- [ ] Every class in the [class diagram](design.md#class-diagram) has a file here
- [ ] `KycData` is not in the list: its readers need no change

---

## Schema Detail

**`kra_connections`** (new): holds one fund's login at CVL.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id` | Added | bigint | — | no | — | unique, FK `entities` | One per fund |
| `environment` | Added | string | 10 | no | `"live"` | — | Picks one of two hosts |
| `status` | Added | string | 20 | no | `"untested"` | — | Routing gate |
| `username` | Added | string | 100 | no | — | — | Login field |
| `pos_code` | Added | string | 50 | no | — | — | Login and every lookup |
| `password` | Added | text | — | no | — | — | Encrypted; ciphertext outgrows a string |
| `api_key` | Added | text | — | no | — | — | Encrypted |
| `aes_key` | Added | text | — | no | — | — | Encrypted |
| `token` | Added | text | — | yes | — | — | Encrypted JWT; empty until first login |
| `token_expires_at` | Added | datetime | — | yes | — | — | From CVL's `validity` |
| `last_tested_at` | Added | datetime | — | yes | — | — | Shown in Admin |
| `last_test_message` | Added | string | 255 | yes | — | — | Messages are truncated to 255 |
| `setup_alerted_on` | Added | date | — | yes | — | — | Once-a-day email claim |

**Migration safety**

- New empty table: no lock on anything large, no backfill.
- Reversible with `drop_table`.
- Commit only this table's hunk in both schema files. The working tree has unrelated local diffs in both.

**Reviewer checks**
- [ ] Unique index on `entity_id` exists as well as the model validation
- [ ] No plain-text column holds a secret

---

## Method Contracts

**`KraConnection`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#usable?` | — | Boolean | — | None | Yes |
| `#record_test!` | `ok:`, `message:` | true | — | Writes status, time, message | Yes |
| `#claim_setup_alert!` | `today:` (India date) | Boolean | — | Conditional update of `setup_alerted_on` | Yes: true once a day |

- `usable?` = `connected? && india_region? && (live? || uat_allowed?)`.
- `uat_allowed?` = `ENV["KRA_ALLOW_UAT"] == "1" && !Rails.env.production?`.
- A change to `environment`, `username`, `pos_code`, `password`, `api_key` or `aes_key` sets `untested` and clears `token`, `token_expires_at`, `last_test_message`.

**`Kra::Cvl::Session`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#token` | — | String | `KraSetupRefused`, `RegistryUnavailable` | May log in and save | Yes |
| `#renew!` | — | String | Same | Logs in, saves token and expiry | Yes |

- `validity` (`yyyyMMddHHmmss`) is parsed in `Asia/Kolkata`.
- The token is written with `update_columns`: a login is not an audited change.

**`Kra::Cvl::Cipher`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.seal` | Hash, key | `"<iv>:<ciphertext>"` | `ArgumentError` on a bad key length | None | New IV each call |
| `.unseal` | String, key | Hash | `RegistryUnavailable(reason: :undecryptable)` | None | Yes |

**`Kra::Cvl::Transport`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.post` | `connection`, `path` (constant), `payload`, `token: nil` | Decrypted Hash, including `error_code` | `RegistryUnavailable` | One HTTPS POST, one masked log line | Read-only at CVL |

- Returns CVL's error codes as data. It raises only when there is no readable answer.

**`Kra::Cvl::Gateway`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#lookup` | `pan:`, `date:` (Date) | Hash in Digio's answer shape | `KraSetupRefused`, `RegistryUnavailable` | 2 calls, at most one renewal and repeat per call | Read-only at CVL |

- Only the holder (first digit of `APP_STATUS`) from the inquiry goes into the answer the user sees. The state is the fetched record's own `APP_STATUS`. The full inquiry goes only to the call log, which is support-only.
- The fetched `APP_PAN_NO` must equal `pan` (upcased, stripped), otherwise `RegistryUnavailable(reason: :wrong_pan)`.

**`Kra::Cvl::Translator`** (Service, pure)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.record` | `status:` (holder digit from the inquiry + state from the fetch, e.g. `107`), `data:` (`KYC_DATA`) | Answer Hash | — | None | Yes |
| `.failure` | `code:`, `message:` | `{ "error_details" => { "error_description" => "WEBERR-012 …" } }` | — | None | Yes |
| `.no_record` | — | `{}` | — | None | Yes |

- `design.md`'s class diagram shows these as one `answer`; they are split by outcome here.

**`Kra::Cvl::ConnectionTest`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call` | `connection` | `[ok, message]` | — | `Session#renew!`, `record_test!` | Yes |

**Reviewer checks**
- [ ] `KraSetupRefused` is rescued in `CkycKraService#get_kra_data` above its `rescue StandardError`
- [ ] `WEBERR-020` can cause at most one extra login per call, never a loop

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `#index`, `#show` | — | `index?`, `show?` | HTML | Redirect "Not authorized." |
| `#create` | `entity_id`, `environment`, `username`, `pos_code`, `password`, `api_key`, `aes_key` | `create?` | Redirect to show | 422 + form errors |
| `#update` | Same without `entity_id` | `update?` | Redirect to show | 422 + form errors |
| `#destroy` | — | `destroy?` | Redirect to index | Redirect with alert |
| `#test_connection` | — | `test_connection?` | Redirect to show, notice "Connected" | Redirect to show, alert "Test failed: …" |

- Same request style as `Admin::CkycConnectionsController` (redirect with flash), per [Screen standards](design.md#what-users-see).
- `entity_id` is `attr_readonly`.
- A blank `password`, `api_key` or `aes_key` on update keeps the saved value.
- `status`, `token`, `token_expires_at` have no form field and are not permitted.

**Reviewer checks**
- [ ] `require_super_user` runs before every action
- [ ] The edit form's HTML contains none of the saved secrets

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `KycVerify`, `CkycKraService` | `KraConnection.find_by(entity_id:)` via `entity.kra_connection` | unique `entity_id` | 0 or 1 | Association cached for the request |
| Admin index | `KraConnection.all` paged | PK | ≤ 1 per fund, 20 per page | `includes(:entity)` |
| Alert claim | `UPDATE … WHERE id = ? AND (setup_alerted_on IS NULL OR setup_alerted_on < ?)` | PK | 1 | — |

**Reviewer checks**
- [ ] The lookup request adds at most 3 queries to today's count
- [ ] Admin index is clean under `PROSOPITE=1`

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Save token | Single-row update | None | None needed: two valid tokens, last write wins | — |
| Claim ops email | Single conditional update | Row, for the statement | Two refusals sending two emails | `setup_alerted_on` |
| Edit credentials during a login | Token save is conditional on the row's `updated_at` as loaded | None | A token from the old password landing on the new one | `updated_at` |

**Reviewer checks**
- [ ] No CVL call and no email inside a transaction

---

## Background Jobs

N/A — no new jobs or cron entries. The ops email uses `deliver_later`. The existing `CkycProxyCheckJob` already watches the proxy host.

**Reviewer checks**
- [ ] Nothing schedules a CVL call: every lookup is started by a person

---

## External Integrations

Hosts: `https://api.kracvl.com/int/api/` (live), `https://krapancheck.cvlindia.com/V3/api/` (UAT).

| Call | Method + path | Auth | Timeouts | Rate limit handling | Error → outcome |
|---|---|---|---|---|---|
| Login | `POST GetToken` | `api_key` header, `user-agent` header, sealed `{username, poscode, password}` | 10 s / 30 s | No retry | `success` ≠ `"1"` → `KraSetupRefused` |
| Inquiry | `POST GetPanStatus` | `Token` header, sealed `{pan, poscode}` | 10 s / 30 s | `WEBERR-015` → `KraSetupRefused` | By status and code, see below |
| Fetch | `POST SolicitPANDetailsFetchALLKRA` | `Token` header, sealed `APP_REQ_ROOT` | 10 s / 30 s | Same | By code, see below |

- TLS: `http.min_version = OpenSSL::SSL::TLS1_2_VERSION`, no `max_version`, `VERIFY_PEER`, `max_retries = 0`.
- Checked 16 Dec 2026: live accepts 1.2 and 1.3; UAT refuses 1.2.
- Proxy: `ENV["CKYC_EGRESS_PROXY"]`, explicit nil when unset, as in `Ckyc::Cersai::Transport.http_for`.

Request and response logging, in two places:

| Where | What | Kept |
|---|---|---|
| Server log, via `ExchangeLog` | Every call, decrypted request and answer, secrets masked | Temporary: removed after a week working on prod |
| KYC call log, `request_data` / `response_data` | Inquiry and fetch, request and full answer, on success and failure; an answer for another PAN is not kept | Permanent, shown to support users only: `?debug=true` on the page, and the KYC data's JSON |

Unconfirmed by CVL's document, each settled by the first real call and held in one place:

| Detail | Starting assumption | Lives in |
|---|---|---|
| How the sealed string sits in the body | JSON string body | `Transport` |
| Date separator on the fetch | `dd/mm/yyyy`, as the field description says | `Gateway::DATE_FORMAT` |

Settled from CVL's sample code (sections 6 to 9 of their document):

- The AES key is base64 and decodes to 16, 24 or 32 bytes.
- Answers are sealed like requests. Ciphertext may be URL-safe or standard base64, so both are read.

- This resolves part of the first risk in [Risks and open questions](design.md#risks-and-open-questions).

**Reviewer checks**
- [ ] No code path builds a CVL host from a column or a param
- [ ] Password, API key, AES key and token appear in no log line, including the temporary one

---

## Error Mapping and Logging

| From CVL | Raised / returned | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| Status `x05`, `000` | `Translator.no_record` | Existing failure path, status Failed | "No KRA record was found for PAN …" | As today |
| Status `999`, `WEBERR-027` | `Translator.failure` | Existing `KRA_PAN_ERRORS` | "KRA says PAN … isn't a valid PAN" | As today |
| `WEBERR-012` | `Translator.failure` | Existing `KRA_DOB_ERRORS` | "… the date of birth doesn't match" | As today |
| Record, not `x07` | `Translator.record` | Existing status branch | "… its status is On Hold (held by NDML), code 103" | As today |
| `WEBERR-001`, `-013`, `-015`, `-023`, `-026`, `-029` | `KycVerify::KraSetupRefused` | New rescue, status Not Configured | "KRA isn't working for this fund right now because of its KRA account. CapHive support has been told." | Warn log with code + email once a day |
| `WEBERR-019`, `-020` first time | — | `Gateway`, via `Session#renew!` | Nothing | Info log |
| `WEBERR-019`, `-020` after renewal | `KraSetupRefused` | As above | As above | As above |
| Status `888`, unknown status or code | `RegistryUnavailable` | Existing `unexpected_failure`, status Unavailable | "The KRA registry isn't responding right now…" | Warn log with the code |
| Timeout, TLS or proxy error, non-2xx, undecryptable | `RegistryUnavailable` | Same | Same | Warn log with reason |
| Record for another PAN | `RegistryUnavailable(reason: :wrong_pan)` | Same | Same | Error log, KycData id only |

- `WEBERR-029` also sets the test message "CVL doesn't accept CapHive's IP for this user. Add it to the user's whitelisted IPs on CVL's site."
- `WEBERR-001` sets "CVL refused the login. Check the username, POS code and password."

**Reviewer checks**
- [ ] A reused failure (within 6 hours) shows the same sentence as the first time
- [ ] No message tells the user to check the PAN when the fund's account was the problem

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | `KraConnectionPolicy`, super users only, every action |
| Tenant isolation | The connection is loaded only as `kyc_data.entity.kra_connection` |
| Secrets | `encrypts` on four columns; `serializable_hash` excludes them; write-only fields; masked in logs |
| Input / output sanitisation | CVL text is rendered escaped, as Digio's is; no uploads |
| Mass assignment | See [Controllers, Params and Responses](#controllers-params-and-responses) |

**Reviewer checks**
- [ ] A KYC in fund B never uses fund A's login, whatever fund A's status

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | Per fund in `kra_connections`. `CKYC_EGRESS_PROXY` (exists), `KRA_ALLOW_UAT` (staging only), `KRA_LOG_EXCHANGES` (default on). India only |
| Feature flag | None: a Connected connection is the switch |
| Cron / schedules | None |
| Deploy order | Migration → code → tinyproxy script on the CKYC host → IP whitelisted at CVL → connection added and tested |
| Rollback | Delete the fund's connection: its lookups go back to Digio. No data cleanup |

**Reviewer checks**
- [ ] With the code deployed and no connections, every KRA lookup behaves as on `main`

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/kyc/kra_direct_connection.feature` | `features/support/cvl_kra_fake.rb` (WebMock) | New `:kra_connection` in `spec/factories/` | `kra_direct_connection_steps.rb` |
| `features/kyc/kra_direct_lookup.feature` | Same fake; Digio stub to assert it is not called | Existing entity, investor KYC, KYC data | `kra_direct_lookup_steps.rb` |

- Fixtures use made-up PANs, names and keys only. Nothing is copied from CVL's document or a real answer.
- Run with one worker, a random `TEST_ENV_NUMBER` and its schema preloaded.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `KraConnection` | Model | `core/investor_kycs` | `usable?`, `record_test!`, `claim_setup_alert!` | `CkycConnection` |
| `KraConnectionPolicy` | Policy | `core/investor_kycs` | `*?` | `CkycConnectionPolicy` |
| `Admin::KraConnectionsController` | Administrate controller | `core/base` | CRUD, `test_connection` | `Admin::CkycConnectionsController` |
| `Kra::Cvl::ConnectionTest` | Service | `core/investor_kycs` | `.call` | `Ckyc::ConnectionTest` |
| `Kra::Cvl::Session` | Service | `core/investor_kycs` | `#token`, `#renew!` | New |
| `Kra::Cvl::Cipher` | Service, pure | `core/investor_kycs` | `.seal`, `.unseal` | `Ckyc::Cersai` sealing |
| `Kra::Cvl::Transport` | Service | `core/investor_kycs` | `.post` | `Ckyc::Cersai::Transport` |
| `Kra::Cvl::ExchangeLog` | Service | `core/investor_kycs` | `.record` | `Ckyc::Cersai::ExchangeLog` |
| `Kra::Cvl::Gateway` | Service | `core/investor_kycs` | `#lookup` | `Ckyc::Cersai::Gateway` |
| `Kra::Cvl::Translator` | Service, pure | `core/investor_kycs` | `.record`, `.failure`, `.no_record` | `Ckyc::Cersai::Translator` |
| `KraOpsMailer` | Mailer | `core/investor_kycs` | `#setup_refused` | `CkycOpsMailer#setup_refused` |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| Admin CRUD | `KraConnectionPolicy#*?` | `policy_scope` | As in Controllers | Super users see all funds | X1 in `kra_direct_connection.feature` |
| `#test_connection` | `test_connection?` | `requested_resource` | None | Same | Same |
| KRA lookup, direct route | Existing KYC policy, unchanged | `kyc_data.entity.kra_connection` | None new | Entity of the KYC | E4 |
| `KraOpsMailer#setup_refused` | N/A, internal | Connection id | — | Recipient is support only | X7 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 15 Hosts and URLs | `Transport::HOSTS` constant keyed by `environment` | `transport.rb` | E5 |
| 16 Enforce at the endpoint | `authorize` + `require_super_user` | `kra_connections_controller.rb` | X1 |
| 17 Impersonation | `has_cached_role?(:super)` | Same | X1 |
| 19 Verification flags | `status` written only by `record_test!` and the reset callback | `kra_connection.rb` | E3 |
| 20 Security events | `SecurityEvents.record("kra_connection.changed", …)` + catalogue entry | `kra_connection.rb`, `security_event_catalogue.rb` | H1 |
| 21 PII and secrets | `encrypts`; `filter_parameters` `/aes_key/i`, `/api_key/i`; `DevPiiScrubber` `kra_connections` row | As named | E2 |
| 22 Emails that carry access | View renders fund name, CVL code, date | `kra_ops_mailer` view | X7 |
| 23 Front end | ERB escaping only | Admin views | E10 |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | Only a `has_one` and scalar checks |
| Dedup in SQL, batch bulk operations | N/A | No bulk work |
| Select only needed `account_entries` columns; no speculative `includes` | N/A | Table not touched |
| Screen dates via `l(...)`; emails `Mon dd, yyyy` | Applies | Admin show and ops email use `l` |
| Date inputs use `f.date_field` | N/A | No date inputs |
| Every query entity-scoped; Pundit on every action | Applies | [Security Detail](#security-detail) |
| MCP surfaces only via ontology YAML | N/A | No MCP surface |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | [Test Plumbing](#test-plumbing) |
| `bundle exec rubocop` clean | Applies | Each phase |
| No query inside a row loop; clean under `PROSOPITE=1` | Applies | Admin index uses `includes(:entity)` |
| Screens copy the reference screen; no new CSS | Applies | Copies Admin › CKYC connections |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
