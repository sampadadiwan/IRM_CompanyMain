# SharePoint / OneDrive — real connection: setup and testing

This guide takes you from nothing to a signed-off **real** SharePoint / OneDrive connection on staging. Real means
a Microsoft 365 tenant, not the simulated tenant that **Try a simulated connection** gives you. The connector is
one-way. CapHive copies a firm's investor documents into a SharePoint library or OneDrive folder through Microsoft
Graph. It never deletes or moves anything there.

Deep detail: [document_storage_sync.md](../document_storage_sync.md), firm setup
[sharepoint_setup.md](../sharepoint_setup.md), worked examples
`openspec/changes/document-storage-sync/business-rules.md`. Code: `app/packs/integrations/sharepoint/`,
`app/packs/integrations/document_storage/`.

**You deliver**

- [ ] An Entra app registration for the staging region, with its secret in the region's credentials
- [ ] `integrations:live:readiness[sharepoint]` with no `[MISSING]` line
- [ ] A real connection on a test firm, with a folder chosen
- [ ] `probe`, `exercise … sync` and `report` run, output kept
- [ ] The manual table in section 7 filled in, attached to the report (section 9)
- [ ] Clean-up done (section 8)

## 0. Development or staging

Shared set-up for both environments, including the tunnel, credentials, restarts and commands, is in
[README › Development or staging](README.md#development-or-staging). For SharePoint / OneDrive:

- **Tunnel on development:** Yes. Microsoft sends the browser back after **Connect**.
- **Vendor app:** A separate Entra app registration for development (in your Microsoft 365 developer tenant) and for staging.
- On development, documents are copied only with Sidekiq running. The hourly catch-up doesn't run, so use **Copy all now**.

Register these with the vendor. `readiness` prints them from `BASE_URL`.

| URL | Development | Staging |
|---|---|---|
| Redirect URI (Entra app registration › Authentication › Web) | `https://yourname.ngrok-free.app/integrations/oauth/sharepoint/callback` | `https://dev.altconnects.com/integrations/oauth/sharepoint/callback` (and `.us`) |

Below, commands are written for staging (`RAILS_ENV=staging` on the server). On development, run them in your
checkout without `RAILS_ENV`, and edit `development` credentials instead of `staging.in`.

## 1. What you need

- **A Microsoft 365 tenant you control**, with SharePoint and OneDrive. A Microsoft 365 Developer Program sandbox
  is ideal if you qualify. Otherwise a Microsoft 365 Business Basic/Standard trial (one month) works. Use a work
  account. Personal Microsoft accounts can't sign in: CapHive uses the `organizations` endpoint.
- **Global admin (or Cloud Application Administrator) in that tenant**, to register the app and grant consent.
- **Two users in the tenant**: the one who connects (e.g. `caphive.test@…`), and a second one, used to share and
  remove folder access.
- **A SharePoint site** (e.g. *Fund Operations*) whose **Documents** library holds a folder **Investor Documents**.
  The connecting user needs **Edit** on it.
- **A CapHive test firm on staging** with at least one fund, two investors with commitments, a capital call you
  can generate notices for, and a KYC. You need a user who is **company admin** and **approver** in that firm.
- **CapHive super admin** access to `/admin/entities` (section 4), and ssh to the staging server.
- **Cost:** none: a developer sandbox, or a trial cancelled in time (below). Graph calls are free.

### Set up the Microsoft side (free)

**Get a Microsoft 365 test tenant.** Make **one** test tenant and use it for Teams, SharePoint/OneDrive and
Dynamics 365. If someone on the team already has one, ask for a user in it instead of making another. See
[README › Free test accounts](README.md#free-test-accounts).

1. **If you have a Visual Studio Professional or Enterprise subscription**, try the free E5 developer sandbox first:
   developer.microsoft.com/microsoft-365/dev-program › **Join now**, sign in with the account that holds the
   subscription, and choose **Set up E5 subscription** › **Instant sandbox**. It comes with 25 licences and sample users,
   and it renews as long as the Visual Studio subscription is active. Many accounts get "You don't currently qualify".
   If you do, use step 2.
2. **Otherwise, start a Microsoft 365 Business Basic one-month trial** (microsoft.com › Microsoft 365 › Business ›
   Business Basic › **Try free for one month**).
   - Sign up with the team test mailbox, not your own. When asked, choose a new tenant name, for example
     `caphivetest<yourname>`, which gives you `admin@caphivetest<yourname>.onmicrosoft.com`. You become its global admin.
   - **The trial asks for a card. It is not charged if you cancel within the trial.** Use the card the team uses
     for vendor trials.
   - Set a reminder for day 25 to cancel: admin.microsoft.com › **Billing** › **Your products** › the subscription ›
     **Cancel subscription**.
   - Don't add a custom domain. The `onmicrosoft.com` name is enough.
   - The trial includes 25 licences.
3. **Add the second user.** admin.microsoft.com › **Users** › **Active users** › **Add a user**, for example
   `caphive.test2@caphivetest<yourname>.onmicrosoft.com`, with a Business Basic (or E5) licence. Sign in once as that
   user in a private window and set the password.
4. **Don't use** a personal Microsoft account (outlook.com / hotmail.com) or free Teams: neither has a work tenant.

**Then set up SharePoint and OneDrive in it:**

5. Sign in at `https://caphivetest<yourname>.sharepoint.com` as the admin › **+ Create site** › **Team site** › name
   `Fund Operations`. Add the connecting user as a **Member**. Members can edit.
6. In the site › **Documents** › **+ New** › **Folder** › `Investor Documents`. Upload a PDF or two so the folder isn't
   empty.
7. Sign in to OneDrive (office.com › OneDrive) once as **each** user. A user's OneDrive is created the first time they
   open it, and the OneDrive tests fail with "not found" until then.
8. The second user shares and removes access in the manual tests. Don't make them a site owner.

## 2. Register CapHive with Microsoft (Entra app registration)

Do this once per region (staging.in and staging.us each get their own). Never reuse a registration's secret across
regions.

1. Get the redirect URI from the server (section 6, step 1). It prints the URI to register, built from `BASE_URL`:
   `https://<BASE_URL host>/integrations/oauth/sharepoint/callback`. Staging.in today: `https://dev.altconnects.com/…`.
2. Microsoft Entra admin centre › **App registrations** › **New registration**.
   - Name: `CapHive documents (staging.in)`.
   - Supported account types: **Accounts in any organizational directory (Multitenant)**.
   - Redirect URI: platform **Web**, the URI from step 1.
3. **API permissions** › **Add a permission** › **Microsoft Graph** › **Delegated permissions**. Add exactly these.
   They match `SharepointProvider::SCOPES`:
   `offline_access`, `openid`, `profile`, `User.Read`, `Files.ReadWrite.All`, `Sites.ReadWrite.All`.
4. Click **Grant admin consent for <tenant>**. In a firm's own tenant this is the step their admin does once.
5. **Certificates & secrets** › **New client secret**. Copy the **Value** (not the Secret ID) now. Note the expiry.
   When it expires, every sign-in and token renewal fails (see Troubleshooting).
6. From **Overview**, copy the **Application (client) ID**.

## 3. Add credentials to CapHive

On your machine (you need `config/credentials/staging.in.key`):

```bash
EDITOR=vim bin/rails credentials:edit --environment staging.in
```

Add:

```yaml
integrations:
  sharepoint:
    client_id: "<Application (client) ID>"
    client_secret: "<client secret Value>"
    # Optional — only for integrations:live:contracts (section 6). Remove after testing.
    sandbox:
      credentials:
        access_token: "<a current Graph access token for a tenant user>"
      settings: {}
      external_account_id: "<that user's object id>"
```

If `integrations:` already exists, add `sharepoint:` under it. Don't create a second `integrations:` key.

The encrypted file is in the repo. The deploy links `config/credentials/staging.yml.enc` to `staging.in.yml.enc`.
Get the change onto the server through a normal PR and deploy (`bundle exec cap staging_in deploy`), which restarts
Puma and Sidekiq. If you change the file in place on the server, restart both yourself:

```bash
cd /home/ubuntu/IRM/current
bundle exec pumactl -S /home/ubuntu/IRM/shared/tmp/pids/puma.state restart
sudo systemctl restart sidekiq_IRM_staging
```

Sidekiq matters: copies run in `IntegrationDeliveryJob` and passes in `IntegrationPassJob`. Then run readiness
(section 6, step 1). It must show no `[MISSING]` line.

## 4. Switch it on for the test firm

A CapHive super admin, at **Admin › Entities** › the test firm › **Edit**:

1. **Permissions**: tick **Enable Integrations**. This shows **Settings › Integrations** to company admins.
2. **Enabled integrations**: tick **Sharepoint**. Without it the card says **Not enabled for your firm** with
   **Ask to enable**, and the sign-in is refused.
3. Save.

## 5. Connect for real

As the firm's company admin, on staging:

1. Top menu › **Integrations**. The **SharePoint / OneDrive** card shows **Connect**. If it says **Not set up in
   this region**, the running process has no credentials (section 3).
2. Click **Connect**, sign in as the tenant's connecting user and accept. You land on the connection page with the
   notice **SharePoint / OneDrive connected to …**. The connection is named `SharePoint · <user principal name>`.
3. The **Storage** tab says *Choose the folder in SharePoint / OneDrive that CapHive copies documents into.
   Nothing is copied until you do.* Do test **SP-M2** now, before choosing a folder.
4. **Choose folder** › under **Libraries in SharePoint / OneDrive** pick `Fund Operations / Documents` (sites show
   as `<site> / <library>`, plus `OneDrive` when the user has one) › open **Investor Documents** ›
   **Use Investor Documents**. The tab then shows the path `Fund Operations / Documents / Investor Documents`.
   You must open a folder: CapHive doesn't copy into the top of a library. Only the first 20 sites Graph returns are
   listed.
5. **What CapHive copies**: defaults are **Capital call notices**, **Distribution notices**, **Statements (SOA)**
   and **Agreements and commitment documents** on; **KYC documents** and **Fund documents** off. Leave the defaults
   for now and click **Save**.

Layout in SharePoint (from `DocumentStoragePath`):

```
<folder>/<Fund>/<Investor>/Capital call notices|Distribution notices|Statements|Agreements/<name>.<ext>
<folder>/KYC/<Investor>/<name>.<ext>
<folder>/<Fund>/Fund documents/<name>.<ext>
```

File name = the CapHive document's name plus its file's extension. SharePoint refuses `" * : < > ? / \ | # %`, so
CapHive changes them to `-`. It also drops a trailing dot, adds `_` before reserved names (CON, PRN, AUX, NUL, COM0–9,
LPT0–9, `.lock`, `desktop.ini`, `_vti_…`) and drops a leading `~$`. Folder names are cut to 80 characters and file
names to 150. A file name is shortened further if the whole path would go past 400 characters.

## 6. Automated checks

Run these on the staging server, from `/home/ubuntu/IRM/current`, as `RAILS_ENV=staging bundle exec bin/rails …`.
They are shown below without that prefix.

1. **Readiness**: credentials, redirect URI, sandbox, connection counts.

   ```bash
   bin/rails "integrations:live:readiness[sharepoint]"
   ```

   Good: `[ok]` for `credentials integrations.sharepoint.client_id` and `.client_secret`, and for
   `connector reports configured? = true` and `BASE_URL = https://…`. An `[info]` line gives the redirect URI to
   register. The sandbox line and `real connections: none yet` (or a count by status) are `[info]`. Any `[MISSING]`
   line makes the task abort.

2. **Contracts (optional).** These run `app/packs/integrations/sharepoint/simulator/contracts.yml` against Graph with
   `integrations.sharepoint.sandbox`. Without it you get `No integrations.sharepoint.sandbox credentials: skipped`.

   ```bash
   bin/rails "integrations:live:contracts[sharepoint]"
   ```

   Read the result with care. The access token isn't renewed, so it must be fresh (under an hour old; Graph Explorer
   can give you one). Most contracts name the **simulated** tenant's fixed ids (drive `b!SIMfundops…`, items
   `01SIM…`, site `simulated.sharepoint.com,…`), so on a real tenant they fail with a 400/404. Only
   *The signed-in user*, *The user's OneDrive*, *Sites the user can reach* and *A request without a valid token*
   are meaningful. Treat them as the drift check. The task aborts when anything fails, which is expected here.

3. **Find the connection id.**

   ```bash
   bin/rails "integrations:live:connections[sharepoint]"
   ```

   Good: one line per real connection, `<id> sharepoint connected SharePoint · <upn> <firm> (<entity id>)`.

4. **Probe (read-only).** It renews the sign-in and runs the GET contracts with the connection's own token.

   ```bash
   bin/rails "integrations:live:probe[<id>]"
   ```

   Good: `[ok] status connected`, `[ok] SharePoint / OneDrive switched on for <firm>`,
   `[ok] sign-in renewed: SharePoint / OneDrive accepted CapHive's renewal token`, and `[ok] GET The signed-in user`
   and `GET Sites the user can reach`. GETs that name simulated ids print `[warn]`, and that is expected. A
   `[MISSING] … refused the renewal` line means the connection needs reconnecting.

5. **Exercise.** Storage has one step, `sync`: the same pass as **Copy all now** (`IntegrationPassJob`, trigger
   `manual` → `DocumentStorageBackfill`, after the daily access check). Dry run first, then for real:

   ```bash
   bin/rails "integrations:live:exercise[<id>,sync]"            # [info] dry run: would run sync …
   EXECUTE=1 bin/rails "integrations:live:exercise[<id>,sync]"
   ```

   Good: `[ok] sync: succeeded (Activity entry N; read R, written W, skipped S, failed 0) — W documents queued to
   copy`. "Written" here means *queued*. Sidekiq then copies each document as its own Activity entry. Run it again:
   it should say `0 documents queued to copy`. Add `USER_ID=<id>` to run it as another user. A connection that is not
   Connected or Sync failing is refused (`Connection N is needs_reconnect; reconnect it first`).

6. **Report** after the manual tests. `SINCE` is in hours (default 24), so make it cover your whole test window.

   ```bash
   SINCE=72 bin/rails "integrations:live:report[<id>]"   # Report written: tmp/integration_live/sharepoint-<id>-<stamp>.md
   ```

   What to review in it:
   - Header: Status `connected`, **Enabled for the firm** `yes`.
   - **Activity**: `pass` rows (trigger `manual` = Copy all now, `schedule` = hourly catch-up) with Written = queued
     and the detail in **Error** (e.g. `3 documents queued to copy`). `event_delivery` rows with Event
     `document.ready` / `document.replaced` / `document.deleted`. Each row's detail is in **Error** even when it
     succeeded: `Copied to …`, `New version of …`, `Already copied, unchanged`, `… are switched off for this
     connection`, `Deleted in CapHive on …`. Status `failed` rows are what you investigate.
   - **Linked records**: `Document | file | caphive | N`. N must equal **Copied** on the Storage tab and the files you
     can count in SharePoint.

## 7. Manual tests

Look in three places. **Activity** is the connection's Activity tab (filter **Failed**, buttons **Retry** and
**Retry all failed (n)**). **Storage** is the Storage tab's **Progress** (**Copied**, **Waiting to copy**,
**Failed (last 7 days)**). **SP** is the SharePoint library in the browser.

Two shortcuts help. To run the hourly catch-up now, use
`bin/rails runner 'IntegrationPassJob.perform_now(<id>, "schedule")'`. The access check runs once a day; to force it,
use `bin/rails runner 'DocumentStorageSettings.merge!(IntegrationConnection.find(<id>), "access_checked_at" => nil)'`
and then exercise `sync`.

| ID | Do this | Expect | Where to look |
|---|---|---|---|
| SP-M1 | Connect (section 5) | **Connected** health badge; name `SharePoint · <upn>`; Storage asks for a folder | Connection page |
| SP-M2 | Before choosing a folder, upload a document on a commitment (`/documents/new?document[owner_type]=CapitalCommitment&document[owner_id]=<id>` or the commitment's documents) | Entry **Failed** "Choose the folder CapHive copies into on the Storage tab first"; health stays **Connected** | Activity |
| SP-M3 | Choose the folder (section 5, step 4) | Notice "CapHive copies documents into … Click Copy all now …"; path shown | Storage |
| SP-M4 | Upload "Side letter" (a PDF) on investor A's commitment | Event **Document ready**, **Delivered**, "Copied to Fund Operations / Documents / Investor Documents / <Fund> / <Investor A> / Agreements / Side letter.pdf"; the file opens and is identical | Activity, SP |
| SP-M5 | Capital call › **Generate Documents**; don't approve | No Activity entry for the notices; nothing in SP | Activity, SP |
| SP-M6 | Approve one notice (document page › **Approve**) | Only that one lands in `<Fund>/<Investor>/Capital call notices/`; the others stay out | Activity, SP |
| SP-M7 | Edit the SP-M4 document, choose a different file, save | **Document replaced**, "New version of …"; same file in SP, version history shows 2.0 | Activity, SP › Version history |
| SP-M8 | Upload a KYC document (KYC is off) | **Delivered**, Skipped 1, detail "KYC documents are switched off for this connection"; nothing in SP | Activity |
| SP-M9 | Switch **KYC documents** on › **Save**; upload another KYC document | Notice "CapHive copies … kyc documents."; file in `<folder>/KYC/<Investor>/`. **Copy all now** also copies SP-M8's document | Storage, SP |
| SP-M10 | Upload a document of a kind never copied (a deal's, a template, a portfolio company's) | No Activity entry; nothing in SP | Activity |
| SP-M11 | With documents that were there before connecting, click **Copy all now** (Storage tab or header) | Notice "Sync started. Activity shows the result."; pass **Completed** "N documents queued to copy"; **Waiting to copy** drops to 0, **Copied** rises by N | Activity, Storage |
| SP-M12 | **Copy all now** again | "0 documents queued to copy"; no duplicate files | Activity, SP |
| SP-M13 | Upload a PDF over **4 MB** (e.g. 12 MB), then replace it with another file over 4 MB | Both **Delivered**; size in SP matches. Above `SharepointClient.simple_upload_max` (4 MB) an upload session sends 3.2 MB chunks | Activity, SP |
| SP-M14 | Upload a document named `Q3: notice <draft>? *final*` | File `Q3- notice -draft-- -final-.pdf` | SP |
| SP-M15 | In SP, put your own `Note.pdf` in investor A's Agreements folder; then upload "Note" for investor A in CapHive | Your file is untouched; CapHive's is `Note (<document id>).pdf` | SP |
| SP-M16 | Delete the SP-M4 document in CapHive | **Document deleted**, "Deleted in CapHive on <date>; the copy in SharePoint / OneDrive is kept"; the file is still in SP | Activity, SP |
| SP-M17 | Delete a copied file in SP. Then (a) **Copy all now**, (b) replace that document's file in CapHive | (a) not copied again (it is still linked); (b) "Copied to …" as a new file | Activity, SP |
| SP-M18 | Rename a copied file in SP, or move it to another folder in the same library; then replace it in CapHive | "New version of …" with CapHive's original name in the detail; the new version goes onto your renamed/moved file (same item id); no new file appears | SP |
| SP-M19 | Rename the investor folder CapHive made; then upload a new document for that investor | A new folder with CapHive's name is created for the new document; the old files stay in the renamed folder | SP |
| SP-M20 | Rename the root folder **Investor Documents** in SP; upload a document | Still copied into the renamed folder (same id); the Storage tab and "Copied to" still show the old path until you choose it again | Storage, SP |
| SP-M21 | Delete the root folder in SP; upload a document; then force the access check and exercise `sync` | Upload **Failed** "SharePoint couldn't find the folder or file (it may have been moved or deleted)"; pass **Failed** "The folder … no longer exists in SharePoint / OneDrive. Choose another on the Storage tab". Restore it from the recycle bin, or **Change folder** (documents already copied are not copied again into the new folder) | Activity |
| SP-M22 | Take the connecting user's access away: remove them from the root folder's permissions (second user owns it), then upload | 401/403 → **Failed** "SharePoint / OneDrive refused CapHive's access", health **Needs reconnecting**, red banner with **Reconnect**, one email "Action required: reconnect <firm>'s SharePoint / OneDrive connection" to the company admins; further documents aren't queued. If Graph answers 404 instead, the entry fails "SharePoint couldn't find …" and the health stays Connected. Record which you got | Header, Activity, mailbox |
| SP-M23 | Revoke the sign-in: Entra › Users › the user › **Revoke sessions** (or the enterprise app › Properties › **Enabled for users to sign-in?** = No). Run `probe` | `[MISSING] SharePoint / OneDrive refused the renewal …`. The probe doesn't change status. The connection moves to **Needs reconnecting** at the first copy after the current access token expires (up to ~90 minutes) | probe, header |
| SP-M24 | Restore access; **Reconnect** as the **same** user | Notice "SharePoint / OneDrive connected to …"; **Connected**. Documents approved meanwhile were not queued; the next hourly catch-up or **Copy all now** copies them | Header, Activity |
| SP-M25 | **Reconnect** but sign in as the **second** user | "That sign-in is for a different SharePoint / OneDrive account (…). Sign in to … to reconnect."; nothing changes | Flash |
| SP-M26 | Actions › **Pause**; upload a document; Actions › **Resume** | Banner "Paused by …"; the entry is **Skipped** "Paused". After Resume, the next catch-up (run it now) copies it | Header, Activity |
| SP-M27 | Optional throttling/lock: check out a copied file in SP as the second user, then replace it in CapHive | Graph 423/429 → retried after 1, 2, 5, 10, 15 min (entry stays Running); check it in within that time → **Delivered**. After ~33 min it fails "SharePoint / OneDrive was unavailable". If Graph answers 409, "SharePoint says a file of that name already exists". Record which | Activity |
| SP-M28 | Optional quota: give the site a small storage limit (SharePoint admin centre) and upload past it | 507 → **Failed** "The SharePoint library is full"; only that document; health unchanged | Activity |
| SP-M29 | Admin › Entities: untick **Sharepoint**; upload a document | Health **Not enabled**, banner "SharePoint / OneDrive isn't enabled for your firm …"; no entry for the upload; **Copy all now** isn't offered. Tick it again → the next catch-up copies the upload | Header, Activity |
| SP-M30 | Actions › **Disconnect** › **Disconnect** | **Disconnected**; nothing more is copied; history kept. SharePoint has no token revocation call, so the consent stays in Entra | Header |

## 8. Clean up

1. Disconnect the connection (SP-M30) unless staging should keep it. A new connection into the **same** folder
   doesn't recognise the old copies. Its Copy all now makes `<name> (<document id>).<ext>` duplicates, so give a
   new connection a fresh folder.
2. In the tenant: delete the test folders (CapHive never deletes). Delete the enterprise application (Entra ›
   **Enterprise applications** › CapHive documents › **Properties** › **Delete**) or keep it for the next run.
3. Remove `integrations.sharepoint.sandbox` from the credentials. Keep `client_id`/`client_secret` only if staging
   keeps offering SharePoint.
4. Untick **Sharepoint** for the firm if it shouldn't keep it.
5. Delete the reports in `tmp/integration_live/` on the server once you have attached them.

## 9. Sign-off

1. Run the report (section 6, step 6) with `SINCE` covering the whole test.
2. Copy it off the server: `scp ubuntu@<staging host>:/home/ubuntu/IRM/current/tmp/integration_live/sharepoint-<id>-*.md .`
3. Fill its **Manual review** table with every SP-M row: pass / fail and notes. Where a row says "record which",
   write which answer you got.
4. Attach the report, the `probe` and `exercise` output, and the tester, date, build and environment to the ticket.

## Troubleshooting

| You see | Cause | Fix |
|---|---|---|
| `[MISSING] credentials integrations.sharepoint.client_id` / readiness aborts | Not in this environment's credentials, or the process wasn't restarted | Section 3; restart web and Sidekiq |
| `[warn] BASE_URL = (unset: http://localhost:3000 is used)` | `.env.staging` has no `BASE_URL` | Set it; register the URI readiness then prints |
| Card says **Not set up in this region** | `configured?` is false in the web process | As above |
| Card says **Not enabled for your firm** / "SharePoint / OneDrive isn't enabled for your firm. A company admin can ask CapHive to enable it from the Integrations page." | **Enabled integrations › Sharepoint** is off | Section 4 |
| Microsoft shows `AADSTS50011` (redirect URI mismatch) | The registered URI isn't exactly readiness's | Fix it in the app registration |
| Microsoft asks for admin approval / `AADSTS65001` | No admin consent in that tenant | **Grant admin consent** (section 2, step 4) |
| "SharePoint / OneDrive didn't accept the sign-in. Please click Connect again." | Code exchange failed: wrong or expired secret, URI mismatch. The log shows `[integrations] sign-in exchange failed provider=sharepoint` | Check the secret Value and expiry |
| "That connection link has expired or isn't yours. Please click Connect again." | The sign-in state expired, or it was finished in another browser/session | Start again with **Connect** |
| "Connections can't be made while CapHive support is signed in as you." | Support impersonation | Sign in as the admin yourself |
| "Connection cancelled. Nothing was saved." | Consent was declined | Connect again and accept |
| Storage browser: "No libraries found for this account." | No OneDrive and no reachable sites, or the site isn't in the first 20 Graph returns | Give the user access to the site; use OneDrive |
| "That folder no longer exists in SharePoint / OneDrive. Choose another." | The folder was deleted between browsing and **Use** | Browse again |
| "Choose the folder CapHive copies into on the Storage tab first" | No folder chosen | Section 5, step 4, then **Copy all now** |
| "SharePoint / OneDrive refused CapHive's access" → **Needs reconnecting** | 401 after one renewal, 403, or a refused renewal (revoked sign-in, expired client secret) | Restore access, then **Reconnect** as the same user; for an expired secret, a new secret in credentials and a restart |
| "SharePoint / OneDrive was unavailable" | 423/429/5xx through all five retries | Retry it from Activity (**Retry**) |
| "SharePoint couldn't find the folder or file (it may have been moved or deleted)" | 404: the root or a CapHive folder is gone, or the user can't see it | SP-M21 |
| "SharePoint says a file of that name already exists" / "<name> already exists in SharePoint / OneDrive and wasn't put there by CapHive" | 409, or both `<name>` and `<name> (<id>)` are taken by other files | Rename or remove the other file; **Retry** |
| "The SharePoint library is full" / "SharePoint refused the file as too large" | 507 / 413 | Free space; check the file |
| "SharePoint returned an upload address CapHive doesn't trust" / "SharePoint didn't finish the upload" | The upload session URL wasn't on a Microsoft host, or it ended without an item | Retry; if it repeats, capture `error_detail` from the entry |
| "The document's fund or investor no longer exists in CapHive" / "The document has no file in CapHive" | Owner deleted / no file attached | Expected; nothing to copy |
| Rake: `Connection N is simulated; live checks need a real connection` | You gave a simulated connection's id | Use an id from `integrations:live:connections` |
| Rake: `sync: skipped (…) — Paused` or `— Choose the folder …` | The pass was skipped | Resume / choose the folder |
