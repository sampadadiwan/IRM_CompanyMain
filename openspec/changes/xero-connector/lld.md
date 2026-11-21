# Xero Connector: Low-Level Design

> **Companions:** [Design](design.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)

> **Planning phase: no code changes.**

## Contents

[Review Summary](#review-summary) · [File Map](#file-map) · [Schema Detail](#schema-detail) · [Method Contracts](#method-contracts) · [Controllers](#controllers-params-and-responses) · [Queries](#queries-and-indexes) · [Concurrency](#transactions-locking-and-concurrency) · [Jobs](#background-jobs) · [External Integrations](#external-integrations) · [Errors](#error-mapping-and-logging) · [Security Review](#security-review) · [Rollout](#configuration-and-rollout) · [Test Plumbing](#test-plumbing) · [Pattern Conformance](#pattern-conformance) · [Security Detail](#security-detail) · [Project Rules](#project-rules-checklist) · [Sign-off](#sign-off)

## Review Summary

- **Userless endpoints** (`GET /integrations/connect/:token`, the organisation picker) — check they reveal names only, are throttled, and act only through a valid, unused link.
- **Link single use** — conditional `update_all … WHERE used_at IS NULL`.
- **Rotating renewal** — the new `refresh_token` is stored in the same locked write as the access token.
- **Nothing bypasses the KPI import** — `XeroKpiSheet` only reads KPIs and creates an `ImportUpload`; all KPI writes are `ImportKpi`'s.

## File Map

| Box | File | New / Mod | Responsibility |
|---|---|---|---|
| ① | `connections/models/integration_connect_link.rb`, `controllers/integration_connect_links_controller.rb`, `views/integration_connect_links/{show,expired,done}.html.erb`, `mailers/integration_mailer.rb#connect_link` + view | New / Mod | links |
| ② | `connections/services/integration_organisation_choice.rb`, `controllers/integration_oauth_controller.rb`, `services/integration_oauth_state.rb`, views `integration_organisation_choice/show` | New / Mod | consent + tenant |
| ③ | `connections/services/integration_oauth_session.rb` (from `salesforce_session.rb`) | Mod | renewal |
| ④ | `xero/services/{xero_provider,xero_client,xero_report_parser}.rb`, `xero/simulator/{schema.yml,seed.yml,xero_mock_api.rb}` | New | connector |
| ⑤ | `connections/models/integration_account_mapping.rb`, `controllers/integration_mappings_controller.rb`, `views/integration_connections/_mapping.html.erb` | New | mapping |
| ⑦ | `xero/services/xero_kpi_sheet.rb` | New | KPI sheet → `ImportUpload` (type `Kpi`) |
| db | `…_create_integration_connect_links.rb`, `…_create_integration_account_mappings.rb` | New | tables |
| showcase | `showcase_portco_books_to_kpis.rb`, seed (portco + simulated Xero) | New / Mod | demo |
| test | `features/integrations/{xero_connect,xero_mapping,xero_fetch,xero_corrections,simulated_xero}.feature`, `features/security/integrations_xero.feature`, steps | New | scenarios |

**Reviewer checks**
- [ ] `integrations_view_paths` includes `xero`; tell the user to restart web + Sidekiq (new pack folder)

## Schema Detail

`integration_connect_links`: `entity_id` bigint not null FK; `investor_id` bigint not null FK; `provider` string(30) not null; `email` string(255) not null; `token_digest` string(64) not null unique; `expires_at` datetime not null; `used_at`, `replaced_at` datetime; `sent_by_id` FK users; `integration_connection_id` FK nullable; timestamps; index `[investor_id, provider]`.

`integration_account_mappings`: `entity_id`, `integration_connection_id` not null FK; `external_id` string(64) not null; `code` string(20); `name` string(150); `account_type` string(30); `account_class` string(20); `target_type` string(40); `target_id` bigint; `status` string(10) default `unmapped`; `latest_amount` decimal(20,2); `latest_period` date; timestamps; unique `[integration_connection_id, external_id]`; index `[integration_connection_id, status]`.

**Reviewer checks**
- [ ] Both schema files; migrations reversible

## Method Contracts

| Method | Returns | Raises | Notes |
|---|---|---|---|
| `IntegrationConnectLink.issue!(entity:, investor:, provider:, email:, user:)` | `[link, token]` | `ActiveRecord::RecordInvalid` | replaces older open links for investor+email |
| `IntegrationConnectLink.find_valid(token)` | link or nil | — | digest lookup; expired/used/replaced → nil |
| `IntegrationConnectLink#consume!(connection)` | bool | — | conditional update |
| `IntegrationOrganisationChoice.hold!(payload)` | id | — | Redis SETEX 600, encrypted |
| `IntegrationOrganisationChoice.fetch(id)` / `.choose!(id, tenant_id)` | payload / connection | `Taken` | GETDEL on choose |
| `XeroProvider#organisations(http, token)` | `[{tenant_id, name}]` | Refused | `GET /connections` |
| `XeroClient#accounts` / `#profit_and_loss(month, periods:)` / `#balance_sheet(date, periods:)` | JSON | error map | tenant header |
| `XeroReportParser.totals(report)` | `{account_id => {month => amount}}` | — | Row cells with `account` attribute |
| `IntegrationAccountMapping.upsert_seen!(connection, accounts, latest)` | count | — | one `upsert_all` |
| `IntegrationAccountMapping.suggest(connection)` / `.confirm!(connection, pairs)` | suggestions / count | — | rule table design ⑤ |
| `XeroKpiSheet.import!(connection, totals)` | `{written:, skipped:, import_upload:}` | `IntegrationProvider::Skip` (no user) | design ⑦; no rows → no upload |

## Controllers, Params and Responses

| Action | Params | Policy | Success | Failure |
|---|---|---|---|---|
| `IntegrationConnectLinksController#create` (admin) | `investor_id`, `email` | `IntegrationConnectionPolicy#send_connect_link?` (new) | flash/stream "Connect link sent…" | 403 / support message |
| `#show` (public) | `token` | none (link is the credential); throttled | page with names | expired page |
| `#start` (public POST) | `token` | link valid | redirect to Xero | expired page |
| `IntegrationOrganisationChoiceController#show/#create` (public) | `id`, `tenant_id` | the held payload | done page | expired / taken message |
| `IntegrationMappingsController#index/#suggest/#confirm/#update/#standard_kpis` | `pairs[]`, `status`, `target_id` | `matches?` / `update?` | frame + `user_alert` | 403 |

## Queries and Indexes

| Where | Shape | Index |
|---|---|---|
| link lookup | `find_by(token_digest:)` | unique |
| tenant duplicate | connections `where(entity_id:, provider: "xero", external_account_id:)` not disconnected | `[entity_id, status]` |
| sheet (unchanged rows) | `Kpi.joins(:kpi_report).where(kpi_reports: {entity, portfolio_company, as_of: 3 dates, period: "Month"}, investor_kpi_mapping_id: ids).pluck(...)` | existing |
| mapping tab | `where(connection).order(:code)` + targets `InvestorKpiMapping.where(id:)` | unique |

## Transactions, Locking and Concurrency

| Operation | Scope | Lock | Race |
|---|---|---|---|
| link consume | single statement | conditional | double use |
| choose org | Redis GETDEL | atomic | double choose |
| renew | `with_lock` | row | double renew |
| KPI write | the existing import job | as for uploads | pass claim prevents two sheets at once |

## Background Jobs

`IntegrationPassJob` (M2), Xero `pass_interval` 24 h; the existing `ImportUploadJob` runs each sheet. No new jobs.

## External Integrations

| Call | Endpoint | Auth | Errors |
|---|---|---|---|
| Authorize | `https://login.xero.com/identity/connect/authorize` | — | `access_denied` |
| Token | `POST https://identity.xero.com/connect/token` | Basic client | `invalid_grant` → Refused |
| Revoke | `POST https://identity.xero.com/connect/revocation` | Basic | swallowed |
| Connections | `GET https://api.xero.com/connections` | Bearer | 401 |
| Accounts / Reports | `GET https://api.xero.com/api.xro/2.0/{Accounts,Reports/ProfitAndLoss,Reports/BalanceSheet}` | Bearer + `xero-tenant-id` | design ④ |

## Error Mapping and Logging

As design ④; tokens, codes and bodies never logged; links logged by id only.

## Security Review

| Concern | Decision |
|---|---|
| Unauthenticated pages | only through a valid link or held choice id; names only; throttled |
| Tenant isolation | entity from the link / connection; KPIs of the connection's company |
| Secrets | Xero client per region; tokens encrypted |

## Configuration and Rollout

`integrations.xero.client_id/client_secret` per region; flag `enable_integrations`; certification before > 25 orgs.

## Test Plumbing

Simulated Xero for connector scenarios; WebMock for `identity.xero.com` / `api.xero.com/connections` in H4; `XeroTestCredentials` in `slack_stubs.rb`'s `@integrations` hook.

## Pattern Conformance

| Class | Modelled on |
|---|---|
| `XeroProvider`, `XeroClient`, `XeroMockApi` | Salesforce counterparts |
| `IntegrationConnectLink` | password-reset style token (digest stored) |
| `IntegrationAccountMapping` | `IntegrationMatcher` (M2) |
| `XeroKpiSheet` | KPI template download (`ImportKpi::STANDARD_HEADERS`) + `ImportUpload` |

## Security Detail

| Action | Policy | Loaded through | Params | Tenant check | Scenario |
|---|---|---|---|---|---|
| send link | `send_connect_link?` | `policy_scope(Investor)` portfolio company of the entity | email | company in entity | X2, X4, X5 |
| link pages | link | digest | token | link's entity | E1–E3, X3 |
| mapping | `update?` | connection scope | target id (KPI mapping of the company) | same company | X6, X7 |
| approve a correction | existing `KpiPolicy` | KPI report | — | entity | existing KPI features |

| Item | Helper | Covered by |
|---|---|---|
| 15 | `safe_sub_domain` in the email link | H1 |
| 17 | `user.support_user_id.blank?` on send/connect | X4 |
| 21 | `filter_parameters` `:email` already; scrubber for `integration_connect_links.email` | — |
| 24 | rack-attack anonymous throttle on `/integrations/connect/*` | E3 |

## Project Rules Checklist

| Rule | Applies | How |
|---|---|---|
| Relation `blank?` | Applies | `exists?` |
| Dates | Applies | email `Mon dd, yyyy`; screens `l()` |
| Cucumber only / random env | Applies | tasks |
| Prosopite | Applies | budgets |
| Real job path on dev | Applies | `perform_now` pass on a dev firm |
| New pack folder | Applies | restart web + Sidekiq |

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
