# Document Storage Sync: Business Rules

> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Tasks](tasks.md)

- **H** happy · **E** edge · **X** error. Spec short name **DS** integrations/document-storage.
- Scenarios run the real connectors against each vendor's simulated system; real sign-in hosts are stubbed.
- Outlines run for SharePoint, Google Drive and Box unless a row names one.

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Entity | Alpha Capital | Integrations on; showcase prepared (Showcase Fund I, Showcase LP 01–20 with commitments and KYCs) |
| User | Meera | Alpha, company admin |
| Simulated folder | SharePoint: Fund Operations / Documents › Investor Documents; Google Drive: Fund Operations (shared drive) › Investor Documents; Box: All Files › Investor Relations | the "investor folder" |

## 1. Connecting and the Storage tab

Feature: `features/integrations/document_storage.feature`.

| # | Scenario | Given | When | Then | Spec |
|---|---|---|---|---|---|
| H1 | Connect | — | Connect, the vendor grants account acct-4417 | Sent to the vendor's sign-in host; connected as "<Vendor> · meera@alpha.example.com"; no folder; default kinds; security event; Storage tab says "Choose the folder in …" | DS: Connect |
| H2 | Choose the folder | Simulated connection | Browse location › folder › Use | Root path "<location> / <folder>"; the tab shows the layout | DS: Folder |
| E2 | Choose kinds | SharePoint | Switch off all but Capital call notices | Only call notices copied; an agreement isn't | DS: Kinds |
| X4 | Folder gone | Box | Post a folder id that doesn't exist | "That folder no longer exists in Box. Choose another."; no folder saved | DS: Folder |

## 2. Copying

| # | Scenario | Given | When | Then | Spec |
|---|---|---|---|---|---|
| H3 | Agreement copied | Investor folder chosen | Upload "Side letter" for Showcase LP 01 | `<folder>/Showcase Fund I/Showcase LP 01/Agreements/Side letter.pdf`, same SHA-256; Activity "Document ready", Delivered "Copied to …" | DS: Copy |
| H4 | Call notice on approval | — | Generate a notice (unapproved), then approve | Nothing before approval; then in …/Capital call notices | DS: Copy |
| H6 | Replaced → new version | Copied agreement | Replace its file | One file, version 2, the new size; Activity "Document replaced", "New version of …" | DS: Versions |
| H7 | Large file | Thresholds lowered to 1 KB / 32 KB chunks | Upload a 96 KB file | Size matches; 3 chunk requests to the session URL | DS: Large files |
| H8 | Deleted in CapHive | Copied agreement | Delete it | File kept; Activity "Document deleted", "Deleted in CapHive on <date>; the copy in <Vendor> is kept" | DS: Deletions |
| E1 | KYC off by default | Google Drive | Upload a KYC document; switch KYC on; upload another | First: "KYC documents are switched off …", no file; second in …/KYC/Showcase LP 06 | DS: Kinds |
| E3 | No folder yet | Box, no folder | Upload | Failed "Choose the folder CapHive copies into on the Storage tab first"; connection still Connected | DS: Folder |
| E4 | Idempotent | Copied agreement | Same delivery sent again | One file; "Already copied, unchanged" | DS: Copy |
| E7 | SharePoint names | SharePoint | "Q3: notice <draft>? *final*" | "Q3- notice -draft-- -final-.pdf" | DS: Names |
| E8 | Others keep names | Google Drive, Box | "Q3: notice A/B" | "Q3: notice A-B.pdf" | DS: Names |
| E9 | Name taken | Someone's "Side letter.pdf" in the same folder | Upload "Side letter" | Theirs untouched; ours "Side letter (<document id>).pdf" | DS: Names |
| E10 | Deleted in storage | Box copy deleted in Box | Replace the file in CapHive | Copied again as a new file | DS: Versions |
| E11 | Token renewed | Access token expired | Upload | Delivered (one renewal, unseen) | DS: Sessions |
| E12 | Rate limited | Next call 429 / Drive userRateLimitExceeded | Upload | Delivered after 2 attempts; one file | DS: Failures |
| E13 | Console tree | SharePoint copy | Open console › Folders | The tree shows Showcase LP 01 › Side letter.pdf | DS: Simulators |

## 3. Copy all now and the hourly pass

| # | Scenario | Given | When | Then | Spec |
|---|---|---|---|---|---|
| H5 | Copy all now | 3 agreements uploaded before connecting | Copy all now | Pass Completed "3 documents queued to copy"; 3 Delivered; Storage tab 3 copied, 0 waiting | DS: Backfill |
| E5 | Twice | 2 agreements | Copy all now twice | Second: "0 documents queued to copy"; one file each | DS: Backfill |
| E6 | Hourly catch-up | Notice approved by a bulk update (no callbacks) | Catch-up pass | The notice is copied | DS: Backfill |
| E15 | Folder deleted in storage | Box investor folder deleted | Catch-up pass | Pass Failed "The folder All Files / Investor Relations no longer exists in Box. Choose another on the Storage tab" | DS: Failures |

## 4. Failures

| # | Scenario | Given | When | Then | Spec |
|---|---|---|---|---|---|
| X1 | Permission revoked | Every call refused (403) | Two uploads | First Failed "<Vendor> refused CapHive's access"; connection Needs reconnecting; one alert email; the second isn't queued | DS: Failures |
| X2 | Revoked, noticed by the pass | SharePoint, every call refused | Catch-up pass | Pass Failed; Needs reconnecting; one alert | DS: Failures |
| X3 | Unavailable | Google Drive, every call 503 | Upload | Failed "Google Drive was unavailable" after 6 attempts | DS: Failures |

## 5. Isolation and sign-in safety

Feature: `features/security/integrations_document_storage.feature`.

| # | Scenario | When | Then | Spec |
|---|---|---|---|---|
| X5 | Another firm's admin | Opens the tab, browses, posts root, kinds and Copy all now | Every request refused (302/403/404); settings and Activity unchanged | DS: Admins only |
| X6 | Employee | Same, as an employee of Alpha | Refused; nothing changed | DS: Admins only |
| X7 | Other firm's documents | Beta uploads a fund document; then a forged Activity entry on Alpha's connection names it | No copy from the event; the forged entry is skipped "The document no longer exists in CapHive"; no file | DS: Isolation |
| X8 | Reconnect to another account | Reconnect signing in as another account | "That sign-in is for a different …"; still Needs reconnecting with its grant | DS: Connect |
| X9 | Unknown token | A request with a forged token to each simulator | 401 from each; nothing left CapHive | DS: Simulators |

## 6. Showcase

Feature: `features/integrations/showcase_document_storage.feature`.

| # | Scenario | When | Then |
|---|---|---|---|
| H11 | Call notice → storage | Run all of notice_to_sharepoint / notice_to_google_drive / notice_to_box | Passed; step 5 shows …/Showcase Fund I/Showcase LP 01/Capital call notices; step 7 "version 2" |
| E14 | Run twice | Run, reset, run notice_to_box | Passed; one Box connection |

## 7. Contracts

`features/integrations/simulator_contracts.feature` H7 runs the contracts of `sharepoint`, `google_drive` and `box`;
E12 checks every public client method has one.
