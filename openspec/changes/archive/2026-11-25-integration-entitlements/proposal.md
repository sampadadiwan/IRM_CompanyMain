# Integration Entitlements (each integration switched on per firm) and About pages: Proposal

> **Audience:** Business team, product, QA, support. **Companions:** [Design](design.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)

## Why

- `enable_integrations` (an existing entity permission) shows Settings › Integrations and lets company admins in — but
  then **every** connector is available. CapHive needs to sell, pilot and support integrations one at a time.
- A firm should still **see** integrations it doesn't have, so it knows they exist, and be able to **ask** for one.
- Each integration needs a page that says **what it does**, like a support agent's page.

## What Changes

- A separate flag set on the entity, **Enabled integrations** (`entities.enabled_integrations`), one switch per connector:
  Slack, Teams, Webhook, Salesforce, HubSpot, Dynamics 365, Xero, Xero · fund books, QuickBooks, Zoho Books, Tally,
  SharePoint, Google Drive, Box. CapHive support switches them at Admin › Entities. `enable_integrations` still gates the
  whole feature (menu and access).
- An integration that is off is **still listed** with "Not enabled for your firm", **Ask to enable** (emails CapHive support,
  at most once a week per integration; the card then shows who asked and when) and **Try a simulated connection**.
- While off, **real** connections of it send and fetch nothing (Activity says so), keep their settings and history, and show a
  banner; new real connections, sign-ins, form adds and founder links are refused. Simulated connections are unaffected.
- An **About page** per integration (`/integrations/systems/:key`): details (direction, who it belongs to, how it connects,
  events, fetch schedule, simulator, region), what it does, enabled badge, actions, and the firm's connections of it.
- On deploy, firms that already have Integrations on get every connector switched on (nothing they use stops).

## Capabilities

### New Capabilities
- `integrations/entitlements`: per-firm switches, Ask to enable, About pages.
