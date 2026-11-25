# Tasks

> **Depends on:** `integration-connections`, `integration-simulated-systems`, `integration-showcase` (committed).
>
> **Phase gate:** the phase's features green; rubocop and Brakeman on changed files; the real job path on Demo Fund
> (entity 157) with `rails runner`; tell the user to restart web + Sidekiq (new pack folders). IDs from
> [business-rules.md](business-rules.md).

## 1. Engine, connectors, simulators

- [x] 1.1 `IntegrationDocumentEvents` (ready / replaced / deleted on `Document`, after commit, storage connectors only). (D3–D6)
- [x] 1.2 `DocumentStorageKinds`, `DocumentStorageNames`, `DocumentStoragePath`, `DocumentStorageSettings`. (D2, D5, D9)
- [x] 1.3 `DocumentStorageSync` (record links, versions, collisions, locks, deletions) and `DocumentStorageBackfill`. (D7–D12)
- [x] 1.4 `DocumentStorageProvider` / `DocumentStorageClient`; SharePoint, Google Drive, Box providers and clients with resumable uploads. (D1, D14, D15)
- [x] 1.5 Mocks, schemas, seeds, contracts for the three; registries. Real path verified on Demo Fund for all three.

## 2. Storage tab and features

- [x] 2.1 Storage tab (folder browser, kinds, progress), policy `storage?` / `configure_storage?`, routes, Copy all now label. (H2, E2, X4)
- [x] 2.2 Simulator console folder tree.
- [x] 2.3 `document_storage.feature` (H1–H8, E1–E15, X1–X4); `security/integrations_document_storage.feature` (X5–X9); contracts in `simulator_contracts.feature`.

## 3. Showcase, docs, checks

- [x] 3.1 Showcase scenarios `notice_to_sharepoint`, `notice_to_google_drive`, `notice_to_box` (connect on first run). (H11, E14)
- [x] 3.2 Daily access / folder check in the pass. (D13, E15, X2)
- [x] 3.3 `docs/modules/integrations/document_storage_sync.md` and the three setup guides; `post_deploy_steps/document-storage-sync.md`.
- [x] 3.4 Rubocop, Brakeman, related integrations features.
- [ ] 3.5 UI review in a real browser (Storage tab, folder browser, console tree).
- [ ] 3.6 (QA) Staging run of qa-checklist.md.
