# Document storage sync — SharePoint / OneDrive, Google Drive, Box

CapHive copies a fund manager's investor documents into the firm's own document storage, one way. Design and worked
examples: `openspec/changes/document-storage-sync/`. Firm setup: [SharePoint](sharepoint_setup.md),
[Google Drive](google_drive_setup.md), [Box](box_setup.md). App registrations: `post_deploy_steps/document-storage-sync.md`.

## What is copied, and where

| Kind (Storage tab) | CapHive document | Default | Lands in |
|---|---|---|---|
| Capital call notices | documents on an investor's remittance | on | `<folder>/<Fund>/<Investor>/Capital call notices/` |
| Distribution notices | documents on an investor's distribution payment | on | `<folder>/<Fund>/<Investor>/Distribution notices/` |
| Statements (SOA) | commitment documents tagged SOA / investor statement, or generated from such a template | on | `<folder>/<Fund>/<Investor>/Statements/` |
| Agreements and commitment documents | other commitment documents (signed agreements, side letters …) | on | `<folder>/<Fund>/<Investor>/Agreements/` |
| KYC documents | documents on an investor's KYC | **off** | `<folder>/KYC/<Investor>/` |
| Fund documents | documents on the fund itself | **off** | `<folder>/<Fund>/Fund documents/` |

- Never copied: templates, documents of deals, portfolio companies, users or the firm, and anything of another firm.
- Generated documents (notices, statements) are copied **when approved** — the same gate investors and emails use.
- What the fund manager can see is what is copied: the storage belongs to the fund manager, so investor access rules
  don't filter it.
- File names are the document's name plus its file's extension, made safe for the vendor (SharePoint refuses
  `" * : < > ? / \ |`, `#`, `%`, trailing dots and reserved names; Google Drive and Box only `/` and `\`). Folders are
  cut to 80 characters, files to 150, and a SharePoint path to 400.

## When

| CapHive | Storage |
|---|---|
| A document is uploaded, or a generated one approved | copied (Activity: *Document ready*) |
| Its file is replaced | a **new version** of the same file (Activity: *Document replaced*) |
| It is deleted | **kept**; Activity records *Document deleted* with the date |
| Copy all now (Storage tab or header) | every document of the switched-on kinds not yet copied is queued, one Activity entry each |
| Every hour | documents changed since the last pass that aren't copied yet (catches bulk approvals that skip callbacks) |

## Behaviour worth knowing

- **Idempotent.** Each copy is remembered as an `IntegrationRecordLink` (document → remote file id, SHA-256 of what was
  sent). The same document sent again unchanged is *Already copied, unchanged*; Copy all now twice queues nothing new.
- **Collisions.** CapHive never overwrites a file it didn't put there: a name already used by someone else's file
  makes this copy `<name> (<document id>).<ext>`.
- **Deleted in storage.** The next change to the document copies it again as a new file.
- **Large files.** Above 4 MB (SharePoint), 5 MB (Google Drive) or 50 MB (Box) a resumable upload session is used,
  in 3.2 MB / 4 MB / Box-chosen parts.
- **Failures.** Temporary errors (429, 5xx, locked) retry after 1, 2, 5, 10 and 15 minutes. A refused or revoked
  permission (401 after renewal, 403) moves the connection to *Needs reconnecting* and emails the firm's company admins
  once. A full library / quota fails only that document. No folder chosen yet: the document fails with "Choose the
  folder …"; choose it and click Copy all now.
- **Tokens** are encrypted with the connection like every other connector; an expired access token is renewed once,
  unseen (Box and Microsoft rotate the refresh token; it is saved in the same write).

## For developers

| Piece | Where |
|---|---|
| Events | `business_events/services/integration_document_events.rb` (attached to `Document` in `config/initializers/integrations.rb`) |
| Kinds, names, path, settings | `document_storage/services/document_storage_{kinds,names,path,settings}.rb` |
| One copy / Copy all now | `DocumentStorageSync` (delivery job) / `DocumentStorageBackfill` (pass job) |
| Connectors and clients | `sharepoint/`, `google_drive/`, `box/` — `*Provider` < `DocumentStorageProvider`, `*Client` < `DocumentStorageClient` |
| Simulators | `<vendor>/simulator/*` on `DocumentStorageMockApi` and `DocumentStorageSimulatedDrive` (folder tree in the console) |
| Storage tab | `IntegrationDocumentStorageController`, `document_storage/views/integration_document_storage/` |
| Features | `features/integrations/document_storage_*.feature`, `showcase_document_storage.feature`, `security/integrations_document_storage.feature` |
