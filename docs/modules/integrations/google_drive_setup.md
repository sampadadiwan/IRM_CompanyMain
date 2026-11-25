# Google Drive setup for a firm

CapHive copies investor documents into a Google Drive folder the firm chooses — in My Drive or, better, a **shared
drive** (files then belong to the firm, not to one person). How it works:
[document_storage_sync.md](document_storage_sync.md).

## 1. Before connecting (the firm's Google Workspace admin)

1. Create a shared drive, e.g. *Fund Operations*, and in it a folder for CapHive, e.g. **Investor Documents**.
2. The person who will connect needs **Content manager** (or Manager) on the shared drive.
3. If the Workspace restricts third-party apps (Admin console › Security › API controls), mark **CapHive** as
   *Trusted*; otherwise the sign-in is blocked.

## 2. Connect (a CapHive company admin)

1. Settings › Integrations › Google Drive › **Connect**, sign in and allow access to Google Drive.
2. On the connection's **Storage** tab: **Choose folder** › *Fund Operations (shared drive)* › *Investor Documents* ›
   **Use**.
3. Check the kinds to copy and **Save**; **Copy all now** for documents that already exist.

## 3. Good to know

- Google Drive allows two files of one name in a folder; CapHive still keeps one file per document and adds the
  document id to a name only when someone else's file already uses it.
- A replaced document becomes a new **revision** of the same file (File › Version history).
- Removing CapHive at myaccount.google.com › Security › Third-party access, or removing the person from the shared
  drive, moves the connection to *Needs reconnecting* and emails the firm's admins.
