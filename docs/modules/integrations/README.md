# Integrations

CapHive connects to the other systems a firm uses: chat tools, CRMs, accounting systems and document stores.
Data comes **in** only through CapHive's own rules (the KPI import, the fund ledger, or a review an admin accepts).
Data goes **out** as projections of CapHive data (figures, alerts, documents). Every connector shares one connection
model, one Activity log, one set of screens, per-firm switches and an in-process simulator.

This page is the starting point. It links to everything written about the feature.

| I want to… | Read |
|---|---|
| Understand how it works and where the code is | [architecture.md](architecture.md) |
| Know what each part must do | [Specs](#specs): `openspec/specs/integrations/` |
| Know why and how a part was built | [Design history](#design-history): the archived openspec changes |
| Set up and test a real connection | [live_testing/](live_testing/README.md): one guide per connector |
| Get a free vendor test account (Slack workspace, Microsoft tenant, HubSpot test account…) | [live_testing › Free test accounts](live_testing/README.md#free-test-accounts), then the guide's section 1 |
| Read what firm admins see (the end-user guides, in-app under User Guides › Integrations) | [docs/user_guides/integrations/](../../user_guides/integrations/integrations_user_guide.md): overview, messaging, CRM, document storage, portfolio accounting, Xero fund books |
| Add a connector | [architecture.md § 7](architecture.md#7-adding-a-connector) and [adding_a_mock_api.md](adding_a_mock_api.md) |
| Deploy a connector | [Deploy steps](#deploy-steps) |
| Explain it to a user | User guide: [docs/user_guides/integration.md](../../user_guides/integration.md), and the About page of each connector in the app (`/integrations/systems/<key>`) |

## Connectors

The code is in `app/packs/integrations/<key>/`, plus the shared core in `app/packs/integrations/connections/`.

| Connector | Key | What it does | Setup notes | Real-connection guide | Specs |
|---|---|---|---|---|---|
| Slack | `slack` | Events out to a channel. Saves Slack messages, notes, tasks and events into CapHive. | [slack_app_manifest.md](slack_app_manifest.md) | [slack](live_testing/slack.md) | [slack](../../../openspec/specs/integrations/slack/spec.md), [slack-capture](../../../openspec/specs/integrations/slack-capture/spec.md), [inbound-capture](../../../openspec/specs/integrations/inbound-capture/spec.md) |
| Microsoft Teams | `teams` | Events out as cards, through a Workflows address | In the guide | [teams](live_testing/teams.md) | [teams](../../../openspec/specs/integrations/teams/spec.md) |
| Webhook | `webhook` | Signed events out to any HTTPS address | [webhook_receiver.md](webhook_receiver.md) | [webhook](live_testing/webhook.md) | [webhook](../../../openspec/specs/integrations/webhook/spec.md), [events](../../../openspec/specs/integrations/events/spec.md) |
| Salesforce | `salesforce` | LP figures out. Won opportunities in for review. Read-back. Instant sync. | [salesforce_setup.md](salesforce_setup.md), [instant_sync.md](instant_sync.md) | [salesforce](live_testing/salesforce.md) | [salesforce](../../../openspec/specs/integrations/salesforce/spec.md), [crm-matching](../../../openspec/specs/integrations/crm-matching/spec.md), [field-mapping](../../../openspec/specs/integrations/field-mapping/spec.md), [crm-two-way](../../../openspec/specs/integrations/crm-two-way/spec.md), [instant-sync](../../../openspec/specs/integrations/instant-sync/spec.md) |
| HubSpot | `hubspot` | As Salesforce | [hubspot_setup.md](hubspot_setup.md) | [hubspot](live_testing/hubspot.md) | [hubspot](../../../openspec/specs/integrations/hubspot/spec.md) and the CRM specs above |
| Dynamics 365 | `dynamics` | As Salesforce | [dynamics_setup.md](dynamics_setup.md) | [dynamics](live_testing/dynamics.md) | [dynamics](../../../openspec/specs/integrations/dynamics/spec.md) and the CRM specs above |
| Xero | `xero` | A portfolio company's books in, as unapproved KPIs | [xero_integration_use_cases.md](xero_integration_use_cases.md) | [xero](live_testing/xero.md) | [xero](../../../openspec/specs/integrations/xero/spec.md), [account-mapping](../../../openspec/specs/integrations/account-mapping/spec.md), [portfolio-scale](../../../openspec/specs/integrations/portfolio-scale/spec.md) |
| QuickBooks Online | `quickbooks` | As Xero | [quickbooks_setup.md](quickbooks_setup.md) | [quickbooks](live_testing/quickbooks.md) | [quickbooks](../../../openspec/specs/integrations/quickbooks/spec.md) |
| Zoho Books | `zoho_books` | As Xero | [zoho_books_setup.md](zoho_books_setup.md) | [zoho_books](live_testing/zoho_books.md) | [zoho-books](../../../openspec/specs/integrations/zoho-books/spec.md) |
| Tally | `tally` | As Xero, from an uploaded XML export | [tally_setup.md](tally_setup.md) | [tally](live_testing/tally.md) | [tally](../../../openspec/specs/integrations/tally/spec.md) |
| Xero · fund books | `xero_ledger` | A fund's books both ways (fund ledger, or statements mode), with a Reconcile tab | [xero_ledger_sync.md](xero_ledger_sync.md) | [xero_ledger](live_testing/xero_ledger.md) | [xero-ledger](../../../openspec/specs/integrations/xero-ledger/spec.md) |
| Plaid · bank feed | `plaid` | A US fund's own bank account read only; new deposits matched to open capital calls by the Remittance Reconciliation agent | [plaid_bank_feed.md](plaid_bank_feed.md) | [plaid](live_testing/plaid.md) | `openspec/changes/plaid-bank-feed/` (not archived yet) |
| Granola | `granola` | Investor meeting summaries in, one way, filed as notes. Connected with an API key. | In the guide | [granola](live_testing/granola.md) | `openspec/changes/granola-notes-sync` |
| SharePoint / OneDrive | `sharepoint` | Approved investor documents copied out | [sharepoint_setup.md](sharepoint_setup.md), [document_storage_sync.md](document_storage_sync.md) | [sharepoint](live_testing/sharepoint.md) | [document-storage](../../../openspec/specs/integrations/document-storage/spec.md) |
| Google Drive | `google_drive` | As SharePoint | [google_drive_setup.md](google_drive_setup.md) | [google_drive](live_testing/google_drive.md) | as above |
| Box | `box` | As SharePoint | [box_setup.md](box_setup.md) | [box](live_testing/box.md) | as above |

## Specs

What the feature must do, one spec per capability in `openspec/specs/integrations/`.

- **Shared core:**
  - [connections](../../../openspec/specs/integrations/connections/spec.md): connect, health, pause, reconnect, disconnect
  - [events](../../../openspec/specs/integrations/events/spec.md): the business events and how they are delivered
  - [sync-runs](../../../openspec/specs/integrations/sync-runs/spec.md): Activity and linked records
  - [pull-passes](../../../openspec/specs/integrations/pull-passes/spec.md): scheduled and on-demand fetches
  - [entitlements](../../../openspec/specs/integrations/entitlements/spec.md): per-firm switches
  - [usability](../../../openspec/specs/integrations/usability/spec.md): retry, filters, clearer pages
  - [health](../../../openspec/specs/integrations/health/spec.md): staff health page
  - [simulated-systems](../../../openspec/specs/integrations/simulated-systems/spec.md): simulators
  - [showcase](../../../openspec/specs/integrations/showcase/spec.md): demo firms and scenarios
- **CRMs:**
  - [crm-matching](../../../openspec/specs/integrations/crm-matching/spec.md)
  - [field-mapping](../../../openspec/specs/integrations/field-mapping/spec.md)
  - [crm-two-way](../../../openspec/specs/integrations/crm-two-way/spec.md)
  - [instant-sync](../../../openspec/specs/integrations/instant-sync/spec.md)
  - [salesforce](../../../openspec/specs/integrations/salesforce/spec.md)
  - [hubspot](../../../openspec/specs/integrations/hubspot/spec.md)
  - [dynamics](../../../openspec/specs/integrations/dynamics/spec.md)
- **Books:**
  - [account-mapping](../../../openspec/specs/integrations/account-mapping/spec.md)
  - [portfolio-scale](../../../openspec/specs/integrations/portfolio-scale/spec.md)
  - [xero](../../../openspec/specs/integrations/xero/spec.md)
  - [quickbooks](../../../openspec/specs/integrations/quickbooks/spec.md)
  - [zoho-books](../../../openspec/specs/integrations/zoho-books/spec.md)
  - [tally](../../../openspec/specs/integrations/tally/spec.md)
  - [xero-ledger](../../../openspec/specs/integrations/xero-ledger/spec.md)
- **Messaging and capture:**
  - [slack](../../../openspec/specs/integrations/slack/spec.md)
  - [slack-capture](../../../openspec/specs/integrations/slack-capture/spec.md)
  - [inbound-capture](../../../openspec/specs/integrations/inbound-capture/spec.md)
  - [teams](../../../openspec/specs/integrations/teams/spec.md)
  - [webhook](../../../openspec/specs/integrations/webhook/spec.md)
- **Documents:**
  - [document-storage](../../../openspec/specs/integrations/document-storage/spec.md)

## Design history

Each part was built from an openspec change: a proposal, a design, business rules with worked examples (the
H/E/X ids that the Cucumber scenarios are named after), tasks and a QA checklist. They were archived on 2026-11-25
in `openspec/changes/archive/2026-11-25-<change>/`, in the order they were built:

| Change | Built |
|---|---|
| [integration-connections](../../../openspec/changes/archive/2026-11-25-integration-connections/proposal.md) | The foundation: connections, events, Activity, Slack alerts, built-in feeds |
| [slack-capture](../../../openspec/changes/archive/2026-11-25-slack-capture/proposal.md) | Saving from Slack into CapHive |
| [integration-simulated-systems](../../../openspec/changes/archive/2026-11-25-integration-simulated-systems/proposal.md) | Mock vendor APIs, simulated sign-in, contracts |
| [integration-showcase](../../../openspec/changes/archive/2026-11-25-integration-showcase/proposal.md) | Demo firms and scenarios |
| [salesforce-connector](../../../openspec/changes/archive/2026-11-25-salesforce-connector/proposal.md) | Salesforce, matching, review items, pull passes |
| [xero-connector](../../../openspec/changes/archive/2026-11-25-xero-connector/proposal.md) | Xero portfolio company books into KPIs, connect links |
| [integration-configurability](../../../openspec/changes/archive/2026-11-25-integration-configurability/proposal.md) | Umbrella proposal, split into the changes below |
| [integration-field-mapping](../../../openspec/changes/archive/2026-11-25-integration-field-mapping/proposal.md) | CRM field mapping and match keys |
| [integration-webhook-out](../../../openspec/changes/archive/2026-11-25-integration-webhook-out/proposal.md) | Signed webhooks |
| [xero-fund-ledger-sync](../../../openspec/changes/archive/2026-11-25-xero-fund-ledger-sync/proposal.md) | A fund's books with Xero, both ways |
| [crm-connectors-hubspot-dynamics](../../../openspec/changes/archive/2026-11-25-crm-connectors-hubspot-dynamics/proposal.md) | HubSpot and Dynamics 365 |
| [salesforce-two-way-sync](../../../openspec/changes/archive/2026-11-25-salesforce-two-way-sync/proposal.md) | Salesforce read-back |
| [integration-usability](../../../openspec/changes/archive/2026-11-25-integration-usability/proposal.md) | Retry, filters, clearer pages |
| [integration-portfolio-scale](../../../openspec/changes/archive/2026-11-25-integration-portfolio-scale/proposal.md) | Copy mapping, bulk connect links |
| [teams-alerts](../../../openspec/changes/archive/2026-11-25-teams-alerts/proposal.md) | Microsoft Teams |
| [integration-entitlements](../../../openspec/changes/archive/2026-11-25-integration-entitlements/proposal.md) | Per-firm switches, Ask to enable, About pages |
| [integration-health-console](../../../openspec/changes/archive/2026-11-25-integration-health-console/proposal.md) | Staff health page |
| [webhook-out-v2](../../../openspec/changes/archive/2026-11-25-webhook-out-v2/proposal.md) | Fund filter, replay, message view |
| [accounting-connectors](../../../openspec/changes/archive/2026-11-25-accounting-connectors/proposal.md) | QuickBooks Online, Zoho Books, Tally |
| [document-storage-sync](../../../openspec/changes/archive/2026-11-25-document-storage-sync/proposal.md) | SharePoint / OneDrive, Google Drive, Box |
| [integration-instant-sync](../../../openspec/changes/archive/2026-11-25-integration-instant-sync/proposal.md) | CRM-triggered sync now |
| [xero-statements-funds](../../../openspec/changes/archive/2026-11-25-xero-statements-funds/proposal.md) | Xero fund books without the ledger |
| [crm-two-way-read-back](../../../openspec/changes/archive/2026-11-25-crm-two-way-read-back/proposal.md) | Read-back for HubSpot and Dynamics |
| [xero-pull-sync](../../../openspec/changes/archive/2026-11-25-xero-pull-sync/proposal.md) | Not built. Superseded by xero-connector and xero-fund-ledger-sync. |

The staging QA and real-browser review tasks in these changes were left open when they were archived. They are
now done with the [real-connection guides](live_testing/README.md).

## Deploy steps

Each change's deploy steps (app registrations, credentials, migrations, restarts) are in `post_deploy_steps/`:
- [integration-connections](../../../post_deploy_steps/integration-connections.md)
- [slack-capture](../../../post_deploy_steps/slack-capture.md)
- [integration-simulated-systems](../../../post_deploy_steps/integration-simulated-systems.md)
- [integration-showcase](../../../post_deploy_steps/integration-showcase.md)
- [salesforce-connector](../../../post_deploy_steps/salesforce-connector.md)
- [salesforce-two-way-sync](../../../post_deploy_steps/salesforce-two-way-sync.md)
- [integration-field-mapping](../../../post_deploy_steps/integration-field-mapping.md)
- [xero-connector](../../../post_deploy_steps/xero-connector.md)
- [xero-fund-ledger-sync](../../../post_deploy_steps/xero-fund-ledger-sync.md)
- [integration-webhook-out](../../../post_deploy_steps/integration-webhook-out.md)
- [crm-connectors-hubspot-dynamics](../../../post_deploy_steps/crm-connectors-hubspot-dynamics.md)
- [crm-two-way-read-back](../../../post_deploy_steps/crm-two-way-read-back.md)
- [accounting-connectors](../../../post_deploy_steps/accounting-connectors.md)
- [document-storage-sync](../../../post_deploy_steps/document-storage-sync.md)

## Background reading

- [third_party_systems_catalogue.md](third_party_systems_catalogue.md): the systems firms and portfolio companies use, and what connecting each would take.
- [outbound_data_feeds_architecture.md](outbound_data_feeds_architecture.md): the push-side design the event layer follows.
- [xero_integration_use_cases.md](xero_integration_use_cases.md): the Xero use cases the books connectors grew from.
- [architecture.md § 9](architecture.md#9-from-the-original-roadmap-not-built): what the original roadmap planned that isn't built.

## Tests

- `features/integrations/*.feature` (58 features) and `features/security/*integration*.feature`. Scenario names
  follow the worked-example ids in each change's business rules.
- Real systems: `bin/rails "integrations:live:readiness[key]"` and the other tasks in [live_testing/](live_testing/README.md).
