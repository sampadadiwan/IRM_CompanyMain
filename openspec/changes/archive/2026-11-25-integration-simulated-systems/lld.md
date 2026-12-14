# Simulated Systems: Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Business rules](business-rules.md) · [Tasks](tasks.md)

> **Planning phase: no code changes.**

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

- **A custom Faraday adapter** (`IntegrationMockTransport`) that never opens sockets. Check it
  handles every option `SlackClient` sets (timeouts, headers, body encoding). See [External Integrations](#external-integrations).
- **`SlackClient` takes an injected `http:`.** This changes the constructor that phase 1 code uses. See [File Map](#file-map).
- **`SlackSimulator` is retired.** `IntegrationSimulation` drives the consent flow headlessly. Check
  that the rake tasks and Simulators page still work.
- **Redaction rules for the API log.** See [Security Detail](#security-detail).
- **The atomic `next`-fault consumption.** See [Transactions](#transactions-locking-and-concurrency).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `app/packs/integrations/slack/services/slack_client.rb` | Modified | `initialize(http:, client_id:, client_secret:)`; no internal Faraday |
| ① | `app/packs/integrations/slack/services/slack_provider.rb` | Modified | `http_for`, simulated `authorize_url`, `test_message`, `mock_api_class` |
| ② | `app/packs/integrations/connections/services/integration_provider.rb` | Modified | `http_for(connection)`, `http_for_simulated_signin`, `mock_api_class` |
| ② | `app/packs/integrations/connections/services/integration_mock_transport.rb` | New | Faraday adapter, Rack env bridge, logging |
| ③ | `app/packs/integrations/connections/services/integration_mock_apis.rb` | New | registry key → mock class |
| ③ | `app/packs/integrations/slack/simulator/slack_mock_api.rb` | New | Rack app: oauth.v2.access, webhooks, auth.revoke, unknown_method |
| ④ | `app/packs/integrations/connections/controllers/integration_simulated_consent_controller.rb` + view | New | simulated permission page |
| ⑤ | `app/packs/integrations/connections/services/integration_simulator_schema.rb` | New | YAML load and validation, ids, seed |
| ⑤ | `app/packs/integrations/slack/simulator/{schema,seed,contracts}.yml` | New | Slack rules, data, contracts |
| ⑥ | `app/packs/integrations/connections/models/integration_simulated_record.rb` | New | store |
| ⑦ | `app/packs/integrations/connections/models/integration_simulated_api_call.rb` | New | log, redaction, pruning |
| ⑦ | `app/packs/integrations/connections/services/integration_simulator_fault.rb` | New | set, clear, consume |
| ⑧ | `app/packs/integrations/connections/controllers/integration_simulator_console_controller.rb` + views | New | console |
| ⑧ | `app/packs/integrations/connections/controllers/integration_connections_controller.rb` | Modified | `test_message` action (simulated connections in this change) |
| ⑨ | `app/packs/integrations/connections/services/integration_contract_checks.rb` | New | runner |
| D10 | `app/packs/integrations/connections/services/integration_mock_caller.rb`, `app/packs/integrations/slack/simulator/slack_mock_caller.rb` | New | vendor-side requests into CapHive (signed, in process) |
| — | `app/packs/integrations/slack/services/slack_simulator.rb` | Removed | replaced by the mock (D9) |
| — | `app/packs/integrations/connections/services/integration_simulation.rb` | Modified | headless consent and exchange |
| db | migration + both schema files | New / Modified | two tables |
| test | `features/integrations/{simulated_systems,simulator_console,simulator_contracts}.feature`, `features/security/integrations_simulated_systems.feature`, steps | New | scenarios |

**Reviewer checks**
- [ ] No connector or client builds `Faraday.new` itself any more (grep)
- [ ] Every class in the design's class diagram has a file here

---

## Schema Detail

**`integration_simulated_records`** (new): the records of each simulated system.

| Column | Type | Limit | Null | Default | Index / FK | Why |
|---|---|---|---|---|---|---|
| `entity_id` | bigint | | no | | FK, idx | tenant |
| `integration_connection_id` | bigint | | no | | FK | owner |
| `record_type` | string | 60 | no | | unique A, idx B | type |
| `external_id` | string | 64 | no | | unique A | vendor id |
| `fields` | json | | no | `{}` (model) | | data |
| `origin` | string | 10 | no | | | seed / mock / console |
| `created_by_id`, `updated_by_id` | bigint | | yes | | FK users | console attribution |
| `deleted_at` | datetime | | yes | | | soft delete |

- Unique A = `[integration_connection_id, record_type, external_id]`.
- B = `[integration_connection_id, record_type, updated_at]`.

**`integration_simulated_api_calls`** (new): the API call log.

| Column | Type | Limit | Null | Why |
|---|---|---|---|---|
| `entity_id`, `integration_connection_id` | bigint | | no | tenant, owner (`[integration_connection_id, id]` idx) |
| `http_method` | string | 10 | no | |
| `url` | string | 2048 | no | masked |
| `request_headers`, `response_headers` | json | | yes | masked |
| `request_body`, `response_body` | text | | yes | masked, truncated 16 KB |
| `status` | integer | | no | |
| `duration_ms` | integer | | no | |
| `fault_applied` | string | 20 | yes | |
| `direction` | string | 10 | no | `outbound` (default) / `inbound` (D10) |

**Migration safety:** both tables are new, and the migration is reversible. Hand-insert into both
schema files (local migrate drift note).

---

## Method Contracts

| Class | Method | Returns | Raises / side effects |
|---|---|---|---|
| `IntegrationProvider` | `#http_for(connection)` | Faraday connection: real adapter, or the mock transport when `connection.simulated?` | — |
| | `#http_for_simulated_signin(state_payload)` | Faraday on the mock transport, bound to a pending sign-in | — |
| `IntegrationMockTransport` | `#call(env)` (Faraday adapter) | Faraday response | `NoMock` for hosts the mock doesn't own; writes an API log row (always) |
| `SlackMockApi` | `.call(rack_env)` | `[status, headers, body]` | reads/writes records; `consume!` fault |
| `IntegrationSimulatorSchema` | `.for(key)`; `#validate!(type, fields)`; `#new_external_id(type, connection)`; `#seed` | schema / ids / seed rows | `Invalid(messages)` |
| `IntegrationSimulatedRecord` | `.reset!(connection)`; `.seed!(connection)` | — | one transaction |
| `IntegrationSimulatedApiCall` | `.record!(connection, req, res, fault:)` | row | prunes beyond 1,000 |
| `IntegrationSimulatorFault` | `.set!/.clear!/.consume!(connection)` | fault hash or nil | conditional update on `settings` |
| `IntegrationContractChecks` | `.run(key, http)` | `[{name, ok, detail}]` | — |
| `IntegrationMockCaller` | `.for(key, connection)` → caller; `#deliver(path:, params:/json:)` | `Rack::MockResponse` | `NotCapHive` for absolute URLs off the app; logs inbound row |
| `SlackMockCaller` | `#sign(body, timestamp)` | `"v0=<hex>"` | — |

---

## Controllers, Params and Responses

| Action | Permitted params | Policy | Success | Failure |
|---|---|---|---|---|
| `IntegrationSimulatedConsentController#show` | `provider`, `state` | signed-in user; state verified with `IntegrationOauthState.peek` (no consume) | page | redirect with the expired message |
| `#create` (Allow / Cancel) | `channel_id`, `decision` | same | redirect to `integration_oauth_callback_path(provider, code:, state:)` or `error=access_denied` | — |
| `IntegrationSimulatorConsoleController#show/records/api_calls` | `connection_id`, `record_type`, `page` | `IntegrationSimulatorPolicy#simulate?(connection.entity)` + `connection.simulated?` | page / frames | 404 |
| `#create_record/#update_record/#destroy_record` | `record: schema keys only` | same | stream | 422 frame with the rule message |
| `#set_fault/#clear_fault/#reset` | `kind`, `scope`, `field` | same | stream + flash | 422 |
| `IntegrationConnectionsController#test_message` | `id` | `update?` and simulated | stream flash | flash with the refusal message |

---

## Queries and Indexes

| Where | Query | Index | Rows |
|---|---|---|---|
| Console records | `where(integration_connection_id:, record_type:, deleted_at: nil).order(updated_at: :desc)` paged 25 | B | 25 |
| API log | `where(integration_connection_id:).order(id: :desc)` paged 25 | `[connection, id]` | 25 |
| Limit check | `where(integration_connection_id:, deleted_at: nil).count` | B prefix | 1 |
| Mock webhook | the Channel record by its id | unique A | 1 |

---

## Transactions, Locking and Concurrency

| Operation | Scope | Race prevented |
|---|---|---|
| `consume!` (next fault) | `UPDATE … WHERE id = ? AND JSON_EXTRACT(settings,'$.simulator_fault.scope') = 'next'`; sqlite uses `json_extract`; affected rows = 1 wins | two calls consuming one fault |
| Reset | one transaction: delete records and calls, `insert_all` seed, clear fault | partial reset |
| Consent code | `Rails.cache.write(key, payload, expires_in: 10.min, unless_exist: true)`; redeemed with `Rails.cache.delete` returning true | replayed code (E15) |

---

## Background Jobs

N/A.

---

## External Integrations

| Item | Decision |
|---|---|
| Real Slack calls | unchanged URLs; `SlackClient` uses the injected `http` (5 s / 10 s timeouts on the real adapter) |
| Mock transport | builds a Rack env: `REQUEST_METHOD`, `SERVER_NAME` = host, `PATH_INFO`, `QUERY_STRING`, `HTTP_*` headers, `rack.input` body; returns `Faraday::Response`; honours `Faraday::Request#options.timeout` by ignoring it (in process) |
| Unknown host | raises `IntegrationMockTransport::NoMock` → `IntegrationProvider::Rejected("No mock for <host>")` |

---

## Error Mapping and Logging

| Mock answer | `SlackClient` raises | Effect |
|---|---|---|
| 404 `no_service`, `invalid_auth` | `Refused` | Needs reconnecting |
| 429 + Retry-After | `Transient(retry_after:)` | retried |
| 503 | `Transient` | retried / Sync failing |
| 400 `no_text` / `invalid_payload` | `Rejected` | run failed, connection unchanged |
| `unknown_method` | `Rejected` | run failed |

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Console and consent per the table above |
| Tenant isolation | `entity_id` + connection scoping on both tables |
| Secrets | Mock tokens `xoxb-sim-<random>` are stored in the connection's encrypted credentials as before; the log masks them |
| Output | Escaped rendering; bodies shown in `<pre>` as text |

---

## Configuration and Rollout

| Item | Value |
|---|---|
| Flags | none (only simulated connections are affected) |
| Credentials | `integrations.slack.sandbox.{webhook_url, client_id, client_secret}`, optional, for `@contract_live` |
| Deploy order | migration → code |
| Rollback | revert code; the tables are unused |

---

## Test Plumbing

| Feature | Plumbing |
|---|---|
| simulated_systems | WebMock disable_net_connect; steps drive the consent page in rack_test |
| simulator_console | console via rack_test; fault steps |
| simulator_contracts | `IntegrationContractChecks.run("slack", provider.http_for(sim_connection))`; `@contract_live` Before hook skips without credentials |
| security | reuse `impersonation_session_for` |

---

## Pattern Conformance

| Class | Pattern | Modelled on |
|---|---|---|
| `IntegrationMockTransport` | Faraday adapter | `Faraday::Adapter::Test` structure |
| `SlackMockApi` | Rack app (plain `call(env)`, routing table) | — |
| Console / consent controllers | controller | `IntegrationSimulatorsController` |
| Store / log models | model | `IntegrationSyncRun` |

## Security Detail

| Item | Helper / rule | Covered by |
|---|---|---|
| Redaction | `IntegrationSimulatedApiCall::MASK` rules: `Authorization`, `client_secret`, `code`, `access_token`, `token`, the webhook URL's last segment | H4 |
| No code from data | `SlackMockApi::ROUTES` fixed hash; record types from schema only | X4, X6 |
| Hosts | the transport's host map `{ "slack.com" => SlackMockApi, "hooks.slack.com" => SlackMockApi }` | X1 |
| PII | `DevPiiScrubber` blanks `integration_simulated_records.fields`, `integration_simulated_api_calls.request_body/response_body` | — |

## Project Rules Checklist

| Rule | Applies? | How |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `exists?` only |
| Batch bulk operations | Applies | Reset uses `delete_all` + `insert_all` scoped to one connection |
| Dates | Applies | console `l(...)`; Slack-style times as `l(time)` |
| Entity-scoped queries; Pundit | Applies | Security Detail |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | tasks |
| GET is read-only (DatabaseSelector) | Applies | consent `show` and console GETs never write; Allow is a POST |
| rubocop; Prosopite | Applies | each phase |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
