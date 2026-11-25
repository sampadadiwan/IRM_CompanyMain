# Document Storage Sync: Design

> **Companions:** [Proposal](proposal.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)

## 1. The idea

Three connectors on the existing foundation share one engine. A document event (or a pass) creates an
`IntegrationSyncRun` for one document; `IntegrationDeliveryJob` runs it through the vendor's connector, whose
`deliver_run` is the shared `DocumentStorageSync`. What differs per vendor is sign-in and the client.

```mermaid
flowchart LR
    D["Document saved / approved / replaced / deleted"] --> E["① IntegrationDocumentEvents<br/><i>after commit</i>"]
    E --> R["IntegrationSyncRun per storage connection<br/>(Activity)"]
    P["⑥ Copy all now / hourly pass<br/><i>DocumentStorageBackfill</i>"] --> R
    R --> J["IntegrationDeliveryJob (existing)<br/><i>retries, health, alerts</i>"]
    J --> S["⑤ DocumentStorageSync<br/><i>kind, folder path, names,<br/>record link, lock</i>"]
    S --> C["⑦ SharepointClient / GoogleDriveClient / BoxClient"]
    C --> V["Vendor API"]
    C -.->|simulated| M["⑧ Mock API + simulated drive"]
    T["② Storage tab<br/><i>folder, kinds, progress</i>"] --> S
```

## 2. Decisions

| # | Decision | Why |
|---|---|---|
| D1 | Connectors `sharepoint`, `google_drive`, `box`; owner Entity; capabilities push_events + pull; base `DocumentStorageProvider` | One engine, three thin vendor layers; pull gives the pass (Copy all now, hourly catch-up) for free |
| D2 | Settings (root, kinds, cursor) in the connection's JSON settings | No migration; same place other connectors keep theirs |
| D3 | Document events in their own catalogue (`IntegrationDocumentEvents`), attached to `Document` in the initializer | `IntegrationEvents.keys` feeds Slack and webhook event lists and their payload builders; document events must not appear there |
| D4 | Event tests are attribute checks only; publish looks up connections only when a document of a copied owner type is ready | `documents` is large and saved constantly; no query for the common case |
| D5 | Ready = not a template, and (not subject to approval or approved) — the gate email attachments use | "Released to investors" in CapHive is approval |
| D6 | Replaced = `file_data` changed from a **stored** file to another | Shrine's cache→store promotion also changes `file_data`; it is not a new file |
| D7 | One `IntegrationRecordLink` per (connection, document): remote file id + SHA-256 of the bytes sent | Idempotency (unchanged → skip), new versions to the same id, and the deletion record |
| D8 | Folders found by name each time (per-run cache) and created under a short per-connection Redis lock | Folders renamed or deleted by people are followed; Google Drive allows duplicate names |
| D9 | A name used by a file CapHive didn't put there → `<name> (<document id>)`; never overwrite | Safety: a person's file is never replaced |
| D10 | A per-document Redis lock around a copy | Ready + replaced events together can't make two files |
| D11 | Deletions recorded (Activity), never propagated | One-way; storage is the fund manager's record |
| D12 | Backfill queues one delivery per document (≤ 5,000 a pass), skipping copied and already-queued ones | Per-document Activity, retries and Retry buttons; bounded queue bursts |
| D13 | The pass checks access and the chosen folder once a day | Revoked access or a deleted folder shows even with no document traffic; keeps Box's refresh token alive |
| D14 | Resumable uploads above 4 MB (Graph), 5 MB (Drive), 50 MB (Box) | Vendors' documented limits; one code path per vendor |
| D15 | Upload URLs from a vendor (Graph uploadUrl, Drive Location, Box session endpoints) are followed only on the vendor's own hosts | A tampered answer can't make CapHive post a file elsewhere |
| D16 | Google scope `drive` (restricted) | Choosing an existing folder in a shared drive needs it; `drive.file` would only see CapHive's own files |

## 3. Vendor table (⑦)

| | SharePoint / OneDrive | Google Drive | Box |
|---|---|---|---|
| Sign-in | login.microsoftonline.com/organizations, delegated `Files.ReadWrite.All Sites.ReadWrite.All offline_access` | accounts.google.com, `drive openid email`, offline + consent | account.box.com OAuth 2.0 |
| Account id | `/me` id | Drive `about.user.permissionId` | `/users/me` id |
| Locations | OneDrive + document libraries of up to 20 sites | My Drive + shared drives | All Files |
| Find child | `items/{parent}:/{name}:` | `files.list` q `name = … and 'parent' in parents` | folder items (paged) |
| Create folder | POST children, conflictBehavior fail; 409 → look up | POST files (folder mime) | POST folders; 409 names the conflict |
| New file | PUT `…:/{name}:/content` | multipart upload | form upload to upload.box.com |
| New version | PUT `items/{id}/content` | PATCH media | POST `files/{id}/content` |
| Resumable | createUploadSession, 320 KiB-multiple chunks | `uploadType=resumable`, 308 + Range | upload_sessions, part SHA-1 digests, commit |
| Refused | 401 after renewal, 403 | 401, 403 (not rate limits) | 401, 403 (not storage limit) |
| Transient | 423, 429, 5xx (Retry-After) | 403 rate limits, 429, 5xx | 429, 5xx |
| Revoke | none (Microsoft has no revoke) | oauth2.googleapis.com/revoke | oauth2/revoke |

## 4. Security

- Every connection action: company admin of the connection's own firm with Integrations on (existing policy);
  the Storage tab adds `storage?` / `configure_storage?` on the same rules. Lookups go through `policy_scope`.
- A delivery loads its document with `entity_id` = the connection's firm; a forged entry for another firm's document
  is skipped (X7). Events publish only to the document's own firm's connections.
- Folder choice is re-checked with the vendor (`folder_name`) before it is saved (X4).
- Tokens stay encrypted in `credentials`; never logged (the mock's API log masks Authorization and token params).

## 5. Large tables

Backfill walks `documents` with `in_batches(of: 500)` plucking 7 columns (Document's `after_initialize` reads
columns a narrow `select` leaves out), checks copied / queued per batch with one query each, and finds statement
templates per batch. The Storage tab's counts are `COUNT`s on indexed columns.
