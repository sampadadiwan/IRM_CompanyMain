# Slack: each firm's own Slack app — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Adds to [design.md](design.md); links instead of repeating.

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

- The capture route gains an optional `:token`; real signatures are accepted **only** with a token, the simulated signature **only** without one — see [Controllers](#controllers-params-and-responses) and [Error Mapping](#error-mapping-and-logging).
- `IntegrationProvider#sign_in_extra` gains an `entity:` keyword (Dynamics' override updated) — see [Method Contracts](#method-contracts).
- Saving-check writes are throttled `update_column`s with no lock — see [Concurrency](#transactions-locking-and-concurrency).
- The welcome message reuses the test-message delivery extracted from `IntegrationConnectionsController` into `IntegrationConnectionTestMessage` — see [Method Contracts](#method-contracts).
- The same-firm guard runs in `IntegrationDeliveryJob` for every connector — see [Background Jobs](#background-jobs).
- Region Slack credentials are no longer read anywhere — see [Configuration](#configuration-and-rollout).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `app/packs/integrations/slack/controllers/slack_apps_controller.rb` | New | show / manifest / update / destroy |
| ① | `app/packs/integrations/slack/policies/slack_app_policy.rb` | New | who may see and change |
| ① | `app/packs/integrations/slack/services/slack_app_manifest.rb` | New | YAML + prefilled link |
| ① | `app/packs/integrations/slack/views/slack_apps/show.html.erb` | New | page (FormCard) |
| ① | `app/packs/integrations/slack/views/slack_apps/_remove_modal.html.erb` | New | confirm remove |
| ① | `app/packs/integrations/slack/views/slack_apps/_saving_check.html.erb` | New | the check line (also on Capture tab) |
| ① | `app/packs/integrations/connections/views/integration_connections/_catalogue_card.html.erb` | Modified | Slack: Set up / Connect a channel |
| ① | `config/routes/integrations.rb` | Modified | `resource :slack_app` + inbound token route |
| ② | `app/packs/integrations/slack/models/slack_app.rb` | New | model |
| ② | `db/migrate/<ts>_create_slack_apps.rb` | New | table |
| ② | `app/packs/core/entities/models/entity.rb` | Not changed | No `has_one :slack_app`: the core pack doesn't depend on the Slack pack; `SlackApp.for_entity(entity)` instead |
| ③ | `app/packs/integrations/slack/services/slack_provider.rb` | Modified | keys from `SlackApp`; workspace check; welcome text |
| ③ | `app/packs/integrations/connections/services/integration_provider.rb` | Modified | `sign_in_extra(params, connection, entity:)`; `welcome_on_connect?` |
| ③ | `app/packs/integrations/dynamics/services/dynamics_provider.rb` | Modified | signature only |
| ③ | `app/packs/integrations/connections/controllers/integration_oauth_controller.rb` | Modified | pass entity; `e.plain`; fix workspace; welcome |
| ③ | `app/packs/integrations/connections/services/integration_connection_test_message.rb` | New | extracted test-message delivery |
| ③ | `app/packs/integrations/connections/controllers/integration_connections_controller.rb` | Modified | use the service |
| ④ | `app/packs/integrations/capture/controllers/integration_inbound_controller.rb` | Modified | token lookup; pass `slack_app` |
| ④ | `app/packs/integrations/capture/services/inbound_request.rb` | Modified | `entity_id`, `app_account_key` fields |
| ④ | `app/packs/integrations/slack/services/slack_inbound_parser.rb` | Modified | carry entity/app |
| ⑤ | `app/packs/integrations/capture/services/integration_capture_connection_finder.rb` | Modified | entity scope; team check |
| ⑤ | `app/packs/integrations/connections/views/integration_connections/_capture.html.erb` | Modified | render saving check |
| ⑥ | `app/packs/integrations/connections/jobs/integration_delivery_job.rb` | Modified | same-firm guard |
| — | `app/packs/core/security_events/services/security_event_catalogue.rb` | Modified | 3 kinds |
| — | `app/packs/core/base/services/dev_pii_scrubber.rb` | Modified | null `slack_apps` secrets |
| — | `app/packs/integrations/connections/services/integration_live_check.rb` | Modified | slack: no region creds |
| — | `docs/modules/integrations/slack_setup.md`, `slack_app_manifest.md`, `live_testing/slack.md`, `live_testing/README.md` | Modified | firm-owned app steps |
| tests | `features/integrations/slack_app.feature`, `features/security/integrations_slack_app.feature` | New | H/E/X |
| tests | `features/integrations/{slack,slack_capture,inbound_capture,events}.feature` | Modified | H/E/X |
| tests | `features/support/integrations/slack_stubs.rb`, `slack_inbound_signing.rb` | Modified | SlackApp-based stubs |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here, and nothing here is missing from it
- [ ] Files follow the pack layout and Packwerk boundaries (slack pack depends on connections and capture, not the reverse — the finder reads `SlackApp` only through `inbound.entity_id` / `app_account_key`)

---

## Schema Detail

**`slack_apps`** (new): firm-level Slack app keys and capture address.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id` | Added | bigint | — | no | — | unique idx; FK entities | one per firm |
| `inbound_token` | Added | string | 40 | no | — | unique idx | `SecureRandom.urlsafe_base64(24)` = 32 chars; route constraint `[A-Za-z0-9_-]{20,100}` |
| `client_id` | Added | string | 40 | yes | — | — | Slack ids are ~22 chars; null until saved |
| `client_secret` | Added | text | — | yes | — | — | `encrypts` ciphertext exceeds 255 |
| `signing_secret` | Added | text | — | yes | — | — | as above |
| `team_id` | Added | string | 20 | yes | — | — | Slack team ids ~11 chars |
| `team_name` | Added | string | 255 | yes | — | — | display only |
| `saved_by_id` | Added | bigint | — | yes | — | idx; FK users | who saved |
| `saved_at` | Added | datetime | — | yes | — | — | when saved |
| `last_verified_at` | Added | datetime | — | yes | — | — | saving check |
| `last_failed_at` | Added | datetime | — | yes | — | — | saving check |
| timestamps | Added | datetime | — | no | — | — | standard |

**Migration safety:** new empty table; no lock on existing tables; reversible `create_table`; update `db/schema.rb` and `db/schema_test.rb` (preload test schema per memory rule before cucumber).

**Reviewer checks**
- [ ] Every new column and index has a "why", and none is unjustified
- [ ] `entity_id` and `saved_by_id` FKs have indexes; uniqueness of entity and token enforced by unique indexes
- [ ] `client_id` validation limit (40) matches the column
- [ ] Migration is reversible

---

## Method Contracts

**`SlackApp`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.for_entity(entity)` | Entity | SlackApp | — | `find_or_create_by!(entity:)` with token; retries once on `RecordNotUnique` | Yes |
| `.by_token(token)` | String | SlackApp or nil | — | — | Yes |
| `#keys_saved?` | — | Boolean | — | — | Yes |
| `#saving_check` | — | `:not_checked`, `:working`, `:failing` | — | — | Yes |
| `#record_check!(kind)` | `:verified` / `:failed` | Boolean (written?) | — | `update_column` when nil or > 60 s old | Yes (throttled) |
| `#fix_workspace!(team_id, team_name)` | Strings | Boolean | — | `where(id:, team_id: nil).update_all` | Yes |
| `#workspace_mismatch?(team_id)` | String | Boolean | — | — | Yes |
| `#replace_keys!(attrs, user:)` | Hash | `:saved` (first save or another app), `:replaced` (secrets), `:unchanged`, or `false` with errors | — | clears check times when a secret changes; clears team when Client ID changes; security event | No (records event) |

**`SlackAppManifest`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.for(slack_app, host:)` | SlackApp, String | YAML String | — | — | Yes |
| `.create_link(slack_app, host:)` | same | URL String | — | — | Yes |

**`SlackProvider`** (Service, modified)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#sign_in_extra(params, connection, entity:)` | — | `{ "client_id" => … }` | `Rejected` (plain "Set up your Slack app first…") | — | Yes |
| `#authorize_url_for(state:, extra:)` | — | URL with `extra["client_id"]` | — | — | Yes |
| `#configured?` | — | `true` | — | — | Yes |
| `#exchange_code(code:, simulated:, entity_id:)` | — | Grant | `Rejected` (plain keys message) on `invalid_client_id`/`bad_client_secret`/`invalid_client`; `IntegrationConnection::WrongAccount` on team mismatch | HTTP | No (code single-use) |
| `#verify_inbound!(request, slack_app: nil)` | — | `simulated?` Boolean | `InboundInvalid` | `slack_app.record_check!` | Yes |
| `#welcome_on_connect?` | — | `true` | — | — | Yes |
| `#connected(connection, simulated:)` | — | — | — | real connect: `fix_workspace!` (hook on `IntegrationProvider`, no-op by default) | Yes |
| `#deliver_event(connection, payload)` | — | — | as today | HTTP | Existing |

**`IntegrationConnectionTestMessage`** (Service, extracted)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call(connection, user:)` | — | `Result(sent, message)` | — (maps Refused/Transient/Rejected as today) | IntegrationSyncRun (`test_message`, trigger `manual`, also for the welcome); HTTP; health | No — one entry per call |

**`IntegrationDeliveryJob`** (Job, modified)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#foreign?(run, connection)` (private) | — | Boolean | — | `run.fail!` + `ExceptionNotifier` when true | Yes (terminal run) |

**Reviewer checks**
- [ ] Every raised error is handled by a caller or listed in Error Mapping
- [ ] `for_entity` creation race handled by the unique index + one retry

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `SlackAppsController#show` | — | `show?` | page | refused (Pundit) |
| `SlackAppsController#manifest` | — | `show?` | `send_data` YAML, `caphive-slack-app.yaml` | refused |
| `SlackAppsController#update` | `slack_app: [:client_id, :client_secret, :signing_secret]` | `update?` | redirect show + flash | 422 re-render with field errors; support → redirect + alert |
| `SlackAppsController#destroy` | — | `destroy?` | redirect integrations + flash | refused |
| `IntegrationInboundController#create` | raw body; `:provider`, `:token` path | none (signature) — `skip_authorization` as today | provider JSON | 401 / 404 / 429 |

Routes:
- `resource :slack_app, only: %i[show update destroy], path: "integrations/slack/app" { get :manifest }`
- `post "integrations/inbound/:provider/:token"` (constraint token `[A-Za-z0-9_-]{20,100}`), same action; existing token-less route kept.

**Reviewer checks**
- [ ] No action without `authorize`; record always `SlackApp.for_entity(current_user.entity)`
- [ ] Permitted params can't set `entity_id`, `team_id`, `inbound_token`, check times
- [ ] Breadcrumbs: Integrations › Slack › Your Slack app

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| inbound | `SlackApp.find_by(inbound_token:)` | unique token | 0–1 | — |
| connect / page | `SlackApp.find_by(entity_id:)` | unique entity | 0–1 | — |
| page | `IntegrationConnection.where(entity_id:, provider: "slack").not_disconnected` | existing entity idx | ≤ 10 | one load |
| catalogue | `SlackApp.where(entity_id:).where.not(client_id: nil).exists?` | unique entity | 1 | memo per request |
| finder | existing + `where(entity_id:)` | existing | ≤ 10 | — |

**Reviewer checks**
- [ ] Every query is entity-scoped (the token lookup yields the entity)
- [ ] Query budgets in design.md asserted by "runs at most N database queries" steps
- [ ] Features clean under `PROSOPITE=1`

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| create app on first view | single insert | — | two tabs | unique `entity_id` + retry |
| fix workspace | single UPDATE `WHERE team_id IS NULL` | — | two first connects | conditional update |
| record check | `update_column` | — | burst writes | 60 s throttle |
| remove app | per connection `disconnect!` (revoke outside txn), then `destroy` | — | — | disconnected connections skipped |
| Client ID change | `update` guarded by live-connection count read just before | — | connect racing a change | acceptable: connect then fails Slack exchange |

**Reviewer checks**
- [ ] No Slack HTTP inside a transaction
- [ ] No row locks introduced

---

## Background Jobs

| Job | Queue | Trigger | Retry / backoff | Discard on | Concurrency guard | Timeout |
|---|---|---|---|---|---|---|
| `IntegrationDeliveryJob` (modified) | `:low` | event | unchanged | — | `run.start!` (existing) | unchanged |

- Guard placement: after `skipped?`, before `deliver`. Compares `run.entity_id`, `connection.entity_id`, and `run.payload["entity_id"]` when present (Integer-cast).

**Reviewer checks**
- [ ] A guarded run is terminal (Failed) and never retried
- [ ] No new cron entries

---

## External Integrations

| Call | Method + path | Auth | Timeouts | Rate limit handling | Error → exception |
|---|---|---|---|---|---|
| OAuth exchange | `POST https://slack.com/api/oauth.v2.access` | Basic (firm's client id/secret) | existing Faraday | — | `invalid_client_id`, `bad_client_secret`, `invalid_client` → `Rejected` plain; others as today |
| Incoming webhook | `POST hooks.slack.com/...` | URL | existing | existing | existing |
| Prefilled create link | `https://api.slack.com/apps?new_app=1&manifest_yaml=<urlenc>` | browser | — | — | — (fallback copy/download) |

**Reviewer checks**
- [ ] Client secret never logged (Basic header not logged; `secret` filtered)
- [ ] Slack error codes mapped above; unknown → existing generic message

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `Rejected` (no app) | `sign_in_extra` | `IntegrationOauthController#start` | "Set up your Slack app first…" | — |
| `Rejected` (bad keys) | `exchange_code` | `finish_sign_in` (uses `e.plain`) | "Slack didn't accept your app's…" | warn, provider + error class |
| `WrongAccount` | `exchange_code` | `finish_sign_in` (existing) | wrong-workspace message | warn |
| `InboundInvalid "signature"` | `verify_inbound!` | inbound controller | 401 | info with token first 4 chars; `record_check!(:failed)` |
| unknown token | controller | — | 404 | info |
| `InboundInvalid` real signature without token | `verify_inbound!` | controller | 401 | info |
| same-firm guard | delivery job | job | Activity Failed "Not sent…" | `ExceptionNotifier` with run id, both entity ids |
| `RecordInvalid` on keys | `SlackApp` | controller | field errors | — |

**Reviewer checks**
- [ ] No bare rescue swallowing errors
- [ ] Log lines carry entity id / run id, never the token in full or any secret

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | `SlackAppPolicy` (admin + integrations + Slack enabled; writes not under support) |
| Tenant isolation | record from `current_user.entity`; inbound entity from token; finder `where(entity_id:)`; delivery guard |
| Secrets | `encrypts`; never rendered (inputs blank on edit); `filter_parameters` `secret`, `token` already match |
| Input / output sanitisation | manifest from a Hash via `to_yaml`, shown in escaped `<pre>`; copy via `textContent` |
| Mass assignment | only the three keys |

**Reviewer checks**
- [ ] A user from another entity cannot reach any `SlackApp` through any route, job or MCP tool
- [ ] No MCP ontology exposure of `slack_apps`

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | none new; `integrations.slack.*` removed from credentials per region; `BASE_URL` (existing) for manifest host |
| Feature flag | none — Slack entitlement per firm (`Entity.enabled_integrations`) |
| Cron / schedules | none |
| Deploy order | migration → code |
| Rollback | revert code; `slack_apps` table can stay; no firm connected before |

**Reviewer checks**
- [ ] Safe to deploy with no firm using Slack, and safe to roll back

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/integrations/slack_app.feature` | WebMock Slack oauth (existing helper) | `:slack_app` (new) | "the firm has saved Slack app details", "Slack sends a signed request to the firm's address at <time>" |
| `features/integrations/slack.feature` | existing | `:slack_app` | "Slack returns workspace <id>", "Slack refuses the client secret" |
| `features/integrations/inbound_capture.feature`, `slack_capture.feature` | `slack_inbound_signing.rb` signs with the app's secret, posts to its token | `:slack_app` | "signed with Beta Partners' app" |
| `features/integrations/events.feature` | — | existing | "an Activity entry for <conn> carrying an event of <entity>" |
| `features/security/integrations_slack_app.feature` | — | — | reuse tenant-isolation steps |

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `SlackApp` | Model | integrations/slack | see contracts | `ZohoSignConnection` (encrypted per-entity keys) |
| `SlackAppManifest` | Service | integrations/slack | `.for`, `.create_link` | `SlackCaptureViews` |
| `SlackAppsController` | Controller | integrations/slack | 4 actions | `IntegrationWebhooksController` |
| `SlackAppPolicy` | Policy | integrations/slack | `show?`, `update?`, `destroy?` | `IntegrationConnectionPolicy` |
| `IntegrationConnectionTestMessage` | Service | integrations/connections | `.call` | extracted from controller |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `SlackAppsController#show/manifest` | `show?` | `SlackApp.for_entity(current_user.entity)` | — | own entity only | employee / other firm refused |
| `#update` | `update?` | same | 3 keys | own entity | support refused; direct PATCH by employee refused |
| `#destroy` | `destroy?` | same | — | connections `where(entity_id:)` | employee refused |
| `IntegrationInboundController#create` (token) | signature | `SlackApp.by_token` | — | finder `where(entity_id:)` | other firm's secret refused (X9) |
| `IntegrationDeliveryJob` | — | `IntegrationSyncRun.find_by` | — | entity equality guard | X14 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 15 Hosts and URLs | host from `ENV["BASE_URL"]`, not `request.host` | `SlackAppManifest` | E3 |
| 16 Enforce at the endpoint | `sign_in_extra` refusal; policy on update/destroy | `SlackProvider`, policy | X5, X2 |
| 17 Impersonation | `user.support_user_id.blank?` in `update?`/`destroy?` | `SlackAppPolicy`, `IntegrationConnectionPolicy` | X3 |
| 20 Security events | `SecurityEvents.record("integration.slack_app_saved" / "integration.slack_app_secrets_replaced" / "integration.slack_app_removed", …)` + catalogue entries (alert: true for saved/removed) | `SlackApp`, controllers | H2, H3, E4 |
| 21 PII and secrets | `encrypts :client_secret, :signing_secret`; `filter_parameters` `secret`/`token` (existing); `DevPiiScrubber` nulls `slack_apps.client_secret`, `signing_secret`, `client_id` | `SlackApp`, `dev_pii_scrubber.rb` | H2 |
| 24 Inbound | signature always required; no log-only mode | `SlackProvider#verify_inbound!` | X8 |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | catalogue uses `exists?`; connection count via `count` once |
| Dedup in SQL, batch bulk operations | N/A | no bulk |
| Select only needed columns for `account_entries` | N/A | not touched |
| Screen dates via `l(...)`; emails `Mon dd, yyyy` | Applies | saved-on and check times via `l(...)`; Slack text keeps the existing outgoing format |
| Date inputs use `f.date_field` | N/A | no date inputs |
| Every query entity-scoped; Pundit on every action | Applies | see Security Detail |
| MCP tool surfaces via ontology YAML | N/A | no MCP change |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | tasks |
| `bundle exec rubocop` clean incl. `IRM/RelationBlankPresent` | Applies | tasks |
| No query inside a row loop; Prosopite clean | Applies | ≤ 10 connections, loaded once |
| Screens copy the reference screen | Applies | `integration_webhooks/new` FormCard |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
