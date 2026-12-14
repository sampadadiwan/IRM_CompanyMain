# Document Storage Integrations User Guide (SharePoint / OneDrive, Google Drive, Box)

Connect CapHive to your firm's own document storage (SharePoint or OneDrive, Google Drive, or Box) so that investor documents (capital call and distribution notices, statements, agreements and, if you choose, KYC and fund documents) are copied there automatically, filed by fund and investor.

> **Where to find it:** Company menu (house icon, top right) → [**Integrations**](/integration_connections) → **Available systems** tab → **Connect** on the **SharePoint / OneDrive**, **Google Drive** or **Box** card. After signing in, open the connection's **Storage** tab to choose the folder and the kinds of documents to copy. Needs the company admin role, with Integrations and that system enabled for your firm.

---

## Table of Contents

1. [What a storage connection does](#what-a-storage-connection-does)
2. [Before you connect: access in your storage](#before-you-connect-access-in-your-storage)
3. [Connecting and choosing the folder](#connecting-and-choosing-the-folder)
4. [What is copied, and where](#what-is-copied-and-where)
5. [When documents are copied](#when-documents-are-copied)
6. [The Storage tab: progress and Copy all now](#the-storage-tab-progress-and-copy-all-now)
7. [File names, versions and name clashes](#file-names-versions-and-name-clashes)
8. [Lost access, full storage and other failures](#lost-access-full-storage-and-other-failures)
9. [Frequently Asked Questions](#frequently-asked-questions)
10. [Related Guides](#related-guides)

---

## What a storage connection does

- **One way.** CapHive copies its documents into your storage. It never reads your files into CapHive, and it never deletes or moves anything in your storage.
- **Filed for you.** CapHive creates the folders it needs under the folder you choose: one per fund, one per investor, one per kind of document.
- **Kept current.** A document replaced in CapHive becomes a new version of the same file in your storage.
- **Every document is an entry in Activity.** The connection's **Activity** tab shows each copy, what happened and any error, with **Retry** on failed ones.

Investors don't see the connection or your storage. What a fund manager's team can see in CapHive is what is copied: investor access rules don't filter it, because the storage belongs to your firm.

## Before you connect: access in your storage

CapHive acts as the person who signs in, so that person needs write access to the folder CapHive will use.

| System | Create first | Access the signing-in person needs | Admin step that may be needed |
|---|---|---|---|
| SharePoint / OneDrive | A folder, for example **Investor Documents**, in a site's document library (or in OneDrive) | **Edit** on that folder | Many Microsoft 365 tenants need an administrator to approve CapHive's access once (the sign-in asks for it) |
| Google Drive | A folder in a shared drive (recommended: the files then belong to the firm, not one person) or in My Drive | **Content manager** or **Manager** on the shared drive (or edit access to the folder) | If your Google Workspace restricts third-party apps, your admin marks CapHive as trusted |
| Box | A folder, ideally owned by a team or service account | **Editor** or **Co-owner** on that folder | If your Box enterprise restricts apps, your admin enables CapHive |

Use a person or service account that will stay with the firm. If that person leaves or loses access, copies stop until someone reconnects.

## Connecting and choosing the folder

1. Open the Company menu (house icon) → **Integrations** → **Available systems**, and click **Connect** on the system's card.
2. Sign in and allow access. You come back to the connection's page with "… connected to …".
3. On the **Storage** tab, click **Choose folder**. CapHive lists the places your account can reach: SharePoint **Libraries** (your OneDrive and the sites' document libraries), Google **Drives** (My Drive and your shared drives) or Box's **Folder tree**. Open one, then open folders until you reach the right one.
4. Click **Use** followed by the folder's name. CapHive confirms "CapHive copies documents into …". CapHive doesn't copy into the very top of a library or drive, so open a folder first.
5. Under **What CapHive copies**, switch on the kinds you want and click **Save**.
6. Click **Copy all now** to copy the documents you already have.

Nothing is copied until a folder is chosen. You can change it later with **Change folder**; documents already copied stay where they are.

## What is copied, and where

| Kind (on the Storage tab) | Which CapHive documents | On for a new connection | Folder |
|---|---|---|---|
| **Capital call notices** | The notice on each investor's remittance | Yes | *folder* / *Fund* / *Investor* / Capital call notices |
| **Distribution notices** | The notice on each investor's distribution payment | Yes | *folder* / *Fund* / *Investor* / Distribution notices |
| **Statements (SOA)** | Statements of account on a commitment (tagged as a statement, or generated from a statement template) | Yes | *folder* / *Fund* / *Investor* / Statements |
| **Agreements and commitment documents** | Other commitment documents: signed and generated agreements, side letters and so on | Yes | *folder* / *Fund* / *Investor* / Agreements |
| **KYC documents** | Documents on an investor's KYC | No | *folder* / KYC / *Investor* |
| **Fund documents** | Documents kept on the fund itself, such as the PPM or LPA | No | *folder* / *Fund* / Fund documents |

Never copied: templates, documents of deals, portfolio companies, users or the firm itself, and logos or profile images.

## When documents are copied

| In CapHive | In your storage | Activity entry |
|---|---|---|
| A document is uploaded | Copied | **Document ready** |
| A generated document (notice, statement) is approved | Copied. Before approval it waits ("Waiting for approval in CapHive") | **Document ready** |
| A document's file is replaced | A new version of the same file | **Document replaced** |
| A document is deleted | The copy is **kept**; Activity records the deletion and its date | **Document deleted** |
| **Copy all now** | Every document of the switched-on kinds not yet copied is queued, one Activity entry each | **Sync** |
| Every hour | Documents changed since the last check that aren't copied yet are queued (this catches approvals made in bulk) | **Sync** |

## The Storage tab: progress and Copy all now

The **Progress** card shows:

- **Copied** — CapHive documents that have a copy in your storage (also the **Documents copied** figure at the top of the page).
- **Waiting to copy** — copies queued or in progress.
- **Failed (last 7 days)** — copies that failed and haven't gone through since. Open **Activity** to see why and use **Retry** or **Retry all failed**.
- The time and result of the last **Copy all now** or hourly catch-up.

**Copy all now** appears once a folder is chosen and the connection is connected. It queues up to 5,000 documents at a time; when there are more, "More documents are queued by the next hourly catch-up" shows, and the rest follow each hour. Clicking it twice queues nothing new.

## File names, versions and name clashes

- **Names.** A file is named after the CapHive document's name plus its file's extension. Characters a system refuses are replaced (SharePoint refuses quotes, asterisks, colons, angle brackets, question marks, slashes, backslashes, vertical bars, # and %; Google Drive and Box refuse only slashes and backslashes), and long names are shortened (folders to 80 characters, files to 150), so an upload is never refused for its name.
- **Versions.** A replaced document is uploaded as a new version of the same file. SharePoint, Google Drive and Box keep the earlier versions in their version history.
- **Name clashes.** CapHive never overwrites a file it didn't put there. If someone else's file already uses the name, CapHive's copy is named "*name* (*document id*)".
- **Deleted or moved in storage.** If someone deletes CapHive's copy in your storage, the next change to that document copies it again as a new file.
- **Large files** upload in parts automatically. Your system's own file size limit still applies (for example a free Box account's per-file limit).

## Lost access, full storage and other failures

| What happened | What CapHive does |
|---|---|
| A temporary problem (the system is busy, a file is locked, a rate limit) | Retries after 1, 2, 5, 10 and 15 minutes |
| The signed-in person lost access to the folder, or CapHive's access was removed in your system | The connection goes to **Needs reconnecting** and the firm's company admins get one email "Action required: reconnect …'s … connection" |
| The chosen folder was deleted or moved | Once a day CapHive checks the folder; the hourly catch-up then fails in Activity (and on the **Storage** tab's last catch-up line) with "The folder … no longer exists in …. Choose another on the Storage tab" |
| Storage is full ("Google Drive storage is full", "The Box account is out of storage", "The SharePoint library is full") | Only that document fails; free space and click **Retry** |
| No folder chosen yet | Copies fail with "Choose the folder CapHive copies into on the Storage tab first" |
| Nothing has worked for 24 hours | The connection shows **Sync failing** and the company admins get one email "…'s … connection is failing" |

---

## Frequently Asked Questions

### Navigation and getting there

**Where do I connect SharePoint, OneDrive, Google Drive or Box to CapHive?**
Open the Company menu (house icon, top right) → [**Integrations**](/integration_connections), stay on the **Available systems** tab and click **Connect** on the **SharePoint / OneDrive**, **Google Drive** or **Box** card. Sign in, then choose the folder on the connection's **Storage** tab.

**Where do I choose the folder CapHive copies documents into?**
Open the connection (Company menu → **Integrations** → **Connections** tab → its name) and go to the **Storage** tab. Click **Choose folder** (or **Change folder**), open the library or drive and the folder, and click **Use** followed by the folder's name.

**Why don't I see Integrations in the Company menu?**
It shows only to company admins of a firm that has Integrations (or market data feeds) switched on by CapHive. If you are a company admin and don't see it, ask CapHive support to enable Integrations for your firm.

**Why does the storage card say "Not enabled for your firm"?**
CapHive switches each integration on per firm. Click **Ask to enable** on the card and CapHive support gets an email from you. Until then you can't make a real connection.

**Who can set up and change a document storage connection?**
Company admins of your firm, with Integrations and that system enabled. They can choose the folder, switch kinds on and off, run **Copy all now**, retry failures, pause and disconnect. Investors and other employees never see it.

### Creating, updating and managing document storage connections

**How do I choose which kinds of documents are copied?**
On the **Storage** tab, under **What CapHive copies**, switch each kind on or off (capital call notices, distribution notices, statements, agreements, KYC documents, fund documents) and click **Save**. Switching a kind off stops new copies; what was already copied stays.

**How do I copy documents that were in CapHive before we connected?**
Click **Copy all now** on the **Storage** tab (or at the top of the connection page). Every document of the switched-on kinds that isn't copied yet is queued, each with its own Activity entry. Progress shows on the **Storage** tab.

**How do I copy KYC documents to our storage?**
On the **Storage** tab switch on **KYC documents** and click **Save**, then click **Copy all now** for the KYC documents you already have. They go into *folder* / KYC / *Investor*, not under a fund. KYC documents are off unless you switch them on.

**How do I change the folder CapHive copies into?**
On the **Storage** tab click **Change folder**, pick the new folder and click **Use** followed by its name. New copies go there. Documents already copied stay in the old folder and CapHive keeps updating those files when the documents change.

**How do I retry a document that failed to copy?**
Open the connection's **Activity** tab, filter to failed entries and click **Retry** on the entry, or **Retry all failed** at the top. The **Storage** tab's **Failed (last 7 days)** shows how many are waiting.

**How do I reconnect after the connection says Needs reconnecting?**
Click **Reconnect** in the red banner (or **Actions** → **Reconnect**) and sign in again with the same account. A different account can't take over the connection: "That sign-in is for a different … account". Use a new connection for a different account.

**How do I pause or disconnect a document storage connection?**
Use **Actions** → **Pause** on the connection page (and **Resume** later), or click **Disconnect** and confirm. See [Integrations](integrations_user_guide) for what each does.

### Why use document storage integrations

**Why copy CapHive documents into our own SharePoint, Google Drive or Box?**
Your firm keeps its own complete, filed copy of every investor notice, statement and agreement where your team already works, without downloading and re-filing by hand. It also gives you a record outside CapHive for audits and retention.

**Why use a shared drive or a team-owned folder?**
Files in a shared drive or a team-owned folder belong to the firm. If the person who connected leaves, the files stay, and another admin can reconnect without moving anything.

**Why are KYC and fund documents off by default?**
KYC documents hold personal identity and address proofs, and fund documents may be internal. CapHive copies them only when an admin chooses to, so they don't reach a shared folder by accident.

**Why does CapHive keep files in storage after I delete the document in CapHive?**
The copy is one way and CapHive never deletes anything in your storage, so a deletion in CapHive can't remove a file someone relies on. Activity records the deletion and its date; remove the file yourself if you want it gone.

### What happens when I …

**What happens when a capital call notice is generated and approved?**
Nothing is copied while it waits for approval. When it is approved, CapHive copies it to *folder* / *Fund* / *Investor* / Capital call notices and records **Document ready** in Activity. No one is notified.

**What happens when I replace a document's file in CapHive?**
CapHive uploads the new file as a new version of the same file in your storage and records **Document replaced** in Activity. The earlier version stays in the file's version history.

**What happens when I delete a document in CapHive?**
The copy in your storage is kept. Activity records "Deleted in CapHive on …; the copy in … is kept".

**What happens when someone deletes CapHive's copy in our storage?**
Nothing at once. The next time that document changes in CapHive, it is copied again as a new file.

**What happens when a file with the same name already exists in the folder?**
If CapHive didn't put that file there, it never overwrites it: CapHive's copy is named "*name* (*document id*)" instead.

**What happens when I click Copy all now twice?**
The second click queues nothing new: documents already copied or already queued are skipped. It queues up to 5,000 documents at a time, and the rest follow with the hourly catch-up.

**What happens when I disconnect a storage connection?**
CapHive stops copying and deletes the access it stored. Everything already copied stays in your storage, and the connection's Activity history is kept. Connecting again later starts a new connection.

**Who is notified when copying fails?**
The firm's active company admins get one email when the connection needs reconnecting (lost access) and one when nothing has worked for 24 hours. A single document failing (for example storage full) sends no email; it shows in Activity and on the **Storage** tab.

### Troubleshooting and edge cases

**Why is nothing being copied?**
Check the **Storage** tab: a folder must be chosen ("Nothing is copied until you do") and the kinds switched on. Generated notices and statements wait until approved. The connection must be connected, not paused or needing reconnecting, and the system must be enabled for your firm.

**Why does the folder list say no libraries, drives or folders were found?**
The account you signed in with can't see any. Make sure it has access to the site, shared drive or folder, or reconnect with an account that does.

**Why can't I use the top of a library or drive?**
CapHive doesn't copy into the very top of a SharePoint library, a drive or Box's All Files. Open a folder (create one in your storage first, such as **Investor Documents**) and use that.

**Why does the connection say Needs reconnecting?**
The system refused CapHive's access: the person who connected lost access to the folder, left the firm, or CapHive's access was removed. Reconnect with the same account once access is restored, or ask another admin to set up a new connection with an account that has access.

**Why did one document fail with "storage is full" or "library is full"?**
Your Google Drive, Box account or SharePoint library has no space left. Only that document fails. Free space or raise the quota in your storage, then click **Retry** on the entry in Activity.

**Why did a large file fail?**
CapHive uploads large files in parts, but your system's own size limit still applies, for example "SharePoint refused the file as too large" or a free Box account's per-file limit. Raise the limit in your storage or reduce the file, then retry.

**Why does a file name in storage look different from the document name?**
Characters the system refuses are replaced and long names are shortened, so the upload is never refused. A name that clashed with someone else's file also gets the document id added in brackets.

**Why does the hourly catch-up say the chosen folder no longer exists?**
Someone deleted or moved the folder in your storage; CapHive checks it once a day. Choose another with **Change folder** on the **Storage** tab, then click **Copy all now**.

**Why does Disconnect not remove CapHive from SharePoint?**
CapHive deletes the access it stored, but Microsoft gives CapHive no way to withdraw it remotely. To be thorough, your Microsoft admin can remove CapHive's app in your Microsoft Entra admin centre.

---

## Related Guides

- [Integrations](integrations_user_guide) — the Integrations page, connection health, Activity, pause and disconnect.
- [Document Management](../document_management_user_guide) — uploading, replacing and deleting the documents that are copied.
- [Capital Calls](../capital_calls_user_guide) — generating and approving the call notices that are copied.
- [Capital Distributions](../capital_distributions_user_guide) — the distribution notices that are copied.
- [Capital Commitments](../capital_commitments_user_guide) — statements and agreements kept on a commitment.
- [Investor KYC](../investor_kyc_user_guide) — the KYC documents you can choose to copy.
