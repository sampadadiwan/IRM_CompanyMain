# Google Drive — real connection: setup and testing

This guide takes you from nothing to a signed-off **real** Google Drive connection on staging. Real means a Google
Workspace domain, not the simulated Drive that **Try a simulated connection** gives you. The connector is one-way.
CapHive copies a firm's investor documents into a folder in My Drive or a shared drive through the Drive API v3. It
never deletes or moves anything there.

Deep detail: [document_storage_sync.md](../document_storage_sync.md), firm setup
[google_drive_setup.md](../google_drive_setup.md), worked examples
`openspec/changes/document-storage-sync/business-rules.md`. Code: `app/packs/integrations/google_drive/`,
`app/packs/integrations/document_storage/`.

**You deliver**

- [ ] A Google Cloud OAuth client for the staging region, with its secret in the region's credentials
- [ ] `integrations:live:readiness[google_drive]` with no `[MISSING]` line
- [ ] A real connection on a test firm, with a shared-drive folder chosen
- [ ] `probe`, `exercise … sync` and `report` run, output kept
- [ ] The manual table in section 7 filled in, attached to the report (section 9)
- [ ] Clean-up done (section 8)

## 0. Development or staging

Shared set-up for both environments, including the tunnel, credentials, restarts and commands, is in
[README › Development or staging](README.md#development-or-staging). For Google Drive:

- **Tunnel on development:** Yes. Google sends the browser back after **Connect**.
- **Vendor app:** One Google Cloud project per developer for development, consent screen **Internal** in your test Workspace. One for staging. Google also accepts several redirect URIs on one client.
- On development, documents are copied only with Sidekiq running. Use **Copy all now** instead of waiting for the catch-up.

Register these with the vendor. `readiness` prints them from `BASE_URL`.

| URL | Development | Staging |
|---|---|---|
| Authorized redirect URI (OAuth client) | `https://yourname.ngrok-free.app/integrations/oauth/google_drive/callback` | `https://dev.altconnects.com/integrations/oauth/google_drive/callback` (and `.us`) |

Below, commands are written for staging (`RAILS_ENV=staging` on the server). On development, run them in your
checkout without `RAILS_ENV`, and edit `development` credentials instead of `staging.in`.

## 1. What you need

- **A Google Workspace test domain you administer.** The 14-day trial is fine. Pick an edition that has **shared
  drives**. A consumer `@gmail.com` account can test My Drive only.
- **Two users in the domain**: the one who connects (e.g. `caphive.test@…`), and a second one, used to share and
  remove access.
- **A shared drive** (e.g. *Fund Operations*) holding a folder **Investor Documents**. The connecting user needs
  **Content manager** (or Manager) on it.
- **A Google Cloud project** created inside that Workspace organisation. You need it for the Internal consent
  screen below.
- **OAuth verification status.** CapHive asks for `https://www.googleapis.com/auth/drive`, a **restricted** scope.
  - **Internal** user type (recommended for staging): only users of your test domain can sign in. You don't need
    verification, and refresh tokens don't expire.
  - **External**, publishing status **Testing**: only the listed test users (up to 100) can sign in, and Google
    makes **refresh tokens expire after 7 days**. The connection then goes to **Needs reconnecting** a week later.
    That is Google's rule, not a CapHive fault.
  - **External, In production** needs Google's verification, including the security assessment. That is
    production's job (`post_deploy_steps/document-storage-sync.md`), not this test.
- **A CapHive test firm on staging** with at least one fund, two investors with commitments, a capital call you
  can generate notices for, and a KYC. You need a user who is **company admin** and **approver** there.
- **CapHive super admin** access to `/admin/entities` (section 4), and ssh to the staging server.
- **Cost:** none with personal Gmail accounts. A Workspace trial is free if you cancel within 14 days. Drive API calls are free within quota.

### Set up the Google side

Choose one of these:

**A. Free, no card: two personal Gmail accounts.** Covers My Drive tests only.

1. Create two Gmail accounts (accounts.google.com › **Create account**), for example `caphive.test.a@gmail.com` and
   `caphive.test.b@gmail.com`.
2. Create the Google Cloud project with account A (console.cloud.google.com › **New project**). No billing account is
   needed for the Drive API.
3. On the OAuth consent screen, choose **External**, leave it in **Testing** and add both accounts as **test users**.
   Expect a reconnect every **7 days**, because Google expires Testing tokens.
4. In account A's My Drive, create **Investor Documents** and share it with account B as **Editor**.
5. Mark the shared-drive tests "n/a: personal accounts" in the sign-off.

**B. Full test, card needed but not charged: a Google Workspace 14-day trial.** Covers shared drives and an Internal
consent screen.

1. workspace.google.com › **Get started** › **Business Standard**. Up to 10 users are free for 14 days.
2. You need a domain or subdomain the team controls, and DNS access to verify it. Ask ops for one, for example
   `gtest.<our domain>`. Don't buy one for this.
3. Google asks for a payment method; it isn't charged until the trial ends. Set a reminder for day 12 to cancel:
   admin.google.com › **Billing** › **Subscriptions** › **Cancel subscription**.
4. Admin console › **Directory** › **Users** › **Add new user** for the second user.
5. drive.google.com › **Shared drives** › **New** › `Fund Operations`. Create the folder **Investor Documents** in it, and
   add the connecting user as **Content manager**.
6. Create the Google Cloud project while signed in as a Workspace user, so it belongs to that organisation and
   **Internal** is offered.

## 2. Register CapHive with Google

Do this once per region. Never reuse a client across regions.

1. Get the redirect URI from the server (section 6, step 1):
   `https://<BASE_URL host>/integrations/oauth/google_drive/callback`.
2. Google Cloud console, your project › **APIs & Services** › **Library** › enable **Google Drive API**.
3. Set up the OAuth consent screen. Newer consoles call it **Google Auth Platform**, with **Branding**,
   **Audience** and **Data Access**.
   - App name `CapHive (staging)`, support email, authorised domain = the `BASE_URL` host's domain.
   - User type / Audience: **Internal**. If you must use External, add both test users under **Test users**.
   - Scopes / Data Access: `openid`, `.../auth/userinfo.email` (shows as `email`) and
     `https://www.googleapis.com/auth/drive`. These match `GoogleDriveProvider::SCOPES`.
4. **Credentials** (or **Clients**) › **Create OAuth client ID** › **Web application**. Under **Authorised redirect
   URIs**, add the URI from step 1. Copy the **Client ID** and **Client secret**.
5. If the test domain restricts third-party apps (Admin console › Security › Access and data control ›
   **API controls**), mark the client as **Trusted**. Otherwise the sign-in is blocked.

CapHive's sign-in sends `access_type=offline` and `prompt=consent`, so Google returns a refresh token on every
sign-in, reconnects included.

## 3. Add credentials to CapHive

On your machine (you need `config/credentials/staging.in.key`):

```bash
EDITOR=vim bin/rails credentials:edit --environment staging.in
```

Add:

```yaml
integrations:
  google_drive:
    client_id: "<…apps.googleusercontent.com>"
    client_secret: "<client secret>"
    # Optional — only for integrations:live:contracts (section 6). Remove after testing.
    sandbox:
      credentials:
        access_token: "<a current access token with the drive scope>"
      settings: {}
      external_account_id: "<the user's Drive permissionId>"
```

If `integrations:` already exists, add `google_drive:` under it.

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
2. **Enabled integrations**: tick **Google Drive**. Without it the card says **Not enabled for your firm** with
   **Ask to enable**, and the sign-in is refused.
3. Save.

## 5. Connect for real

As the firm's company admin, on staging:

1. Top menu › **Integrations**. The **Google Drive** card shows **Connect**. **Not set up in this region** means the
   running process has no credentials.
2. Click **Connect**, choose the test user and allow access to Google Drive. You land on the connection page with
   **Google Drive connected to …**. The connection is named `Google Drive · <email>`.
3. The **Storage** tab says *Choose the folder in Google Drive that CapHive copies documents into. Nothing is copied
   until you do.* Do test **GD-M2** now.
4. **Choose folder** › under **Drives in Google Drive** pick `Fund Operations (shared drive)` (or `My Drive`) › open
   **Investor Documents** › **Use Investor Documents**. The tab shows
   `Fund Operations (shared drive) / Investor Documents`. You must open a folder: CapHive doesn't copy into the top
   of a drive.
5. **What CapHive copies**: defaults are **Capital call notices**, **Distribution notices**, **Statements (SOA)**
   and **Agreements and commitment documents** on; **KYC documents** and **Fund documents** off. Click **Save**.

Layout (from `DocumentStoragePath`):

```
<folder>/<Fund>/<Investor>/Capital call notices|Distribution notices|Statements|Agreements/<name>.<ext>
<folder>/KYC/<Investor>/<name>.<ext>
<folder>/<Fund>/Fund documents/<name>.<ext>
```

File name = the document's name plus its file's extension. For Google Drive only `/` and `\` are replaced (by `-`).
Folders are cut to 80 characters, files to 150. Drive allows two files with one name. CapHive still keeps one file
per document, and it creates folders under a lock so two documents for a new investor don't make two folders.

## 6. Automated checks

Run these on the staging server, from `/home/ubuntu/IRM/current`, as `RAILS_ENV=staging bundle exec bin/rails …`.
They are shown below without that prefix.

1. **Readiness**

   ```bash
   bin/rails "integrations:live:readiness[google_drive]"
   ```

   Good: `[ok]` for `credentials integrations.google_drive.client_id` / `.client_secret`, for
   `connector reports configured? = true` and for `BASE_URL = https://…`. An `[info]` line gives the redirect URI to
   register. The sandbox and connection count lines are `[info]`. Any `[MISSING]` aborts the task.

2. **Contracts (optional)**: `contracts.yml` against Drive with `integrations.google_drive.sandbox`.

   ```bash
   bin/rails "integrations:live:contracts[google_drive]"
   ```

   The token isn't renewed, so it must be under an hour old (the OAuth 2.0 Playground with the drive scope can
   give you one). Many contracts name the simulated Drive's fixed ids (`0ASIMfundops…`, `1SIMinvestordocs…`,
   `1SIMreadme…`), so on a real domain they fail with 404 or an empty list. The writes (folder create, uploads)
   target those ids and are refused. Meaningful ones: *The signed-in user*, *Shared drives*,
   *A missing file is notFound*, *A query Drive doesn't understand*, *A request without a valid token*. The task
   aborts when any contract fails, which is expected here.

3. **Connection id**

   ```bash
   bin/rails "integrations:live:connections[google_drive]"
   ```

4. **Probe (read-only)**

   ```bash
   bin/rails "integrations:live:probe[<id>]"
   ```

   Good: `[ok] status connected`, `[ok] Google Drive switched on for <firm>`,
   `[ok] sign-in renewed: Google Drive accepted CapHive's renewal token`, `[ok] GET The signed-in user` and
   `GET Shared drives`. GETs naming simulated ids print `[warn]`, and that is expected.
   `[MISSING] Google Drive refused the renewal (invalid_grant)` means the refresh token is dead. Typical causes are
   a revoke, a password change, or the 7-day Testing expiry.

5. **Exercise.** The one step is `sync`: the **Copy all now** pass, after the daily access check.

   ```bash
   bin/rails "integrations:live:exercise[<id>,sync]"
   EXECUTE=1 bin/rails "integrations:live:exercise[<id>,sync]"
   ```

   Good: `[ok] sync: succeeded (Activity entry N; read R, written W, skipped S, failed 0) — W documents queued to
   copy`. Written = queued, and Sidekiq copies each one. A second run says `0 documents queued to copy`.

6. **Report**

   ```bash
   SINCE=72 bin/rails "integrations:live:report[<id>]"   # tmp/integration_live/google_drive-<id>-<stamp>.md
   ```

   Review: header Status `connected` and **Enabled for the firm** `yes`. In **Activity**, the `pass` rows (manual =
   Copy all now, schedule = hourly) with "N documents queued to copy" in **Error**. The `event_delivery` rows
   (`document.ready` / `.replaced` / `.deleted`) carry their detail in **Error** (`Copied to …`, `New version of …`,
   `Already copied, unchanged`, `Deleted in CapHive on …`). Investigate every `failed`. **Linked records**
   `Document | file | caphive | N` must equal **Copied** on the Storage tab.

## 7. Manual tests

Where to look: **Activity** tab (filter **Failed**, **Retry**, **Retry all failed (n)**), **Storage** tab
**Progress** (**Copied**, **Waiting to copy**, **Failed (last 7 days)**), **GD** = Google Drive in the browser.

Shortcuts: `bin/rails runner 'IntegrationPassJob.perform_now(<id>, "schedule")'` runs the hourly catch-up now. To
force the once-a-day access check, run
`bin/rails runner 'DocumentStorageSettings.merge!(IntegrationConnection.find(<id>), "access_checked_at" => nil)'` and
then exercise `sync`.

| ID | Do this | Expect | Where to look |
|---|---|---|---|
| GD-M1 | Connect (section 5) | **Connected**; name `Google Drive · <email>`; Storage asks for a folder | Connection page |
| GD-M2 | Before choosing a folder, upload a document on a commitment (`/documents/new?document[owner_type]=CapitalCommitment&document[owner_id]=<id>`) | **Failed** "Choose the folder CapHive copies into on the Storage tab first"; still **Connected** | Activity |
| GD-M3 | Choose the shared-drive folder | Notice "CapHive copies documents into … Click Copy all now …" | Storage |
| GD-M4 | Upload "Side letter" (PDF) on investor A's commitment | **Document ready**, **Delivered**, "Copied to Fund Operations (shared drive) / Investor Documents / <Fund> / <Investor A> / Agreements / Side letter.pdf"; identical file; owned by the shared drive | Activity, GD |
| GD-M5 | Capital call › **Generate Documents**; don't approve | No Activity entry; nothing in GD | Activity |
| GD-M6 | Approve one notice (document page › **Approve**) | Only it lands in `…/Capital call notices/` | GD |
| GD-M7 | Edit the GD-M4 document, choose a different file, save | **Document replaced**, "New version of …"; same file id in GD; **Manage versions** shows two | Activity, GD |
| GD-M8 | Upload a KYC document (KYC off) | **Delivered**, Skipped 1, "KYC documents are switched off for this connection"; nothing in GD | Activity |
| GD-M9 | Switch **KYC documents** on › **Save**; upload another KYC document | It lands in `<folder>/KYC/<Investor>/`; **Copy all now** also copies GD-M8's | GD |
| GD-M10 | Upload a document of a kind never copied (deal, template, portfolio company) | No Activity entry | Activity |
| GD-M11 | With documents from before connecting, **Copy all now** | "Sync started. Activity shows the result."; pass **Completed** "N documents queued to copy"; **Copied** rises by N | Activity, Storage |
| GD-M12 | **Copy all now** again | "0 documents queued to copy"; no duplicates | Activity, GD |
| GD-M13 | Upload a PDF over **5 MB** (e.g. 12 MB); then replace it with another over 5 MB | Both **Delivered**, sizes match. Above `GoogleDriveClient.simple_upload_max` (5 MB) a resumable session sends 4 MB chunks | Activity, GD |
| GD-M14 | Upload a document named `Q3: notice A/B` | File `Q3: notice A-B.pdf` (only `/` changes) | GD |
| GD-M15 | In GD, add your own `Note.pdf` to investor A's Agreements folder; upload "Note" in CapHive | Yours untouched; CapHive's is `Note (<document id>).pdf` | GD |
| GD-M16 | Delete the GD-M4 document in CapHive | **Document deleted**, "Deleted in CapHive on <date>; the copy in Google Drive is kept" | Activity, GD |
| GD-M17 | Move a copied file to the trash in GD. Then (a) **Copy all now**, (b) replace the document's file | (a) not copied again; (b) "Copied to …" as a new file (a trashed file counts as gone) | GD |
| GD-M18 | Rename a copied file in GD, or move it to another folder; replace it in CapHive | "New version of …"; the version goes onto your renamed/moved file (same id); no new file | GD |
| GD-M19 | Rename the investor folder CapHive made; upload a new document for that investor | A new folder with CapHive's name is created; old files stay where they are | GD |
| GD-M20 | Rename the root folder; upload a document | Still copied into it (same id); the Storage tab path stays the old text until re-chosen | Storage, GD |
| GD-M21 | Trash the root folder; upload a document; force the access check and exercise `sync` | Pass **Failed** "The folder … no longer exists in Google Drive. Choose another on the Storage tab". The upload before the check may fail "Google Drive couldn't find the folder or file …" or be created inside the trashed folder. Record which. Restore from trash or **Change folder** (already-copied documents aren't re-copied) | Activity, GD |
| GD-M22 | Downgrade the connecting user on the shared drive to **Viewer**; upload | 403 → **Failed** "Google Drive refused CapHive's access", **Needs reconnecting**, banner with **Reconnect**, one email "Action required: reconnect <firm>'s Google Drive connection"; later documents not queued | Header, Activity, mailbox |
| GD-M23 | Remove the user from the shared drive entirely; upload | Drive usually answers 404 for items you can't see: **Failed** "Google Drive couldn't find the folder or file (it may have been moved or deleted)", health stays **Connected**. A 403 behaves as GD-M22. Record which | Activity |
| GD-M24 | Revoke: the user's myaccount.google.com › Security › third-party connections › CapHive › remove access. Run `probe`, then upload | Probe `[MISSING] Google Drive refused the renewal …`; the upload → **Needs reconnecting** + one email | probe, header |
| GD-M25 | **Reconnect** as the same user | "Google Drive connected to …"; **Connected**. Documents approved while it needed reconnecting were not queued; the next catch-up or **Copy all now** copies them | Header, Activity |
| GD-M26 | **Reconnect** signing in as the second user | "That sign-in is for a different Google Drive account (…). Sign in to … to reconnect."; nothing changes | Flash |
| GD-M27 | Actions › **Pause**; upload; Actions › **Resume** | "Paused by …"; entry **Skipped** "Paused"; after Resume the next catch-up copies it | Header, Activity |
| GD-M28 | Optional quota: give the shared drive (or the user) a small storage limit in the Admin console; upload past it | 403 `storageQuotaExceeded` → **Failed** "Google Drive storage is full"; only that document; health unchanged | Activity |
| GD-M29 | Admin › Entities: untick **Google Drive**; upload a document | **Not enabled** health + banner; no entry for the upload; **Copy all now** isn't offered. Tick it again → next catch-up copies it | Header, Activity |
| GD-M30 | Actions › **Disconnect** › **Disconnect** | **Disconnected**; CapHive revokes the token at Google (CapHive disappears from the user's third-party access list); history kept | Header, Google account |

Rate limits (403 `userRateLimitExceeded`/`rateLimitExceeded`, 429, 5xx) retry after 1, 2, 5, 10 and 15 minutes,
then fail "Google Drive was unavailable". They are hard to provoke by hand, and Cucumber covers them (E12, X3).

## 8. Clean up

1. Disconnect (GD-M30) unless staging keeps it. A new connection into the **same** folder doesn't recognise the old
   copies. Its Copy all now makes `<name> (<document id>).<ext>` duplicates, so use a fresh folder.
2. Delete the test folders in the shared drive. Remove the test users from the consent screen if you used External.
3. Remove `integrations.google_drive.sandbox` from the credentials. Keep the client only if staging keeps
   offering Google Drive.
4. Untick **Google Drive** for the firm if it shouldn't keep it.
5. Delete the attached reports from `tmp/integration_live/` on the server.

## 9. Sign-off

1. Run the report with `SINCE` covering the whole test.
2. `scp ubuntu@<staging host>:/home/ubuntu/IRM/current/tmp/integration_live/google_drive-<id>-*.md .`
3. Fill its **Manual review** table with every GD-M row. For "record which" rows, write what you saw.
4. State the consent-screen user type you tested with (Internal / External Testing). Attach the report, the
   `probe` and `exercise` output, tester, date, build and environment.

## Troubleshooting

| You see | Cause | Fix |
|---|---|---|
| `[MISSING] credentials integrations.google_drive.client_id` | Not in this environment's credentials, or not restarted | Section 3 |
| Card **Not set up in this region** | `configured?` false in the web process | Section 3, restart |
| Card **Not enabled for your firm** / "Google Drive isn't enabled for your firm. A company admin can ask CapHive to enable it from the Integrations page." | **Enabled integrations › Google Drive** off | Section 4 |
| Google: `Error 400: redirect_uri_mismatch` | Authorised redirect URI isn't exactly readiness's | Fix it on the OAuth client |
| Google: "Access blocked: … has not completed the Google verification process" / `access_denied` | External + Testing and the user isn't a test user, or the domain blocks the app | Add the test user, use Internal, or trust the app in API controls |
| "Google Drive didn't accept the sign-in. Please click Connect again." | Code exchange failed: wrong secret, URI mismatch. Log `[integrations] sign-in exchange failed provider=google_drive` | Check the client secret |
| "That connection link has expired or isn't yours. Please click Connect again." | Sign-in state expired or another session | **Connect** again |
| "Connection cancelled. Nothing was saved." | Consent declined | Connect and allow |
| Browser: "No drives found for this account." | Never shown for Drive: **My Drive** is always listed. If shared drives are missing, the user isn't a member | Add them to the shared drive |
| "Choose the folder CapHive copies into on the Storage tab first" | No folder chosen | Section 5, then **Copy all now** |
| "Google Drive refused CapHive's access" → **Needs reconnecting** | 401 after renewal, 403 (not quota or rate), or `invalid_grant` on renewal (revoked, 7-day Testing expiry) | Fix access, **Reconnect** as the same user |
| A week after connecting, **Needs reconnecting** for no reason | External + Testing consent screen: Google expires refresh tokens after 7 days | Use Internal, or reconnect |
| "Google Drive was unavailable" | Rate limits / 5xx through all retries | **Retry** |
| "Google Drive couldn't find the folder or file (it may have been moved or deleted)" | 404: gone, trashed, or not visible to the user | GD-M21 / GD-M23 |
| "Google Drive storage is full" | `storageQuotaExceeded` | Free space |
| "Google Drive rejected the request (<reason>)" | Another 4xx | Read `error_detail` on the entry |
| "Google Drive returned an upload address CapHive doesn't trust" / "Google Drive didn't finish the upload" | The resumable session URI isn't `www.googleapis.com`, or it ended without a file | Retry; capture the detail |
| "<name> already exists in Google Drive and wasn't put there by CapHive" | Both `<name>` and `<name> (<id>)` are other people's files | Rename theirs; **Retry** |
| Rake `Connection N is simulated …` / `… is needs_reconnect; reconnect it first` | Wrong id / not deliverable | `integrations:live:connections`; reconnect |
