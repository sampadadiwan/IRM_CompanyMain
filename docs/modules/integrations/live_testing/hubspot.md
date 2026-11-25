# HubSpot — real connection: setup and testing

The HubSpot connector keeps each matched LP's figures (committed, called, paid, unfunded, distributed) on one
**CapHive commitment** custom-object record per commitment, associated with the LP's HubSpot company. It reads those
records back every hour and puts right anything edited or deleted there. It also fetches won deals into the
connection's **Review** tab. Code: `app/packs/integrations/hubspot/`. Firm-facing setup:
[hubspot_setup.md](../hubspot_setup.md).

**You deliver**

- [ ] A HubSpot developer account, an Enterprise developer test account with the CapHive commitment object
- [ ] A HubSpot app for the staging region, its client id and secret in staging credentials, deployed
- [ ] A real connection on a staging test firm, with investors matched
- [ ] `integrations:live:readiness`, `probe`, `exercise` all clean
- [ ] Every manual test in section 7 run and recorded
- [ ] The `integrations:live:report` file attached to the sign-off, with the manual table filled in

## 0. Development or staging

Shared set-up for both environments, including the tunnel, credentials, restarts and commands, is in
[README › Development or staging](README.md#development-or-staging). For HubSpot:

- **Tunnel on development:** Yes. HubSpot sends the browser back after **Connect**, and Instant sync makes a HubSpot workflow call `<address>/integrations/push/<id>`.
- **Vendor app:** One HubSpot public app per developer, from your own developer account, with your own test portal. One app for staging.
- On development, figures go out only with Sidekiq running, and won deals arrive only on **Sync now** or a manual sweep.

Register these with the vendor. `readiness` prints them from `BASE_URL`.

| URL | Development | Staging |
|---|---|---|
| Redirect URL (app Auth settings) | `https://yourname.ngrok-free.app/integrations/oauth/hubspot/callback` | `https://dev.altconnects.com/integrations/oauth/hubspot/callback` (and `.us`) |

Below, commands are written for staging (`RAILS_ENV=staging` on the server). On development, run them in your
checkout without `RAILS_ENV`, and edit `development` credentials instead of `staging.in`.

## 1. What you need

- **A HubSpot developer account** (free, developers.hubspot.com) and, inside it, a **developer test account**
  (Test accounts › Create test account). Test accounts have Enterprise features of every hub for 90 days. You need
  Enterprise: custom objects (and the `crm.schemas.custom.read` / `crm.objects.custom.*` scopes CapHive asks for) need
  it, and the workflow **Send a webhook** action used by Instant sync needs Operations Hub Professional or higher.
- **Super admin** in the test account (to create the object, properties and workflow, and to install apps).
- **A staging test firm** where you are a **company admin** (alerts go to the firm's active company admins), with a
  fund, 2–3 investors with commitments, a capital call you can approve, and one investor with a **verified KYC** that
  has a PAN (the tax-id match key reads the latest verified KYC's PAN).
- **Admin access to staging** (`/admin/entities`), ssh to the staging box, and the staging credentials key.
- **Cost:** none.

### Set up the HubSpot side (free)

1. Go to **developers.hubspot.com** › **Get started** (Create a developer account). Sign up with the team test mailbox.
   Since March 2026 this is a standard HubSpot account on the free tier, with the **Development** menu. No card is
   asked. If the team already has one, ask to be added as a user instead.
2. In that account: **Development** › **Testing** › **Test accounts** › **Create developer test account** › name
   `CapHive test <yourname>`. Keep the default: Enterprise trials of every hub. One account can hold up to 10 test
   accounts.
3. Open the test account from that list. You are its **super admin**. Do everything below in the **test account**, not
   the parent account: the parent's free tier has no custom objects or workflows.
4. A test account **expires after 90 days without API calls**. A connected staging connection's hourly sync keeps it
   alive. To renew one, use the same Test accounts page, no more than 30 days before it expires.
5. Add two **Companies** (CRM › Companies › **Create company**), for example "LT Test Capital" and "LT Orbit
   Partners". You fill in their PAN once the `pan` property below exists.

**Create in the test account** (defaults in `HubspotProvider::DEFAULTS`):

1. Settings › Data Management › Objects › Custom Objects › **Create custom object**: singular/plural CapHive
   commitment / CapHive commitments, internal name `caphive_commitment` (CapHive calls it `p_caphive_commitment`),
   primary display property CapHive id, associated with **Companies**.
2. Its properties (internal names exactly):

| Label | Internal name | Field type |
|---|---|---|
| CapHive id | `caphive_id` | Single-line text, **Require unique values** (CapHive upserts by it: `CH-<commitment id>`) |
| Fund / Folio / Currency | `fund` / `folio` / `currency` | Single-line text |
| Committed / Called / Paid / Unfunded / Distributed | `committed` / `called` / `paid` / `unfunded` / `distributed` | Number |
| CapHive link | `caphive_url` | Single-line text |

3. Settings › Properties › **Company properties** › Create property: label PAN, internal name `pan`, single-line text
   (the tax-id match key).
4. Add the CapHive commitments card to the company record's right sidebar so you can see the records.

## 2. Register CapHive with HubSpot

1. On the staging box, print the redirect URI: `RAILS_ENV=staging bin/rails "integrations:live:readiness[hubspot]"`
   → `register this redirect URI with the vendor app: https://<staging host>/integrations/oauth/hubspot/callback`
   (from `BASE_URL`: staging.in `https://dev.altconnects.com`, staging.us `https://dev.altconnects.us`).
2. In the **developer account**: Apps › **Create app** (a public app). If your account only offers projects-based
   apps, create one with the HubSpot CLI and put the same redirect URL and scopes in its app config.
3. **Auth** tab: Redirect URL = the URI above, exactly. Add these scopes, all as **required** (CapHive asks for all of
   them in one `scope` parameter, `HubspotProvider::SCOPES`):

```
oauth crm.objects.companies.read crm.objects.contacts.read crm.objects.deals.read crm.objects.owners.read
crm.objects.custom.read crm.objects.custom.write crm.schemas.companies.read crm.schemas.deals.read crm.schemas.custom.read
```

4. Copy the **Client ID** and **Client secret**.

## 3. Add credentials to CapHive

On your machine (keep any other `integrations:` keys already there):

```bash
EDITOR=vim bin/rails credentials:edit --environment staging.in   # or staging.us
```

```yaml
integrations:
  hubspot:
    client_id: 1a2b3c4d-....
    client_secret: 5e6f7a8b-....
    # Optional: only for integrations:live:contracts (section 6)
    sandbox:
      credentials:
        access_token: CJS...      # a live access token, see section 6 (HubSpot needs no settings)
      external_account_id: "12345678"
```

Commit the `.yml.enc` change and deploy (`bundle exec cap staging_in deploy`); the deploy restarts Puma and Sidekiq,
which is required because credentials are read at boot. On the staging box:

```bash
ssh ubuntu@<staging host>
cd /home/ubuntu/IRM/current
RAILS_ENV=staging bin/rails "integrations:live:readiness[hubspot]"
```

Good output (no `[MISSING]`; the task aborts if there is one):

```
[info]    HubSpot (hubspot) — guide: docs/modules/integrations/live_testing/hubspot.md
[ok]      credentials integrations.hubspot.client_id
[ok]      credentials integrations.hubspot.client_secret
[ok]      connector reports configured? = true
[ok]      BASE_URL = https://dev.altconnects.com
[info]    register this redirect URI with the vendor app: https://dev.altconnects.com/integrations/oauth/hubspot/callback
[info]    no integrations.hubspot.sandbox credentials (integrations:live:contracts will skip)
[info]    real connections: none yet
```

All later commands run from `/home/ubuntu/IRM/current` with `RAILS_ENV=staging`.

## 4. Switch it on for the test firm

`/admin/entities` › the test firm › **Edit**:

1. **Permissions** › tick **Enable Integrations**.
2. **Enabled integrations** › tick **Hubspot** (without it the card says **Not enabled for your firm**).

Save. Sign in as the firm's company admin; the menu now has **Integrations**.

## 5. Connect for real, then Fields and Matches

1. Settings › **Integrations** › **Available systems** › HubSpot card › **Connect**. (**Not set up in this region**
   means section 3 is not live.) Not possible while CapHive support is signed in as you.
2. HubSpot asks which account: choose the **test account**, review the scopes, **Connect app**.
3. You land on the connection page: "HubSpot connected to Portal <hub id>", named `HubSpot · Portal <hub id>`. Note
   the connection id in the URL. Each **Connect** makes a new connection; to test a reconnect use **Reconnect**.
4. **Matches** › **Check again** → **Installed** ("The CapHive commitment object is installed.").
5. **Fields** › **How investors are matched to Companies**: key 1 **Tax id: PAN, EIN or SSN/TIN (in a Company
   field)** with field `pan`, key 2 **Exact name** › **Save match keys**. Leave **Figures sent to HubSpot** and
   **Won deals fetched from HubSpot** on their defaults (`p_caphive_commitment` by `caphive_id`; `deals` with
   `dealstage` = `closedwon`).
6. In HubSpot, create a company per test investor: one with the exact investor name, one with another name and `pan`
   = the investor's verified PAN. HubSpot's search lags a few seconds behind new records; wait before suggesting.
7. **Matches** › **Suggest matches** › tick › **Confirm selected** → "N investors matched".

## 6. Automated checks

Replace `123` with your connection id.

```bash
RAILS_ENV=staging bin/rails "integrations:live:connections[hubspot]"
RAILS_ENV=staging bin/rails "integrations:live:probe[123]"
```

Probe is read-only (renews the sign-in, runs the GET contracts with this connection's token). Good output:

```
[info]    HubSpot · Portal 12345678 (connection 123, connected)
[ok]      status connected
[ok]      HubSpot switched on for Test Firm (Admin › Entities › Enabled integrations)
[ok]      sign-in renewed: HubSpot accepted CapHive's renewal token
[ok]      GET Properties of an object
[ok]      GET List owners
```

`GET Properties of an object` reads `p_caphive_commitment`, so it warns until the object exists.

```bash
RAILS_ENV=staging bin/rails "integrations:live:exercise[123]"            # dry run: sync, send_all
EXECUTE=1 RAILS_ENV=staging bin/rails "integrations:live:exercise[123]"
# [ok]      sync: succeeded (Activity entry 901; read 0, written 0, skipped 0, failed 0)
# [ok]      send_all: queued (Activity entry 902); Sidekiq delivers it — run the report once it finishes
```

HubSpot has `sync` and `send_all`; `test_message` and `reconcile` don't apply.

**Optional: contracts.** `integrations:live:contracts[hubspot]` runs the eight contracts in
`hubspot/simulator/contracts.yml`. **Batch upsert** writes a `p_caphive_commitment` record `CH-CONTRACT-1` into the
portal. Three contracts use the simulator's fixed ids (company `18200000001`, deal `26100000001`): **Batch read
companies**, **Associate records with companies** and **Read records' associated companies**. Those ids don't exist in
your portal, so these can fail on status alone (HubSpot answers 207/404 for unknown ids); treat that as a limit of the
contract file, not a HubSpot change. Any shape problem (`… is missing`, `… expected …`) is real. HubSpot access
tokens last 30 minutes, so copy a fresh one and run it straight away, ideally locally with the block in `development`
credentials:

```bash
RAILS_ENV=staging bin/rails "integrations:live:probe[123]"   # renews the token
RAILS_ENV=staging bin/rails runner 'c = IntegrationConnection.find(123); puts c.credentials_hash["access_token"], c.external_account_id'
bin/rails "integrations:live:contracts[hubspot]"             # locally, after pasting the sandbox block
```

The printed token is a live secret; remove the block when done.

**Report** after the manual tests: `SINCE=72 RAILS_ENV=staging bin/rails "integrations:live:report[123]"` →
`tmp/integration_live/hubspot-123-<time>.md`. Check:

- **Activity**: `pass` (Sync) and `event_delivery` (events, **Send all figures**); no unexplained `failed`.
- **Linked records**: `Investor ↔ Account` (origin `external`; CapHive stores companies under the type `Account`),
  `CapitalCommitment ↔ p_caphive_commitment` (origin `caphive`), `CapitalCommitment ↔ deals` per accepted item.
- **Review items**: type `deals`, with their status.
- **Mappings**: "Field mappings: N customised" after HS-M12.

## 7. Manual tests

**Activity** = the connection's Activity tab (Event · Result · Detail). Bell + email go to the firm's company admins.
Use **Sync now** rather than waiting for the hourly sync.

| ID | Do this | Expect | Where to look |
|---|---|---|---|
| HS-M1 | Create a company with `pan` = an unmatched investor's verified PAN; **Suggest matches** › tick › **Confirm selected** | "1 suggested (1 by tax id)", then "1 investor matched"; nothing matched before you confirm | Matches |
| HS-M2 | **Send all figures** | Activity "Send all figures" · Delivered "N sent · 0 skipped" (+ "K not matched"); each matched company's sidebar shows CapHive commitments with fund, committed, called, paid, unfunded = committed − called | Activity; HubSpot company |
| HS-M3 | **Send all figures** again | "0 sent · N skipped" | Activity |
| HS-M4 | Approve a capital call on the fund | Activity "Capital call approved" · Delivered; called/unfunded updated on every matched LP's record | Activity; HubSpot |
| HS-M5 | Record an LP's remittance as fully paid | Activity "Investor payment received in full"; that record's paid/unfunded updated | Activity; HubSpot |
| HS-M6 | Create a deal on a matched company (after connecting) and move it to **Closed won**; **Sync now** | Sync · Completed "read 1 · written 1"; Review › To review shows name, company, amount, close date, owner; one bell + email "1 won deal to review in HubSpot" | Review; bell; inbox |
| HS-M7 | **Accept** › fund, amount, new investor name + email (or an existing investor) › **Save** | "<Investor> and a <amount> commitment to <fund> were created"; item Accepted; the investor is matched to the deal's company | Review; Matches |
| HS-M8 | Win another deal; **Sync now**; **Dismiss**; change its amount in HubSpot; **Sync now** | Returns to To review only after the amount change | Review |
| HS-M9 | Change the amount of the deal accepted in HS-M7; **Sync now** | "Changed in HubSpot since you accepted it"; the commitment is unchanged | Review › Accepted |
| HS-M10 | Edit `paid` on a CapHive commitment record; delete another record; **Sync now** | Detail "1 edited, 1 deleted in HubSpot, put right (paid)"; paid restored; the deleted record recreated and associated with the company again | Activity; HubSpot |
| HS-M11 | Untick **Put right edits made in HubSpot** (Attributes); edit `paid`; **Sync now**; tick; **Sync now** | "1 edited in HubSpot, not corrected (off)", then "put right" | Attributes; Activity |
| HS-M12 | Add a Number property `paid_copy` to the object; Fields › **Load fields** › Paid → `paid_copy` › **Save mapping**; **Send all figures**. Then map Paid → `fund` › Save | `paid_copy` filled; the second Save refused "fund is a text field; Paid needs a number field". **Reset to defaults** restores | Fields; HubSpot |
| HS-M13 | Delete a matched company, or merge it into another (company › Actions › Merge); **Sync now** | Investor unmatched; detail "1 matched Company gone from HubSpot"; one bell + email "1 HubSpot Company to match again"; no repeat alert next Sync | Matches; Activity; inbox |
| HS-M14 | **Instant sync** › **Turn on**; copy address and token (shown once); build the workflow below; win a deal | Within a minute "Sync (instant)" · Completed and the item in Review; tab "On since … · 1 push, last …" | Instant sync; Activity |
| HS-M15 | Quiet window: curl (below) three times in a few seconds | `202 {"status":"syncing"}`, then `202 {"status":"queued"}`; one instant sync now and one about a minute later | Terminal; Activity |
| HS-M16 | Wrong token; then **New token** and the old token | `401`; the workflow's webhook fails until updated | Terminal; workflow history |
| HS-M17 | API limit | CapHive has no usage guard for HubSpot (only Salesforce). On HubSpot's 429 it retries after `Retry-After` (or HubSpot's window) up to 5 times; Activity shows "(N attempts)". Not forceable on a test account: record N/A unless seen | Activity |
| HS-M18 | **Actions** › **Pause**; approve a call; curl; **Resume** | Paused banner; "Capital call approved" · Skipped "Paused"; curl `409 {"status":"not_syncing","reason":"Paused"}`; after Resume use **Send all figures** (nothing is caught up) | Header; Activity |
| HS-M19 | Admin › Entities › untick **Hubspot**; open the connection; approve a call; `probe`; re-tick | Health **Not enabled** + "HubSpot isn't enabled for your firm, so nothing is sent or fetched. Its settings and history are kept."; no delivery entry; **Sync now** isn't offered; probe `[MISSING]` | Connection; Activity |
| HS-M20 | Revoke: test account › Settings › Integrations › **Connected Apps** › your app › **Uninstall**; **Sync now** | Sync · Failed "HubSpot refused CapHive's access"; **Needs reconnecting** with **Reconnect**; one bell + email "Action required: reconnect <Firm>'s HubSpot connection". If it still completes, the 30-minute access token is alive: wait and Sync again | Header; Activity; inbox |
| HS-M21 | Still in Needs reconnecting (Reconnect is only offered then): **Reconnect** and choose another HubSpot account; then **Reconnect** to the original test account | First refused: "That sign-in is for a different HubSpot account (Portal …). Sign in to Portal … to reconnect." (nothing stored). Then "HubSpot connected to Portal <id>", same connection id, history and matches kept | Header |
| HS-M22 | **Unmatch** one investor; approve a call | "<Investor> unmatched. No further figures are sent for them."; delivery detail "1 not matched" | Matches; Activity |

**Instant sync workflow (HS-M14)**, as listed on the tab (`HubspotProvider#push_setup_steps`):

1. Automation › Workflows › Create › **Deal-based**, enrolment trigger **Deal stage is Closed won**.
2. Action **Send a webhook**: method **POST**, URL = the push address; Authentication **API key**, in a request
   header named `X-CapHive-Token`, value = the token. No body is needed (CapHive never reads it).
3. Review and **Turn on**.

```bash
curl -i -X POST https://<staging host>/integrations/push/123 -H "X-CapHive-Token: chpush_…"
```

## 8. Clean up

1. In HubSpot: delete the CapHive commitment records (including `CH-CONTRACT-1`), test companies and deals, and the
   workflow.
2. In CapHive: **Disconnect** › **Disconnect**. CapHive deletes its refresh token at HubSpot, then its own copy;
   Activity is kept; records in HubSpot stay.
3. Uninstall the app from the test account if still installed; remove any `sandbox:` block.
4. Keep the app and staging credentials if staging should keep offering HubSpot; otherwise delete them and untick
   **Hubspot** for the test firm.

## 9. Sign-off

1. `SINCE=<hours since you started> RAILS_ENV=staging bin/rails "integrations:live:report[123]"`.
2. Copy `tmp/integration_live/hubspot-123-<time>.md` off the box
   (`/home/ubuntu/IRM/current/tmp/integration_live/`).
3. Fill the **Manual review** table with every HS-M row (pass / fail / N/A, notes, Activity entry ids), tester, date.
4. Attach it with the readiness and probe output. Open a defect for any fail, with the Activity entry id.

## Troubleshooting

| Message | Cause | Fix |
|---|---|---|
| Card: **Not set up in this region** | Credentials missing in this environment, or not restarted | Section 3 |
| Card: **Not enabled for your firm** | **Hubspot** unticked under Enabled integrations | Section 4 |
| HubSpot install page refuses the scopes | The account chosen isn't Enterprise | Install into the developer test account |
| HubSpot page: redirect URL mismatch | App's Redirect URL differs from `readiness` | Fix it on the Auth tab |
| "HubSpot didn't accept the sign-in. Please click Connect again." | Code exchange or token lookup failed (wrong secret, or no hub id; log `sign-in exchange failed provider=hubspot`) | Check the client secret; connect again |
| "Connection cancelled. Nothing was saved." | You cancelled, or HubSpot returned an error | Connect again |
| "That sign-in is for a different HubSpot account (…)" | Reconnect signed in to another portal | Choose the original portal |
| "Create the CapHive commitment object in HubSpot first" | `p_caphive_commitment` missing (404 / "Unable to infer object type") | Section 1; Matches › **Check again** |
| "HubSpot rejected property X" | Property missing or misspelt | Create it, or fix the Fields mapping |
| "X isn't a HubSpot property name" | A mapping or match-key field isn't an API name | Use the internal name |
| "HubSpot refused CapHive's access" → Needs reconnecting | 401 or **403**, or the refresh token refused. A missing scope also answers 403, so check the app's scopes before reconnecting | **Reconnect** |
| "HubSpot rejected the request (…)" | Other 4xx; the category is in brackets | Activity entry detail |
| "HubSpot was unavailable" | 429/5xx after 5 retries | Retry later |
| Suggest matches finds nothing for a new company | HubSpot search lags new records by a few seconds | Wait, suggest again |
| Won deal not in Review | Not in stage `closedwon` (a custom pipeline uses another internal value), or won before the connection | Fields › Won deals › set the stage value; win a new deal |
| `contracts`: "status 401, expected 200" | Sandbox token expired (30 minutes) | Copy a fresh one |
| `probe`: `[warn] GET Properties of an object: status …` | Object not created yet | Section 1 |
| Matches › Check again: "Install the CapHive commitment object in HubSpot first." | Same | Section 1 |
| Push `401` / `409 not_syncing` | Wrong token or Instant sync off / paused, needs reconnecting, or off for the firm (`reason`) | As for Salesforce: new token, or fix the state |
