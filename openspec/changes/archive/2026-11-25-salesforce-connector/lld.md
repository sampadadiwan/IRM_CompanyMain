# Salesforce Connector: Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companions:** [Design](design.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)
> **Depends on:** [`integration-connections` LLD](../integration-connections/lld.md), [`integration-simulated-systems` LLD](../integration-simulated-systems/lld.md).

> **Planning phase: no code changes.**

---

## Contents

- [Review Summary](#review-summary) · [File Map](#file-map) · [Schema Detail](#schema-detail) · [Method Contracts](#method-contracts) · [Controllers, Params and Responses](#controllers-params-and-responses) · [Queries and Indexes](#queries-and-indexes) · [Transactions, Locking and Concurrency](#transactions-locking-and-concurrency) · [Background Jobs](#background-jobs) · [External Integrations](#external-integrations) · [Error Mapping and Logging](#error-mapping-and-logging) · [Security Review](#security-review) · [Configuration and Rollout](#configuration-and-rollout) · [Test Plumbing](#test-plumbing) · [Pattern Conformance](#pattern-conformance) · [Security Detail](#security-detail) · [Project Rules Checklist](#project-rules-checklist) · [Sign-off](#sign-off)

---

## Review Summary

- **Session renewal under a row lock**, once per expiry (design D7). Check the "token changed since the call" short-circuit.
- **SOQL is built from constants and escaped literals only.** Check `SalesforceSoql.quote`.
- **Accept is one transaction** creating investor, commitment, links and item status, as the admin.
- **The pass claim** is M1's `claim_pass!`; the job releases it in `ensure`, retries re-claim.
- **The mock's SOQL parser** is a whitelist grammar; it never evaluates input.

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ⑤ | `app/packs/integrations/connections/jobs/integration_pass_job.rb` | New | claim, run `sync_pass`, retry, record |
| ⑤ | `app/packs/integrations/connections/jobs/integration_sweep_job.rb` | Modified | enqueue due passes |
| ⑤ | `app/packs/integrations/connections/controllers/integration_connections_controller.rb` | Modified | `#sync_now`, `#send_all`, Matches/Review tab actions |
| ② | `app/packs/integrations/connections/services/integration_matcher.rb` | New | suggest, confirm, search |
| ⑦ | `app/packs/integrations/connections/models/integration_review_item.rb` | New | upsert_from!, accept!, dismiss! |
| ⑦ | `app/packs/integrations/connections/services/integration_review_accept.rb` | New | investor + commitment + links |
| ⑦ | `app/packs/integrations/connections/controllers/integration_review_items_controller.rb` | New | accept, dismiss |
| ⑦ | `app/packs/integrations/connections/controllers/integration_matches_controller.rb` | New | suggest, confirm, pick, unmatch |
| ⑧ | `…/views/integration_connections/_matches.html.erb`, `_review.html.erb`, `_accept_form.html.erb` | New | tabs |
| ①③④⑥ | `app/packs/integrations/salesforce/services/salesforce_provider.rb`, `salesforce_client.rb`, `salesforce_session.rb`, `salesforce_commitment_rows.rb`, `salesforce_soql.rb` | New | connector |
| ⑧ | `app/packs/integrations/salesforce/simulator/{schema.yml,seed.yml,salesforce_mock_api.rb,soql_subset.rb}` | New | simulated org |
| ⑧ | `app/packs/integrations/salesforce/views/salesforce_simulator/_opportunity_tools.html.erb`, controller | New | Mark Closed Won |
| reg | `integration_providers.rb`, `integration_mock_apis.rb`, `integration_simulator_schema.rb` (id format `salesforce_id`) | Modified | registry |
| ⑧ | `integration_connection_notifier.rb` | Modified | kind `new_items` |
| showcase | `showcase_lp_pays_to_crm.rb`, `showcase_won_opportunity_to_draft_lp.rb`, seed (simulated Salesforce) | New / Modified | demos |
| db | `db/migrate/…_create_integration_review_items.rb`, schema files | New | table |
| test | `features/integrations/{pull_passes,crm_matching,salesforce,simulated_salesforce}.feature`, `features/security/integrations_salesforce.feature`, steps, `features/support/integrations/test_fetcher_provider.rb` | New | scenarios |
| docs | `docs/modules/integrations/salesforce_setup.md`, `post_deploy_steps/salesforce-connector.md` | New | ops |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here
- [ ] `config/application.rb` integrations view paths include `salesforce`

---

## Schema Detail

`integration_review_items` (new).

| Column | Type | Limit | Null | Default | Index / FK | Why |
|---|---|---|---|---|---|---|
| `entity_id` | bigint | — | no | — | FK, idx | tenant |
| `integration_connection_id` | bigint | — | no | — | FK | source |
| `external_type` | string | 40 | no | — | unique (conn, type, id) | `Opportunity` |
| `external_id` | string | 64 | no | — | same | `006…` |
| `status` | string | 10 | no | `pending` | (conn, status, id) | lifecycle |
| `fields` | json | — | no | `{}` | — | ≤ 4 KB, validated |
| `fingerprint` | string | 64 | yes | — | — | change detection |
| `changed_since_accept` | boolean | — | no | false | — | E14 |
| `record_type`/`record_id` | string 40 / bigint | — | yes | — | idx | accepted commitment |
| `reviewed_by_id` | bigint | — | yes | — | FK users | who |
| `reviewed_at` | datetime | — | yes | — | — | when |

**Migration safety:** new table; reversible; no backfill.

**Reviewer checks**
- [ ] `entity_id`, `integration_connection_id`, `external_type`, `external_id` are `attr_readonly`
- [ ] Both schema files updated

---

## Method Contracts

| Method | Args | Returns | Raises | Notes |
|---|---|---|---|---|
| `IntegrationPassJob#perform(connection_id, trigger, user_id)` | ids | — | — | lost claim → Skipped run |
| `IntegrationProvider#sync_pass(connection, run)` | | `{read:, written:, skipped:, failed:}` | `Refused`, `Transient` | connector code |
| `IntegrationMatcher.suggest(connection, investors)` | ≤ 100 per call | `[[investor_id, account_id, name]]` | `Transient` | unique names only |
| `IntegrationMatcher.confirm!(connection, user, pairs)` | `[[investor_id, account_id]]` | count | `Conflict` per pair (collected) | |
| `IntegrationMatcher.search(connection, q)` | ≤ 100 chars | `[[id, name]]` ≤ 20 | `Transient` | |
| `IntegrationReviewItem.upsert_from!(connection, type, id, fields)` | | `:new` / `:returned` / `:flagged` / `:unchanged` | — | fingerprint of `fields` |
| `IntegrationReviewAccept.call(item, user, params)` | permitted params | `Result(ok, record, errors)` | — | one transaction |
| `SalesforceSession.renew!(connection, failed_token)` | | access token | `Refused` | row lock |
| `SalesforceClient#query(soql)` | built SOQL | records (all pages ≤ 10) | per error map | |
| `SalesforceClient#upsert_commitments(rows)` | ≤ 200 | per-row results | per error map | composite, `allOrNone:false` |
| `SalesforceClient#describe(object)` | constant name | fields or nil (404) | | |
| `SalesforceCommitmentRows.for(connection, commitment_ids)` | | `[[commitment_id, row, fingerprint]]` | — | 3 queries |
| `SalesforceSoql.quote(value)` | string | `'…'` escaped | — | `\` and `'` |

**Reviewer checks**
- [ ] No method in ④ writes to the database except `SalesforceSession` (token) and limit info
- [ ] `sync_pass` never creates CapHive business records

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success | Failure |
|---|---|---|---|---|
| `IntegrationConnectionsController#sync_now` | — | `sync_now?` (update? && pull?) | stream flash "Sync started" | 403 |
| `#send_all` | — | `send_all?` (update? && push_events? && deliverable?) | "Sending all figures" | 403 |
| `IntegrationMatchesController#index` (tab) | `status`, `q`, `page` | `matches?` | frame | — |
| `#suggest` | — | `update?` | frame with suggestions | Transient → flash |
| `#confirm` | `pairs[][investor_id, account_id]` (≤ 100) | `update?` | stream rows | per-pair message |
| `#pick` | `investor_id`, `account_id` | `update?` | stream row | Conflict message |
| `#destroy` (unmatch) | — | `update?` | stream row | — |
| `IntegrationReviewItemsController#index` | `status`, `page` | `review?` | frame | — |
| `#accept` | `investor_id` or `investor_name`, `fund_id`, `amount`, `folio_id` | `update?` + model policies as the user | stream row | 422 with rule messages |
| `#dismiss` | — | `update?` | stream row | — |
| `SalesforceSimulatorController#mark_won` | `record_id` | `IntegrationSimulatorPolicy#simulate?` | redirect to console | 404 |

**Reviewer checks**
- [ ] Items and matches loaded through `policy_scope(IntegrationConnection)` → connection-scoped finds
- [ ] `amount` parsed as money in major units; `onboarding_completed` never permitted

---

## Queries and Indexes

| Where | Shape | Index | Rows | Batching |
|---|---|---|---|---|
| ② tab | links `where(conn, local_type: Investor, local_id: ids)` | local unique | 25 | one query |
| ③ | `CapitalCommitment.where(fund_id:, investor_id: matched_ids).pluck(...)` | `[fund_id]` | ≤ 600 | pluck |
| ③ | links `where(conn, local_type: CapitalCommitment, local_id: ids)` | local unique | ≤ 600 | one query |
| ⑥ | items `where(conn, external_type, external_id: ids)` | unique | ≤ 200 | one per page |
| ⑥ | links `where(conn, external_type: Opportunity, external_id: ids)` | external unique | ≤ 200 | one per page |
| sweep | `IntegrationConnection.where(status:, provider: pull providers).where(last_pass_started_at < …)` | `[status, provider]` | few | — |

**Reviewer checks**
- [ ] No per-row query in ③ or ⑥ (Prosopite clean)

---

## Transactions, Locking and Concurrency

| Operation | Scope | Lock | Race prevented | Idempotency |
|---|---|---|---|---|
| Pass | none (claim) | `claim_pass!` conditional update | two passes | cursor + item fingerprint |
| Renew | one statement | `connection.with_lock` | double renewal | token compare |
| Accept | one transaction | item `with_lock` | double accept | item status pending only |
| Push | none | — | — | upsert by external id |

**Reviewer checks**
- [ ] No HTTP inside the Accept transaction
- [ ] Item status re-checked inside the lock

---

## Background Jobs

| Job | Queue | Args | Retry | Idempotent by |
|---|---|---|---|---|
| `IntegrationPassJob` | low | connection_id, trigger, user_id | explicit: 1/2/5/10/15 min on `Transient` | claim + cursor |
| `IntegrationDeliveryJob` (M1) | low | run_id | M1 | upsert |
| `IntegrationSweepJob` (M1) | low | — | none | due check |

**Reviewer checks**
- [ ] Jobs reload the connection and re-check the flag and status before calling Salesforce

---

## External Integrations

| Call | Method + path | Auth | Timeouts | Errors |
|---|---|---|---|---|
| Authorize | `GET https://login.salesforce.com/services/oauth2/authorize?response_type=code&client_id&redirect_uri&state&scope=api%20refresh_token` | — | — | `access_denied` → cancelled |
| Token | `POST /services/oauth2/token` (`authorization_code` / `refresh_token`) | client id/secret | 5 / 10 s | `invalid_grant` → Refused |
| Revoke | `POST /services/oauth2/revoke` | token | 5 / 10 s | swallowed |
| Query | `GET {instance}/services/data/v62.0/query?q=` (+ `nextRecordsUrl`) | Bearer | 5 / 20 s | design ④ table |
| Describe | `GET …/sobjects/CapHive_Commitment__c/describe` | Bearer | 5 / 20 s | 404 → not installed |
| Upsert | `PATCH …/composite/sobjects/CapHive_Commitment__c/CapHive_Id__c` | Bearer | 5 / 20 s | per-row `errors[]` |

- `Sforce-Limit-Info: api-usage=N/M` parsed on every response.

**Reviewer checks**
- [ ] Tokens, codes and bodies never logged
- [ ] `instance_url` host allowlisted before storing

---

## Error Mapping and Logging

| Exception / answer | Raised in | Handled by | User sees | Logged |
|---|---|---|---|---|
| 401 after renewal / `invalid_grant` | ④① | jobs | "Salesforce refused CapHive's access"; Needs reconnecting | info |
| 403 `REQUEST_LIMIT_EXCEEDED`, 5xx | ④ | jobs | retried; then "Salesforce was unavailable" | warn |
| `INVALID_FIELD` | ④ | jobs | "Salesforce rejected field X" | warn |
| `MALFORMED_QUERY` | ④ | jobs | "Salesforce rejected the query" | error |
| limit < 10% | ⑥ | pass | Skipped "Salesforce API limit low (N% left)" | info |
| Accept rule errors | ⑦ | controller | the rule's messages | — |

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | connection policy per action; Accept also `CapitalCommitmentPolicy#create?`/`InvestorPolicy#create?` as the admin |
| Tenant isolation | everything via the connection's entity; fund and investor ids checked in scope |
| Secrets | `integrations.salesforce.client_id/client_secret` per region; tokens in encrypted credentials |
| Sanitisation | SOQL quoting; names rendered escaped |
| Mass assignment | Accept permits five fields |

---

## Configuration and Rollout

| Item | Value |
|---|---|
| Credentials | `integrations.salesforce.client_id`, `client_secret` per region |
| Flag | `enable_integrations` (M1) |
| Cron | none new (M1 sweep adds due passes) |
| Deploy order | migration → code → connected app + credentials → setup guide to CS |
| Rollback | pause/disconnect connections; table harmless |

---

## Test Plumbing

| Feature file | Stubs / fixtures | New steps |
|---|---|---|
| `pull_passes.feature` | `@integrations` registers `TestFetcherProvider` | `the test fetcher returns …`, `the sweep runs at …` |
| `salesforce.feature` | simulated org; WebMock for `login.salesforce.com` token/authorize in H8, E17's renewal path uses the mock | `Salesforce has …`, `the CapHive commitment record for … shows …` |
| `crm_matching.feature` | simulated org | `I suggest matches`, `I accept the item …` |
| `simulated_salesforce.feature` | simulated org | console steps reused |

---

## Pattern Conformance

| Class | Pattern | Modelled on |
|---|---|---|
| `SalesforceProvider` | connector | `SlackProvider` |
| `SalesforceClient` | thin client on injected Faraday | `SlackClient` |
| `SalesforceMockApi` | Rack mock | `SlackMockApi` |
| `IntegrationPassJob` | job | `IntegrationDeliveryJob` |
| `IntegrationReviewAccept` | service `.call` | `IntegrationCaptureFiler` |

## Security Detail

| Action / job | Policy method | Loaded through | Params | Tenant checks | Scenario |
|---|---|---|---|---|---|
| accept | `IntegrationConnectionPolicy#update?` + model policies | `policy_scope(IntegrationConnection)` → `connection.integration_review_items.find` | five fields | fund/investor in `policy_scope` | X7, X8 |
| confirm/pick | `update?` | same | pairs | investor in scope | X8 |
| sync_now/send_all | `sync_now?` / `send_all?` | same | — | — | X8 |
| pass job | — | connection by id, re-check flag/status | — | entity of connection | E2, E8 |

| Item | Helper | File | Covered by |
|---|---|---|---|
| 15 Hosts | `SalesforceProvider::INSTANCE_HOST` regexp; `safe_sub_domain` for CapHive links | provider, rows | H8, H11 |
| 16 Endpoint | policy methods above | controllers | X8 |
| 20 Security events | M1 `integration.connected/reconnected/disconnected` | M1 | H8 |
| 21 PII | `DevPiiScrubber` `integration_review_items.fields` → `{}` | scrubber | — |
| 24 Inbound | N/A — pull only | — | — |

## Project Rules Checklist

| Rule | Applies? | How |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `exists?` |
| Dedup in SQL; batch bulk ops | Applies | pluck, batches of 200 |
| `account_entries` hygiene | N/A | not touched |
| Dates: screens `l(...)`; emails `Mon dd, yyyy` | Applies | alert email via mailer views |
| MCP ontology | N/A | — |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | tasks |
| rubocop clean | Applies | each phase |
| Prosopite clean | Applies | budgets |
| Real job path verified on dev DB | Applies | `perform_now` on a dev firm before hand-over |

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
