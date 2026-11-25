# Box setup for a firm

CapHive copies investor documents into a Box folder the firm chooses. How it works:
[document_storage_sync.md](document_storage_sync.md).

## 1. Before connecting (the firm's Box admin)

1. Create a folder for CapHive, e.g. **Investor Relations**, owned by a service or team account rather than one
   person if possible.
2. The person who will connect needs **Editor** (or Co-owner) on that folder.
3. If the enterprise restricts third-party apps (Admin Console › Apps › Custom Apps Manager / Integrations), enable
   **CapHive**.

## 2. Connect (a CapHive company admin)

1. Settings › Integrations › Box › **Connect**, sign in to Box and **Grant access**.
2. On the connection's **Storage** tab: **Choose folder** › *All Files* › *Investor Relations* › **Use**.
3. Check the kinds to copy and **Save**; **Copy all now** for documents that already exist.

## 3. Good to know

- Box names are unique in a folder without regard to case; CapHive adds the document id to a name only when someone
  else's file already uses it.
- A replaced document is uploaded as a **new version** of the same file. Files over 50 MB use Box's chunked upload.
- Box rotates CapHive's refresh token on each use; if the connection is idle for 60 days the token expires and the
  connection shows *Needs reconnecting*.
