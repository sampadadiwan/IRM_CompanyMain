# Salesforce — real connection: setup and testing

The Salesforce connector keeps each matched LP's figures (committed, called, paid, unfunded, distributed) on one
**CapHive commitment** record per commitment in Salesforce. It reads those records back every hour and puts right
anything edited or deleted there. It also fetches won opportunities into the connection's **Review** tab.
Code: `app/packs/integrations/salesforce/`. Firm-facing setup: [salesforce_setup.md](../salesforce_setup.md).

**You deliver**

- [ ] A Salesforce Developer Edition org with the CapHive commitment object and a `PAN__c` field on Account
- [ ] A connected app for the staging region, its key and secret in staging credentials, deployed
- [ ] A real connection on a staging test firm, with investors matched
- [ ] `integrations:live:readiness`, `probe`, `exercise` all clean
- [ ] Every manual test in section 7 run and recorded
- [ ] The `integrations:live:report` file attached to the sign-off, with the manual table filled in

## 0. Development or staging

Shared set-up for both environments, including the tunnel, credentials, restarts and commands, is in
[README › Development or staging](README.md#development-or-staging). For Salesforce:

- **Tunnel on development:** Yes. Salesforce sends the browser back after **Connect**, and Instant sync makes Salesforce call `<address>/integrations/push/<id>`.
- **Vendor app:** Use your own free Developer Edition org and connected app for development. Staging uses the team's staging connected app. A connected app takes several callback URLs, but keep development and staging apps apart so their keys stay apart.
- On development, figures go out only with Sidekiq running, and won opportunities arrive only on **Sync now** or a manual sweep (no schedule).

Register these with the vendor. `readiness` prints them from `BASE_URL`.

| URL | Development | Staging |
|---|---|---|
| Callback URL (connected app) | `https://yourname.ngrok-free.app/integrations/oauth/salesforce/callback` | `https://dev.altconnects.com/integrations/oauth/salesforce/callback` (and `.us`) |

Below, commands are written for staging (`RAILS_ENV=staging` on the server). On development, run them in your
checkout without `RAILS_ENV`, and edit `development` credentials instead of `staging.in`.

## 1. What you need

- **A Salesforce Developer Edition org** (free, developer.salesforce.com/signup). Do **not** use a Salesforce
  sandbox: CapHive always signs in at `login.salesforce.com` (`SalesforceProvider::LOGIN_HOST`), and sandbox users
  sign in at `test.salesforce.com`. The org's instance must be a `*.my.salesforce.com` host, or the sign-in is refused.
- **You are a System Administrator** in that org (to create the connected app, object, fields, Flow).
- **A staging test firm** where you are a **company admin** (alerts go to the firm's active company admins). The firm
  needs a fund with 2–3 investors and commitments, one capital call you can approve, and at least one investor with a
  **verified KYC** that has a PAN (the tax-id match key reads the latest verified KYC's PAN).
- **Admin access to staging** (`/admin/entities`) and ssh to the staging box.
- **The staging credentials key** (`config/credentials/staging.in.key` or `staging.us.key`) to edit credentials.
- **Cost:** none. Developer Edition allows 15,000 API calls a day; CapHive's hourly sync uses a handful.

### Set up the Salesforce side (free)

1. Go to **developer.salesforce.com/signup**. It may show an "Agentforce" Developer Edition form; any Developer
   Edition is fine.
2. Fill in the form with the team test mailbox as **Email**. The **Username** must look like an email and be unique
   across all of Salesforce, but it doesn't have to receive mail, for example `caphive.test.<yourname>@example.dev`.
   No card is asked.
3. Open the verification email, set a password and save the username in the team password manager.
4. Note the org's domain: **Setup** › **My Domain**. A Developer Edition host looks like
   `<name>-dev-ed.develop.my.salesforce.com`, which CapHive accepts.
5. Add two **Accounts** (App Launcher › Accounts › **New**), for example "LT Test Capital" and "LT Orbit Partners". You
   add their PAN after creating `PAN__c` below.
6. Developer Edition orgs never expire while in use, but Salesforce deactivates orgs nobody signs in to for months.
   Sign in now and then. Developer Edition has two full user licences, so you can add a second user if a test needs
   one.

**Create in the org** (Setup › Object Manager), exactly these API names (defaults in
`IntegrationFieldCatalogue::OUTBOUND`):

| What | API name | Type |
|---|---|---|
| Custom object | `CapHive_Commitment__c` (label CapHive Commitment, Record Name Auto Number `CHC-{0000}`) | |
| CapHive Id | `CapHive_Id__c` | Text(40), **External ID**, **Unique** |
| Account | `Account__c` | Lookup(Account) |
| Fund / Folio / Currency | `Fund__c` / `Folio__c` / `Currency__c` | Text(255) / Text(80) / Text(3) |
| Committed / Called / Paid / Unfunded / Distributed | `Committed__c` … `Distributed__c` | Number(16, 2) |
| CapHive link | `CapHive_URL__c` | URL(255) |
| On **Account**: PAN | `PAN__c` | Text(20) — the tax-id match key |

Give the System Administrator profile Read/Edit field-level security on every field (the wizard's default). Add the
**CapHive Commitments** related list to the Account page layout so you can see the records.

## 2. Register CapHive with Salesforce

1. On the staging box, print the redirect URI (section 3 shows how to run commands):
   `bin/rails "integrations:live:readiness[salesforce]"` → the line
   `register this redirect URI with the vendor app: https://<staging host>/integrations/oauth/salesforce/callback`.
   It is built from `BASE_URL` (staging.in: `https://dev.altconnects.com`, staging.us: `https://dev.altconnects.us`).
2. Setup › App Manager › **New Connected App** (if only **New External Client App** is offered, use it; the settings
   are the same).
   - Enable OAuth Settings: on. Callback URL: the redirect URI above, exactly.
   - Selected OAuth Scopes: **Manage user data via APIs (api)** and **Perform requests at any time
     (refresh_token, offline_access)**. CapHive asks for `api refresh_token`.
   - **Untick "Require Proof Key for Code Exchange (PKCE)"**. CapHive does not send a PKCE challenge, so with it on
     the sign-in fails.
   - "Require Secret for Web Server Flow": on is fine (CapHive sends the secret).
3. Save, then **Manage Consumer Details** → copy the Consumer Key and Consumer Secret.
4. Manage › Edit Policies: Permitted Users **All users may self-authorize**; Refresh Token Policy **valid until
   revoked**. A new connected app can take up to 10 minutes to work.

## 3. Add credentials to CapHive

On your machine, edit the region's file (keep any other `integrations:` keys already there):

```bash
EDITOR=vim bin/rails credentials:edit --environment staging.in   # or staging.us
```

```yaml
integrations:
  salesforce:
    client_id: 3MVG9...          # Consumer Key
    client_secret: 1A2B3C...     # Consumer Secret
    # Optional: only for integrations:live:contracts (section 6). Leave out unless you run it.
    sandbox:
      credentials:
        access_token: 00D...!AQ...                                   # a live session token, see section 6
      settings:
        instance_url: https://yourorg-dev-ed.develop.my.salesforce.com
      external_account_id: 00D5g000000XXXX
```

Never copy credentials between regions. Commit the `.yml.enc` change and deploy
(`bundle exec cap staging_in deploy`); the deploy restarts Puma and Sidekiq, which is required because credentials
are read at boot. Then on the staging box:

```bash
ssh ubuntu@<staging host>
cd /home/ubuntu/IRM/current
RAILS_ENV=staging bin/rails "integrations:live:readiness[salesforce]"
```

Good output (no `[MISSING]`; the task aborts if there is one):

```
[info]    Salesforce (salesforce) — guide: docs/modules/integrations/live_testing/salesforce.md
[ok]      credentials integrations.salesforce.client_id
[ok]      credentials integrations.salesforce.client_secret
[ok]      connector reports configured? = true
[ok]      BASE_URL = https://dev.altconnects.com
[info]    register this redirect URI with the vendor app: https://dev.altconnects.com/integrations/oauth/salesforce/callback
[info]    no integrations.salesforce.sandbox credentials (integrations:live:contracts will skip)
[info]    real connections: none yet
```

All later commands in this guide run from `/home/ubuntu/IRM/current` with `RAILS_ENV=staging`.

## 4. Switch it on for the test firm

Two switches, both at `/admin/entities` › the test firm › **Edit**:

1. **Permissions** › tick **Enable Integrations** (shows Settings › Integrations to company admins).
2. **Enabled integrations** › tick **Salesforce** (`Entity#enabled_integrations`; without it the card says
   **Not enabled for your firm** and only a simulated connection is offered).

Save. Sign in as the firm's company admin; the menu now has **Integrations**.

## 5. Connect for real, then Fields and Matches

1. Settings › **Integrations** › **Available systems** › Salesforce card › **Connect**. (If the card says
   **Not set up in this region**, section 3 is not live yet.) You cannot connect while CapHive support is signed in
   as you.
2. Salesforce shows its login and consent page. Sign in as the org admin and **Allow**.
3. You land on the connection page: "Salesforce connected to Org <org id>", named `Salesforce · <instance host>`. Note the
   connection id in the URL (`/integration_connections/<id>`). Each **Connect** makes a new connection; to test a
   reconnect use **Reconnect**, not Connect.
4. **Matches** tab › **Check again** → badge **Installed** ("The CapHive commitment object is installed.").
5. **Fields** tab › **How investors are matched to Accounts**: key 1 **Tax id: PAN, EIN or SSN/TIN (in an Account
   field)** with field `PAN__c`, key 2 **Exact name** › **Save match keys**. Leave **Figures sent to Salesforce** and
   **Won deals fetched from Salesforce** on their defaults (`CapHive_Commitment__c`, `Opportunity`, `IsWon = true`).
6. In Salesforce, create an Account per test investor: one with the exact investor name, one with a different name
   but `PAN__c` = the investor's verified KYC PAN (write it with spaces or dashes too; it still matches).
7. **Matches** › **Suggest matches** → "N suggested (… by tax id, … by name). Tick the ones that are right and
   confirm." › **Confirm selected** → "N investors matched".

## 6. Automated checks

Run in this order. Replace `123` with your connection id.

```bash
RAILS_ENV=staging bin/rails "integrations:live:connections[salesforce]"
# 123    salesforce    connected        Salesforce · yourorg-dev-ed.develop.my.salesforce.com   Test Firm (45)

RAILS_ENV=staging bin/rails "integrations:live:probe[123]"
```

Probe is read-only: it renews the sign-in with the refresh token and runs the GET contracts with this connection's
token. Good output:

```
[info]    Salesforce · yourorg-… (connection 123, connected)
[ok]      status connected
[ok]      Salesforce switched on for Test Firm (Admin › Entities › Enabled integrations)
[ok]      sign-in renewed: Salesforce accepted CapHive's renewal token
[ok]      GET SOQL query returns records
[ok]      GET describe lists an object's fields
```

```bash
RAILS_ENV=staging bin/rails "integrations:live:exercise[123]"            # dry run: lists sync and send_all
EXECUTE=1 RAILS_ENV=staging bin/rails "integrations:live:exercise[123]"  # really runs them
# [ok]      sync: succeeded (Activity entry 901; read 0, written 0, skipped 0, failed 0)
# [ok]      send_all: queued (Activity entry 902); Sidekiq delivers it — run the report once it finishes
```

Salesforce has two steps, `sync` (as **Sync now**, run in-process) and `send_all` (as **Send all figures**, queued for
Sidekiq). `test_message` and `reconcile` don't apply. `USER_ID=<id>` runs them as another user (default: whoever
connected).

**Optional: contracts against the vendor.** `integrations:live:contracts[salesforce]` runs all four contracts in
`salesforce/simulator/contracts.yml`, including the composite upsert, which **writes** a `CapHive_Commitment__c` record
`CH-CONTRACT` (Fund "Contract check") into the org. It needs the `sandbox:` block (section 3) with a live session
token. Tokens expire (about 2 hours), so it is easiest to run locally with the block in `development` credentials:

```bash
RAILS_ENV=staging bin/rails runner 'c = IntegrationConnection.find(123); puts c.credentials_hash["access_token"], c.settings_hash["instance_url"], c.external_account_id'
# paste into the sandbox block (EDITOR=vim bin/rails credentials:edit --environment development), then locally:
bin/rails "integrations:live:contracts[salesforce]"
# [ok]   SOQL query returns records … 4/4 contracts match
```

The printed token is a live secret: don't paste it anywhere else, and remove the block when done.

**Report.** After the manual tests:

```bash
SINCE=72 RAILS_ENV=staging bin/rails "integrations:live:report[123]"
# Report written: tmp/integration_live/salesforce-123-20261125143000.md
```

Review in it:

- **Activity** kinds: `pass` (Sync), `event_delivery` (events and **Send all figures**). No unexplained `failed`;
  `skipped` only where a test expected it (Paused, API limit, not enabled).
- **Linked records**: `Investor ↔ Account` (origin `external`, one per match) and
  `CapitalCommitment ↔ CapHive_Commitment__c` (origin `caphive`, one per sent commitment);
  `CapitalCommitment ↔ Opportunity` for each accepted review item.
- **Review items**: the won opportunities from SF-M6/M7 with their status.
- **Mappings**: "Field mappings: N customised" after SF-M11.

## 7. Manual tests

Where to look: **Activity** = the connection's Activity tab (Event · Result · Detail). Bell + email go to the firm's
company admins. Use **Sync now** instead of waiting for the hourly sync (the sweep starts one when the last is over
60 minutes old).

| ID | Do this | Expect | Where to look |
|---|---|---|---|
| SF-M1 | Create an Account with `PAN__c` = an unmatched investor's verified PAN; **Matches** › **Suggest matches** › tick › **Confirm selected** | "1 suggested (1 by tax id)", then "1 investor matched"; nothing is matched before you confirm | Matches tab |
| SF-M2 | **Send all figures** | Activity "Send all figures" · Delivered · "N sent · 0 skipped" (+ "K not matched" for unmatched investors); each matched Account shows CapHive Commitments with Fund, Committed, Called, Paid, Unfunded = Committed − Called, CapHive link | Activity; Salesforce Account › CapHive Commitments |
| SF-M3 | **Send all figures** again | "0 sent · N skipped" (unchanged figures are not resent) | Activity |
| SF-M4 | In CapHive, approve a capital call on the fund | Activity "Capital call approved" · Delivered; Called and Unfunded updated on every matched LP's record | Activity; Salesforce records |
| SF-M5 | Record an LP's remittance as fully paid (status Paid) | Activity "Investor payment received in full"; that commitment's Paid and Unfunded updated, others skipped | Activity; Salesforce |
| SF-M6 | In Salesforce, set an opportunity on a matched Account to **Closed Won** (after connecting: the first fetch starts at the connection time); **Sync now** | Activity Sync · Completed "read 1 · written 1"; **Review** › To review shows it with amount, close date, owner; one bell + email "1 won opportunity to review in Salesforce" | Review tab; bell; inbox |
| SF-M7 | Review › **Accept** › pick a fund, amount, (new investor name + email, or an existing investor) › **Save** | "<Investor> and a <amount> commitment to <fund> were created"; item moves to Accepted; the investor is matched to the opportunity's Account | Review; Matches; the commitment |
| SF-M8 | Win a second opportunity; **Sync now**; **Dismiss** it; change its Amount in Salesforce; **Sync now** | Stays dismissed until the amount change, then returns to To review (and alerts again) | Review |
| SF-M9 | Change the amount of the opportunity accepted in SF-M7; **Sync now** | Badge "Changed in Salesforce since you accepted it"; the CapHive commitment is unchanged | Review › Accepted |
| SF-M10 | Edit `Paid__c` on a CapHive Commitment record; delete another record; **Sync now** | Activity Sync detail "1 edited, 1 deleted in Salesforce, put right (Paid__c)"; Paid is back and the deleted record is recreated | Activity; Salesforce |
| SF-M11 | Untick **Put right edits made in Salesforce** (connection Attributes); edit `Paid__c`; **Sync now**; tick it again; **Sync now** | First: "1 edited in Salesforce, not corrected (off)" and the edit stays; second: "put right" | Attributes; Activity |
| SF-M12 | Fields tab: add a Number field `Paid_Copy__c` to the object; **Figures sent to Salesforce** › **Load fields** › set Paid → `Paid_Copy__c` › **Save mapping**; **Send all figures**. Then map Paid to `Fund__c` (text) and Save | Records now fill `Paid_Copy__c`; the second Save is refused with "Fund__c is a text field; Paid needs a number field" and nothing is saved. **Reset to defaults** restores the default mapping | Fields tab; Salesforce; Activity |
| SF-M13 | Delete a matched Account (or merge it away: Accounts › Merge, keep the other one); **Sync now** | The investor is unmatched; Activity detail "1 matched Account gone from Salesforce"; exactly one bell + email "1 Salesforce Account to match again"; a second Sync now sends no new alert | Matches; Activity; inbox |
| SF-M14 | **Instant sync** tab › **Turn on**; copy the push address and `X-CapHive-Token` (shown once). Set up the Flow (below), then win an opportunity | Within a minute Activity shows "Sync (instant)" · Completed and the item in Review; the tab shows "On since … · 1 push, last …" | Instant sync tab; Activity |
| SF-M15 | Quiet window: run the curl below three times within a few seconds | 1st `202 {"status":"syncing"}`, then `202 {"status":"queued"}`; Activity shows one "Sync (instant)" now and one about a minute later, not three | Terminal; Activity |
| SF-M16 | curl with a wrong token; then **New token** and curl with the old token | `401` both times; the Flow fails until you update its header | Terminal |
| SF-M17 | API limit: set the stored usage to 92% (command below); **Sync now** | Activity Sync · Skipped "Salesforce API limit low (8% left)"; then **Send all figures** (it stores the org's real usage) and **Sync now** completes again | Activity |
| SF-M18 | **Actions** › **Pause**; approve a call; curl the push address; **Actions** › **Resume** | Banner "Paused by <you> on <date>. Nothing is sent or fetched while paused."; Activity "Capital call approved" · Skipped "Paused"; curl `409 {"status":"not_syncing","reason":"Paused"}`. After Resume nothing is caught up: use **Send all figures** | Header; Activity |
| SF-M19 | Admin › Entities › untick **Salesforce** in Enabled integrations; open the connection; approve a call; run `probe`; re-tick | Health **Not enabled**, banner "Salesforce isn't enabled for your firm, so nothing is sent or fetched. Its settings and history are kept."; no delivery entry for the call; **Sync now** isn't offered; probe `[MISSING] Salesforce switched on …`. Re-ticked: works again | Connection page; Activity |
| SF-M20 | Revoke: Setup › **Connected Apps OAuth Usage** › your app › **Revoke** (or the user's Settings › Connections); **Sync now** | Activity Sync · Failed "Salesforce refused CapHive's access"; Health **Needs reconnecting**, red banner with **Reconnect**; exactly one bell + email "Action required: reconnect <Firm>'s Salesforce connection" | Header; Activity; inbox |
| SF-M21 | **Reconnect** › Allow | "Salesforce connected to Org <org id>"; same connection id, history and matches kept; **Sync now** completes. Salesforce does not check it is the same org (HubSpot and Dynamics 365 do), so sign in to the same org | Header; Activity |
| SF-M22 | Unmatch one investor (Matches › **Unmatch**); approve a call | "<Investor> unmatched. No further figures are sent for them."; delivery detail "1 not matched" | Matches; Activity |

**Instant sync Flow (SF-M14).** CapHive lists these steps on the tab (`SalesforceProvider#push_setup_steps`):

1. Setup › Named Credentials › **External Credentials** › New: Authentication Protocol **No Authentication**, add a
   Principal. Give your user a permission set with External Credential Principal Access to it.
2. Named Credentials › **New**: URL = the push address; External Credential = step 1; add a **Custom Header**
   `X-CapHive-Token` = the token.
3. Setup › Flows › New › **Record-Triggered Flow** on Opportunity, when a record is updated, condition `IsWon`
   Equals True, "only when a record is updated to meet the condition". Add a **Run Asynchronously** path (record
   triggers can only call out there).
4. On that path: Action › **Create HTTP Callout** › the named credential, method POST, no body. Save and activate.

```bash
curl -i -X POST https://<staging host>/integrations/push/123 -H "X-CapHive-Token: chpush_…"
```

**API limit (SF-M17):**

```bash
RAILS_ENV=staging bin/rails runner 'c = IntegrationConnection.find(123); c.update_columns(settings: c.settings_hash.merge("api_usage" => { "used" => 13800, "max" => 15000 }))'
```

Real usage is in Setup › Company Information › API Requests, Last 24 Hours; CapHive stores the `Sforce-Limit-Info`
answer after each call and skips the fetch below 10% left (`API_LOW`).

## 8. Clean up

1. In Salesforce: delete the CapHive Commitment records (including `CH-CONTRACT` if you ran contracts), the test
   Accounts and Opportunities, the Flow, named and external credentials.
2. In CapHive: **Disconnect** › **Disconnect** on each real test connection. CapHive asks Salesforce to revoke its
   token, then deletes it; Activity is kept. Records already in Salesforce stay (CapHive never deletes them).
3. Remove the `sandbox:` block from any credentials file you added it to.
4. Keep the connected app and the staging `client_id`/`client_secret` if staging should keep offering Salesforce;
   otherwise delete the app and the credentials, and untick **Salesforce** for the test firm.

## 9. Sign-off

1. `SINCE=<hours since you started> RAILS_ENV=staging bin/rails "integrations:live:report[123]"`.
2. Copy `tmp/integration_live/salesforce-123-<time>.md` off the box
   (`scp ubuntu@<host>:/home/ubuntu/IRM/current/tmp/integration_live/… .`).
3. Fill its **Manual review** table with every SF-M row (pass / fail, notes, Activity entry ids), plus tester and date.
4. Attach it to the ticket with the readiness and probe output. Any fail: open a defect with the Activity entry id.

## Troubleshooting

| Message | Cause | Fix |
|---|---|---|
| Card: **Not set up in this region** | `client_id`/`client_secret` missing in this environment's credentials, or not restarted | Section 3; `readiness` shows `[MISSING]` |
| Card: **Not enabled for your firm** | Enabled integrations › Salesforce unticked | Section 4 |
| No **Integrations** menu | Firm lacks **Enable Integrations**, or you aren't a company admin | Section 4 |
| "Connections can't be made while CapHive support is signed in as you." | Support session | Sign in as the admin yourself |
| Salesforce page: `redirect_uri_mismatch` | Callback URL differs from `readiness`'s redirect URI | Fix the connected app's Callback URL |
| "Salesforce didn't accept the sign-in. Please click Connect again." | Code exchange failed: wrong secret, PKCE required, new app not active yet, or the instance isn't `*.my.salesforce.com` (log: `sign-in exchange failed provider=salesforce`) | Check secret, untick PKCE, wait 10 minutes, use a Developer Edition org |
| "Connection cancelled. Nothing was saved." | You clicked Deny, or Salesforce returned an error | Connect again |
| "Install the CapHive commitment object in Salesforce first" | `CapHive_Commitment__c` missing or not visible to the user | Section 1; Matches › **Check again** |
| "Salesforce rejected field X" | Field missing, misspelt, or no field-level security for the connecting user | Create it / grant Edit FLS |
| "Salesforce rejected the query" | Inbound mapping names a field the org lacks (e.g. `CurrencyIsoCode` in a single-currency org) | Fields › Won deals › fix or **Reset to defaults** |
| "Salesforce refused CapHive's access" → Needs reconnecting | 401, a 403 other than `REQUEST_LIMIT_EXCEEDED`, or the refresh token refused | **Reconnect** |
| "Salesforce API limit low (N% left)" (Skipped) | Org under 10% of its daily API calls | Wait, or see SF-M17 |
| "Salesforce was unavailable" | 5xx/429/timeouts after 5 retries (~33 minutes) | Retry later; check status.salesforce.com |
| "N of M failed: …" on a delivery | Salesforce refused some rows | Read the first message; fix the field/object |
| `exercise`: "sync: no pass entry was recorded (paused, switched off or already running?)" | As it says | Resume / enable / wait |
| `exercise`: "Connection 123 is paused; reconnect it first" | Not Connected / Sync failing | Resume or Reconnect |
| `contracts`: "No integrations.salesforce.sandbox credentials: skipped." | No `sandbox:` block in this environment | Section 6 |
| `contracts`: "status 401, expected 200" | The sandbox `access_token` expired | Copy a fresh one |
| `probe`: "Connection 123 is simulated; live checks need a real connection" | You used a simulated connection's id | `integrations:live:connections[salesforce]` |
| Push answers `401` | Wrong/old token, Instant sync off, or wrong connection id | Copy the address and **New token** again |
| Push answers `409 not_syncing` | Paused, Needs reconnecting, or Integrations/Salesforce off (`reason` says which) | Fix that |
