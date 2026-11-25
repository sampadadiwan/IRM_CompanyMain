# Integration Connections: Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Business rules](business-rules.md) · [Tasks](tasks.md)

> **Planning phase: no code changes.** This adds to [design.md](design.md). Link to its
> diagrams and worked examples rather than repeating them.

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

- **Callbacks attached from the integrations pack** to three fund models via `to_prepare`.
  Check reload safety (no double attach) and the stash-on-save / publish-on-commit pattern.
  See [Transactions](#transactions-locking-and-concurrency).
- **Retry design on ActiveJob `retry_on` with a custom wait list**, re-entering a `running` row
  by `job_id`. See [Background Jobs](#background-jobs).
- **One JSON column for `subscribed_events`**, filtered in Ruby, given sqlite in test and MySQL
  in production. See [Queries](#queries-and-indexes).
- **The test message runs inline in the request** (10 s cap). See [Controllers](#controllers-params-and-responses).
- **A new `EntityEnabled` bit.** Confirm the position against `main` at merge. See [Configuration](#configuration-and-rollout).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| pack | `app/packs/integrations/package.yml` | New | declares dependencies `core`, `funds` |
| ① | `app/packs/integrations/connections/services/integration_providers.rb` | New | registry, `fetch`, `available_for`, `register_for_test!` |
| ① | `app/packs/integrations/connections/services/integration_provider.rb` | New | base class, `Grant`, `Refused`, `Transient`, `Unknown` |
| ② | `app/packs/integrations/connections/controllers/integration_oauth_controller.rb` | New | `start`, `callback` |
| ② | `app/packs/integrations/connections/services/integration_oauth_state.rb` | New | `issue`, `consume` |
| ③ | `app/packs/integrations/connections/models/integration_connection.rb` | New | model, transitions, claim, token |
| ③ | `app/packs/integrations/connections/policies/integration_connection_policy.rb` | New | access rules |
| ④ | `app/packs/integrations/connections/services/integration_events.rb` | New | `CATALOGUE` |
| ④ | `app/packs/integrations/connections/services/integration_event_observer.rb` | New | `attach!` |
| ④ | `app/packs/integrations/connections/services/integration_event_publisher.rb` | New | fan-out |
| ④ | `app/packs/integrations/connections/services/integration_event_payload.rb` | New | PII-free payloads |
| ④ | `config/initializers/integrations.rb` | New | `to_prepare { IntegrationEventObserver.attach! }` |
| ⑤ | `app/packs/integrations/connections/models/integration_sync_run.rb` | New | run lifecycle |
| ⑤ | `app/packs/integrations/connections/jobs/integration_delivery_job.rb` | New | deliveries and tests |
| ⑤ | `app/packs/integrations/connections/jobs/integration_pass_job.rb` | New | pull passes |
| ⑤ | `app/packs/integrations/connections/jobs/integration_sweep_job.rb` | New | requeue, due passes, 24h failing |
| ⑤ | `config/initializers/sidekiq.rb` | Modified | cron `integration_sweep` every 5 min |
| ⑥ | `app/packs/integrations/slack/services/slack_provider.rb` | New | connector |
| ⑥ | `app/packs/integrations/slack/services/slack_client.rb` | New | Faraday client |
| ⑥ | `app/packs/integrations/slack/services/slack_message_builder.rb` | New | Block Kit bodies |
| ⑦ | `app/packs/integrations/connections/models/integration_record_link.rb` | New | matched records |
| ⑧ | `app/packs/integrations/connections/controllers/integration_connections_controller.rb` | New | pages and actions |
| ⑧ | `app/packs/integrations/connections/views/integration_connections/{index,show,_connection,_header,_events,_activity,_catalogue_card,_disconnect_modal}.html.erb` + `.turbo_stream.erb` | New | screens |
| ⑧ | `app/packs/integrations/connections/mailers/integration_connection_notifier.rb` | New | Noticed notifier |
| ⑧ | `app/packs/integrations/connections/services/integration_built_in_feeds.rb` | New | feed rows from `MarketDataSetting` + latest `MarketDataRun` (D15) |
| ① | `app/packs/integrations/slack/services/slack_simulator.rb` | New | Slack stand-in, no network (D16) |
| ① | `app/packs/integrations/connections/services/integration_simulation.rb`, `lib/tasks/integrations_simulate.rake` | New | simulate connect / fail / recover / remove for an entity id, dry run unless `EXECUTE=1` |
| ⑧ | `app/packs/integrations/connections/views/integration_connections/_built_in_feeds.html.erb` | New | read-only section |
| ⑧ | `app/packs/core/entities/mailers/entity_mailer.rb` + 2 views | Modified | `integration_needs_reconnect`, `integration_sync_failing` |
| ⑧ | `app/packs/core/security_events/services/security_event_catalogue.rb` | Modified | 3 kinds + advice |
| ⑧ | `app/packs/core/base/views/layouts/modernize/_company_menus.html.erb` | Modified | Integrations link |
| ⑧ | `config/routes/integrations.rb` (+ `draw` in routes.rb) | New / Modified | routes |
| ③ | `app/packs/core/entities/models/concerns/entity_enabled.rb` | Modified | `enable_integrations` appended |
| ③ | `config/initializers/filter_parameter_logging.rb` | Modified | filters |
| ③ | `app/packs/core/base/services/dev_pii_scrubber.rb` | Modified | blank credentials |
| db | `db/migrate/2026112*_create_integration_tables.rb`, `db/schema.rb`, `db/schema_test.rb` | New / Modified | 3 tables |
| test | `features/integrations/{connections,sync_runs,events,slack}.feature`, `features/security/integrations_access.feature` | New | scenarios |
| test | `features/step_definitions/integrations_steps.rb`, `features/support/integrations/{slack_stubs,test_fetcher_provider}.rb` | New | steps, stubs, test connector |
| test | `features/factories/integrations.rb` (or the repo's factory location) | New | factories |
| docs | `post_deploy_steps/integration-connections.md` | New | steps |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here, and nothing here is missing from it
- [ ] `git grep -il integration app/packs/funds app/packs/core/entities/models` shows only the flag line
- [ ] `bin/packwerk check` is clean; nothing outside `integrations` references its constants except the company menu (policy call) and routes

---

## Schema Detail

**`integration_connections`** (new): one row per firm ↔ external account.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id` | Added | bigint | | no | | FK, `[entity_id, status]` | tenant scope |
| `owner_type` | Added | string | 30 | no | `"Entity"` | `[owner_type, owner_id]` | allowlisted: Entity, Fund, Investor |
| `owner_id` | Added | bigint | | no | | ″ | |
| `provider` | Added | string | 30 | no | | `[status, provider]` | registry key |
| `name` | Added | string | 100 | no | | | display |
| `external_account_id` | Added | string | 100 | yes | | | `T0ALPHA/C0FUND` |
| `external_account_name` | Added | string | 255 | yes | | | workspace name |
| `status` | Added | string | 20 | no | `"connected"` | ″ | lifecycle |
| `credentials` | Added | text | | yes | | | `encrypts`; JSON; nil after disconnect |
| `token_expires_at` | Added | datetime | | yes | | | refresh |
| `settings` | Added | json | | yes | | | non-secret config, cursor |
| `subscribed_events` | Added | json | | yes | `[]` set in model | | subscriptions |
| `connected_by_id` / `paused_by_id` / `disconnected_by_id` | Added | bigint | | yes | | FK users, indexed | who |
| `connected_at` / `paused_at` / `disconnected_at` | Added | datetime | | `connected_at` no | | | when |
| `last_success_at`, `first_failed_at` | Added | datetime | | yes | | | health |
| `last_error` | Added | string | 255 | yes | | | plain words |
| `sync_started_at`, `last_pass_started_at` | Added | datetime | | yes | | | claim, due |

**`integration_sync_runs`** (new): the activity log.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id` | Added | bigint | | no | | FK, idx | scope |
| `integration_connection_id` | Added | bigint | | no | | FK, `[integration_connection_id, id]` | owner; newest-first paging |
| `kind` | Added | string | 20 | no | | | 3 values |
| `trigger` | Added | string | 20 | no | | | event/manual/schedule |
| `event_name` | Added | string | 60 | yes | | | catalogue key |
| `subject_type` | Added | string | 40 | yes | | `[subject_type, subject_id]` | allowlisted 3 types |
| `subject_id` | Added | bigint | | yes | | ″ | |
| `status` | Added | string | 20 | no | `"queued"` | `[status, queued_at]` | lifecycle |
| `payload` | Added | json | | yes | | | event-time data |
| `attempts` | Added | integer | | no | 0 | | |
| `read_count`, `written_count`, `skipped_count`, `failed_count` | Added | integer | | no | 0 | | pass counts |
| `error_message` | Added | string | 255 | yes | | | shown |
| `error_detail` | Added | text | | yes | | | support only, scrubbed |
| `job_id` | Added | string | 64 | yes | | | retry re-entry |
| `created_by_id` | Added | bigint | | yes | | FK users | manual actions |
| `queued_at`, `started_at`, `finished_at` | Added | datetime | | `queued_at` no | | | |

**`integration_record_links`** (new): matched records.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id` | Added | bigint | | no | | FK, idx | scope |
| `integration_connection_id` | Added | bigint | | no | | FK; both uniques lead with it | |
| `local_type` | Added | string | 40 | no | | unique A | |
| `local_id` | Added | bigint | | no | | unique A | |
| `external_type` | Added | string | 60 | no | | unique A, unique B | `Account`, `Contact` |
| `external_id` | Added | string | 255 | no | | unique B | Salesforce 18-char, Dataverse GUID, Xero GUID |
| `origin` | Added | string | 10 | no | | | caphive/external |
| `fingerprint` | Added | string | 64 | yes | | | SHA-256 hex |
| `last_synced_at` | Added | datetime | | yes | | | |

- Unique A = `[integration_connection_id, local_type, local_id, external_type]`.
- Unique B = `[integration_connection_id, external_type, external_id]`. 4+60+255 chars × utf8mb4
  is within InnoDB's 3072-byte limit.

**Migration safety:** all three tables are new and empty, so there are no locks on existing
tables. The flag is a bit in an existing integer and needs no DDL. One reversible migration.
Update `schema.rb` and `schema_test.rb` by hand per the local-schema-drift note.

**Reviewer checks**
- [ ] Every new or changed column and index has a "why", and none is unjustified
- [ ] Every foreign key has an index, and every uniqueness rule is enforced by a unique index
- [ ] Column limits match validation limits (`name` 100, `last_error`/`error_message` 255 truncated)
- [ ] Migration is reversible and safe on the production table size

---

## Method Contracts

**`IntegrationProviders`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.fetch(key)` | String | provider instance | `Unknown` | — | Yes |
| `.all` | — | `[provider or ComingSoon]` in display order | — | — | Yes |
| `.available_for(entity)` | Entity | providers with `configured?` and flag on | — | — | Yes |
| `.register_for_test!(key, klass)` | | | `RuntimeError` unless `Rails.env.test?` | mutates a test-only overlay hash | Yes |

**`IntegrationOauthState`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.issue(session:, user:, entity:, provider:, connection: nil)` | | signed String | — | `session[:integration_oauth_nonce] = nonce` | No (new nonce) |
| `.consume(session:, token:, user:)` | | `{provider:, entity_id:, connection_id:}` | `Invalid` (signature, expiry, nonce mismatch, user/entity mismatch) | deletes the session nonce **before** returning or raising | Yes (second call raises) |

**`IntegrationConnection`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.create_from_grant!(entity:, owner:, provider:, grant:, user:)` | | record | `RecordInvalid` | insert; `SecurityEvents.record("integration.connected")` | No |
| `#reconnect!(grant, user)` | | self | — | lock; replace credentials; status connected; clear failures; security event | Yes |
| `#pause!(user)` / `#resume!(user)` | | bool | — | conditional update | Yes |
| `#disconnect!(user)` | | self | — | `provider.revoke` (rescued, logged); update credentials nil, status, by/at; security event | Yes |
| `#mark_needs_reconnect!(reason)` | String | bool (transitioned) | — | conditional update from connected/sync_failing; notifier if true | Yes |
| `#mark_sync_failing!` | | bool | — | conditional update from connected where `first_failed_at < 24h ago`; notifier if true | Yes |
| `#record_success!` | | — | — | `last_success_at`, clear failure fields; sync_failing→connected conditional | Yes |
| `#record_failure!(reason)` | | — | — | `first_failed_at ||= now`, `last_error` | Yes |
| `#access_token!` | | String | `Refused` | may refresh under `with_lock` | Yes |
| `#claim_pass!` / `#release_pass!` | | bool / — | — | conditional update / `sync_started_at = nil` | Yes |
| `#deliverable?`, `#subscribed_to?(key)`, `#provider` | | | `Unknown` for `provider` if the registry lost a key | — | Yes |

**`IntegrationSyncRun`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#start!(job_id)` | | bool | — | `where(id:, status: "queued").or(status: "running", job_id:)` → running, attempts+1, started_at | Yes |
| `#succeed!(counts = {})` | | — | `ReadOnlyRecord` if terminal | status succeeded, counts, finished_at | Yes (no-op when terminal) |
| `#fail!(message, detail = nil)` | | — | ″ | status failed, truncate 255 | Yes |
| `#skip!(reason)` | | — | ″ | status skipped | Yes |
| `.enqueue_stale!` | | count | — | `perform_later` for queued > 10 min | Yes |

**`IntegrationEventPublisher`** (Service): `.call(key, record)` → Integer (runs written), raises
nothing (rescues, logs, reports), writes runs and enqueues. Idempotent per transition only, and
called once per commit by the observer.

**`IntegrationRecordLink`** (Model): see design card ⑦. `.link!` raises `Conflict` on either
unique violation (`ActiveRecord::RecordNotUnique` rescued and re-raised as `Conflict`).

**`SlackProvider`** (Service): implements the contract in design card ①. `deliver_event` and
`test_message` return `true` or raise `Refused`/`Transient`/`Rejected` (non-auth 4xx).

**Reviewer checks**
- [ ] Every raised error is handled by a caller or listed in Error Mapping
- [ ] Anything a retry can repeat is idempotent

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `IntegrationConnectionsController#index` | — | `index?` (on class): company admin and (`enable_integrations` or a market data flag); connections and catalogue rendered only with `enable_integrations` | HTML | 403 / redirect with access denied |
| `#show` | `id` | `show?` | HTML | 404 via scope |
| `#activity` | `id`, `page` | `show?` | turbo frame | 404 |
| `#update` | `integration_connection: { subscribed_events: [] }` | `update?` | stream: Events frame + flash "Events saved" | 422 frame |
| `#pause` / `#resume` | `id` | `pause?` / `resume?` | stream: row or header + banner + stats | 404 / 403 |
| `#destroy` | `id` | `destroy?` | stream or redirect to index, flash | 404 / 403 |
| `#investor_details` | `integration_connection: { include_investor_details: "0"/"1" }` (cast to boolean; the who/when keys are set by code) | `configure_investor_details?` (company admin, `support_user_id.blank?`, Slack connection) | stream: Events frame + flash | 403 with the support message (X17) |
| `#test_message` | `id` | `test_message?` (also deliverable + push_events) | stream flash "Test message sent" or the refusal message | 403 when not deliverable (E33) |
| `#sync_now` | `id` | `sync_now?` (also `pull`) | stream flash "Sync started" | 403 |
| `IntegrationOauthController#start` | `provider`, `connection_id` | `connect?` (new record built with entity) or `reconnect?` (scoped record) | 303 to `authorize_url` (`allow_other_host: true`, host checked against `provider.authorize_host`) | redirect back with the support message (X6), or 404 (X7) |
| `#callback` | `provider`, `code`, `state`, `error` | `connect?` / `reconnect?` after `consume` | redirect to the connection with "… connected to #…" | redirect to the index with the matching message (E1–E4, X1) |

- `test_message` runs inline. It creates a run, calls `IntegrationDeliveryJob.perform_now(run.id)`
  with a client timeout of 10 s, then renders the run's outcome. `perform_now` raises on
  `Transient`, which the controller rescues and reports as "Slack was unavailable. Try again
  shortly."

**Reviewer checks**
- [ ] No action without `authorize` / `policy_scope`
- [ ] Permitted params can't set `entity_id`, `user_id` or other ownership fields
- [ ] Actions that change one row or card answer `format.turbo_stream` with an HTML redirect fallback
- [ ] Every page action sets `@bread_crumbs`; the activity frame renders only its frame for `turbo_frame_request?`

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| Index page | `policy_scope(IntegrationConnection).includes(:connected_by).order(:provider, :name)` | `[entity_id, status]` | ≤ 20 | includes |
| Built-in feeds | `MarketDataSetting.find_by(entity_id:, fund_id: nil)`; `MarketDataRun.where(entity_id:, kind: kinds).group(:kind, :provider).maximum(:id)`; `MarketDataRun.where(id: ids).select(:id, :kind, :provider, :run_date, :status, :loaded_count, :missing)` | `[entity_id, fund_id]` unique; `idx_market_data_runs_unique` (entity_id prefix) | ≤ 6 | 3 queries total |
| Activity | `connection.integration_sync_runs.order(id: :desc)` paged 25 (pagy) | `[integration_connection_id, id]` | 25 | none needed (payload holds names) |
| Publisher | `IntegrationConnection.where(entity_id:, status: %w[connected sync_failing paused]).select(:id, :provider, :status, :subscribed_events)` | `[entity_id, status]` | ≤ 20 | filter `subscribed_to?` in Ruby |
| Slack investor details | `connection.entity.capital_remittances.includes(:investor).select(:id, :investor_id, :collected_amount_cents, …).find_by(id: payload.trigger.id)` | PK | 1 | `includes(:investor)`, only when the opt-in is on |
| Payload, remittance | `CapitalRemittance.where(capital_call_id:).group(:status).count` → paid, total | `capital_call_id` | 1 grouped query | replaces 2 counts |
| Sweep, stale | `IntegrationSyncRun.where(status: "queued").where("queued_at < ?", 10.min.ago).select(:id).find_each` | `[status, queued_at]` | usually 0 | `find_each` |
| Sweep, due | `IntegrationConnection.where(status: %w[connected sync_failing], provider: pull_keys)` then `due?` in Ruby | `[status, provider]` | small | `find_each` |
| Sweep, failing | `where(status: "connected").where("first_failed_at < ?", 24.h.ago)` | `[status, provider]` (status prefix) | small | `find_each` |
| Links | `where(integration_connection_id:, local_type:, local_id:, external_type:)` | unique A | 1 | — |

**Reviewer checks**
- [ ] Every query is scoped by `entity_id` or by a connection already loaded through the entity
- [ ] No N+1 on list pages. No unbounded loads (use `find_each` / `in_batches`)
- [ ] Every page / frame / job from design.md's **Query budget** has its preloads named here
- [ ] The phase's features run clean under Prosopite for this change's code

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Event stash/publish | none (after_commit) | — | firing on rollback; double fire across saves | per-instance `@integration_pending_events` (Set) cleared on commit/rollback |
| Delivery start | single UPDATE | conditional | double enqueue delivering twice (E19) | `status = queued` or own `job_id` |
| Health transition | single UPDATE | conditional | two alerts (E6) | from-states |
| Token refresh | `with_lock` | row | two refreshes rotating the refresh token | re-check `token_expires_at` inside the lock |
| Pass claim | single UPDATE | conditional | parallel passes (E15) | `sync_started_at` |
| Link create | insert | unique indexes | duplicate twins (X10) | unique A / B |
| Disconnect | revoke HTTP, **then** UPDATE | — | — | status already disconnected → no-op |

- Observer attach: `IntegrationEventObserver.attach!` guards with a class-level
  `@integration_observer_attached` flag per model, so `to_prepare` reloads in development don't
  stack callbacks.

**Reviewer checks**
- [ ] No external HTTP call or email inside a transaction
- [ ] Lock order is consistent everywhere two rows are locked (only one row is ever locked)

---

## Background Jobs

| Job | Queue | Trigger | Retry / backoff | Discard on | Concurrency guard | Timeout |
|---|---|---|---|---|---|---|
| `IntegrationDeliveryJob` | `:low` | publisher, test, sweep | `retry_on Transient, attempts: 6, wait: ->(n) { [1,2,5,10,15][n-1].minutes }`, overridden by `retry_after` when larger; after the last attempt: `fail!` + `record_failure!` | `ActiveRecord::RecordNotFound`; `Refused` handled (no retry) | `start!` conditional | HTTP 5 s open / 10 s read |
| `IntegrationPassJob` | `:low` | sweep, Sync now | same | same | `claim_pass!` | provider-defined; pass ≤ 30 min |
| `IntegrationSweepJob` | `:low` | sidekiq-cron `*/5 * * * *` (UTC, both regions) | none | — | none needed (all steps idempotent) | — |

**Reviewer checks**
- [ ] A job that runs twice, or out of order, is harmless
- [ ] The cron entry is registered in `config/initializers/sidekiq.rb` beside the existing cron hash, non-local envs only

---

## External Integrations

| Call | Method + path | Auth | Timeouts | Rate limit handling | Error → exception |
|---|---|---|---|---|---|
| Authorize | `GET https://slack.com/oauth/v2/authorize?client_id&scope=incoming-webhook&redirect_uri&state` | — (browser) | — | — | `error=access_denied` → cancelled |
| Exchange | `POST https://slack.com/api/oauth.v2.access` (form: code, redirect_uri; basic auth client id/secret) | client credentials | 5 / 10 s | 429 → `Transient` | `ok:false` → `Refused(error)` |
| Revoke | `POST https://slack.com/api/auth.revoke` | Bearer `access_token` | 5 / 10 s | — | any error → logged, swallowed by `disconnect!` |
| Post | `POST <incoming_webhook.url>` JSON `{text, blocks}` | URL is the secret | 5 / 10 s | 429 + `Retry-After` → `Transient(retry_after:)` | 403/404/410 → `Refused`; other 4xx → `Rejected`; 5xx/timeouts → `Transient` |

- The webhook URL host must equal `hooks.slack.com` (validated when the grant is saved), so a
  stored URL can't be pointed elsewhere.
- Faraday logging is off for these clients. Errors log the status and Slack's error code only.

**Reviewer checks**
- [ ] Secrets never logged, and request/response logging is off
- [ ] Every non-2xx status maps to a named exception

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `IntegrationProviders::Unknown` | ①, controllers | `rescue_from` → 404 | not found | info |
| `IntegrationOauthState::Invalid` | ② | callback | "That connection link has expired or isn't yours…" | info with user id |
| `IntegrationProvider::Refused` (exchange) | ⑥ | callback | "Slack didn't accept the sign-in…" | warn with Slack error code |
| `Refused` (delivery/pass) | ⑥ | delivery/pass job | run Failed "Slack refused CapHive's access"; Needs reconnecting | warn; notifier once |
| `Transient` | ⑥ | `retry_on`; exhaustion handler | run Failed "Slack was unavailable" after ≈33 min | warn per attempt |
| `IntegrationProvider::Rejected` | ⑥ | delivery job | run Failed "Slack rejected the message" | error + ExceptionNotifier (our bug) |
| `IntegrationRecordLink::Conflict` | ⑦ | connector pass | counted failed, Detail names the external id | info |
| any error in publisher | ④ | publisher `rescue => e` → `Rails.logger.error` + `ExceptionNotifier.notify_exception` | nothing (business action succeeds) | error |
| `Redis::BaseError` / enqueue error | publisher | rescued | run stays Queued | warn |

**Reviewer checks**
- [ ] No bare `rescue => e` that swallows silently. The publisher's rescue reports.
- [ ] Log lines carry `entity_id`, `integration_connection_id`, `run_id`, provider error code

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | `IntegrationConnectionPolicy` per action; `Scope` = `where(entity_id: user.entity_id)`; flag + company_admin in every predicate |
| Tenant isolation | `entity_id` `attr_readonly` on all three models; owner must belong to `entity_id` (validation); jobs reload through the run's connection and compare `entity_id`s |
| Secrets | `encrypts :credentials`; never rendered (no attribute in views/JSON); `audited except: [:credentials]`; filter_parameters; DevPiiScrubber |
| Input / output sanitisation | ERB escaping; Slack `rich_text` literals + escaped fallback |
| Mass assignment | only `subscribed_events: []` |

**Reviewer checks**
- [ ] A user from another entity cannot reach any record through any route, job or MCP tool (no MCP surface added)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | `credentials.integrations.slack.client_id`, `.client_secret`, per region credentials file; IN and US separate apps |
| Feature flag | `EntityEnabled#permissions` `enable_integrations`, appended after `enable_fund_ledger` |
| Cron / schedules | `integration_sweep` `*/5 * * * *` in `config/initializers/sidekiq.rb` |
| Deploy order | migration → code (flag off everywhere) → credentials → switch on demo firms |
| Rollback | untick the flag (everything stops; jobs skip); code rollback leaves three unused tables |

**Reviewer checks**
- [ ] Safe to deploy with the feature unused, and safe to roll back

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/integrations/connections.feature` | `SlackStubs.oauth_access`, `.revoke`, `.webhook(status:, body:)` | `:integration_connection` (traits `:slack`, `:needs_reconnect`, `:paused`, `:disconnected`), `:integration_sync_run` | `Given Alpha's Slack connection …`, `When I complete Slack sign-in for #channel`, `Then the connection is "…"`, `Then {name} gets {n} integration alert(s)` |
| `features/integrations/sync_runs.feature` | `@integrations_test_fetcher` registers `TestFetcherProvider` (scripted responses) | `:integration_record_link` | `Given the test fetcher returns …`, `When the sweep runs at …` (Timecop), `Then a pass entry …` |
| `features/integrations/events.feature` | Slack webhook stub; `ActiveJob` test adapter performing enqueued jobs | existing fund/call/remittance factories | `When Raj approves …`, `Then {n} deliveries …`, `Given enqueueing fails` |
| `features/integrations/slack.feature` | webhook stubs with sequences (429 then 200) | — | `Then Slack receives text "…"` |
| `features/security/integrations_access.feature` | — | — | reuse `tenant_isolation_batch1` steps |

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `IntegrationProviders` | registry service | integrations | `fetch`, `all`, `available_for` | `SecurityEventCatalogue` (frozen hash) |
| `IntegrationProvider` / `SlackProvider` | service (adapter) | integrations | contract (design ①) | `ZohoSignClient` |
| `IntegrationOauthState` | service | integrations | `issue`, `consume` | Rails message verifier usage elsewhere |
| `IntegrationConnection` | model | integrations | transitions | `ZohoSignConnection` |
| `IntegrationSyncRun`, `IntegrationRecordLink` | model | integrations | design ⑤⑦ | `ImportUpload` status pattern |
| `IntegrationEventObserver`, `IntegrationEventPublisher`, `IntegrationEventPayload` | service | integrations | `attach!`, `.call` | `config/initializers/noticed.rb` injection |
| 3 jobs | job | integrations | `perform` | `ApplicationJob` |
| `IntegrationConnectionPolicy` | policy | integrations | predicates | `ApiTokenPolicy` |
| `IntegrationConnectionNotifier` | notifier | integrations | — | `ZohoSignConnectionNotifier` |
| 2 controllers | controller | integrations | routes above | `ZohoSignConnectionsController` |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| index | `index?` | `policy_scope` | — | scope | X3, X4 |
| show / activity | `show?` | `policy_scope(...).find` | — | scope → 404 | X5 |
| update | `update?` | scope | `subscribed_events: []` | scope | E29 |
| pause / resume / destroy | ″ | scope | — | scope | X4, X5, E11 |
| test_message / sync_now | ″ | scope | — | scope | E33 |
| oauth start | `connect?` / `reconnect?` | new record with `current_user.entity` / scope | `provider`, `connection_id` | connection via scope | X6, X7 |
| oauth callback | ″ after `consume` | state's ids compared with `current_user` | `code`, `state`, `error` | state user/entity = current | E2–E4 |
| delivery / pass jobs | n/a (system) | `IntegrationSyncRun.find` → connection → entity, flag re-checked | ids only | run.entity_id == connection.entity_id | E12, X13 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 15 Hosts and URLs | `Entity#safe_sub_domain` for links and `redirect_uri`; webhook host allowlist `hooks.slack.com` | `IntegrationEventPayload`, `SlackProvider` | H2, H14 |
| 16 Enforce at the endpoint | policy + deliverable/capability checks in `test_message` / `sync_now` / `start` | controllers | E9, E33, X6 |
| 17 Impersonation | `user.support_user_id.blank?` in `connect?` / `reconnect?` / `configure_investor_details?` | policy | X6, E11, X17 |
| 20 Security events | `SecurityEvents.record("integration.connected" / "integration.reconnected" / "integration.disconnected" / "integration.investor_details_on" / "integration.investor_details_off", …)` + catalogue entries | `IntegrationConnection`, controller | H2, H5, H6, E36, E37 |
| 21 PII and secrets | `filter_parameters += [/credentials/i, /webhook_url/i]`, callback `code`/`state` filtered; `DevPiiScrubber` nulls `integration_connections.credentials` | initializers, scrubber | E30 |
| 22 Emails that carry access | alert links to the sign-in-protected page only | `EntityMailer` | X2 |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | publisher uses one loaded `select`; no relation predicates |
| Dedup in SQL, batch bulk operations | Applies | sweep `find_each`; grouped count |
| Select only needed columns for `account_entries`; no speculative `includes` | N/A | no large tables touched |
| Screen dates via `l(...)`; emails `Mon dd, yyyy`; no human `strftime` | Applies | views `l(...)`; mailer views via `EmailDateLocalization`; Slack + bell `I18n.l(…, format: :email, locale: :en)` |
| Date inputs `f.date_field` / JS dates via `locale_date_format.js` | N/A | no date inputs |
| Every query entity-scoped; Pundit on every action | Applies | Security Detail |
| MCP ontology | N/A | no MCP tools added |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | tasks |
| rubocop clean incl. `IRM/RelationBlankPresent` | Applies | each phase |
| No query inside a row loop; Prosopite clean | Applies | query budget |
| Screens copy reference screens; FormCard; mw-100; lazy pills; tooltips; no new CSS; `.ios-toggle`; "Immediate Actions" modal | Applies | design Screen standards |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
