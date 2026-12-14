# SharePoint / OneDrive setup for a firm

CapHive copies investor documents into a SharePoint document library (or a OneDrive folder) the firm chooses. How it
works: [document_storage_sync.md](document_storage_sync.md).

## 1. Before connecting (the firm's Microsoft 365 admin)

1. Pick the library, e.g. site *Fund Operations* › *Documents*, and create a folder for CapHive, e.g.
   **Investor Documents**. CapHive creates everything beneath it.
2. The person who will connect needs **Edit** (Contribute) on that folder.
3. CapHive asks for `Files.ReadWrite.All` and `Sites.ReadWrite.All` (delegated). Most tenants require an
   administrator to consent once: Entra admin centre › Enterprise applications › *CapHive documents* › Permissions ›
   **Grant admin consent**, or approve the request the first sign-in raises.

## 2. Connect (a CapHive company admin)

1. Settings › Integrations › SharePoint / OneDrive › **Connect**, sign in with the Microsoft 365 account above.
2. On the connection's **Storage** tab: **Choose folder** › the site's library › *Investor Documents* › **Use**.
3. Check the kinds to copy (KYC and fund documents are off by default) and **Save**.
4. **Copy all now** to copy documents that already exist. Progress shows on the Storage tab; each document is its own
   Activity entry.

## 3. Good to know

- CapHive acts as the person who connected. If they leave or lose access to the folder, copies fail and the
  connection shows *Needs reconnecting*; another admin reconnects with an account that has access (the same account
  is required to reconnect — a different one must be a new connection).
- SharePoint keeps every replaced file in its **version history**.
- CapHive never deletes or moves anything in SharePoint.
