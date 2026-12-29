# Integrations: architecture for developers

How CapHive connects to the other systems a firm uses: what is built, how it fits together, where the code
lives and how to add or test a connector. Start from the [Integrations overview](README.md), read this, then the
spec and archived openspec change for the connector you're working on.

> This file used to be the strategy note "Integration roadmap: CapHive as the hub" (2026-11-19, written
> before any code). Most of its Phase 1 and Phase 2 is now built. Section 9 lists what was not built.
> The original note is in git history (`git show 5a88c51caa:docs/modules/integrations/integration_roadmap.md`).

Companions:
- [Third-party systems catalogue](third_party_systems_catalogue.md): the wider market of systems.
- [Outbound data feeds architecture](outbound_data_feeds_architecture.md): the push-side design the event layer follows.
- [Real-connection setup and testing](live_testing/README.md): one guide per connector, and the `integrations:live:*` tasks.
- User guide: `docs/user_guides/integration.md`.

---

## 1. The idea in one paragraph

CapHive is the system of record for the fund and investor domain: commitments, calls, distributions, KYC,
investor documents, portfolio companies and KPIs. Firms keep their own CRM, accounting system, chat tool
and document store. Each **connector** either brings data into CapHive through CapHive's own rules (KPI
import, the fund ledger, a reviewed draft investor) or sends a projection of CapHive data out (figures to the
CRM, alerts to a channel, documents to storage). All connectors share one connection model, one Activity
log, one set of screens and one simulator framework. A new connector is mostly a provider class and a client.

## 2. What is built

| Connector | Key | Belongs to | Direction | What it does |
|---|---|---|---|---|
| Slack | `slack` | Firm | Both | Posts chosen events to a channel. Capture: save a Slack message or `/caphive` note, task or event into CapHive. |
| Microsoft Teams | `teams` | Firm | Out | Posts events as Adaptive Cards through a Teams Workflows address. |
| Webhook | `webhook` | Firm | Out | Posts events, HMAC-signed, to any HTTPS address. Includes retry, replay, fund filter and secret rotation. |
| Salesforce | `salesforce` | Firm | Both | LP figures go onto matched Accounts. Won opportunities come in for review, and accepting one creates an investor and a commitment. Read-back puts right CRM edits and handles deleted or merged accounts. |
| HubSpot | `hubspot` | Firm | Both | As Salesforce, on companies, a CapHive commitment object and deals. |
| Dynamics 365 | `dynamics` | Firm | Both | As Salesforce, on accounts, a CapHive commitment table and opportunities. |
| Xero | `xero` | Portfolio company | In | The company's books become unapproved KPIs through the KPI import, after account mapping. |
| QuickBooks Online | `quickbooks` | Portfolio company | In | As Xero. |
| Zoho Books | `zoho_books` | Portfolio company | In | As Xero. Data centre set per region. |
| Tally | `tally` | Portfolio company | In | As Xero, from an uploaded Tally XML export. There is no cloud API. |
| Xero · fund books | `xero_ledger` | Fund | Both | A fund's books by account, both ways. Works with the fund ledger, or with financial statements for funds without the ledger (statements mode). Has a Reconcile tab. |
| Granola | `granola` | Firm | In | Investor meeting summaries, filed as notes. One way; connected with an API key (`connect_by_key?`), not a sign-in. |
| SharePoint / OneDrive | `sharepoint` | Firm | Out | Approved investor documents are copied into the firm's library or folder, filed by fund and investor, with versions. |
| Google Drive | `google_drive` | Firm | Out | As SharePoint, including shared drives. |
| Box | `box` | Firm | Out | As SharePoint. |
| Built-in data feeds | none | Firm | In | The market data feeds (FX and prices) are shown read-only on the Integrations page. They are not connectors. |

Around the connectors:
- **Settings › Integrations**: an **Available systems** tab with a card per connector and a **Connections** tab.
  Each connection's page has the tabs Fields, Matches, Review, Mapping, Reconcile, Instant sync and Activity,
  shown only where they apply.
- **About pages** (`/integrations/systems/:key`) say what each connector does and how to set it up.
- **Entitlements**: the `enable_integrations` entity permission turns the feature on. The `enabled_integrations`
  flags switch each connector on per firm. A connector that is switched off is still listed, with **Ask to
  enable** and a simulated try.
- **Simulators** (profile menu, or Integrations › Simulators): every connector has an in-process imitation of
  the vendor. **Showcase** prepares demo firms and runs two-sided scenarios.
- **Integrations health** (CapHive staff only): connections across firms that need attention.
- **Connect links** let a founder connect their own company's books. The **Portfolio companies** page sends
  them in bulk.
- **Instant sync**: a CRM can call a private address to ask for a sync now (Salesforce, HubSpot and Dynamics).

## 3. Where the code is

Everything is under `app/packs/integrations/`. Business code never calls it. Integrations attach themselves to
the app's models (section 4.1), so removing a connector pack leaves the app working.

| Pack | Holds |
|---|---|
| `connections/` | The shared core: models, controllers, views, jobs, policies, mailers, and the services the connectors share (OAuth, matching, review, KPI sheet, CRM figures and read-back, health, simulators, contracts, live checks). |
| `business_events/` | The event catalogue (`IntegrationEvents`), the observer that notices them, and the publisher that queues deliveries. Document events for storage connectors are here too. |
| `capture/` | Inbound requests from chat tools (Slack): finding the connection, user and owner, then filing notes, tasks and events. |
| `<connector>/` (`slack`, `teams`, `webhook`, `salesforce`, `hubspot`, `dynamics`, `xero`, `xero_ledger`, `quickbooks`, `zoho_books`, `tally`, `sharepoint`, `google_drive`, `box`, `plaid`, `granola`) | `services/<key>_provider.rb` and `<key>_client.rb`, and sometimes controllers or views. `simulator/` holds `<key>_mock_api.rb`, `schema.yml`, `seed.yml` and `contracts.yml`. |
| `document_storage/` | What the three storage connectors share: copy, catch-up, naming and folder rules. |
| `showcase/` | Demo firm preparation and scenarios. |

Also: routes in `config/routes/integrations.rb`, the observers attached in `config/initializers/integrations.rb`,
and the sweep scheduled in `config/initializers/sidekiq.rb`.

A new pack folder isn't autoloaded until the web server and Sidekiq restart.

## 4. How it works

### 4.1 The model

| Model | Is |
|---|---|
| `IntegrationConnection` | One firm's link to one account in another system. Holds the provider key, the owner (`Entity`, `Fund` or a portfolio company `Investor`), encrypted `credentials` (excluded from audits), `settings`, subscribed events and the status: `connected`, `sync_failing`, `needs_reconnect`, `paused` or `disconnected`. A simulated connection has `settings.simulated = true`. |
| `IntegrationSyncRun` | One Activity entry. Kinds: `event_delivery`, `test_message`, `pass` and `capture`. Triggers: `event`, `manual`, `schedule` and `inbound`. Records read, written, skipped and failed counts and errors. It is read-only once finished. |
| `IntegrationRecordLink` | A CapHive record ↔ an external record (an investor ↔ an Account, a commitment ↔ a CRM row, a document ↔ a file), with a fingerprint of what was last sent. This makes updates idempotent and stops echo loops. |
| `IntegrationReviewItem` | Something from outside that a person must accept, for example a won deal. |
| `IntegrationAccountMapping` | An account in the books ↔ a KPI, or ↔ a fund ledger account with a direction. |
| `IntegrationFieldMapping` | A CRM field ↔ a CapHive field, per connection (the Fields tab). |
| `IntegrationConnectLink` | A founder's connect link. |
| `IntegrationSimulatedRecord`, `IntegrationSimulatedApiCall` | The simulators' data and call log. |

### 4.2 The connector contract

`IntegrationProvider` (in `connections/services/integration_provider.rb`) is the base class. It documents every
hook with a default, and `IntegrationProviders` is the registry. The hooks that matter most:

- **Identity:** `key`, `label`, `description`, `capabilities` (`:push_events`, `:pull`), `owner_types` and `configured?`.
- **Connecting:**
  - OAuth: `authorize_url`, `exchange_code`, `refresh`, `revoke` and `token_request`.
  - Organisations: `chooses_organisation?`.
  - Form connectors: `connect_by_form?`.
  - Upload connectors: `uploads_exports?`.
- **Out:** `deliver_event`, `test_message`, `send_all?`, `fund_filter?` and `signs_messages?`.
- **In:** `sync_pass` and `pass_interval`. Then `maps_accounts?`, `matching?`, `read_back?`, `push_sync?` and `capture?`.
- **Errors:** raise `IntegrationProvider::Refused` (access removed → Needs reconnecting and one alert),
  `Transient` (try again later) or `Rejected` (the data was refused; the connection itself is fine).

Clients never build their own HTTP connection. They use `provider.http_for(connection)`, which returns the real
network or, for a simulated connection, `IntegrationMockTransport`. OAuth tokens are renewed under the
connection's row lock by `IntegrationOauthSession#renew!`.

### 4.3 Events out

```
model after_commit ──► IntegrationEventObserver (is it an event in IntegrationEvents::CATALOGUE?)
                   ──► IntegrationEventPublisher: one Queued IntegrationSyncRun per subscribed connection
                   ──► IntegrationDeliveryJob ──► provider.deliver_event ──► Succeeded / Failed / retried
```

- Events: `capital_call.approved`, `capital_remittance.paid` and `capital_distribution.approved`. Document events
  for storage are in `IntegrationDocumentEvents`. **Send all figures** is a `figures.all` delivery.
- A firm with Integrations off, or with the connector switched off, publishes nothing. A paused connection gets
  a Skipped entry.

### 4.4 Passes in

`IntegrationSweepJob` runs every 5 minutes (sidekiq-cron). It re-queues lost deliveries, moves connections that
have failed for 24 hours to Sync failing, and starts an `IntegrationPassJob` for each pull connection whose
`pass_interval` is due. The pass job claims the connection (one pass at a time) and calls
`provider.sync_pass(connection, run)`. **Sync now** and Instant sync start the same job with the `manual` or
`inbound` trigger. All integration jobs run on the `:low` queue.

What a pass does:
- **Books** (`IntegrationBooks`, `IntegrationKpiSheet`): accounts go to the Mapping tab, and month totals go
  through the existing **KPI import** as **unapproved** KPIs. Approved KPIs are never changed.
- **CRMs:** won deals become review items (`IntegrationCrmWonDeals`), then read-back runs (`IntegrationCrmReadBack`).
  Figures go out on events (`IntegrationCrmFigures`).
- **Fund books** (`xero_ledger`): the fund ledger or statements both ways, with a two-person approval for
  inbound journals.
- **Storage:** catch-up and Copy all (`DocumentStorageBackfill`).

Data comes into CapHive only through CapHive's own paths: the import services, the fund ledger, or a review
item an admin accepts (`IntegrationReviewAccept`, which uses the normal models and policies as that admin).
A connector never writes rows directly.

### 4.5 Inbound requests

- **Capture** (Slack): `POST /integrations/inbound/:provider`. The connector verifies the signature and parses the
  request into an `InboundRequest`. `capture/` then resolves the connection, user and owner again on every request
  and files a note, task or event.
- **Instant sync**: `POST /integrations/push/:id` with the connection's token. `IntegrationPush.nudge!` schedules a
  pass after a 60-second quiet window. The request body is never read.

### 4.6 Rules every connector follows

- **One owner per field.** CapHive owns the figures it sends. The CRM owns its accounts. Read-back puts CapHive's
  figures right and never overwrites CRM-owned fields.
- **Broken connections are visible.** Refused → Needs reconnecting, one alert to the firm's admins, and a
  **Reconnect** button. Failing for 24 hours → Sync failing.
- **Isolation.** Credentials are per connection, encrypted and never shown. App credentials are per region in
  `config/credentials/<env>.yml.enc` under `integrations.<key>`. Support signed in as a user can't make real
  connections.
- **Kill switch.** **Pause** keeps the configuration. Switching a connector off for the firm stops all traffic
  but keeps its settings and history.

## 5. Simulators and contracts

Every connector has a mock vendor API (`<key>/simulator/<key>_mock_api.rb`, registered in `IntegrationMockApis`)
that runs in-process. The real client code runs unchanged against it, and nothing leaves CapHive.
`contracts.yml` records the requests each client makes and the response shape the vendor documents:
- `IntegrationContractChecks` runs them against the mock in Cucumber.
- Every public client method must be covered.
- `integrations:live:contracts[key]` runs them against a vendor sandbox.

How to add a mock: [adding_a_mock_api.md](adding_a_mock_api.md). Simulated connections are made from the
Simulators page, the catalogue card's **Try a simulated connection**, or `bin/rails "integrations:simulate:connect[key,entity_id]" EXECUTE=1`.

## 6. Testing

- **Cucumber:** `features/integrations/*.feature` (one feature per area, worked examples named after the openspec
  business rules, such as H1 or X4) and `features/security/*integration*.feature`. Outside calls are blocked by
  WebMock, so every outside request has to be stubbed or simulated. Run with a random `TEST_ENV_NUMBER`.
- **Real systems:** [live_testing/](live_testing/README.md) has a setup and test guide per connector and the tasks
  `integrations:live:readiness`, `contracts`, `connections`, `probe`, `exercise` and `report`.

## 7. Adding a connector

1. Write the openspec change first (proposal, design, business rules with worked examples, tasks). The existing
   changes are good templates: `accounting-connectors` for books, `crm-connectors-hubspot-dynamics` for CRMs,
   `teams-alerts` for a form connector, `document-storage-sync` for storage.
2. Create `app/packs/integrations/<key>/` with the provider (a subclass of `IntegrationProvider`, or of a family
   base such as `DocumentStorageProvider`) and its client. Register both in `IntegrationProviders`.
3. Add the mock API, `schema.yml`, `seed.yml` and `contracts.yml`. Register the mock in `IntegrationMockApis` and
   the client in `IntegrationContractChecks::CLIENTS`.
4. Add the key to `Entity`'s `enabled_integrations` flags. This needs a migration, and existing firms with
   Integrations on should get the new bit. Then add its About text in `IntegrationAbout`, its credential names
   in `IntegrationLiveCheck::CREDENTIALS`, and a guide in `live_testing/`.
5. Write the features from the worked examples. Restart the web server and Sidekiq for the new pack.
6. Add the deploy steps (app registration, credentials) to `post_deploy_steps/<change>.md`.

## 8. Where to read more

What the feature must do is in the specs, one per capability: `openspec/specs/integrations/<capability>/spec.md`
(29 of them, listed in the [overview](README.md#specs)). How and why each part was built is in its openspec change,
archived on 2026-11-25 as `openspec/changes/archive/2026-11-25-<change>/` (proposal, design, business rules with
worked examples, tasks, QA checklist):
- `integration-connections`, `integration-simulated-systems`, `integration-showcase`
- `slack-capture`, `integration-webhook-out`, `webhook-out-v2`, `teams-alerts`
- `salesforce-connector`, `salesforce-two-way-sync`, `integration-field-mapping`, `crm-connectors-hubspot-dynamics`,
  `crm-two-way-read-back`, `integration-instant-sync`
- `xero-connector`, `xero-fund-ledger-sync`, `xero-statements-funds`, `accounting-connectors`
- `document-storage-sync`
- `integration-entitlements`, `integration-health-console`, `integration-portfolio-scale`, `integration-usability`

`xero-pull-sync` was superseded by `xero-fund-ledger-sync` and `xero-connector`, so it was archived without
syncing its specs. `integration-configurability` is an umbrella proposal whose parts became the changes above.
Code comments still cite `openspec/changes/<change>`; read that as the archived folder.

Per-connector app registration notes are in `docs/modules/integrations/<key>_setup.md`, and receiver docs in
`webhook_receiver.md` and `instant_sync.md`.

## 9. From the original roadmap, not built

These were in the 2026-11-19 plan and don't exist yet. Pick them up only with an openspec change.

| Item | Status |
|---|---|
| Published, versioned REST API with OpenAPI from the MCP ontology; per-entity API credentials (roadmap 0.1, 0.2) | Not built. Outbound webhooks (0.3) are built. |
| Open-format data drop to a client's S3 or SFTP (0.4) | Not built |
| Capital-call, distribution and fee journals pushed to a portfolio company's Xero or QBO (2.6) | Not built. Fund books both ways (`xero_ledger`) is built. |
| Business Central; Affinity and DealCloud deal pipeline (2.1, 2.5) | Not built |
| SSO (SAML or OIDC) and SCIM (2.7) | Not built |
| A unified API such as Codat for the long tail (3.1) | Not used. Zoho Books and Tally were built natively instead. |
| NetSuite and Sage Intacct fund books; bank statement reconciliation; fund administrator file layouts; marketplace listings; PitchBook and Crunchbase enrichment (3.2–3.7) | Not built |
| Starting payments from CapHive; general two-way sync with conflict resolution | Out of scope, as before |

Known gaps in what is built are listed in the PR for the live testing guides (#1961) and in each guide's
troubleshooting section. For example, Salesforce sandbox orgs can't connect, and Dynamics and SharePoint
Disconnect don't revoke the app in Entra.
