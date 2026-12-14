# Plaid fund bank feed — Low-Level Design

> Additive to [design.md](design.md). IDs refer to [business-rules.md](business-rules.md).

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

## Review Summary

- New pack folder `app/packs/integrations/plaid/` (provider, client, sync, verifier, two controllers, mock, view, JS).
- New table `bank_feed_deposits` + `BankFeedDeposit`, `BankFeedReconcile`, `PlaidNarrationParser` in
  `funds/capital_remittances`.
- Modified: `RemittanceReconciliationAgent` (feed input, guard, fingerprint, source), `SupportAgentJob` (+`bank_feed`),
  `SupportAgentsController#run` (+`bank_feed`), `_remittance_run_modal`, `_reconciliation_frame`, results panel (source
  line), `IntegrationProvider` (+`link_sign_in?`), `IntegrationSimulation` (link path, fund owner), `IntegrationProviders`,
  `IntegrationMockApis`, `IntegrationConnectionPolicy` (+`connect_bank_feed?`), `IntegrationConnectionNotifier` (+2 kinds),
  `IntegrationMailer` (+2 emails), `Entity` flag, `IntegrationAbout`, `IntegrationLiveCheck::CREDENTIALS`,
  `IntegrationContractChecks::CLIENTS`, `filter_parameter_logging`, `DevPiiScrubber`.

**Reviewer checks**
- [ ] No change to `capital_remittance_payments` or any existing table's columns.
- [ ] `funds/*` code never references an `integrations/*` constant except in views guarded by `defined?`.

## File Map

| File | New / Mod | Purpose |
|---|---|---|
| `db/migrate/2026120910xxxx_create_bank_feed_deposits.rb` | New | table |
| `app/packs/funds/capital_remittances/models/bank_feed_deposit.rb` | New | model, `window_for`, `reference_no`, `to_deposit_hash` |
| `app/packs/funds/capital_remittances/services/bank_feed_reconcile.rb` | New | open calls → `SupportAgentJob` |
| `app/packs/funds/capital_remittances/services/bank_deposit_narration_parser/plaid_narration_parser.rb` | New | institution → parser; counterparty fallback |
| `app/packs/funds/capital_remittances/services/remittance_reconciliation_agent.rb` | Mod | feed path, guard, fingerprint, source |
| `app/packs/ai/support_agents/jobs/support_agent_job.rb` | Mod | `bank_feed:` kwarg passthrough |
| `app/packs/ai/support_agents/controllers/support_agents_controller.rb` | Mod | `source=bank_feed` |
| `app/packs/ai/support_agents/views/support_agents/_remittance_run_modal.html.erb` | Mod | source choice |
| `app/packs/funds/capital_calls/views/capital_calls/_reconciliation_frame.html.erb` | Mod | render card |
| `app/packs/funds/capital_calls/views/capital_calls/_capital_remittance_reconciliation_panel.html.erb` | Mod | Source line |
| `app/packs/integrations/plaid/services/plaid_provider.rb` | New | connector |
| `app/packs/integrations/plaid/services/plaid_client.rb` | New | HTTP |
| `app/packs/integrations/plaid/services/plaid_feed_sync.rb` | New | the pass |
| `app/packs/integrations/plaid/services/plaid_webhook_verifier.rb` | New | JWT |
| `app/packs/integrations/plaid/controllers/plaid_connections_controller.rb` | New | link token, create, simulated link page |
| `app/packs/integrations/plaid/controllers/plaid_webhooks_controller.rb` | New | webhook |
| `app/packs/integrations/plaid/views/plaid/_bank_feed_card.html.erb` | New | card |
| `app/packs/integrations/plaid/views/plaid_connections/simulated_link.html.erb` | New | simulated popup page |
| `app/javascript/controllers/plaid_link_controller.js` | New | Link |
| `app/packs/integrations/plaid/simulator/{plaid_mock_api.rb,schema.yml,seed.yml,contracts.yml}` | New | mock |
| `config/routes/integrations.rb` | Mod | 4 routes |
| `app/packs/integrations/connections/**` (provider base, providers, mock apis, simulation, policy, notifier, about, live check, contract checks) | Mod | registration |
| `app/packs/integrations/connections/views/integration_mailer/{consent_expiring,deposit_withdrawn}.html.erb` | New | emails |
| `app/packs/core/entities/models/concerns/entity_enabled.rb` | Mod | `plaid` flag appended |
| `config/initializers/filter_parameter_logging.rb` | Mod | `public_token`, `access_token` |
| `app/packs/core/base/services/dev_pii_scrubber.rb` | Mod | deposits' description, counterparty |
| `features/integrations/plaid_connect.feature`, `plaid_feed.feature`, `features/funds/capital_call_bank_feed_reconciliation.feature`, `features/security/plaid_bank_feed_security.feature`, `features/step_definitions/integrations/plaid_steps.rb` | New | tests |
| `docs/modules/integrations/live_testing/plaid.md`, README rows, user guide section | New/Mod | docs |
| `post_deploy_steps/plaid-bank-feed.md` | New | deploy |

**Reviewer checks**
- [ ] Every new file has a header comment naming the change and its IDs.

## Schema Detail

| Column | Type | Null | Default | Note |
|---|---|---|---|---|
| entity_id | bigint | no | — | `attr_readonly` |
| fund_id | bigint | no | — | |
| integration_connection_id | bigint | no | — | |
| transaction_id | string(100) | no | — | Plaid `transaction_id` |
| account_id | string(100) | yes | | |
| account_mask | string(10) | yes | | |
| date | date | no | | Plaid `date` (posted) |
| amount_cents | decimal(20,2) | no | | `-amount * 100` |
| currency | string(5) | yes | | `iso_currency_code` |
| description | string(1000) | yes | | `original_description || name` |
| counterparty_name | string(255) | yes | | first counterparty name |
| withdrawn_at | datetime | yes | | |
| created_at / updated_at | datetime | no | | |

Indexes: `idx_bank_feed_deposits_conn_txn` unique (integration_connection_id, transaction_id) ·
`index_bank_feed_deposits_on_fund_id_and_date` · `index_bank_feed_deposits_on_entity_id`. No foreign keys (app convention for new integration tables? — follows `integration_sync_runs`: none).

**Reviewer checks**
- [ ] Migration also edited into `db/schema.rb` and `db/schema_test.rb` by hand (local migrate drift rule).

## Method Contracts

| Method | Signature | Returns | Raises |
|---|---|---|---|
| `PlaidProvider.fund_owner?` | `(fund)` | `fund.currency == "USD"` | — |
| `PlaidProvider#connect!` | `(fund:, public_token:, user:, simulated: false)` | `IntegrationConnection` | `IntegrationOrganisationChoice::Taken`, `IntegrationProvider::Rejected` |
| `PlaidProvider#reconnect_with!` | `(connection, user:)` | connection | `Refused` |
| `PlaidProvider#sync_pass` | `(connection, run)` | `{read:, written:, skipped:, failed:, detail:}` | framework errors |
| `PlaidClient#transactions_sync` | `(access_token:, cursor:)` | parsed JSON hash | `Refused/Transient/Rejected`, `PlaidClient::Mutation` |
| `PlaidFeedSync#call` | `()` | counts | — |
| `PlaidWebhookVerifier.verify!` | `(raw_body:, jwt:, connection:)` | true | `IntegrationProvider::InboundInvalid` |
| `BankFeedDeposit.window_for` | `(capital_call)` | relation (agent columns) | — |
| `BankFeedDeposit#reference_no` | `()` | `"PLD-" + sha256(transaction_id)[0,32]` | — |
| `BankFeedDeposit#to_deposit_hash` | `(label)` | agent deposit hash | — |
| `BankFeedReconcile.enqueue` | `(fund, connection = nil, user: nil)` | count of jobs | — |
| `BankFeedReconcile.open_calls` | `(fund)` | relation | — |
| `PlaidNarrationParser.parse` | `(text, institution_name:, counterparty:)` | `BankDepositNarrationParser::Result` | never |

**Reviewer checks**
- [ ] `reference_no` length is 36 for every input.
- [ ] `parse` is total (never nil).

## Controllers, Params and Responses

| Route | Action | Params permitted | Auth | Response |
|---|---|---|---|---|
| `POST /integrations/plaid/link_token` | `PlaidConnectionsController#link_token` | `fund_id`, `connection_id` | `connect_bank_feed?` / `reconnect?` | JSON `{link_token}`; 403 JSON `{error}` |
| `GET /integrations/plaid/simulated_link` | `#simulated_link` | `fund_id`, `connection_id`, `capital_call_id` | simulator policy `simulate?` + same fund check | HTML page (institution, accounts, Approve/Cancel) |
| `POST /integrations/plaid` | `#create` | `fund_id`, `public_token`, `connection_id`, `simulated`, `account_ids[]`, `capital_call_id`, `cancelled` | `connect_bank_feed?` / `reconnect?` (simulated: `simulate?`) | redirect to call (tab reconciliation) or Integrations with flash |
| `POST /integrations/plaid/webhook` | `PlaidWebhooksController#create` | raw body | JWT | 202 / 200 / 401 / 400 / 409 / 429 |

**Reviewer checks**
- [ ] `entity_id`, `owner_*`, `status` never read from params.

## Queries and Indexes

| Query | Shape | Index |
|---|---|---|
| connection by item | `IntegrationConnection.where(provider: "plaid", inbound_account_key: item_id).not_disconnected.first` | `idx_integration_connections_on_inbound_key` |
| existing ids per page | `BankFeedDeposit.where(integration_connection_id:, transaction_id: ids).pluck(:transaction_id, :amount_cents, :date, :description, :withdrawn_at)` | unique |
| window | `where(fund_id:, withdrawn_at: nil, date: from..).order(:date, :id).select(cols)` | fund_id+date |
| open calls | one query with subselect | `capital_remittances.capital_call_id` |
| recorded check for removed | `CapitalRemittancePayment.where(fund_id:, reference_no: refs).pluck(:reference_no, :id)` | `reference_no` index? (check; else fund_id) |

**Reviewer checks**
- [ ] No per-transaction query inside the page loop.

## Transactions, Locking and Concurrency

- Pass single-flight via `claim_pass!` (framework).
- Per pass: one `BankFeedDeposit.transaction` with upserts, withdraw/delete, and `connection.update_columns(settings: …cursor)`.
- Connect: `IntegrationOrganisationChoice.connect!` locks the firm row.
- Webhook burst: `IntegrationPush.nudge!` row lock.

**Reviewer checks**
- [ ] Cursor never saved outside the rows' transaction.

## Background Jobs

| Job | Queue | Args | Idempotent by | Retry |
|---|---|---|---|---|
| `IntegrationPassJob` (existing) | low | connection id, trigger | unique index + cursor | framework waits |
| `SupportAgentJob` (existing, +kwarg) | existing | support_agent_id, target, `bank_feed: true` | payment `reference_no` | existing |

## External Integrations

| Plaid endpoint | Used by | Body keys | Response keys read |
|---|---|---|---|
| `/link/token/create` | link_token | client_id, secret, client_name "CapHive", user.client_user_id, products [transactions], country_codes [US], language en, webhook, transactions.days_requested 90, access_token (update) | link_token |
| `/sandbox/public_token/create` | simulated connect | institution_id, initial_products, options.webhook | public_token |
| `/item/public_token/exchange` | connect | public_token | access_token, item_id |
| `/accounts/get` | connect | access_token | accounts[].{account_id, mask, name, subtype, type}, item.institution_id |
| `/item/get` | pass, reconnect | access_token | item.{item_id, institution_id, consent_expiration_time}, status? |
| `/transactions/sync` | pass | access_token, cursor, count 500, options.include_original_description true | added, modified, removed[].transaction_id, next_cursor, has_more |
| `/item/remove` | disconnect | access_token | — |
| `/webhook_verification_key/get` | webhook | key_id | key (JWK) |

Hosts: `production.plaid.com`, `sandbox.plaid.com`; simulated `plaid.simulated.caphive.test`. Timeouts open 5 s, read 30 s.

## Error Mapping and Logging

| Plaid | Class |
|---|---|
| `ITEM_LOGIN_REQUIRED`, `ITEM_NOT_FOUND`, `ACCESS_NOT_GRANTED`, `INVALID_ACCESS_TOKEN`, `USER_PERMISSION_REVOKED`, `NO_ACCOUNTS`, `ITEM_LOCKED` | `Refused` |
| 429, `RATE_LIMIT_EXCEEDED`, `INSTITUTION_DOWN`, `INSTITUTION_NOT_RESPONDING`, `INSTITUTION_NO_LONGER_SUPPORTED`? (no — Refused), `PRODUCT_NOT_READY`, `INTERNAL_SERVER_ERROR`, 5xx, Faraday errors | `Transient` |
| `TRANSACTIONS_SYNC_MUTATION_DURING_PAGINATION` | `PlaidClient::Mutation` |
| `INVALID_PUBLIC_TOKEN` and others | `Rejected` (plain "Plaid couldn't finish connecting. Try again." at connect) |

Logs: `[plaid]` prefix, connection id, error code only — never tokens or bodies.

## Security Review

See [Security Detail](#security-detail).

## Configuration and Rollout

| Key | Where | Example |
|---|---|---|
| `integrations.plaid.client_id` | credentials per env | — |
| `integrations.plaid.secret` | credentials per env | — |
| `integrations.plaid.environment` | credentials | `production` / `sandbox` |
| Flag | `Entity.enabled_integrations` bit 15 `plaid` | off |

## Test Plumbing

- Simulated connection via the card's "Try a simulated bank" (real UI) → `simulated_link` page.
- Mock deposits written with `IntegrationSimulatedRecord.write!(connection, "Transaction", …)` in Given steps.
- Faults via `IntegrationSimulatorFault.set!` (existing) plus a Plaid error code field.
- Webhook messages signed with the mock's EC key (`PlaidMockApi.signing_key`) and POSTed with Rack::Test-free `Net::HTTP` to the Capybara server (an external system call).
- Jobs: Sidekiq inline in features (existing setup); confirm.

## Pattern Conformance

| Pattern | Conforms | Note |
|---|---|---|
| Packwerk | yes | funds never references plaid classes |
| Thin controllers | yes | |
| Reuse | yes | framework + agent |

## Security Detail

| Action / job | Policy method | Loaded through | Permitted params | Scenario |
|---|---|---|---|---|
| link_token | `IntegrationConnectionPolicy#connect_bank_feed?` (fund) / `#reconnect?` (connection) | `policy_scope(Fund)`; `policy_scope(IntegrationConnection).where(provider: "plaid")` | fund_id, connection_id | X1, X2, S1, S4 |
| simulated_link | `IntegrationSimulatorPolicy#simulate?` + `connect_bank_feed?` minus support rule | same | fund_id, connection_id, capital_call_id | H1 |
| create | as link_token | same | as above | H1, E4, S1, S3 |
| webhook | none (sessionless; JWT) | connection by item | raw body | X6–X8 |
| pass / reconcile | job re-reads connection, entity flags | ids | — | E24 |

Items 13–24: 13 N/A · 14 N/A · 15 Plaid hosts constant in `PlaidClient::HOSTS` · 16 policy at endpoints · 17 `connect?`
support rule · 18 existing auto-apply · 19 N/A · 20 existing integration.* events · 21 `filter_parameters` +
`DevPiiScrubber` + `encrypts :credentials` · 22 links need sign-in · 23 Plaid script unpinned (documented), card
text escaped · 24 JWT always on.

## Project Rules Checklist

| Rule | Applies | How |
|---|---|---|
| No `blank?/present?` on relations | Applies | `exists?` / `none?` |
| Dedup in SQL | Applies | `distinct.pluck` with `unscope(:order)` |
| Batch bulk ops | Applies | `upsert_all` per page |
| Select needed columns | Applies | window select |
| Dates: `l(...)` on screens; `I18n.l(format: :email, locale: :en)` in notifier text | Applies | card, source line, emails |
| MCP ontology | N/A | no MCP tool |
| IRM cops | Applies | rubocop clean |

## Sign-off

| Reviewer | Date | Decision |
|---|---|---|
| (self-review, user away) | 2026-12-09 | approved to build per user instruction |
