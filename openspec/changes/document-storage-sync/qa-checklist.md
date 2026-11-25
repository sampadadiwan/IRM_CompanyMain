# Document Storage Sync: QA Checklist

> Staging, with simulated connections (Integrations › <vendor> › Try a simulated connection) or the staging apps in
> `post_deploy_steps/document-storage-sync.md`. Repeat the marked rows for SharePoint, Google Drive and Box.

| ☐ | ID | Check | Steps | Expected | P/F |
|---|---|---|---|---|---|
| ☐ | H1 | Connect (×3) | Connect; allow | Connected; Storage tab asks for a folder | |
| ☐ | H2 | Folder (×3) | Choose folder › location › folder › Use | The path shows on the tab | |
| ☐ | H3 | Agreement (×3) | Upload a document on a commitment | In <folder>/<Fund>/<Investor>/Agreements; Activity Delivered "Copied to …" | |
| ☐ | H4 | Notice | Generate call notices; approve one | Only the approved one is copied, under Capital call notices | |
| ☐ | H6 | Version | Replace the file of a copied document | Same file, a new version in the vendor's history | |
| ☐ | H8 | Delete | Delete a copied document | File kept; Activity "Deleted in CapHive …" | |
| ☐ | H5 | Copy all now | Connect a firm with existing documents; Copy all now | Pass "N documents queued"; Storage tab counts move to N copied | |
| ☐ | E2 | Kinds | Switch KYC on; upload a KYC document | In <folder>/KYC/<Investor> | |
| ☐ | X1 | Revoked | Console › Faults › Access refused (every); upload | Needs reconnecting; one email to company admins | |
| ☐ | E13 | Console | Console › Folders | The tree shows what was copied | |
| ☐ | H11 | Showcase | Scenarios › Call notice → SharePoint / Google Drive / Box › Run all | passed | |
| ☐ | Real | Real vendor (one firm) | Connect a real test tenant / Workspace / Box account | A document arrives where expected | |

| Tester | Build | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
