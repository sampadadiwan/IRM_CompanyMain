# QuickBooks Online — real connection: setup and testing

The `quickbooks` connector reads a portfolio company's QuickBooks Online company once a day. It reads the chart of
accounts, and the ProfitAndLoss and BalanceSheet reports by month (accrual basis), for the **last three closed months**.
The accounts mapped to KPIs go through the KPI import as **unapproved** KPIs. It never writes to QuickBooks. It
behaves like Xero. The differences:

- Intuit names the company on the callback (`realmId`), so there is no organisation picker. CapHive accepts only
  digits there, and reads CompanyInfo with the new token before it saves anything.
- The API host is fixed per region by `integrations.quickbooks.environment`: `sandbox-quickbooks.api.intuit.com` or
  `quickbooks.api.intuit.com`. It is stored on each connection when the connection is made.

Overview and rake tasks: [README.md](README.md). Design: `openspec/changes/accounting-connectors/` (QB1–QB10 in
business-rules.md). Admin guide: [../quickbooks_setup.md](../quickbooks_setup.md).

**You deliver**

- [ ] An Intuit app with both redirect URIs (development keys), and its credentials with `environment: sandbox` in staging.
- [ ] `integrations:live:readiness[quickbooks]` with no `[MISSING]`.
- [ ] A real connection to an Intuit sandbox company, mapped, with figures imported as unapproved KPIs.
- [ ] The probe, exercise and report output, and the manual table filled in.
- [ ] Clean-up done.

## 0. Development or staging

Shared set-up for both environments, including the tunnel, credentials, restarts and commands, is in
[README › Development or staging](README.md#development-or-staging). For QuickBooks Online:

- **Tunnel on development:** Yes. Intuit sends the browser back after **Connect** and after a founder's connect link.
- **Vendor app:** Use the app's **Development** keys with `environment: sandbox` on both development and staging. Production keys are for production only. One app per developer for development.
- On development, books arrive only on **Sync now** or a manual sweep.

Register these with the vendor. `readiness` prints them from `BASE_URL`.

| URL | Development | Staging |
|---|---|---|
| Redirect URI: admin connect | `https://yourname.ngrok-free.app/integrations/oauth/quickbooks/callback` | `https://dev.altconnects.com/integrations/oauth/quickbooks/callback` (and `.us`) |
| Redirect URI: founder connect link | `https://yourname.ngrok-free.app/integrations/connect/quickbooks/callback` | `https://dev.altconnects.com/integrations/connect/quickbooks/callback` (and `.us`) |

Below, commands are written for staging (`RAILS_ENV=staging` on the server). On development, run them in your
checkout without `RAILS_ENV`, and edit `development` credentials instead of `staging.in`.

## 1. What you need

| Item | Notes |
|---|---|
| Intuit developer account | Free, at developer.intuit.com. Use a team mailbox. |
| Sandbox companies | In the developer portal › **Sandbox** › **Add a sandbox**. Make **two**: one for the main tests, and one for the "already connected" and copy-mapping tests. Pick **United States** (or UK/CA/AU). QuickBooks Online no longer sells in India, so don't expect an India sandbox. A sandbox comes with sample customers, invoices and expenses. |
| Staging access | A shell on `/home/ubuntu/IRM/current`, the `staging.in.key` (or `staging.us.key`), and a super-admin login. |
| Test firm | Two company admin users. Log in directly, not through support's sign-in-as. |
| Two portfolio companies | Category **Portfolio Company**, for example "LT Rhea Tech" and "LT Orbit Labs". |
| A mailbox | For the connect link. The firm's **Sandbox** entity setting reroutes the email. |
| Cost and approvals | Development keys and sandboxes are free. **Production keys need Intuit's app assessment**: don't request them for staging, and never put production keys in staging. The credentials change goes through a PR. |

### Set up the Intuit side (free)

1. Go to **developer.intuit.com** › **Sign up** with the team test mailbox. No card is asked.
2. In the developer portal, open **Sandboxes** (from your account menu or the dashboard) › **Add a sandbox** ›
   **QuickBooks Online Plus** (or Advanced) › country **United States**. Repeat for the second sandbox.
3. Open each sandbox (**Go to company**) and rename it, for example `LT Rhea Tech` and `LT Orbit Labs`: gear ›
   **Account and settings** › **Company name**. The connection name in CapHive comes from it.
4. Each sandbox comes with sample customers, invoices and expenses. Add one invoice and one expense in the **current
   month**, so the latest month has figures.
5. Sandboxes are free and last a long time, and you can **reset** one from the Sandboxes page. A reset keeps the
   company id, but the data goes back to the sample set.

## 2. Register CapHive with Intuit

1. Get the URIs. `integrations:live:readiness[quickbooks]` prints the admin one. The founder's one has the same base:

   | URI | Used by |
   |---|---|
   | `<BASE_URL>/integrations/oauth/quickbooks/callback` | An admin connecting (readiness prints it) |
   | `<BASE_URL>/integrations/connect/quickbooks/callback` | A founder's connect link (readiness prints it as "for connect links sent to founders") |

2. Go to developer.intuit.com › **Dashboard** › **Create an app** › **QuickBooks Online and Payments**. Name it "CapHive
   staging (in)". Tick the scope **com.intuit.quickbooks.accounting** only. It is the one CapHive requests
   (`QuickbooksProvider::SCOPES`).
3. Open **Keys & credentials** › **Development**. Add both redirect URIs exactly as above (https, no trailing slash).
   Copy the **Client ID** and the **Client Secret**.

## 3. Add credentials to CapHive

```bash
EDITOR=vim bin/rails credentials:edit --environment staging.in
```

```yaml
integrations:
  quickbooks:
    client_id: "AB..."
    client_secret: "..."
    environment: sandbox            # development keys talk only to sandbox companies; production is the default
    # Optional, only for integrations:live:contracts[quickbooks] (run on your machine, see §6):
    # sandbox:
    #   external_account_id: "9341452..."             # the sandbox company's realmId
    #   credentials: { access_token: "eyJ..." }       # valid for 1 hour
    #   settings: { api_host: sandbox-quickbooks.api.intuit.com }
```

Any value other than `sandbox` or `production` falls back to production without a warning. Check the spelling.
Commit the `.yml.enc` in a PR, deploy (`cap staging_in deploy`, which restarts web and Sidekiq), then run:

```bash
cd /home/ubuntu/IRM/current
RAILS_ENV=staging bin/rails "integrations:live:readiness[quickbooks]"
```

You should see `[ok]` for client_id and client_secret, `[info] credentials integrations.quickbooks.environment =
sandbox`, `[ok] connector reports configured? = true` and the redirect URI. Changing `environment` later does **not**
move existing connections. Reconnect them, or connect again.

## 4. Switch it on for the test firm

In **Admin › Entities** › the firm › **Edit**:

- Under **Permissions**, tick **Enable Integrations** and **Enable Kpis**.
- Under **Enabled integrations**, tick **Quickbooks**.
- Save.

The QuickBooks Online card on **Settings › Integrations** must not say **Not enabled for your firm** or **Not set up in
this region**.

## 5. Connect for real, then map accounts

1. Open the portfolio company › **Misc** › **Connect QuickBooks Online**. Under **Or connect it yourself**, click
   **Connect QuickBooks Online**.
2. Sign in to Intuit with your developer login. Pick the sandbox company and click **Connect**.
3. You should see "QuickBooks Online connected to <sandbox company name>". The connection is named
   "QuickBooks · LT Rhea Tech".
4. Click **Sync now**, or wait up to 5 minutes for the sweep. The **Mapping** tab then lists the accounts. Sub-accounts
   are listed by their full name ("Parent:Child") and count as accounts in their own right.
5. Click **Add standard KPIs**, then **Suggest**, then **Confirm selected**. The suggestions are:
   - Income / Other Income → Revenue
   - Cost of Goods Sold → COGS
   - Expense / Other Expense → Operating expenses
   - Bank → Cash

   Map the rest by hand, then click **Sync now**.

## 6. Automated checks

On the server, with `RAILS_ENV=staging`:

```bash
bin/rails "integrations:live:connections[quickbooks]"
bin/rails "integrations:live:probe[<id>]"
```

A good probe shows `[ok] status connected`, `[ok] QuickBooks Online switched on for …` and `[ok] sign-in renewed:
QuickBooks Online accepted CapHive's renewal token`. It also shows five `[ok] GET` lines: company info, chart of
accounts, monthly profit and loss, monthly balance sheet, and another company's realm is refused. That last contract
expects HTTP 403. If Intuit answers differently, it is a `[warn]`. Note it in the ticket.

```bash
bin/rails "integrations:live:exercise[<id>]"            # dry run
EXECUTE=1 bin/rails "integrations:live:exercise[<id>]"
# [ok]      sync: succeeded (Activity entry 77; read 3, written 12, skipped 0, failed 0)
```

Run it a second time: you should get `written 0` and `skipped 12`. The KPI import itself runs in Sidekiq. Use the
Activity entry's **View import** link.

**Contracts (optional).** These need a sandbox access token, which lasts 1 hour. Get one from Intuit's **OAuth 2.0
Playground** (developer portal › Playground). Pick the app, tick the accounting scope and get the tokens; the realmId is
shown there. Run on your machine in development:
`EDITOR=vim bin/rails credentials:edit --environment development`, then
`bin/rails "integrations:live:contracts[quickbooks]"` (expect "5/5 contracts match"), then
`git checkout config/credentials/development.yml.enc`.

**Report:** `SINCE=48 bin/rails "integrations:live:report[<id>]"`. Check that the Activity rows are `pass` /
`succeeded` with read 3, that the Mappings line shows mapped, unmapped and ignored counts, and that **Enabled for the
firm** is yes.

## 7. Manual tests

In the sandbox company, use **+ New** › **Invoice**, **Expense**, **Bill** or **Journal entry**. Manage the chart of
accounts in **Accounting** (or **Settings**) › **Chart of accounts** › **New**. QuickBooks menus move between versions,
so look for those names. After each change, click **Sync now**, then check **Activity** and the company's **Kpis** tab ›
**Kpis**. Example today: Nov 25, 2026, so the closed months are Aug, Sep and Oct.

| ID | Do this | Expect | Where to look |
|---|---|---|---|
| QB-M1 | First fetch after mapping | One import named "QuickBooks Online · LT Rhea Tech · Aug–Oct 2026", with unapproved KPIs. No Nov report. | Activity › **View import**; Kpis |
| QB-M2 | Compare Oct with QuickBooks › Reports › Profit and Loss (Accrual, Oct) and the Balance Sheet at Oct 31 | Revenue, COGS and Operating expenses match the sums of their mapped accounts. Cash is the month-end Bank balance. | QuickBooks reports |
| QB-M3 | Create an invoice dated Oct 14 2026 for 1,000 (income account mapped to Revenue). Sync now. | Oct Revenue +1,000, still unapproved and updated in place. The import is "… · Oct 2026", with 1 row. | Kpis; Activity |
| QB-M4 | Create an expense dated Sep 9 on a mapped expense account | Sep Operating expenses go up | Kpis |
| QB-M5 | Post a journal entry in Aug between two accounts mapped to the same KPI | That KPI doesn't change | Kpis |
| QB-M6 | Approve Oct's KPIs. Edit the Oct invoice (+500). Sync now. | The approved value is kept. A new unapproved value waits beside it. | Oct KPI report |
| QB-M7 | Sync now again without changes | `written 0` and no new import | Activity |
| QB-M8 | Add a new **Income** account "Consulting income" with a sub-account, and post to it in Oct | Both arrive as **Not mapped**, the sub-account listed as "Consulting income:…" | Mapping (**Not mapped** filter) |
| QB-M9 | Map them to Revenue. Sync now. | Oct Revenue includes them | Kpis |
| QB-M10 | Post an invoice dated in the current month | Nothing arrives for Nov | Kpis |
| QB-M11 | Connect a second company "LT Orbit Labs" to the **second** sandbox. Use **Copy mapping from…** › "QuickBooks · LT Rhea Tech" › **Copy**. | "N accounts copied …". Accounts are paired by account number, or by name when either has none. | Mapping |
| QB-M12 | Try to connect a third company to the first sandbox company | "That QuickBooks company is already connected to LT Rhea Tech." | Flash |
| QB-M13 | Disconnect LT Orbit Labs. **Misc › Connect QuickBooks Online** › **Send link** to your mailbox. | "Connect link sent to … (valid until Dec 02, 2026)". The email is "<firm> asks LT Orbit Labs to connect QuickBooks Online". | Flash; mailbox |
| QB-M14 | Open it in a private window › **Connect QuickBooks Online** › sign in › pick the second sandbox › Connect | "LT Orbit Labs's QuickBooks Online is connected. You can close this page." Connected by = the admin who sent the link. | Founder page; connection page |
| QB-M15 | Open the link again | "This link has expired. Ask <firm> for a new one." | Founder page |
| QB-M16 | Send a new link and click **Cancel** at Intuit | "Connection cancelled. Nothing was saved. You can open the link again to connect." The link still works. | Founder page |
| QB-M17 | **Settings › Integrations** › QuickBooks Online › **Portfolio companies** › select › **Send links to selected** | "N links sent". The status moves from **Link sent** to **Link opened** to **Connected**. | Portfolio companies page |
| QB-M18 | **Revoke.** In the sandbox company, disconnect the CapHive staging app from the connected-apps list (Apps / Manage apps). Sync now. If you can't find the menu, see Troubleshooting for the console fallback. | Failed "QuickBooks Online refused CapHive's access". **Needs reconnecting** and a red banner. One email to each admin: "Action required: reconnect <firm>'s QuickBooks Online connection". | Connection page; mailbox |
| QB-M19 | **Reconnect** and sign in to the same company | "QuickBooks Online reconnected", and Sync now works. Signing in to another company instead gives "That QuickBooks sign-in can't see …". | Flash |
| QB-M20 | **Actions › Pause**, try exercise, then **Resume** | Paused banner. No Sync now. Exercise aborts with "is paused; reconnect it first". After Resume, Sync now is back. | Connection page; shell |
| QB-M21 | Untick **Quickbooks** under Enabled integrations | **Not enabled** badge and banner. **Sync now** isn't offered. New links are refused with "QuickBooks Online isn't enabled for your firm…". Tick it again. | Connection page |
| QB-M22 | **Disconnect** | "QuickBooks Online (…) disconnected. Its activity history is kept." CapHive revokes the token at Intuit. | Connection page |

## 8. Clean up

1. Delete or void the test invoices, expenses and journals in the sandbox, or delete the sandbox company in the portal.
2. **Disconnect** every test connection.
3. Delete the test KPI reports and imports if the firm is shared.
4. Keep the Intuit app (development keys) and the staging credentials. Remove any `sandbox:` block from the development
   credentials.

## 9. Sign-off

Run `SINCE=<hours> RAILS_ENV=staging bin/rails "integrations:live:report[<id>]"` for each connection and copy the
reports from `tmp/integration_live/`. Fill in the **Manual review** table with QB-M1…QB-M22. Attach the reports with the
probe and exercise output.

## Troubleshooting

| You see | Cause | Fix |
|---|---|---|
| **Not set up in this region** | The client_id or client_secret is missing, or the servers weren't restarted | Readiness. Redeploy or restart. |
| Intuit: "redirect_uri is invalid" / the "Something went wrong" page | The URI isn't listed under the **Development** (or Production) keys you use | Add both URIs from §2 |
| "QuickBooks Online didn't accept the sign-in. Please click Connect again." | The token exchange failed. Or the callback had no or bad `realmId` ("QuickBooks didn't say which company" / "QuickBooks sent an unexpected company id"). Or CompanyInfo was refused. | Check the keys and `environment`. Development keys + `environment: production` = CompanyInfo is refused. |
| The founder page: "QuickBooks didn't accept the sign-in. Please open the link again." | The same causes, on the link path | As above |
| Failed "QuickBooks Online refused CapHive's access" | The app was disconnected, the refresh token is over ~100 days old or was revoked | **Reconnect** |
| "QuickBooks refused it: …" | Intuit's own validation message | Check the company in QuickBooks |
| "(2 attempts)" on a Completed row | Intuit throttled (429) or 5xx, and CapHive retried | Nothing |
| Figures are all zero, but the accounts are listed | Nothing is mapped, or the months have no accrual activity | Map accounts. Check the dates in QuickBooks. |
| Revoke fallback (QB-M18) | You can't find the connected-apps menu | In a staging console, break the session and let Intuit refuse the renewal: `c = IntegrationConnection.find(ID); c.update!(credentials: c.credentials_hash.merge("access_token" => "x", "refresh_token" => "revoked").to_json)`. Then Sync now. Reconnect afterwards. |
