# Document Storage Sync: Proposal

> **Companions:** [Design](design.md) · [Business rules](business-rules.md) · [Tasks](tasks.md) · [QA checklist](qa-checklist.md)

## Why

Fund managers keep their records in their own document storage — a SharePoint library, a Google shared drive, a Box
folder — and today they download every notice, statement and signed agreement from CapHive and file it by hand.
They ask for CapHive to put investor documents into their storage automatically, in a predictable folder layout,
without anyone remembering to.

## What changes

- Three new connectors on the integrations foundation (`integration-connections`): **SharePoint / OneDrive**
  (`sharepoint`, Microsoft Graph), **Google Drive** (`google_drive`, incl. shared drives) and **Box** (`box`).
  OAuth sign-in like the CRM connectors; tokens encrypted on the connection.
- A **Storage tab** on such a connection: the folder CapHive copies into, chosen after sign-in by browsing the
  account's own storage; switches for the kinds of document copied; progress (copied / waiting / failed).
- **Document events** (`document.ready`, `document.replaced`, `document.deleted`) attached to `Document` from the
  business-events pack. They are offered only to storage connectors.
- **One-way copy**: `<folder>/<Fund>/<Investor>/<kind>/<file>`; generated documents once approved; a replaced file
  becomes a new version; a deletion is recorded, never propagated; large files use the vendor's resumable session.
- **Copy all now** (the connection's pass) queues every document not yet copied, one Activity entry each; an hourly
  catch-up does the same for documents changed since the last pass, and checks once a day that access and the folder
  are still there.
- **Simulators** for the three vendors (Graph, Drive v3, Box Content API) with a folder tree in the console, fault
  injection and contract checks; three showcase scenarios ("Call notice → SharePoint / Google Drive / Box").

## Capabilities

### New
- `integrations/document-storage` — connect, choose folder and kinds, copy, version, record deletions, backfill.

### Modified
- `integrations/connections` — the Storage tab replaces the Events tab for storage connectors; "Copy all now"
  replaces "Sync now"; the API log records an upload's size instead of its bytes.

## Out of scope (assumptions made while the user was away)

- Two-way sync, deleting or moving files in storage, and renaming copies when a document is renamed in CapHive.
- Per-fund or per-investor folder overrides; one root folder per connection. A firm wanting two layouts makes two
  connections.
- Investor-access filtering: the storage belongs to the fund manager, so what the fund manager can see is copied.
- Document kinds beyond the six listed (deal, portfolio-company, user and firm documents are never copied).
- Dropbox, Egnyte and network shares.

## Impact

- New packs: `app/packs/integrations/{document_storage,sharepoint,google_drive,box}`.
- Shared files touched additively: `IntegrationProviders.registry`, `IntegrationMockApis::REGISTRY`,
  `IntegrationContractChecks::CLIENTS`, `IntegrationSimulatorSchema::ID_FORMATS`, `IntegrationEvents.label`,
  `IntegrationConnectionPolicy` (`storage?`, `configure_storage?`), connection `show` / `_header`, routes,
  `config/application.rb` view paths, `config/initializers/integrations.rb`, showcase catalogue,
  `IntegrationSimulatedApiCall.mask_body`.
- No migration: settings live in the connection's JSON; copies are `integration_record_links`.
- Region setup: one app registration per vendor (`post_deploy_steps/document-storage-sync.md`).
