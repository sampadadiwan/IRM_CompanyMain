# Dynamics 365 — real connection: setup and testing

The Dynamics 365 connector keeps each matched LP's figures (committed, called, paid, unfunded, distributed) on one
**CapHive commitment** row per commitment in a custom Dataverse table, linked to the LP's account. It reads those rows
back every hour and puts right anything edited or deleted there. It also fetches won opportunities into the
connection's **Review** tab. Sign-in is Microsoft Entra ID, for one org URL. Code: `app/packs/integrations/dynamics/`.
Firm-facing setup: [dynamics_setup.md](../dynamics_setup.md).

**You deliver**

- [ ] A Dynamics 365 Sales trial environment with the CapHive commitment table, its alternate key and `cap_pan`
- [ ] An Entra app registration for the staging region, its id and secret in staging credentials, deployed
- [ ] A real connection on a staging test firm, with investors matched
- [ ] `integrations:live:readiness`, `probe`, `exercise` all clean
- [ ] Every manual test in section 7 run and recorded
- [ ] The `integrations:live:report` file attached to the sign-off, with the manual table filled in

## 0. Development or staging

Shared set-up for both environments, including the tunnel, credentials, restarts and commands, is in
[README › Development or staging](README.md#development-or-staging). For Dynamics 365:

- **Tunnel on development:** Yes. Microsoft sends the browser back after **Connect**, and Instant sync makes a Power Automate flow call `<address>/integrations/push/<id>`.
- **Vendor app:** An Entra app registration takes several redirect URIs, but use a separate registration for development (in your trial tenant) and for staging.
- On development, figures go out only with Sidekiq running, and won opportunities arrive only on **Sync now** or a manual sweep.

Register these with the vendor. `readiness` prints them from `BASE_URL`.

| URL | Development | Staging |
|---|---|---|
| Redirect URI (Entra app registration › Authentication › Web) | `https://yourname.ngrok-free.app/integrations/oauth/dynamics/callback` | `https://dev.altconnects.com/integrations/oauth/dynamics/callback` (and `.us`) |

Below, commands are written for staging (`RAILS_ENV=staging` on the server). On development, run them in your
checkout without `RAILS_ENV`, and edit `development` credentials instead of `staging.in`.

## 1. What you need

- **A Dynamics 365 Sales trial** (30 days, extendable once) signed up with a **work or school** account, not a
  personal Microsoft account. You need the Sales app, not a bare Power Apps developer environment: the connector reads
  the `opportunity` table. Note the **org URL**, e.g. `https://org1a2b3c.crm8.dynamics.com` (Power Platform admin
  centre › Environments › the environment › Environment URL). Only commercial-cloud hosts matching
  `<name>.crm<N>.dynamics.com` are accepted (`DynamicsProvider::ORG_HOST`).
- **Roles:** System Administrator in that environment, and in Entra ID an account that can register apps and grant
  admin consent (the trial tenant's global admin can).
- **A staging test firm** where you are a **company admin** (alerts go to the firm's active company admins), with a
  fund, 2–3 investors with commitments, a capital call you can approve, and one investor with a **verified KYC** that
  has a PAN.
- **Admin access to staging** (`/admin/entities`), ssh to the staging box, and the staging credentials key.
- **Cost:** none on the trial. Instant sync uses Power Automate's HTTP action, a premium connector; if the trial
  doesn't let you add it, start a Power Automate Premium trial.

### Set up the Dynamics side (free)

**Get a Microsoft 365 test tenant** (or reuse the team's). Make **one** test tenant and use it for Teams, SharePoint/OneDrive and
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

**Then add the Dynamics 365 Sales trial to the same tenant:**

5. Sign in to the browser as the tenant's global admin. Then open the Dynamics 365 Sales free trial page
   (dynamics.microsoft.com › Sales › **Try for free**, or Microsoft Learn's "Sign up for a free Dynamics 365 Sales
   trial") and enter the admin's `onmicrosoft.com` address.
   - It is **30 days and needs no card**.
   - If you enter an address outside a tenant, Microsoft makes a new tenant for you. That works for Dynamics alone, but
     Teams and SharePoint then live in a different tenant.
6. Wait for **Launch trial** (a few minutes). Pick the region nearest the staging region; India gives a `crm8` host.
7. In the Power Platform admin centre (admin.powerplatform.microsoft.com) › **Environments** › the trial environment,
   copy the **Environment URL**. That is the org URL above.
8. Optional: install sample data so you have ready Accounts. In Dynamics, go to **Settings** › **Advanced settings** ›
   **Data management** › **Sample data** › **Install sample data**. Add two Accounts of your own with a PAN in
   `cap_pan` (after the next step creates the column).
9. Only one active trial per app per tenant. You can't reset it, so when it ends, delete the environment and start
   another tenant's trial, or ask for a paid sandbox.
10. For Instant sync, Power Automate offers a **Premium trial** the first time you add the HTTP action. Accept it: it
    is free and needs no card.

**Create in the environment** (make.powerapps.com › the environment › Solutions › **New solution** with a publisher
whose prefix is `cap`; defaults in `DynamicsProvider::DEFAULTS`):

| What | Logical name | Type |
|---|---|---|
| Table CapHive commitment | `cap_commitment` (entity set `cap_commitments`) | primary column CapHive id |
| CapHive id | `cap_caphiveid` | Text (40), primary column |
| Account | `cap_accountid` | Lookup → Account |
| Fund / Folio / Currency | `cap_fund` / `cap_folio` / `cap_currency` | Text (255) / (80) / (3) |
| Committed / Called / Paid / Unfunded / Distributed | `cap_committed` … `cap_distributed` | Currency |
| CapHive link | `cap_caphiveurl` | Text (255), format URL |
| On **Account**: PAN | `cap_pan` | Text — the tax-id match key |

Then the table's **Keys** › **New key** "CapHive id" on `cap_caphiveid`. CapHive upserts by this alternate key
(UpsertMultiple). Key creation runs in the background: wait until its status is **Active**. Publish all
customisations. Add a CapHive commitments subgrid to the Account form so you can see the rows.

## 2. Register CapHive with Microsoft Entra ID

1. On the staging box, print the redirect URI: `RAILS_ENV=staging bin/rails "integrations:live:readiness[dynamics]"`
   → `register this redirect URI with the vendor app: https://<staging host>/integrations/oauth/dynamics/callback`
   (from `BASE_URL`: staging.in `https://dev.altconnects.com`, staging.us `https://dev.altconnects.us`).
2. entra.microsoft.com › App registrations › **New registration**: supported account types **Accounts in any
   organizational directory (Multitenant)** (CapHive signs in at `login.microsoftonline.com/organizations`); redirect
   URI platform **Web**, the URI above.
3. **API permissions** › Add a permission › **Dynamics CRM** › Delegated › `user_impersonation`. Then **Grant admin
   consent for <tenant>**. CapHive asks for `<org URL>/.default offline_access`, which only works for permissions
   listed here.
4. **Certificates & secrets** › New client secret. Copy the **Value** (not the Secret ID) and note the expiry date.
5. Copy the **Application (client) ID** from Overview.

## 3. Add credentials to CapHive

On your machine (keep any other `integrations:` keys already there):

```bash
EDITOR=vim bin/rails credentials:edit --environment staging.in   # or staging.us
```

```yaml
integrations:
  dynamics:
    client_id: 0f1e2d3c-....        # Application (client) ID
    client_secret: abC8Q~....       # the secret's Value
    # Optional: only for integrations:live:contracts (section 6)
    sandbox:
      credentials:
        access_token: eyJ0eXAi...   # a live token, see section 6
      settings:
        instance_url: https://org1a2b3c.crm8.dynamics.com
      external_account_id: 4c3b2a19-....   # the organisation id
```

Commit the `.yml.enc` change and deploy (`bundle exec cap staging_in deploy`); the deploy restarts Puma and Sidekiq,
which is required because credentials are read at boot. On the staging box:

```bash
ssh ubuntu@<staging host>
cd /home/ubuntu/IRM/current
RAILS_ENV=staging bin/rails "integrations:live:readiness[dynamics]"
```

Good output (no `[MISSING]`; the task aborts if there is one):

```
[info]    Dynamics 365 (dynamics) — guide: docs/modules/integrations/live_testing/dynamics.md
[ok]      credentials integrations.dynamics.client_id
[ok]      credentials integrations.dynamics.client_secret
[ok]      connector reports configured? = true
[ok]      BASE_URL = https://dev.altconnects.com
[info]    register this redirect URI with the vendor app: https://dev.altconnects.com/integrations/oauth/dynamics/callback
[info]    no integrations.dynamics.sandbox credentials (integrations:live:contracts will skip)
[info]    real connections: none yet
```

All later commands run from `/home/ubuntu/IRM/current` with `RAILS_ENV=staging`.

## 4. Switch it on for the test firm

`/admin/entities` › the test firm › **Edit**:

1. **Permissions** › tick **Enable Integrations**.
2. **Enabled integrations** › tick **Dynamics** (without it the card says **Not enabled for your firm**).

Save. Sign in as the firm's company admin; the menu now has **Integrations**.

## 5. Connect for real, then Fields and Matches

1. Settings › **Integrations** › **Available systems** › Dynamics 365 card. It has an **Org URL** box
   (placeholder `https://yourorg.crm.dynamics.com`). Type your org URL and click **Connect**. A bad address is refused
   before any redirect: "Enter your Dynamics 365 org URL, like https://yourorg.crm.dynamics.com". Not possible while
   CapHive support is signed in as you.
2. Microsoft asks you to sign in with the work account and to accept the permissions.
3. You land on the connection page: "Dynamics 365 connected to <org host>", named `Dynamics 365 · <org host>`
   (CapHive calls WhoAmI to learn the organisation id). Note the connection id in the URL. Each **Connect** makes a new
   connection; to test a reconnect use **Reconnect**.
4. **Matches** › **Check again** → **Installed** ("The CapHive commitment object is installed.").
5. **Fields** › **How investors are matched to Accounts**: key 1 **Tax id: PAN, EIN or SSN/TIN (in an Account
   field)** with field `cap_pan`, key 2 **Exact name** › **Save match keys**. Leave **Figures sent to Dynamics 365**
   and **Won deals fetched from Dynamics 365** on their defaults (`cap_commitment` by `cap_caphiveid`; `opportunity`
   with `statecode` = `1`, amount from `actualvalue`).
6. In Dynamics, create an account per test investor: one with the exact investor name, one with another name and
   `cap_pan` = the investor's verified PAN.
7. **Matches** › **Suggest matches** › tick › **Confirm selected** → "N investors matched".

## 6. Automated checks

Replace `123` with your connection id.

```bash
RAILS_ENV=staging bin/rails "integrations:live:connections[dynamics]"
RAILS_ENV=staging bin/rails "integrations:live:probe[123]"
```

Probe is read-only (renews the sign-in; Entra hands back a new refresh token, which is stored; then the GET
contracts with this connection's token). Good output:

```
[info]    Dynamics 365 · org1a2b3c.crm8.dynamics.com (connection 123, connected)
[ok]      status connected
[ok]      Dynamics 365 switched on for Test Firm (Admin › Entities › Enabled integrations)
[ok]      sign-in renewed: Dynamics 365 accepted CapHive's renewal token
[ok]      GET Table definition with columns and alternate keys
[ok]      GET Entity set name of a table
[ok]      GET Query with $select, $filter, $expand and paging
[ok]      GET Accounts by accountid (read back)
[ok]      GET Rows by the alternate key (read back)
[ok]      GET WhoAmI names the organisation
```

```bash
RAILS_ENV=staging bin/rails "integrations:live:exercise[123]"            # dry run: sync, send_all
EXECUTE=1 RAILS_ENV=staging bin/rails "integrations:live:exercise[123]"
# [ok]      sync: succeeded (Activity entry 901; read 0, written 0, skipped 0, failed 0)
# [ok]      send_all: queued (Activity entry 902); Sidekiq delivers it — run the report once it finishes
```

Dynamics 365 has `sync` and `send_all`; `test_message` and `reconcile` don't apply.

**Optional: contracts.** `integrations:live:contracts[dynamics]` runs the seven contracts in
`dynamics/simulator/contracts.yml`. **UpsertMultiple by alternate key** writes a `cap_commitments` row
`CH-CONTRACT-1` (Fund "Contract Fund", paid 100) into the environment. Entra tokens last about an hour, so copy a
fresh one and run straight away, ideally locally with the block in `development` credentials:

```bash
RAILS_ENV=staging bin/rails "integrations:live:probe[123]"   # renews the token
RAILS_ENV=staging bin/rails runner 'c = IntegrationConnection.find(123); puts c.credentials_hash["access_token"], c.settings_hash["instance_url"], c.external_account_id'
bin/rails "integrations:live:contracts[dynamics]"            # locally, after pasting the sandbox block
# … 7/7 contracts match
```

The printed token is a live secret; remove the block when done.

**Report** after the manual tests: `SINCE=72 RAILS_ENV=staging bin/rails "integrations:live:report[123]"` →
`tmp/integration_live/dynamics-123-<time>.md`. Check:

- **Activity**: `pass` (Sync) and `event_delivery` (events, **Send all figures**); no unexplained `failed`.
- **Linked records**: `Investor ↔ Account` (origin `external`), `CapitalCommitment ↔ cap_commitment` (origin
  `caphive`), `CapitalCommitment ↔ opportunity` per accepted item.
- **Review items**: type `opportunity`, with their status.
- **Mappings**: "Field mappings: N customised" after DY-M12.

## 7. Manual tests

**Activity** = the connection's Activity tab (Event · Result · Detail). Bell + email go to the firm's company admins.
Use **Sync now** rather than waiting for the hourly sync.

| ID | Do this | Expect | Where to look |
|---|---|---|---|
| DY-M1 | Create an account with `cap_pan` = an unmatched investor's verified PAN; **Suggest matches** › tick › **Confirm selected** | "1 suggested (1 by tax id)", then "1 investor matched"; nothing matched before you confirm | Matches |
| DY-M2 | **Send all figures** | Activity "Send all figures" · Delivered "N sent · 0 skipped" (+ "K not matched"); each matched account's subgrid shows rows with fund, committed, called, paid, unfunded = committed − called, account lookup set | Activity; Dynamics account |
| DY-M3 | **Send all figures** again | "0 sent · N skipped" | Activity |
| DY-M4 | Approve a capital call on the fund | "Capital call approved" · Delivered; called/unfunded updated on every matched LP's row | Activity; Dynamics |
| DY-M5 | Record an LP's remittance as fully paid | "Investor payment received in full"; that row's paid/unfunded updated | Activity; Dynamics |
| DY-M6 | Create an opportunity on a matched account (after connecting); **Close as Won** and enter an **Actual Revenue**; **Sync now** | Sync · Completed "read 1 · written 1"; Review › To review with name, account, amount (= Actual Revenue), close date, owner; one bell + email "1 won opportunity to review in Dynamics 365" | Review; bell; inbox |
| DY-M7 | **Accept** › fund, amount, new investor name + email (or existing investor) › **Save** | "<Investor> and a <amount> commitment to <fund> were created"; item Accepted; investor matched to the opportunity's account | Review; Matches |
| DY-M8 | Win another opportunity; **Sync now**; **Dismiss**; reopen it, change the revenue, close as won again; **Sync now** | Returns to To review only after the amount or stage changes | Review |
| DY-M9 | Change the revenue of the opportunity accepted in DY-M7 (reopen, close as won); **Sync now** | "Changed in Dynamics 365 since you accepted it"; the commitment unchanged | Review › Accepted |
| DY-M10 | Edit `cap_paid` on one row; point another row's Account lookup at a different account; delete a third row; **Sync now** | Detail like "2 edited, 1 deleted in Dynamics 365, put right (cap_paid, cap_accountid)"; values and lookup restored; the deleted row recreated | Activity; Dynamics |
| DY-M11 | Untick **Put right edits made in Dynamics 365** (Attributes); edit `cap_paid`; **Sync now**; tick; **Sync now** | "1 edited in Dynamics 365, not corrected (off)", then "put right" | Attributes; Activity |
| DY-M12 | Add a Currency column `cap_paidcopy` to the table; Fields › **Load fields** › Paid → `cap_paidcopy` › **Save mapping**; **Send all figures**. Then map Paid → `cap_fund` › Save | `cap_paidcopy` filled; second Save refused "cap_fund is a text field; Paid needs a number field". **Reset to defaults** restores | Fields; Dynamics |
| DY-M13 | Delete a matched account, or merge it into another (the merged-away one is deactivated with `merged = true`); **Sync now** | Investor unmatched; detail "1 matched Account gone from Dynamics 365"; one bell + email "1 Dynamics 365 Account to match again"; no repeat alert next Sync | Matches; Activity; inbox |
| DY-M14 | **Instant sync** › **Turn on**; copy address and token (shown once); build the flow below; win an opportunity | Within a minute "Sync (instant)" · Completed and the item in Review; tab "On since … · 1 push, last …" | Instant sync; Activity |
| DY-M15 | Quiet window: curl (below) three times in a few seconds | `202 {"status":"syncing"}`, then `202 {"status":"queued"}`; one instant sync now and one about a minute later | Terminal; Activity |
| DY-M16 | Wrong token; then **New token** and the old token | `401`; the flow's HTTP action fails until updated | Terminal; flow run history |
| DY-M17 | API limit | No usage guard for Dynamics 365 (only Salesforce). On Dataverse's 429 CapHive waits the `Retry-After` and retries up to 5 times; Activity shows "(N attempts)". Not forceable on a trial (6,000 requests per 5 minutes per user): record N/A unless seen | Activity |
| DY-M18 | **Actions** › **Pause**; approve a call; curl; **Resume** | Paused banner; "Capital call approved" · Skipped "Paused"; curl `409 {"status":"not_syncing","reason":"Paused"}`; after Resume use **Send all figures** (nothing is caught up) | Header; Activity |
| DY-M19 | Admin › Entities › untick **Dynamics**; open the connection; approve a call; `probe`; re-tick | Health **Not enabled** + "Dynamics 365 isn't enabled for your firm, so nothing is sent or fetched. Its settings and history are kept."; no delivery entry; **Sync now** isn't offered; probe `[MISSING]` | Connection; Activity |
| DY-M20 | Revoke: Entra admin centre › Enterprise applications › your app › Properties › **Enabled for users to sign-in?** = No (or delete the enterprise application); run `probe`, then **Sync now** | `probe`: `[MISSING] Dynamics 365 refused the renewal …`. Sync · Failed "Dynamics 365 refused CapHive's access"; **Needs reconnecting** with **Reconnect**; one bell + email "Action required: reconnect <Firm>'s Dynamics 365 connection". If Sync still completes, the old access token (about an hour) is alive: wait and Sync again | Terminal; header; inbox |
| DY-M21 | Re-enable the app; **Reconnect** (it reuses the stored org URL; no box to type in) | "Dynamics 365 connected to <org host>"; same connection id, history and matches kept. A sign-in that WhoAmI shows is another organisation is refused: "That sign-in is for a different Dynamics 365 account (…). Sign in to … to reconnect." | Header |
| DY-M22 | **Unmatch** one investor; approve a call | "<Investor> unmatched. No further figures are sent for them."; delivery detail "1 not matched" | Matches; Activity |

**Instant sync flow (DY-M14)**, as listed on the tab (`DynamicsProvider#push_setup_steps`):

1. make.powerautomate.com › Create › **Automated cloud flow** › trigger Dataverse **When a row is added, modified or
   deleted**: change type Modified, table Opportunities, scope Organization, **Filter rows** `statecode eq 1`.
2. Action **HTTP**: method POST, URI = the push address, header `X-CapHive-Token` = the token. No body is needed.
3. Save; win an opportunity and check the flow's run history.

```bash
curl -i -X POST https://<staging host>/integrations/push/123 -H "X-CapHive-Token: chpush_…"
```

## 8. Clean up

1. In Dynamics: delete the CapHive commitment rows (including `CH-CONTRACT-1`), test accounts and opportunities, the
   flow. Delete the solution if the environment is shared.
2. In CapHive: **Disconnect** › **Disconnect**. **Dynamics 365 has no revoke call** (`DynamicsProvider` doesn't
   override `revoke`), so CapHive only deletes its own copy of the tokens; Activity is kept; rows in Dynamics stay.
3. So remove CapHive's access in Microsoft yourself: Entra admin centre › Enterprise applications › your app ›
   delete it (or Permissions › revoke the consent). Remove any `sandbox:` block.
4. Keep the app registration and staging credentials if staging should keep offering Dynamics 365 (put the secret's
   expiry in the ops calendar); otherwise delete them and untick **Dynamics** for the test firm.

## 9. Sign-off

1. `SINCE=<hours since you started> RAILS_ENV=staging bin/rails "integrations:live:report[123]"`.
2. Copy `tmp/integration_live/dynamics-123-<time>.md` off the box
   (`/home/ubuntu/IRM/current/tmp/integration_live/`).
3. Fill the **Manual review** table with every DY-M row (pass / fail / N/A, notes, Activity entry ids), tester, date.
4. Attach it with the readiness and probe output. Open a defect for any fail, with the Activity entry id.

## Troubleshooting

| Message | Cause | Fix |
|---|---|---|
| Card: **Not set up in this region** | Credentials missing in this environment, or not restarted | Section 3 |
| Card: **Not enabled for your firm** | **Dynamics** unticked under Enabled integrations | Section 4 |
| "Enter your Dynamics 365 org URL, like https://yourorg.crm.dynamics.com" | Not `https://<name>.crm<N>.dynamics.com` with no path (gov clouds and custom domains are refused) | Paste the Environment URL only |
| Microsoft `AADSTS50011` (redirect URI mismatch) | App's Web redirect URI differs from `readiness` | Fix it in the app registration |
| Microsoft `AADSTS700016` (app not found in the directory) | App registered single-tenant | Make it multitenant |
| Microsoft `AADSTS65001` / "Need admin approval" | Consent not granted for the tenant | **Grant admin consent** (section 2.3) |
| "Dynamics 365 didn't accept the sign-in. Please click Connect again." | Token exchange or WhoAmI failed: wrong or expired secret (Microsoft's `AADSTS7000215`), or no organisation id (log `sign-in exchange failed provider=dynamics`) | New secret; check the org URL is the environment's |
| "Connection cancelled. Nothing was saved." | You cancelled, or Microsoft returned an error | Connect again |
| "Install the CapHive commitment table in Dynamics 365 first" | `cap_commitment` missing or not published | Section 1; Matches › **Check again** |
| Matches › Check again: "Install the CapHive commitment object in Dynamics 365 first." | Same as above (this message says "object") | Same |
| "Dynamics 365 rejected column X" | Column missing or misspelt | Create it, or fix the Fields mapping |
| "X isn't a Dynamics 365 column name" | A mapping or match-key field isn't a logical name | Use the logical name (lower case) |
| "Dynamics 365 refused CapHive's access" → Needs reconnecting | 401 or **403**, or the refresh token refused. Dataverse also answers 403 for a missing security-role privilege, so check the user's role before reconnecting | Fix the role, then **Reconnect** |
| "Dynamics 365 rejected the request (…)" | Other 4xx, often UpsertMultiple without an **Active** alternate key on `cap_caphiveid` | Section 1 Keys |
| "Dynamics 365 was unavailable" | 429/5xx after 5 retries | Retry later |
| Won opportunity amount is 0 or blank | `actualvalue` (Actual Revenue) not entered when closing | Enter it, or map another column on Fields › Won deals |
| `contracts`: "status 401, expected 200" | Sandbox token expired | Copy a fresh one |
| Push `401` / `409 not_syncing` | Wrong token or Instant sync off / paused, needs reconnecting, or off for the firm (`reason`) | New token, or fix the state |
