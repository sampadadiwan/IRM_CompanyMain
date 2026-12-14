# Xero (portfolio company books) — real connection: setup and testing

The `xero` connector reads a portfolio company's Xero organisation once a day. It reads the chart of accounts, the
Profit and Loss and the Balance Sheet for the **last three closed months**. It adds up the accounts mapped to each KPI
and sends the totals through the KPI import as **unapproved** KPIs. It never writes to Xero. The fund-books connector
(`xero_ledger`) uses the same Xero app and credentials. Its guide is [xero_ledger.md](xero_ledger.md).

Overview of every connector and the rake tasks: [README.md](README.md). Design and worked examples:
`openspec/changes/xero-connector/` (business-rules.md, qa-checklist.md).

**You deliver**

- [ ] A staging Xero app with all three redirect URIs registered, and its credentials in `staging.in` (and/or `staging.us`).
- [ ] `integrations:live:readiness[xero]` with no `[MISSING]`.
- [ ] One real connection to the Xero Demo Company, mapped, with figures imported as unapproved KPIs.
- [ ] Probe, exercise and report output, and the manual table below filled in.
- [ ] Clean-up done.

## 0. Development or staging

Shared set-up for both environments, including the tunnel, credentials, restarts and commands, is in
[README › Development or staging](README.md#development-or-staging). For Xero:

- **Tunnel on development:** Yes. Xero sends the browser back after **Connect** and after a founder's connect link.
- **Vendor app:** One Xero app per developer for development (Xero apps are free and connect the Demo Company). One for staging. Add all the redirect URIs to the same app.
- On development, books arrive only on **Sync now** or a manual sweep. Figures go through the KPI import, which runs in Sidekiq.

Register these with the vendor. `readiness` prints them from `BASE_URL`.

| URL | Development | Staging |
|---|---|---|
| Redirect URI: admin connect | `https://yourname.ngrok-free.app/integrations/oauth/xero/callback` | `https://dev.altconnects.com/integrations/oauth/xero/callback` (and `.us`) |
| Redirect URI: founder connect link | `https://yourname.ngrok-free.app/integrations/connect/xero/callback` | `https://dev.altconnects.com/integrations/connect/xero/callback` (and `.us`) |
| Redirect URI: fund books, if you test xero_ledger with the same app | `https://yourname.ngrok-free.app/integrations/oauth/xero_ledger/callback` | `https://dev.altconnects.com/integrations/oauth/xero_ledger/callback` (and `.us`) |

Below, commands are written for staging (`RAILS_ENV=staging` on the server). On development, run them in your
checkout without `RAILS_ENV`, and edit `development` credentials instead of `staging.in`.

## 1. What you need

| Item | Notes |
|---|---|
| Xero developer account | Free, at developer.xero.com. Use a team mailbox, not a personal one. |
| Xero **Demo Company** | Free. In Xero, open the organisation menu › **Demo Company**. It has invoices and bills in recent months. Its currency is the region you pick (UK, US, AU…). CapHive copies amounts as they are and does not convert them. |
| A second Xero organisation | A free 30-day trial organisation. Needed for the organisation picker, the "already connected" and the copy-mapping tests. |
| Staging access | A shell on the staging server (`/home/ubuntu/IRM/current`), the `config/credentials/staging.in.key` file locally, and a super-admin login for **Admin › Entities**. |
| A test firm on staging | Two company admin users, and you log in as one directly. Real connections are refused while CapHive support is signed in as someone: "Connections can't be made while CapHive support is signed in as you." |
| Two portfolio companies | Investors in the test firm with category **Portfolio Company**, for example "LT Rhea Tech" and "LT Orbit Labs". KPIs are optional: **Add standard KPIs** creates them. |
| A mailbox you can read | For the founder's connect link. If the firm's entity setting **Sandbox** is on, the email goes to the firm's sandbox addresses, not the address you type. |
| Cost and approvals | All free. An uncertified Xero app can connect at most 25 organisations, which is enough for testing. Create a separate staging app. Never reuse the production app or its keys. The credentials change goes through a PR. |

### Set up the Xero side (free)

1. Go to **developer.xero.com** › **Sign up** with the team test mailbox. The same login works in xero.com. No card is
   asked.
2. **Demo Company:** login.xero.com › the organisation menu (top left) › **My Xero** › **Try the Demo Company**. Pick
   the region (UK, US, AU…).
   - It comes with contacts, invoices and bills in recent months.
   - Xero **resets the Demo Company** about every 28 days, and whenever you reset it yourself. After a reset, its
     organisation id changes: disconnect and reconnect in CapHive, and expect old record links to go.
3. **Second organisation:** **My Xero** › **Add an organisation** › name it `LT Orbit Labs` › **Start trial**. It is
   free for 30 days, and no card is needed.
   - Add a few invoices and bills dated in the last three months (**Business** › **Invoices** › **New**).
   - After 30 days it becomes read-only. Add a fresh trial organisation then.
4. Save the login in the team password manager. Don't connect your own or a client's Xero organisation.

## 2. Register CapHive with Xero

1. Get the redirect URIs. Run this on the staging server (Section 3 explains the command). The readiness check prints the
   admin one only. Build the other two from the same `BASE_URL`.

   | URI | Used by |
   |---|---|
   | `<BASE_URL>/integrations/oauth/xero/callback` | An admin connecting a portfolio company (readiness prints it) |
   | `<BASE_URL>/integrations/connect/xero/callback` | A founder using a connect link (readiness prints it as "for connect links sent to founders") |
   | `<BASE_URL>/integrations/oauth/xero_ledger/callback` | A fund's books (`readiness[xero_ledger]` prints it) |

   `BASE_URL` is `https://dev.altconnects.com` on staging.in and `https://dev.altconnects.us` on staging.us.
2. Go to developer.xero.com › **My Apps** › **New app**. Choose **Web app**. Name it "CapHive staging (in)". Set the
   company URL to the `BASE_URL`, and set the redirect URI to the first one above.
3. Open the app › **Configuration**. Add the other two redirect URIs. All three must be on this one app, because `xero`
   and `xero_ledger` share `integrations.xero.*`.
4. Click **Generate a secret**. Copy the **Client id** and the **Client secret**.
5. You don't set scopes in the app. CapHive asks for them at sign-in (`XeroProvider::SCOPES`):
   `openid profile email accounting.reports.read accounting.settings.read offline_access`.

## 3. Add credentials to CapHive

On your machine, in the repo:

```bash
EDITOR=vim bin/rails credentials:edit --environment staging.in   # or staging.us
```

```yaml
integrations:
  xero:
    client_id: "ABC123..."
    client_secret: "xyz..."
    # Optional, only for integrations:live:contracts[xero] (see 6.5). Leave it out on staging.
    # sandbox:
    #   external_account_id: "<Demo Company tenantId>"
    #   credentials: { access_token: "<a current access token>" }
```

Commit `config/credentials/staging.in.yml.enc` in a PR and deploy it (`cap staging_in deploy`). The deploy restarts the
web servers and Sidekiq. To restart them without a deploy, run `cap staging_in puma:ensure_clean_restart` and
`cap staging_in sidekiq:restart`. Then, on the server:

```bash
cd /home/ubuntu/IRM/current
RAILS_ENV=staging bin/rails "integrations:live:readiness[xero]"
```

The output should look like this. Nothing should be `[MISSING]`, and the task should not abort.

```
[info]    Xero (xero) — guide: docs/modules/integrations/live_testing/xero.md
[ok]      credentials integrations.xero.client_id
[ok]      credentials integrations.xero.client_secret
[ok]      connector reports configured? = true
[ok]      BASE_URL = https://dev.altconnects.com
[info]    register this redirect URI with the vendor app: https://dev.altconnects.com/integrations/oauth/xero/callback
[info]    no integrations.xero.sandbox credentials (integrations:live:contracts will skip)
[info]    real connections: none yet
```

## 4. Switch it on for the test firm

As super admin, go to **Admin › Entities**, open the test firm and click **Edit**.

- Under **Permissions**, tick **Enable Integrations** and **Enable Kpis**.
- Under **Enabled integrations**, tick **Xero**.
- Save.

Log in as the firm's company admin and open **Settings › Integrations**. The Xero card must not say **Not enabled for
your firm** (the entity flag is missing) or **Not set up in this region** (the credentials are missing, or the servers
weren't restarted).

## 5. Connect for real, then map accounts

1. Open the portfolio company "LT Rhea Tech" › **Misc** › **Connect Xero**. A dialog opens: "Connect LT Rhea Tech's Xero".
2. Under **Or connect it yourself**, click **Connect Xero**. Sign in to Xero and allow access.
3. If your login sees more than one organisation, CapHive asks "Which organisation is …". Pick the **Demo Company** and
   click **Connect**.
4. You land on the connection page with the message "Xero connected to Demo Company (…)". The connection's name is
   "Xero · LT Rhea Tech".
5. Open the **Mapping** tab. It stays empty until the first fetch. Click **Sync now**, or wait up to 5 minutes for the
   sweep (`IntegrationSweepJob`) to run the first pass. Reload the tab.
6. Click **Add standard KPIs**. It adds Revenue, COGS, Gross profit, Operating expenses, Net profit and Cash to the
   company. Then click **Suggest**, then **Confirm selected**. You should see "N accounts mapped".
   The suggestions come from the Xero account type: REVENUE/SALES/OTHERINCOME → Revenue, DIRECTCOSTS → COGS,
   EXPENSE/OVERHEADS/DEPRECIATN → Operating expenses, BANK → Cash.
7. Map or **Ignore** the rest with each row's dropdown. Then click **Sync now** again. This fetch sends the figures.

## 6. Automated checks

Run these on the staging server in `/home/ubuntu/IRM/current`, prefixed with `RAILS_ENV=staging`.

**6.1 Find the connection id**

```bash
bin/rails "integrations:live:connections[xero]"
# 42     xero          connected        Xero · LT Rhea Tech                          LT Fund Admin (17)
```

**6.2 Probe (read-only)**

```bash
bin/rails "integrations:live:probe[42]"
```

Good output shows: `[ok] status connected`, `[ok] Xero switched on for …`, and `[ok] sign-in renewed: Xero accepted
CapHive's renewal token`. It also shows four `[ok] GET` lines: chart of accounts, monthly profit and loss, monthly
balance sheet, and another organisation's tenant id is refused. A `[warn] GET …` line means Xero's answer no longer
matches `app/packs/integrations/xero/simulator/contracts.yml`. Raise it, because the connector may parse the answer
wrongly. The probe renews the token, and Xero rotates the refresh token. That is expected, and CapHive stores the new one.

**6.3 Exercise (runs Sync now in-process)**

```bash
bin/rails "integrations:live:exercise[42]"              # dry run: "would run sync on Xero · LT Rhea Tech"
EXECUTE=1 bin/rails "integrations:live:exercise[42]"
# [ok]      sync: succeeded (Activity entry 913; read 3, written 18, skipped 0, failed 0)
```

`read` is always 3 (the months). `written` is the KPI rows sent, which is months × mapped KPIs that changed. Run it a
second time without changing anything in Xero. You should get `written 0` and `skipped` equal to the earlier `written`.
That proves an unchanged day creates no import.

**6.4 The KPI import runs in Sidekiq** (2 seconds later). Open the Activity entry's **View import** link and check
that it finished. You can also check from a console:

```ruby
Kpi.joins(:kpi_report).where(kpi_reports: { portfolio_company_id: <investor id>, period: "Month" })
   .order("kpi_reports.as_of").pluck("kpi_reports.as_of", :investor_kpi_mapping_id, :value, :status)
```

**6.5 Contracts against the sandbox (optional).** The probe already runs the GET contracts with the connection's own
token. `integrations:live:contracts[xero]` needs an `integrations.xero.sandbox` block with an **access token, which
Xero expires after 30 minutes**. So run it on your machine in development, and revert the change afterwards:

```bash
EDITOR=vim bin/rails credentials:edit --environment development   # add integrations.xero.sandbox
bin/rails "integrations:live:contracts[xero]"                     # expect "4/4 contracts match"
git checkout config/credentials/development.yml.enc
```

Copy a fresh token right after a probe, in a staging console:
`c = IntegrationConnection.find(42); [c.external_account_id, c.credentials_hash["access_token"]]`.

**6.6 Report**

```bash
SINCE=48 bin/rails "integrations:live:report[42]"
# Report written: tmp/integration_live/xero-42-20261125143000.md
```

Check these in the report:

- **Activity** — every Sync row is `pass` / `succeeded`, with read 3 and the written and skipped counts you expect.
  Any `failed` row has an Error you can explain from the manual tests.
- **Mappings** — for example "Accounts: 9 mapped, 31 unmapped, 2 ignored".
- **Enabled for the firm** — yes. **Status** — connected.

## 7. Manual tests

Today is Nov 25, 2026 in these examples, so the closed months are Aug, Sep and Oct 2026. In the Demo Company, an
invoice is **New** › **Invoice** (approve it), a bill is **New** › **Bill**, and a journal is **Accounting** ›
**Manual journals**. After each change in Xero, click **Sync now**. Then check **Activity** and the company's **Kpis**
tab › **Kpis**.

| ID | Do this | Expect | Where to look |
|---|---|---|---|
| XE-M1 | First fetch after mapping (Section 5) | One import named "Xero · LT Rhea Tech · Aug–Oct 2026". Three monthly reports with unapproved KPIs. No Nov 2026 report (the current month is never read). | Activity › **View import**; company › **Kpis** |
| XE-M2 | Compare with Xero | Each KPI for Oct = the sum of its mapped accounts on Xero's Oct P&L. Cash = the mapped bank accounts' balance on Oct 31 from the Balance Sheet. | Xero › Reports › Profit and Loss / Balance Sheet |
| XE-M3 | In Xero, approve an invoice dated Oct 15 2026 for 1,000 to a Sales account. Sync now. | Oct Revenue goes up by 1,000. It is still unapproved and updated in place, with no second unapproved value. The import is named "… · Oct 2026", with 1 row. | Kpis; Activity |
| XE-M4 | Post a bill dated Sep 10 to an expense account that is mapped. Sync now. | Sep Operating expenses go up by the bill's amount. | Kpis |
| XE-M5 | Post a manual journal in Aug that moves an amount between two expense accounts mapped to the same KPI | No change to Aug Operating expenses (the accounts are added up). | Kpis |
| XE-M6 | Approve the Oct KPIs on the KPI report. Then edit the Oct invoice in Xero (+500). Sync now. | The approved value is unchanged. A new unapproved value (+500) waits beside it. The import is named "… · Oct 2026", with 1 row. | Kpi report for Oct |
| XE-M7 | Leave that correction unapproved. Sync now again. | No new import (`written 0`). | Activity |
| XE-M8 | In Xero, **Accounting › Chart of accounts › Add Account** (Revenue type, code 299). Post an Oct invoice to it. Sync now. | Account 299 arrives as **Not mapped**, with its latest month amount. Revenue doesn't include it until you map it. | Mapping tab (filter **Not mapped**) |
| XE-M9 | Map 299 to Revenue. Sync now. | Oct Revenue includes 299's amount. | Kpis |
| XE-M10 | Set an expense account to **Ignore**. Sync now. | Operating expenses drop by that account's amount. | Kpis |
| XE-M11 | Post an invoice dated in the **current** month | Nothing arrives for Nov. | Kpis |
| XE-M12 | Connect "LT Orbit Labs" to the second organisation. Map nothing. On its Mapping tab, use **Copy mapping from…** › "Xero · LT Rhea Tech" › **Copy**. | "N accounts copied from Xero · LT Rhea Tech". Accounts are paired by code, or by name when there is no code. Only Not mapped rows change. | Mapping tab |
| XE-M13 | Try to connect LT Orbit Labs (or a third company) to the Demo Company again | "That Xero organisation is already connected to LT Rhea Tech." | Flash on the company page |
| XE-M14 | Disconnect LT Orbit Labs. Then, on its **Misc › Connect Xero**, type a mailbox under **Send the company a connect link** and click **Send link**. | "Connect link sent to … (valid until Dec 02, 2026)". The email is titled "<firm> asks LT Orbit Labs to connect Xero" and its dates read "Mon dd, yyyy". | Flash; mailbox |
| XE-M15 | Open the link in a private window › **Connect Xero** › sign in › pick the organisation › **Connect** | "LT Orbit Labs's Xero is connected. You can close this page." The connection is on LT Orbit Labs, and **Connected by** is the admin who sent the link. | Founder page; connection page |
| XE-M16 | Open the same link again | "This link has expired. Ask <firm> for a new one." | Founder page |
| XE-M17 | Send a link, then click **Cancel** on Xero's consent page | "Connection cancelled. Nothing was saved. You can open the link again to connect." The link still works. | Founder page |
| XE-M18 | **Settings › Integrations** › Xero card › **Portfolio companies**. Select two companies, type their emails, then **Send links to selected**. | "2 links sent". A company that is already connected is listed as "already connected: …". The status changes from **Link sent** to **Link opened** to **Connected** as each founder acts. | Xero · portfolio companies page |
| XE-M19 | In Xero, go to **Settings › Connected apps** and disconnect the CapHive staging app. Sync now. | Activity shows Failed "Xero refused CapHive's access". The health is **Needs reconnecting**, with a red banner "Xero refused CapHive's access on …". Each company admin gets **one** email: "Action required: reconnect <firm>'s Xero connection". | Connection page; mailbox |
| XE-M20 | Click **Reconnect**, sign in, and allow the same organisation | "Xero reconnected". The health is Connected, and Sync now works. | Connection page |
| XE-M21 | Reconnect but sign in with a login that can't see the organisation | "That Xero sign-in can't see Demo Company (…)." Nothing changes. | Flash |
| XE-M22 | **Actions › Pause**. Then wait for the sweep, or run exercise. | "Xero (…) paused". The banner reads "Paused by …". **Sync now** is gone. Exercise aborts with "is paused; reconnect it first". **Resume** brings Sync now back. | Connection page; shell |
| XE-M23 | In Admin › Entities, untick **Xero** under Enabled integrations | The connection shows **Not enabled**, with the banner "Xero isn't enabled for your firm, so nothing is sent or fetched…". **Sync now** isn't offered. Tick Xero again afterwards. | Connection page; Activity |
| XE-M24 | Untick **Enable Integrations** (the permission) | Settings › Integrations is gone, and the Misc › Connect items are gone. Tick it again. | Menus |
| XE-M25 | **Disconnect** › confirm | "Xero (…) disconnected. Its activity history is kept." CapHive also revokes its token in Xero (the app leaves Connected apps). | Connection page; Xero |

## 8. Clean up

1. Void the test invoices, bills and journals in the Demo Company, or reset the Demo Company. A reset drops the
   connection, so reconnect afterwards if you need it again.
2. **Disconnect** every test connection. Check that the staging app is gone from Xero › Settings › Connected apps.
3. Delete the test KPI reports and imports if the firm is shared.
4. Leave the staging Xero app and its credentials in place. Remove any `sandbox:` block you added to the development
   credentials.

## 9. Sign-off

1. Run `SINCE=<hours since you started> RAILS_ENV=staging bin/rails "integrations:live:report[<id>]"` for each test
   connection. Copy the files off the server with
   `scp ubuntu@<staging host>:/home/ubuntu/IRM/current/tmp/integration_live/xero-*.md .`.
2. Fill in the report's **Manual review** table with XE-M1…XE-M25 (pass or fail, with notes) and your name and date.
3. Attach the reports to the ticket, with the probe and exercise output.

## Troubleshooting

| You see | Cause | Fix |
|---|---|---|
| The Xero card says **Not set up in this region** | `integrations.xero.client_id`/`client_secret` are missing, or the servers weren't restarted | Run readiness. Deploy, or restart web and Sidekiq. |
| **Not enabled for your firm** / "Xero isn't enabled for your firm…" | Enabled integrations › Xero is unticked | Section 4 |
| Xero shows a redirect_uri / "Invalid redirect" error | The URI isn't registered on the app, or `BASE_URL` differs | Register the exact URIs from Section 2. Founder links use `/integrations/connect/xero/callback`. |
| Xero shows `invalid_scope` or `unauthorized_client` at consent | The app can't grant the broad scopes CapHive asks for. Xero has been moving new apps to granular scopes. | Check the app's allowed scopes in the Xero portal. A code change to `XeroProvider::SCOPES` may be needed. Report it. |
| "Xero didn't accept the sign-in. Please click Connect again." | The code exchange failed: wrong secret, or a reused or late code | Check the secret. Connect again. |
| "That connection link has expired or isn't yours. Please click Connect again." | The sign-in took too long, or ran in another browser session | Start again from the same browser |
| "Connections can't be made while CapHive support is signed in as you." | You used support's sign-in-as | Log in as the admin directly |
| "Xero returned no organisation" | The login sees only practices | Use a login with an organisation |
| Activity: Failed "Xero refused CapHive's access" | The app was disconnected in Xero, or the renewal token was revoked or unused for 60 days | **Reconnect** |
| Activity: Skipped "Xero API limit low (N% left)" | Under 10% of Xero's 5,000 daily calls are left for that organisation | Wait for the next day |
| Activity: Skipped "Reconnect Xero: no one to run the import as" | The user who connected it is gone | Reconnect as a current admin |
| Activity: "(2 attempts)" on a Completed row | Xero answered 429 or 5xx once, and CapHive retried | Nothing |
| Exercise: "sync: no pass entry was recorded (paused, switched off or already running?)" | A pass is already running, or the connection is paused | Wait, or Resume |
| Probe: `[warn] GET …: status 401` after a reset | The Demo Company was reset, which removes connections | Reconnect |
