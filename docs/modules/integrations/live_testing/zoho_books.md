# Zoho Books — real connection: setup and testing

The `zoho_books` connector reads a portfolio company's Zoho Books organisation once a day. It reads the chart of
accounts, and for each of the **last three closed months** the profit and loss and the month-end balance sheet (accrual
basis). The accounts mapped to KPIs go through the KPI import as **unapproved** KPIs. It asks only for read access and
never writes to Zoho. Two things differ from Xero:

- **Data centres.** CapHive's Zoho client is registered in one data centre, `accounts.zoho.in` by default, with
  **Multi-DC** on. A founder whose account is elsewhere (US, EU, AU, JP, CA, SA, UK) signs in at their own data centre.
  Zoho names that data centre on the callback (`accounts-server`) and in the token answer (`api_domain`). CapHive
  accepts only Zoho's own hosts there (`ZohoBooksProvider::ACCOUNTS_HOSTS` / `API_DOMAINS`).
- **Report shapes are not confirmed.** Zoho doesn't publish the `profitandloss` and `balancesheet` report endpoints.
  Their shapes in `simulator/contracts.yml` follow the Books web app and **must be confirmed by a live run** (see
  accounting-connectors Z-A4). The contract and probe checks in §6 are the main point of this test.

Overview and rake tasks: [README.md](README.md). Design: `openspec/changes/accounting-connectors/` (ZB1–ZB9). Admin
guide: [../zoho_books_setup.md](../zoho_books_setup.md).

**You deliver**

- [ ] A Zoho server-based client with both redirect URIs and Multi-DC on, and its credentials in staging.
- [ ] `integrations:live:readiness[zoho_books]` with no `[MISSING]`.
- [ ] A real connection to a Zoho Books organisation in India, and one in another data centre.
- [ ] The probe (all GET contracts `[ok]`), exercise and report output, and the manual table filled in.
- [ ] Clean-up done.

## 0. Development or staging

Shared set-up for both environments, including the tunnel, credentials, restarts and commands, is in
[README › Development or staging](README.md#development-or-staging). For Zoho Books:

- **Tunnel on development:** Yes. Zoho sends the browser back after **Connect** and after a founder's connect link.
- **Vendor app:** Register the client in the same Zoho data centre as your test organisation, and set `accounts_host` to it, on both environments. One client per developer for development.
- On development, books arrive only on **Sync now** or a manual sweep.

Register these with the vendor. `readiness` prints them from `BASE_URL`.

| URL | Development | Staging |
|---|---|---|
| Authorized redirect URI: admin connect | `https://yourname.ngrok-free.app/integrations/oauth/zoho_books/callback` | `https://dev.altconnects.com/integrations/oauth/zoho_books/callback` (and `.us`) |
| Authorized redirect URI: founder connect link | `https://yourname.ngrok-free.app/integrations/connect/zoho_books/callback` | `https://dev.altconnects.com/integrations/connect/zoho_books/callback` (and `.us`) |

Below, commands are written for staging (`RAILS_ENV=staging` on the server). On development, run them in your
checkout without `RAILS_ENV`, and edit `development` credentials instead of `staging.in`.

## 1. What you need

| Item | Notes |
|---|---|
| Zoho account in **India** (zoho.in) | Sign up at zoho.in/books. A Books **trial** organisation is free for 14 days, and India also has a free plan. Create **two** organisations under the same login (Zoho Books › organisation menu › **New organisation**). You need them for the picker, "already connected" and copy-mapping tests. |
| A Zoho account in another data centre | For example a free zoho.com (US) Books trial with a different email. It tests Multi-DC and the region. |
| Staging access, test firm, two portfolio companies, a mailbox | As in [xero.md](xero.md) §1. Log in as the company admin directly. |
| Cost and approvals | Free (trials). Register a separate staging client; never reuse production's. The credentials change goes through a PR. |

### Set up the Zoho side (free)

1. Go to **zoho.in/books** › **Sign up** with the team test mailbox (India data centre). No card is asked.
   - Organisation location **India**. GST registration is optional; leave it off unless you test GST.
   - Sign-up starts a trial of a paid plan. When it ends, choose the **Free** plan, which is permanent in India for
     small turnovers. Don't buy a plan.
2. Second organisation: the organisation name (top right) › **Manage organisations** / **New organisation** ›
   `LT Orbit Labs`.
3. Another data centre: sign up at **zoho.com/books** (US) with a **different** address, for example `qa+zohous@…`. This
   tests Multi-DC and the region. One email can belong to only one data centre.
4. In each organisation, add a few invoices (**Sales** › **Invoices**) and expenses (**Purchases** › **Expenses**)
   dated across the last three months and the current month.
5. Save the logins in the team password manager.

## 2. Register CapHive with Zoho

1. The URIs. Readiness prints the admin one:

   | URI | Used by |
   |---|---|
   | `<BASE_URL>/integrations/oauth/zoho_books/callback` | An admin connecting (readiness prints it) |
   | `<BASE_URL>/integrations/connect/zoho_books/callback` | A founder's connect link (readiness prints it as "for connect links sent to founders") |

2. Go to **api-console.zoho.in** (India) › **Add Client** › **Server-based Applications**. Fill in:
   - Client Name: "CapHive staging (in)"
   - Homepage URL: the `BASE_URL`
   - Authorized Redirect URIs: **both** URIs above
3. **Create**, then copy the **Client ID** and **Client Secret**.
4. Open the client's **Settings** tab and turn on **Multi-DC**. Without it, accounts in other data centres can't sign in.
5. Scopes are sent by CapHive at sign-in: `ZohoBooks.settings.READ,ZohoBooks.accountants.READ,ZohoBooks.reports.READ`.
   It also sends `access_type=offline` and `prompt=consent`, so every sign-in returns a refresh token.

## 3. Add credentials to CapHive

```bash
EDITOR=vim bin/rails credentials:edit --environment staging.in
```

```yaml
integrations:
  zoho_books:
    client_id: "1000.ABC..."
    client_secret: "..."
    # accounts_host: accounts.zoho.in   # only if the client is registered outside India; must be one of ACCOUNTS_HOSTS
    # Optional, only for integrations:live:contracts[zoho_books] (run on your machine, see §6):
    # sandbox:
    #   external_account_id: "60012345678"                     # organization_id
    #   credentials: { access_token: "1000.xxx" }              # valid for 1 hour
    #   settings: { api_domain: "https://www.zohoapis.in" }
```

**Note.** When `accounts_host` is unset, readiness prints "(not set; defaults to accounts.zoho.in; use the data centre of the test organisation)".
The code really defaults to **`accounts.zoho.in`** (`ZohoBooksProvider::DEFAULT_ACCOUNTS_HOST`). A value outside the
list also falls back to `accounts.zoho.in`. Register the client in the data centre that `authorize_host` points to.

Commit the `.yml.enc`, deploy (`cap staging_in deploy`, which restarts web and Sidekiq), then run:

```bash
cd /home/ubuntu/IRM/current
RAILS_ENV=staging bin/rails "integrations:live:readiness[zoho_books]"
```

You should see `[ok]` for both keys, `[ok] connector reports configured? = true` and the redirect URI. No `[MISSING]`.

## 4. Switch it on for the test firm

In **Admin › Entities** › the firm › **Edit**:

- Under **Permissions**, tick **Enable Integrations** and **Enable Kpis**.
- Under **Enabled integrations**, tick **Zoho Books**.
- Save.

Then check **Settings › Integrations** › Zoho Books. It must show neither **Not enabled for your firm** nor **Not set up
in this region**.

## 5. Connect for real, then map accounts

1. Open the portfolio company › **Misc** › **Connect Zoho Books** › **Connect Zoho Books** (under "Or connect it
   yourself").
2. Zoho's consent page lists the three read scopes. Click **Accept**.
3. Your login sees two organisations, so CapHive asks "Which organisation is …". Pick one and click **Connect**. You
   should see "Zoho Books connected to <organisation>". The connection is named "Zoho Books · LT Rhea Tech".
4. Click **Sync now**, or wait up to 5 minutes for the sweep. The **Mapping** tab then lists the chart of accounts.
5. Click **Add standard KPIs**, then **Suggest**, then **Confirm selected**. The suggestions are:
   - income / other_income → Revenue
   - cost_of_goods_sold → COGS
   - expense / other_expense → Operating expenses
   - bank / cash → Cash

   Map the rest, then click **Sync now**.

## 6. Automated checks

On the server, with `RAILS_ENV=staging`:

```bash
bin/rails "integrations:live:connections[zoho_books]"
bin/rails "integrations:live:probe[<id>]"
```

Expect these lines:

- `[ok] sign-in renewed: Zoho Books accepted CapHive's renewal token`. Zoho returns a new access token only. The
  refresh token is kept.
- Five `[ok] GET` lines: organisations the sign-in can see, chart of accounts, one month's profit and loss, balance
  sheet on a month end, and another organisation is refused. The last one expects 401.

**A `[warn] GET one month's profit and loss` or `[warn] GET balance sheet …` line is a real finding.** It means Zoho's
report JSON isn't the shape the parser (`ZohoBooksReportParser`) expects. Attach the probe output, and a sample answer
if you can, and raise it before any client uses Zoho.

```bash
bin/rails "integrations:live:exercise[<id>]"
EXECUTE=1 bin/rails "integrations:live:exercise[<id>]"
# [ok]      sync: succeeded (Activity entry 301; read 3, written 12, skipped 0, failed 0)
```

A pass makes seven calls: the chart of accounts, then a P&L and a balance sheet for each of 3 months. Run it a second
time: you should get `written 0`. The KPI import runs in Sidekiq. Use **View import** on the Activity entry.

**Contracts (optional).** To get a 1-hour token for the `sandbox` block, use **api-console.zoho.in** › **Add Client** ›
**Self Client** › **Generate Code**. Use the three scopes above, then exchange the code at
`https://accounts.zoho.in/oauth/v2/token`. Run on your machine in development, then revert the development credentials:

```bash
bin/rails "integrations:live:contracts[zoho_books]"   # expect "5/5 contracts match"
git checkout config/credentials/development.yml.enc
```

**Report:** run `SINCE=48 bin/rails "integrations:live:report[<id>]"` for each connection. Check that the Activity rows
are `pass` / `succeeded`, that the Mappings line shows mapped, unmapped and ignored counts, and that **Enabled for the
firm** is yes.

## 7. Manual tests

In Zoho Books, use **Sales › Invoices › New**, **Purchases › Bills** (or **Expenses**) › **New**, **Accountant ›
Manual Journals › New**, and **Accountant › Chart of Accounts › New Account**. After each change, click **Sync now**,
then check **Activity** and the company's **Kpis** tab › **Kpis**. Example today: Nov 25, 2026, so the closed months are
Aug, Sep and Oct.

| ID | Do this | Expect | Where to look |
|---|---|---|---|
| ZB-M1 | First fetch after mapping | One import named "Zoho Books · LT Rhea Tech · Aug–Oct 2026", with unapproved KPIs. No Nov report. | Activity › **View import**; Kpis |
| ZB-M2 | Compare Oct with Zoho › Reports › Profit and Loss (Accrual, Oct) and the Balance Sheet at Oct 31 | The KPIs equal the sums of their mapped accounts. Cash is the month-end bank and cash balance. | Zoho reports |
| ZB-M3 | Create and send an invoice dated Oct 15 2026 for ₹1,000 (an income account mapped to Revenue). Sync now. | Oct Revenue +1,000, unapproved and updated in place. The import is "… · Oct 2026", with 1 row. | Kpis |
| ZB-M4 | Record a bill or expense dated Sep 8 on a mapped expense account | Sep Operating expenses go up | Kpis |
| ZB-M5 | Post a manual journal in Aug between two accounts mapped to the same KPI | That KPI doesn't change | Kpis |
| ZB-M6 | Approve Oct's KPIs. Edit the Oct invoice (+500). Sync now. | The approved value is kept. A new unapproved value waits beside it. | Oct KPI report |
| ZB-M7 | Sync now again without changes | `written 0` and no new import | Activity |
| ZB-M8 | Add a new account (type Income) "Consulting" and invoice it in Oct | It arrives **Not mapped** with its latest amount. After you map it to Revenue and Sync now, Revenue includes it. | Mapping; Kpis |
| ZB-M9 | Post in the current month | Nothing arrives for Nov | Kpis |
| ZB-M10 | Connect "LT Orbit Labs" to the **second** organisation. Use **Copy mapping from…** › "Zoho Books · LT Rhea Tech" › **Copy**. | "N accounts copied …". Accounts are paired by account code, or by name when there is none. | Mapping |
| ZB-M11 | Connect a third company and pick the first organisation | "That Zoho Books organisation is already connected to LT Rhea Tech." | Flash |
| ZB-M12 | Disconnect LT Orbit Labs. **Send link** to your mailbox. Open it in a private window › **Connect Zoho Books** › Accept › pick the organisation › **Connect**. | Email: "<firm> asks LT Orbit Labs to connect Zoho Books". The page then says "LT Orbit Labs's Zoho Books is connected. You can close this page." Connected by = the sender. Opening the link again gives "This link has expired. Ask <firm> for a new one." | Mailbox; founder page |
| ZB-M13 | **Other data centre.** Send a link (or connect yourself) and sign in with the **zoho.com** account | Zoho takes you to accounts.zoho.com. The connection works, and Sync now reads from `https://www.zohoapis.com`. Check it in a console: `IntegrationConnection.find(ID).settings_hash.values_at("accounts_server", "api_domain")`. | Console; Activity |
| ZB-M14 | **Region mismatch.** Turn **Multi-DC off** on the Zoho client. Repeat ZB-M13 with the zoho.com account. | Zoho refuses at its own page (the client isn't known in that data centre). Nothing is saved in CapHive. Turn Multi-DC back on. | Zoho's page |
| ZB-M15 | **Wrong accounts_host** (optional: it needs a credentials change and a redeploy, so do it only if you are redeploying anyway). Set `accounts_host: accounts.zoho.com` while the client lives in India. Click Connect. | CapHive sends you to accounts.zoho.com (`authorize_host`), and Zoho rejects the client there. That shows the setting must match where the client is registered. Revert it. | Zoho's page |
| ZB-M16 | **Portfolio companies** page (Settings › Integrations › Zoho Books › **Portfolio companies**) › select two › **Send links to selected** | "2 links sent". The status moves from **Link sent** to **Link opened** to **Connected**. | Portfolio companies page |
| ZB-M17 | **Revoke.** At accounts.zoho.in, open **Connected Apps** and remove the CapHive staging client. Sync now. | Failed "Zoho Books refused CapHive's access". **Needs reconnecting**, one email per admin. **Reconnect** to the same organisation shows "Zoho Books reconnected". | Connection page; mailbox |
| ZB-M18 | Cancel at Zoho's consent page (admin path) | "Connection cancelled. Nothing was saved." | Flash |
| ZB-M19 | **Actions › Pause** / **Resume** | Same as XE-M22 in [xero.md](xero.md) | Connection page |
| ZB-M20 | Untick **Zoho Books** under Enabled integrations | **Not enabled**. **Sync now** isn't offered. Tick it again. | Connection page |
| ZB-M21 | **Disconnect** | "Zoho Books (…) disconnected. Its activity history is kept." The token is revoked at Zoho. | Connection page; Connected Apps |

## 8. Clean up

1. Void or delete the test invoices, bills and journals, or delete the trial organisations.
2. **Disconnect** every test connection. Check Connected Apps in both Zoho accounts.
3. Turn Multi-DC back on, and remove any `accounts_host` experiment. Remove the development `sandbox:` block.
4. Delete the test KPI reports and imports if the firm is shared.

## 9. Sign-off

Write a report for each connection (India and the other data centre). Fill in **Manual review** with ZB-M1…ZB-M21.
Attach the reports with the probe output. **State explicitly whether the report-shape contracts passed.**

## Troubleshooting

| You see | Cause | Fix |
|---|---|---|
| **Not set up in this region** | The client_id or client_secret is missing, or the servers weren't restarted | Readiness. Redeploy. |
| Zoho: "Invalid Redirect Uri" | A URI is missing on the client | Add both URIs (§2) |
| Zoho: "Invalid Client" | `accounts_host` points at a data centre where the client isn't registered, or Multi-DC is off for another-DC users | §3 note. Turn Multi-DC on. |
| "Zoho Books didn't accept the sign-in. Please click Connect again." | The code exchange failed. Zoho answers token errors with HTTP 200 and an `error`. Or the callback named a host outside Zoho's list ("Zoho sent an unexpected sign-in server" / "Zoho sent an unexpected API address" in the log). Or the login has no organisation ("Zoho Books returned no organisation"). | Check the secret and Multi-DC. Use a login with a Books organisation. |
| The founder page: "Zoho didn't accept the sign-in. Please open the link again." | The same, on the link path | As above |
| Failed "Zoho Books refused CapHive's access" | The client was removed in Connected Apps, or the refresh token was deleted. Zoho keeps a limited number of refresh tokens per user and client, so many test reconnects can retire an older connection's token. | **Reconnect** |
| "Zoho Books refused it: …" | Zoho's own message (for example the organisation was deleted) | Check the organisation |
| "(2 attempts)" on Completed | Zoho's per-minute limit (429), and CapHive retried | Nothing |
| Probe `[warn] GET … body.profit_and_loss is missing` (or similar) | The report shape differs from the contract | Raise it; this is the Z-A4 confirmation |
