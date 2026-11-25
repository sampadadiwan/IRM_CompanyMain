# Box — real connection: setup and testing

This guide takes you from nothing to a signed-off **real** Box connection on staging. Real means a Box account, not
the simulated Box that **Try a simulated connection** gives you. The connector is one-way. CapHive copies a firm's
investor documents into a Box folder through the Box Content API. It never deletes or moves anything there.

Deep detail: [document_storage_sync.md](../document_storage_sync.md), firm setup [box_setup.md](../box_setup.md),
worked examples `openspec/changes/document-storage-sync/business-rules.md`. Code: `app/packs/integrations/box/`,
`app/packs/integrations/document_storage/`.

**You deliver**

- [ ] A Box OAuth 2.0 custom app for the staging region, with its secret in the region's credentials
- [ ] `integrations:live:readiness[box]` with no `[MISSING]` line
- [ ] A real connection on a test firm, with a folder chosen
- [ ] `probe`, `exercise … sync` and `report` run, output kept
- [ ] The manual table in section 7 filled in, attached to the report (section 9)
- [ ] Clean-up done (section 8)

## 0. Development or staging

Shared set-up for both environments, including the tunnel, credentials, restarts and commands, is in
[README › Development or staging](README.md#development-or-staging). For Box:

- **Tunnel on development:** Yes. Box sends the browser back after **Connect**.
- **Vendor app:** One Box custom app per developer for development, one for staging.
- On development, documents are copied only with Sidekiq running. Use **Copy all now** instead of waiting for the catch-up.

Register these with the vendor. `readiness` prints them from `BASE_URL`.

| URL | Development | Staging |
|---|---|---|
| Redirect URI (custom app › Configuration) | `https://yourname.ngrok-free.app/integrations/oauth/box/callback` | `https://dev.altconnects.com/integrations/oauth/box/callback` (and `.us`) |

Below, commands are written for staging (`RAILS_ENV=staging` on the server). On development, run them in your
checkout without `RAILS_ENV`, and edit `development` credentials instead of `staging.in`.

## 1. What you need

- **A Box account for the developer console.** A free Box developer sign-up works. A Box Business trial is better
  if you also want to test the enterprise admin steps (app approval, collaborator roles, storage limits).
- **Two Box users**: user A owns the folder; user B (the one who connects) is invited to it as **Editor**. With a
  single user you can't test removed access, because the owner can't lose access to their own folder.
- **A folder** (e.g. **Investor Relations**) in All Files, owned by user A and shared with user B as Editor.
- **File size limit:** Box plans cap single files (a free account: 250 MB). The large-file test needs a file over
  50 MB, so keep it between 51 MB and the plan limit.
- **A CapHive test firm on staging** with at least one fund, two investors with commitments, a capital call you
  can generate notices for, and a KYC. You need a user who is **company admin** and **approver** there.
- **CapHive super admin** access to `/admin/entities` (section 4), and ssh to the staging server.
- **Cost:** none on a free account. A Business trial is free for its trial period.

### Set up the Box side (free)

1. User A: box.com › **Pricing** › **Individual** › **Sign up free** (10 GB, 250 MB per file) with the team test mailbox.
   No card is asked.
2. User B: a second free account with another address, for example `qa+boxb@…`.
3. As user A: **All Files** › **New** › **Folder** › `Investor Documents` › **Share** › **Invite people**: user B as
   **Editor**. Accept the invite as user B.
4. Open the developer console (app.box.com/developers/console) as **user B**, the one who connects. Section 2 creates
   the app there.
5. Optional: test the enterprise admin steps (app approval, storage limit per user) on a **Box Business trial**
   (14 days). It may ask for a card; set a reminder to cancel. Free accounts skip those tests.

## 2. Register CapHive with Box

Do this once per region. Never reuse an app's credentials across regions.

1. Get the redirect URI from the server (section 6, step 1):
   `https://<BASE_URL host>/integrations/oauth/box/callback`.
2. Box Developer Console › **Create New App** (or **Create Platform App**) › **Custom App** › authentication
   **User Authentication (OAuth 2.0)**. Name `CapHive (staging.in)`.
3. **Configuration** tab:
   - **OAuth 2.0 Redirect URIs**: add the URI from step 1.
   - **Application Scopes**: tick **Read all files and folders stored in Box** and **Write all files and folders
     stored in Box**. Together these are `root_readwrite`, which is what CapHive records as the granted scope.
     CapHive sends no scope in the authorize URL, so the app's configured scopes are what Box grants.
   - CORS domains: none.
   - Copy the **Client ID** and **Client Secret**.
4. Enterprise accounts that restrict third-party apps: Admin Console › **Integrations** › **Platform Apps Manager**
   (older consoles: Apps › Custom Apps Manager) › enable the app. A free account needs no admin step.

Box rotates the refresh token on every renewal, and CapHive saves the new one in the same write. A refresh token
unused for 60 days expires, and the connection then shows **Needs reconnecting**. CapHive's once-a-day access check
renews it while a pass runs.

## 3. Add credentials to CapHive

On your machine (you need `config/credentials/staging.in.key`):

```bash
EDITOR=vim bin/rails credentials:edit --environment staging.in
```

Add:

```yaml
integrations:
  box:
    client_id: "<Client ID>"
    client_secret: "<Client Secret>"
    # Optional — only for integrations:live:contracts (section 6). Remove after testing.
    sandbox:
      credentials:
        access_token: "<a Developer Token from the app's Configuration tab (60 minutes)>"
      settings: {}
      external_account_id: "<the Box user id>"
```

If `integrations:` already exists, add `box:` under it.

The encrypted file is in the repo. The deploy links `config/credentials/staging.yml.enc` to `staging.in.yml.enc`.
Ship it with a normal PR and deploy (`bundle exec cap staging_in deploy`), which restarts Puma and Sidekiq. After an
in-place change on the server, restart both yourself:

```bash
cd /home/ubuntu/IRM/current
bundle exec pumactl -S /home/ubuntu/IRM/shared/tmp/pids/puma.state restart
sudo systemctl restart sidekiq_IRM_staging
```

Then run readiness (section 6, step 1). It must show no `[MISSING]` line.

## 4. Switch it on for the test firm

A CapHive super admin, at **Admin › Entities** › the test firm › **Edit**:

1. **Permissions**: tick **Enable Integrations**.
2. **Enabled integrations**: tick **Box**. Without it the card says **Not enabled for your firm** with
   **Ask to enable**, and the sign-in is refused.
3. Save.

## 5. Connect for real

As the firm's company admin, on staging:

1. Top menu › **Integrations**. The **Box** card shows **Connect**. **Not set up in this region** means the running
   process has no credentials.
2. Click **Connect**, sign in to Box as **user B** and grant access. You land on the connection page with
   **Box connected to …**. The connection is named `Box · <login>`.
3. The **Storage** tab says *Choose the folder in Box that CapHive copies documents into. Nothing is copied until you
   do.* Do test **BX-M2** now.
4. **Choose folder** › under **Folder trees in Box** pick **All Files** (Box has one tree per user) › open
   **Investor Relations** › **Use Investor Relations**. The tab shows `All Files / Investor Relations`. You must
   open a folder: CapHive doesn't copy into the top of a folder tree.
5. **What CapHive copies**: defaults are **Capital call notices**, **Distribution notices**, **Statements (SOA)**
   and **Agreements and commitment documents** on; **KYC documents** and **Fund documents** off. Click **Save**.

Layout (from `DocumentStoragePath`):

```
<folder>/<Fund>/<Investor>/Capital call notices|Distribution notices|Statements|Agreements/<name>.<ext>
<folder>/KYC/<Investor>/<name>.<ext>
<folder>/<Fund>/Fund documents/<name>.<ext>
```

File name = the document's name plus its file's extension. For Box, `/` and `\` and control characters are replaced,
leading and trailing spaces are trimmed, and `.` / `..` get a `_` prefix. Folders are cut to 80 characters, files to
150. Box names are unique in a folder regardless of case, and a file and a folder can't share a name. Box has no
lookup by name, so CapHive lists a folder's items (up to 10 pages of 1,000).

## 6. Automated checks

Run these on the staging server, from `/home/ubuntu/IRM/current`, as `RAILS_ENV=staging bundle exec bin/rails …`.
They are shown below without that prefix.

1. **Readiness**

   ```bash
   bin/rails "integrations:live:readiness[box]"
   ```

   Good: `[ok]` for `credentials integrations.box.client_id` / `.client_secret`, for
   `connector reports configured? = true` and for `BASE_URL = https://…`. An `[info]` line gives the redirect URI to
   register. The sandbox and connection count lines are `[info]`. Any `[MISSING]` aborts the task.

2. **Contracts (optional)**: `contracts.yml` against Box with `integrations.box.sandbox`.

   ```bash
   bin/rails "integrations:live:contracts[box]"
   ```

   A Developer Token lasts 60 minutes, and the task doesn't renew it. Contracts naming the simulated Box's fixed ids
   (`190000000001`, `190000000101`) fail with 404 on a real account. Meaningful ones: *The signed-in user*,
   *All Files, the one location*, *All Files' items*, *A missing folder's items*, *A request without a valid
   token*. **Beware:** *Creating a folder whose name is taken* POSTs a real folder **Investor Relations** into the
   token user's All Files. On the first run Box creates it and answers 201 (reported as a failure). Later runs get the
   expected 409. Delete that folder afterwards if you didn't want it. The task aborts when any contract fails, which is
   expected here.

3. **Connection id**

   ```bash
   bin/rails "integrations:live:connections[box]"
   ```

4. **Probe (read-only towards Box files).** It does renew the sign-in, and Box rotates the refresh token. That is
   safe, because CapHive saves the new token.

   ```bash
   bin/rails "integrations:live:probe[<id>]"
   ```

   Good: `[ok] status connected`, `[ok] Box switched on for <firm>`,
   `[ok] sign-in renewed: Box accepted CapHive's renewal token`, and `[ok] GET The signed-in user`,
   `GET All Files, the one location`, `GET All Files' items`, `GET A missing folder's items`. GETs naming
   simulated ids print `[warn]`, and that is expected. `[MISSING] Box refused the renewal …` means reconnect.

5. **Exercise.** The one step is `sync`: the **Copy all now** pass, after the daily access check.

   ```bash
   bin/rails "integrations:live:exercise[<id>,sync]"
   EXECUTE=1 bin/rails "integrations:live:exercise[<id>,sync]"
   ```

   Good: `[ok] sync: succeeded (Activity entry N; read R, written W, skipped S, failed 0) — W documents queued to
   copy`. Written = queued, and Sidekiq copies each one. A second run says `0 documents queued to copy`.

6. **Report**

   ```bash
   SINCE=72 bin/rails "integrations:live:report[<id>]"   # tmp/integration_live/box-<id>-<stamp>.md
   ```

   Review: header Status `connected` and **Enabled for the firm** `yes`. In **Activity**, the `pass` rows (manual =
   Copy all now, schedule = hourly) with "N documents queued to copy" in **Error**. The `event_delivery` rows
   (`document.ready` / `.replaced` / `.deleted`) carry their detail in **Error** (`Copied to …`, `New version of …`,
   `Already copied, unchanged`, `Deleted in CapHive on …`). Investigate every `failed`. **Linked records**
   `Document | file | caphive | N` must equal **Copied** on the Storage tab.

## 7. Manual tests

Where to look: **Activity** tab (filter **Failed**, **Retry**, **Retry all failed (n)**), **Storage** tab
**Progress** (**Copied**, **Waiting to copy**, **Failed (last 7 days)**), **BX** = Box in the browser.

Shortcuts: `bin/rails runner 'IntegrationPassJob.perform_now(<id>, "schedule")'` runs the hourly catch-up now. To
force the once-a-day access check, run
`bin/rails runner 'DocumentStorageSettings.merge!(IntegrationConnection.find(<id>), "access_checked_at" => nil)'` and
then exercise `sync`.

| ID | Do this | Expect | Where to look |
|---|---|---|---|
| BX-M1 | Connect as user B (section 5) | **Connected**; name `Box · <login>`; Storage asks for a folder | Connection page |
| BX-M2 | Before choosing a folder, upload a document on a commitment (`/documents/new?document[owner_type]=CapitalCommitment&document[owner_id]=<id>`) | **Failed** "Choose the folder CapHive copies into on the Storage tab first"; still **Connected** | Activity |
| BX-M3 | Choose **All Files › Investor Relations** | Notice "CapHive copies documents into All Files / Investor Relations. Click Copy all now …" | Storage |
| BX-M4 | Upload "Side letter" (PDF) on investor A's commitment | **Document ready**, **Delivered**, "Copied to All Files / Investor Relations / <Fund> / <Investor A> / Agreements / Side letter.pdf"; identical file (Box shows its SHA-1 in file info) | Activity, BX |
| BX-M5 | Capital call › **Generate Documents**; don't approve | No Activity entry; nothing in BX | Activity |
| BX-M6 | Approve one notice (document page › **Approve**) | Only it lands in `…/Capital call notices/` | BX |
| BX-M7 | Edit the BX-M4 document, choose a different file, save | **Document replaced**, "New version of …"; same Box file, version badge **V2**. Version history needs a plan that keeps versions | Activity, BX |
| BX-M8 | Upload a KYC document (KYC off) | **Delivered**, Skipped 1, "KYC documents are switched off for this connection"; nothing in BX | Activity |
| BX-M9 | Switch **KYC documents** on › **Save**; upload another KYC document | It lands in `<folder>/KYC/<Investor>/`; **Copy all now** also copies BX-M8's | BX |
| BX-M10 | Upload a document of a kind never copied (deal, template, portfolio company) | No Activity entry | Activity |
| BX-M11 | With documents from before connecting, **Copy all now** | "Sync started. Activity shows the result."; pass **Completed** "N documents queued to copy"; **Copied** rises by N | Activity, Storage |
| BX-M12 | **Copy all now** again | "0 documents queued to copy"; no duplicates | Activity, BX |
| BX-M13 | Upload a PDF over **50 MB** (e.g. 60 MB); then replace it with another over 50 MB | Both **Delivered**, sizes match. Above `BoxClient.simple_upload_max` (50 MB) a chunked upload session is used, in the part size Box answers, committed with the file's SHA-1. If Box answers 202 to the commit, the entry stays Running and retries the whole upload | Activity, BX |
| BX-M14 | Upload a document named `Q3: notice A/B` | File `Q3: notice A-B.pdf` | BX |
| BX-M15 | In BX, add your own `note.PDF` to investor A's Agreements folder; upload "Note" in CapHive | Yours untouched (the match ignores case); CapHive's is `Note (<document id>).pdf` | BX |
| BX-M16 | Create a **file** named exactly like investor B in `<folder>/<Fund>/`; then upload investor B's first document | **Failed** "Box has a file named <Investor B> where CapHive needs a folder" | Activity |
| BX-M17 | Delete the BX-M4 document in CapHive | **Document deleted**, "Deleted in CapHive on <date>; the copy in Box is kept" | Activity, BX |
| BX-M18 | Move a copied file to the Box trash. Then (a) **Copy all now**, (b) replace the document's file | (a) not copied again; (b) "Copied to …" as a new file (a trashed file counts as gone) | BX |
| BX-M19 | Rename a copied file in BX, or move it to another folder; replace it in CapHive | "New version of …"; the version goes onto your renamed/moved file (same id); no new file | BX |
| BX-M20 | Rename the investor folder CapHive made; upload a new document for that investor | A new folder with CapHive's name is created; old files stay where they are | BX |
| BX-M21 | Rename the root folder; upload a document | Still copied into it (same id); the Storage tab path stays the old text until re-chosen | Storage, BX |
| BX-M22 | Trash the root folder (as user A); upload; force the access check and exercise `sync` | Upload **Failed** "Box couldn't find the folder or file (it may have been moved or deleted)"; pass **Failed** "The folder All Files / Investor Relations no longer exists in Box. Choose another on the Storage tab". Restore from trash or **Change folder** (already-copied documents aren't re-copied) | Activity |
| BX-M23 | As user A, change user B's role on the root folder to **Viewer**; upload | 403 → **Failed** "Box refused CapHive's access", **Needs reconnecting**, banner with **Reconnect**, one email "Action required: reconnect <firm>'s Box connection"; later documents not queued | Header, Activity, mailbox |
| BX-M24 | As user A, remove user B from the folder entirely; upload | Box usually answers 404 for items you can't see: **Failed** "Box couldn't find the folder or file …", health stays **Connected**. A 403 behaves as BX-M23. Record which | Activity |
| BX-M25 | Restore Editor; **Reconnect** as user B | "Box connected to …"; **Connected**. Documents approved while it needed reconnecting were not queued; the next catch-up or **Copy all now** copies them | Header, Activity |
| BX-M26 | **Reconnect** signing in as user A | "That sign-in is for a different Box account (…). Sign in to … to reconnect."; nothing changes | Flash |
| BX-M27 | Actions › **Pause**; upload; Actions › **Resume** | "Paused by …"; entry **Skipped** "Paused"; after Resume the next catch-up copies it | Header, Activity |
| BX-M28 | Optional quota: fill the account (free: 10 GB) or set user B's storage limit low (Business Admin Console); upload past it | 403 `storage_limit_exceeded` → **Failed** "The Box account is out of storage"; only that document; health unchanged | Activity |
| BX-M29 | Admin › Entities: untick **Box**; upload a document | **Not enabled** health + banner; no entry for the upload; **Copy all now** isn't offered. Tick it again → next catch-up copies it | Header, Activity |
| BX-M30 | Actions › **Disconnect** › **Disconnect** | **Disconnected**; CapHive revokes the token at Box and wipes its copy; history kept. `probe` now says "no renewable sign-in for Box (nothing to renew)" | Header |

Rate limits (429) and 5xx retry after 1, 2, 5, 10 and 15 minutes (or Box's Retry-After when longer), then fail
"Box was unavailable". They are hard to provoke by hand, and Cucumber covers them.

## 8. Clean up

1. Disconnect (BX-M30) unless staging keeps it. A new connection into the **same** folder doesn't recognise the old
   copies. Its Copy all now makes `<name> (<document id>).<ext>` duplicates, so use a fresh folder.
2. Delete the test folders in Box, including any **Investor Relations** the contracts task created in All Files.
3. Remove `integrations.box.sandbox` from the credentials. Keep the app only if staging keeps offering Box.
4. Untick **Box** for the firm if it shouldn't keep it.
5. Delete the attached reports from `tmp/integration_live/` on the server.

## 9. Sign-off

1. Run the report with `SINCE` covering the whole test.
2. `scp ubuntu@<staging host>:/home/ubuntu/IRM/current/tmp/integration_live/box-<id>-*.md .`
3. Fill its **Manual review** table with every BX-M row. For "record which" rows, write what you saw.
4. State the Box plan you tested on. Attach the report, the `probe` and `exercise` output, tester, date, build and
   environment.

## Troubleshooting

| You see | Cause | Fix |
|---|---|---|
| `[MISSING] credentials integrations.box.client_id` | Not in this environment's credentials, or not restarted | Section 3 |
| Card **Not set up in this region** | `configured?` false in the web process | Section 3, restart |
| Card **Not enabled for your firm** / "Box isn't enabled for your firm. A company admin can ask CapHive to enable it from the Integrations page." | **Enabled integrations › Box** off | Section 4 |
| Box: `redirect_uri_mismatch` / "The redirect URI is missing or doesn't match" | The app's redirect URI isn't exactly readiness's | Fix it on the Configuration tab |
| Box: the app is disabled / unauthorised for the enterprise | The admin restricts third-party apps | Platform Apps Manager (section 2, step 4) |
| "Box didn't accept the sign-in. Please click Connect again." | Code exchange failed: wrong secret, URI mismatch. Log `[integrations] sign-in exchange failed provider=box` | Check Client Secret |
| "That connection link has expired or isn't yours. Please click Connect again." | Sign-in state expired or another session | **Connect** again |
| "Connection cancelled. Nothing was saved." | Access denied on Box's consent page | Connect and grant |
| "Choose the folder CapHive copies into on the Storage tab first" | No folder chosen | Section 5, then **Copy all now** |
| "Box refused CapHive's access" → **Needs reconnecting** | 401 after renewal, 403 (not storage), or a refused renewal (refresh token expired after 60 days idle, app disabled, secret reset) | Fix access, **Reconnect** as the same user |
| "Box was unavailable" | 429/5xx through all retries | **Retry** |
| "Box is still processing the upload" (in the entry's detail) | Commit answered 202; retried | Wait for the retry |
| "Box couldn't find the folder or file (it may have been moved or deleted)" | 404: gone, trashed or not visible | BX-M22 / BX-M24 |
| "Box has a file named <name> where CapHive needs a folder" | A file uses a folder name CapHive needs | Rename that file; **Retry** |
| "Box says an item of that name already exists" / "<name> already exists in Box and wasn't put there by CapHive" | 409, or both names are taken by others | Rename theirs; **Retry** |
| "The Box account is out of storage" | `storage_limit_exceeded` | Free space |
| "Box rejected the request (<code>)" | Another 4xx (e.g. a file over the plan's size limit) | Read `error_detail` on the entry |
| "Box returned an upload address CapHive doesn't trust" / "Box didn't finish the upload" / "Box didn't return the uploaded file" | Session endpoints not on `upload.box.com`, or no entries back | Retry; capture the detail |
| Rake `Connection N is simulated …` / `… is needs_reconnect; reconnect it first` | Wrong id / not deliverable | `integrations:live:connections`; reconnect |
