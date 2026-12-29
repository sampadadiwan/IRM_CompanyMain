# A server per client for CKYC and KRA — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/kyc/registry-server/spec.md) · [Tasks](tasks.md)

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

- The backfill lives in the migration and reads `ENV`. It decides whether Exponentia keeps working. See [Schema Detail](#schema-detail).
- A blank `server_ip` must be refused **before** a socket is opened. `Net::HTTP.new(host, port, nil, nil)` would go out directly, from the app server's own IP. See [Method Contracts](#method-contracts).
- An IP change writes the sibling row. It must not re-enter the sync. See [Transactions](#transactions-locking-and-concurrency).
- Presence is validated on every save; format, ownership and sibling rules only when `server_ip` changes, so existing shared rows keep saving.
- The CERSAI transport tests (E39 in the existing feature) and `ProxyCheck` call `http_for` without a connection today. Both get an explicit IP.

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `app/packs/core/dashboards/ckyc_connection_dashboard.rb` | Modified | Form and show attribute; hidden under 2.0 |
| ① | `app/packs/core/dashboards/kra_connection_dashboard.rb` | Modified | Form and show attribute |
| ② | `app/packs/core/investor_kycs/models/concerns/with_server_ip.rb` | New | Validations, sibling sync, status reset |
| ② | `app/packs/core/investor_kycs/models/ckyc_connection.rb` | Modified | Include concern; `usable?` |
| ② | `app/packs/core/investor_kycs/models/kra_connection.rb` | Modified | Include concern; `usable?` |
| ③ | `db/migrate/*_add_server_ip_to_registry_connections.rb` | New | Two columns and the fill |
| ③ | `db/schema.rb`, `db/schema_test.rb` | Modified | Both schemas |
| ④ | `app/packs/core/investor_kycs/services/ckyc/cersai/transport.rb` | Modified | Proxy from argument |
| ④ | `app/packs/core/investor_kycs/services/ckyc/cersai/gateway.rb` | Modified | Pass `connection.server_ip` |
| ④ | `app/packs/core/investor_kycs/services/kra/cvl/transport.rb` | Modified | Proxy from `connection.server_ip` |
| ⑤ | `lib/tasks/support/ckyc_host.rb` | Modified | Closing message names the Server IP |
| ⑦ | `app/packs/core/investor_kycs/services/ckyc/cersai/proxy_check.rb` | Modified | `failure(server_ip)` |
| ⑦ | `app/packs/core/investor_kycs/jobs/ckyc_proxy_check_job.rb` | Modified | Loop, state per IP |
| ⑦ | `app/packs/core/investor_kycs/mailers/ckyc_ops_mailer.rb` + 2 views | Modified | Client names and IP |
| ⑦ | `lib/tasks/ckyc.rake` | Modified | `ckyc:proxy:check` lists each server |
| ⑦ | `config/initializers/sidekiq.rb` | Modified | Comment only: no longer waits for the env var |
| docs | `docs/operations/ckyc_direct_infra_setup.md`, `docs/operations/kra_direct_setup.md` | Modified | Per-client steps |
| deploy | `post_deploy_steps/ckyc-server-per-client.md` | New | Post-deploy steps |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here
- [ ] No new pack and no cross-pack call

---

## Schema Detail

**`ckyc_connections`** and **`kra_connections`** (existing): each records which server its requests leave from.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `server_ip` | Added | string | 45 | yes | none | none | Proxy host. 45 fits any textual IP. Nullable because 2.0 rows and US have none |

**Migration safety:**
- Both tables have one row per client: tens of rows. No lock concern.
- Order: add both columns, then fill `WHERE server_ip IS NULL` with `URI.parse(ENV["CKYC_EGRESS_PROXY"]).host` when the variable is present.
- The fill is a plain `UPDATE`: no callbacks, so no status reset, no sibling sync, no security events.
- Down migration drops the columns. Old code reads the env var, which stays set.
- `schema_test.rb` is synced with `bin/sync_schema_test.rb`, never `db:migrate` in test env.

**Reviewer checks**
- [ ] The fill can't overwrite a value and can't change `status`
- [ ] Capistrano's migrate step has `.env.<stack>` loaded (confirm before relying on D4)

---

## Method Contracts

**`WithServerIp`** (Concern)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| validations | none | errors on `:base` | none | none | Yes |
| `after_save` sync, only if `server_ip` changed | none | nil | DB errors roll back the save | Sibling's `server_ip` and `status` | Yes: no-op when equal |
| `WithServerIp.clients_by_server` | none | `{ "10.0.1.150" => ["Acme Capital"] }` across both tables | none | none | Yes |

**`Ckyc::Cersai::Transport`** and **`Kra::Cvl::Transport`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.http_for(url, server_ip)` | URI, String | `Net::HTTP` with proxy `server_ip:8888` | `KycVerify::RegistryUnavailable` (`reason: :no_server`) when blank | none | Yes |
| `Cersai::Transport.post(url, body, server_ip:)` | URI, String, String | body | as today, plus `:no_server` | One request, never retried | No, as today |

**`Ckyc::Cersai::ProxyCheck`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.failure(server_ip)` | String | nil, or `"Class: message"` | nothing | Opens and closes one TLS connection | Yes |

**Reviewer checks**
- [ ] There is no code path where a blank `server_ip` reaches `Net::HTTP.new`
- [ ] Nothing still reads `ENV["CKYC_EGRESS_PROXY"]` except the migration

---

## Controllers, Params and Responses

N/A — no actions are added. Both Administrate controllers permit what their dashboard's form attributes list, behind the existing super-role guard.

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| Ownership check | `where(server_ip:).where.not(entity_id:).exists?`, once per table | none | ≤ 50 | n/a |
| Sibling | `find_by(entity_id:)` on the other table | unique `entity_id` / existing | 0 or 1 | n/a |
| Job | `where.not(server_ip: nil).includes(:entity)`, once per table | none | ≤ 50 | `includes(:entity)` for names |

- The ownership check is deliberately not scoped to one `entity_id`: finding another client's row is its purpose. It returns a boolean and never the other client's name.

**Reviewer checks**
- [ ] The refusal message doesn't reveal which client owns the IP
- [ ] No query inside the job's per-server loop

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Server move | Connection save + sibling `save!(validate: false)` | Row locks from the writes | One record moved and the other not | Sibling skipped when already equal |

- The sibling is written with `save!(validate: false)`, so its own callbacks do the rest: status back to Not tested, KRA's cached `token` cleared, the audit row and the security event.
- Its `after_save` sync then finds both connections on the same IP and does nothing.

**Reviewer checks**
- [ ] No external HTTP call inside the transaction
- [ ] A failed sibling write rolls back the first

---

## Background Jobs

| Job | Queue | Trigger | Retry / backoff | Discard on | Concurrency guard | Timeout |
|---|---|---|---|---|---|---|
| `CkycProxyCheckJob` | `low` | existing cron, `*/5` | none added | n/a | State per IP at cache key `ckyc/proxy_check/<ip>` | Existing open timeout per server |

- A rescue per server: one server's failure never stops the others being checked.
- State for an IP no longer on any connection is deleted.

**Reviewer checks**
- [ ] Running the job twice in a row sends at most one email per server per outage

---

## External Integrations

| Call | Method + path | Auth | Timeouts | Rate limit handling | Error → exception |
|---|---|---|---|---|---|
| CERSAI | Unchanged; CONNECT via `server_ip:8888` | Unchanged | Unchanged | None, never retried | Unchanged |
| CVL | Unchanged; CONNECT via `server_ip:8888` | Unchanged | Unchanged | None, never retried | Unchanged |

**Reviewer checks**
- [ ] TLS minimum versions and certificate verification are untouched

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `RegistryUnavailable(:no_server)` | Either `http_for` | Existing `RegistryUnavailable` handling | Existing "isn't responding" message | Warn with `connection_id` |
| Proxy refused or timed out | Either transport | Existing handling | Existing "isn't responding" message | Existing log; ops email via the job |
| Validation failure | `WithServerIp` | Administrate form | The message from the proposal | Nothing |

**Reviewer checks**
- [ ] Log lines carry the connection id and the server IP

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Unchanged: existing policies plus the super-role guard |
| Tenant isolation | Sibling looked up by the record's own `entity_id` |
| Secrets | `server_ip` is not a secret; not encrypted, not filtered |
| Input / output sanitisation | Parsed with `IPAddr`; RFC 1918 only (loopback outside production); escaped on display |
| Mass assignment | Only `server_ip` joins the form attributes |

**Reviewer checks**
- [ ] `169.254.169.254`, `0.0.0.0` and a hostname are all refused

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | No new ones. `CKYC_EGRESS_PROXY` read once by the migration, removed in a later change |
| Feature flag | None |
| Cron / schedules | Unchanged |
| Deploy order | Migrations (with fill) → code restart → `check-server-ips` |
| Rollback | Deploy the previous release; no data to clean up |

**Reviewer checks**
- [ ] Safe to deploy on US, where the variable is unset and there are no connections

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/kyc/ckyc_server_per_client.feature` | Faked CERSAI and CVL from the existing direct features, asserting the proxy host | `:kra_connection` gains `server_ip` | `features/step_definitions/kyc/ckyc_server_per_client_steps.rb` |
| `features/kyc/ckyc_proxy_check.feature` | Stub `ProxyCheck.failure` per IP | `:kra_connection` | Extend `ckyc_proxy_check_steps.rb` |

- Existing steps that create a `CkycConnection` by hand get a default private IP.
- `the CKYC egress proxy is "..."` (existing E38) is rewritten to set the connection's `server_ip`.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `WithServerIp` | Concern | `core/investor_kycs` | `WithServerIp.clients_by_server` | `CkycConnection#reset_status_when_login_changes` |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `Admin::CkycConnectionsController#create/#update` | `CkycConnectionPolicy` + `require_super_user` | Existing | Dashboard form attributes + `server_ip` | `entity_id` is `attr_readonly` | X6 |
| `Admin::KraConnectionsController#create/#update` | `KraConnectionPolicy` + `require_super_user` | Existing | Dashboard form attributes + `server_ip` | `entity_id` is `attr_readonly` | X6 |
| `CkycProxyCheckJob` | n/a, cron | Both tables | n/a | Read only | E9 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 15 Hosts and URLs | `IPAddr#private?`, fixed port 8888, rule applied when the value changes | `with_server_ip.rb` | X3 |
| 16 Enforce at the endpoint | Model validation | `with_server_ip.rb` | X6 |
| 19 Verification flags | `status` reset in the same save | `with_server_ip.rb` | E1, E2 |
| 20 Security events | `SecurityEvents.record("ckyc_connection.changed" / "kra_connection.changed", details: { change: "server" })` | Both models | E2 |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | Ownership check uses `exists?` |
| Dedup in SQL (`distinct.pluck`), batch bulk operations | N/A | Tens of rows; the job needs names with the IPs |
| Select only needed columns when loading many `account_entries` | N/A | Not touched |
| Screen dates via `l(...)` | N/A | No dates added |
| Date inputs use `f.date_field` | N/A | No date inputs |
| Every query entity-scoped; Pundit on every action | Applies | Except the ownership check, by design; see Queries |
| MCP tool surfaces changed only via the ontology YAML | N/A | No MCP surface |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` on every run | Applies | Two feature files |
| `bundle exec rubocop` clean | Applies | Run on changed files |
| No query inside a row loop | Applies | Job reads once, then loops over a Hash |
| Screens copy the reference screen | Applies | One field on existing Administrate screens |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
