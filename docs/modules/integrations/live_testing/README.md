# Integrations — real connection setup and testing

These guides are for a developer tasked with one connector: register CapHive with the real system, connect a
test firm to a real account, run the automated checks, do the manual tests and sign off. Simulated connections
(Settings › Integrations › **Simulators**) are for demos and Cucumber; nothing here uses them.

Work on **staging** (`staging.in` or `staging.us`) with a test firm and the vendor's sandbox, demo or trial
account. Never connect a real client's account or production data while testing.

## Assigning the work

One developer per row. Each guide is self-contained: what you need, setup, automated checks, manual tests,
clean-up and sign-off.

| Connector | Key | Guide | Vendor account needed | Developer | Status |
|---|---|---|---|---|---|
| Slack | `slack` | [slack.md](slack.md) | Free Slack workspace | | |
| Microsoft Teams | `teams` | [teams.md](teams.md) | Microsoft 365 test tenant (shared with SharePoint and Dynamics) | | |
| Webhook | `webhook` | [webhook.md](webhook.md) | None (a test HTTPS receiver) | | |
| Salesforce | `salesforce` | [salesforce.md](salesforce.md) | Salesforce Developer Edition org | | |
| HubSpot | `hubspot` | [hubspot.md](hubspot.md) | Free HubSpot account and a developer test account | | |
| Dynamics 365 | `dynamics` | [dynamics.md](dynamics.md) | Dynamics 365 Sales 30-day trial in the Microsoft 365 test tenant | | |
| Xero (portfolio company books) | `xero` | [xero.md](xero.md) | Xero developer account and the Demo Company | | |
| Xero · fund books | `xero_ledger` | [xero_ledger.md](xero_ledger.md) | The same Xero app; a second Xero organisation | | |
| Plaid · bank feed | `plaid` | [plaid.md](plaid.md) | Plaid developer account (Sandbox keys, free); a USD fund; US site only | | |
| QuickBooks Online | `quickbooks` | [quickbooks.md](quickbooks.md) | Intuit developer account and sandbox company | | |
| Zoho Books | `zoho_books` | [zoho_books.md](zoho_books.md) | Zoho Books (India free plan) and a zoho.com account | | |
| Tally | `tally` | [tally.md](tally.md) | TallyPrime (educational mode is enough) | | |
| Granola | `granola` | [granola.md](granola.md) | Granola Business workspace (no sandbox) | | |
| SharePoint / OneDrive | `sharepoint` | [sharepoint.md](sharepoint.md) | Microsoft 365 test tenant | | |
| Google Drive | `google_drive` | [google_drive.md](google_drive.md) | Two Gmail accounts, or a Workspace 14-day trial for shared drives | | |
| Box | `box` | [box.md](box.md) | Two free Box accounts | | |

## Free test accounts

Each guide's section 1 has a **Set up the … side** subsection: step by step, how to make the vendor account, the
users and the test data. Every connector can be tested without paying. A few trials ask for a card, but don't
charge it if you cancel in time.

| Vendor | What to get | Card? | How long it lasts |
|---|---|---|---|
| Slack | Free workspace | No | No end date. Free plan: at most 10 apps installed. |
| Microsoft (Teams, SharePoint, Dynamics) | The E5 developer sandbox if you have Visual Studio Pro or Enterprise; otherwise a Microsoft 365 Business Basic trial. Add the Dynamics 365 Sales trial to the same tenant. | Business Basic: **yes**. Dynamics: no. | Business Basic: one month, so **cancel by day 25**. Dynamics: 30 days. Sandbox: renews while your Visual Studio subscription is active. |
| Salesforce | Developer Edition org | No | No end date while you sign in now and then |
| HubSpot | Free account plus a developer test account (Enterprise trials) | No | 90 days without API calls, then renewable |
| Xero | Developer account, Demo Company and a trial organisation | No | Demo Company resets about every 28 days. The trial becomes read-only after 30 days. |
| QuickBooks | Intuit developer account and sandbox companies | No | Long-lived; you can reset them |
| Zoho Books | India sign-up (trial, then the Free plan) and a zoho.com account | No | Free plan: no end date |
| Tally | TallyPrime Educational mode | No | No end date |
| Google Drive | Two Gmail accounts (My Drive only), or a Workspace trial (shared drives) | Workspace: **yes**, and you need a domain | Workspace: 14 days, so **cancel by day 12** |
| Box | Two free Individual accounts | No | No end date |
| Webhook | Nothing: the receiver runs on your machine | No | — |

Rules for all of them:

- **Sign up with the team test mailbox**, using `+` aliases for extra users (for example `qa+slack2@…`). Never use
  your personal accounts, and never a client's.
- **Save every login** in the team password manager, with the date the trial started and when it ends.
- **One shared Microsoft test tenant** covers Teams, SharePoint and Dynamics. Before you make a new one, ask whether
  the team already has one: each new trial tenant is another card and another reminder.
- **Card-required trials:** use the card the team uses for vendor trials. Set a calendar reminder to cancel. Don't add
  paid add-ons or a custom domain.
- **Never put real investor data** into a test account. Use the test firm's made-up names, such as "LT Rhea Tech".
- **When a trial ends,** the connection goes to **Needs reconnecting** or starts failing. That is expected: make a
  fresh trial, reconnect and note it in the sign-off.

## Development or staging

Every guide works on either. Set up **development** on your own machine to build and debug a connector.
Use **staging** for the test sign-off. Each guide's section 0 lists what differs for that connector.

| | Development (your machine) | Staging |
|---|---|---|
| CapHive address | Your tunnel, for example `https://yourname.ngrok-free.app`. See below. | `https://dev.altconnects.com` (`staging.in`) or `https://dev.altconnects.us` (`staging.us`) |
| `BASE_URL` | `.env.development` | `.env.staging.in` / `.env.staging.us` (already set) |
| App credentials | `config/credentials/development.yml.enc`. The key, `config/credentials/development.key`, is not in git; ask the team for it. | `config/credentials/staging.in.yml.enc` / `staging.us.yml.enc`, committed and deployed |
| Edit credentials | `EDITOR=nano bin/rails credentials:edit --environment development` | `RAILS_ENV=staging EDITOR=nano bin/rails credentials:edit --environment staging.in` (needs the staging key), then commit and `cap staging_in deploy` |
| Vendor app | **One per developer.** Each app's URLs point at your own tunnel. Slack: none; each test firm creates its own app from **Your Slack app**, built from `BASE_URL`. | One per region, named for example `CapHive staging`. Never the production app. Slack: none; each test firm creates its own. |
| Restart after `.env` or credentials changes | Stop and start `bin/dev` (port 3001) and Sidekiq (`bundle exec sidekiq`) | The deploy restarts them. By hand: `sudo systemctl restart puma_IRM_staging sidekiq_IRM_staging` |
| Background jobs | Run Sidekiq locally. Without it, event deliveries stay **Queued**. | Running |
| Scheduled fetches (every 5 minutes) | **Off.** Scheduled jobs aren't registered in development. Use **Sync now**, or run one sweep with `bin/rails runner 'IntegrationSweepJob.perform_now'`. | On |
| Rake tasks | `bin/rails "integrations:live:readiness[slack]"` | On the server, in the app folder: `RAILS_ENV=staging bin/rails "integrations:live:readiness[slack]"` |
| Switch the connector on | `http://localhost:3001/admin/entities` (or via the tunnel) › your firm › **Enable Integrations** and the connector under **Enabled integrations** | Admin › Entities on staging, the same way |

### A tunnel for development

Most vendors send the browser back to CapHive after sign-in, and some call CapHive directly: Slack commands and
shortcuts, and Instant sync from a CRM. Both need a public HTTPS address. Use one fixed address so you register
it with the vendor once.

1. Sign up at ngrok.com, then under **Domains** claim your free static domain, for example `yourname.ngrok-free.app`.
2. Install ngrok and add your token:
   ```bash
   sudo snap install ngrok
   ngrok config add-authtoken <token>
   ```
3. Start the tunnel and keep it running while you test:
   ```bash
   ngrok http --domain=yourname.ngrok-free.app 3001
   ```
4. In `.env.development`, set `BASE_URL=https://yourname.ngrok-free.app`, then restart `bin/dev` and Sidekiq. Rails
   already accepts `*.ngrok-free.app` hosts (`config/environments/development.rb`).
5. **Use CapHive through the tunnel address**, not `localhost:3001`, whenever you connect. The sign-in keeps its
   state in your session, and the cookie for `localhost` isn't sent to the tunnel address, so a connect started on
   `localhost` fails when the vendor sends you back.
6. Run `bin/rails "integrations:live:readiness[<key>]"`. It prints the exact URLs to register with the vendor, built
   from `BASE_URL`.

Teams, Webhook and Tally don't need a tunnel for CapHive itself (section 0 of their guides).

### Keep your own app's secrets out of git (development)

`development.yml.enc` is shared in git, but your vendor apps are your own. After adding your keys, stop git from
picking up the file:

```bash
git update-index --skip-worktree config/credentials/development.yml.enc
```

Undo it with `--no-skip-worktree` before pulling a change someone else made to that file, then add your keys again.

## The steps, for every connector

1. **Vendor account.** Set up the vendor's free test account (the guide's section 1).
2. **Readiness.** Register CapHive's app with the vendor and put its credentials in the environment's credentials
   file (`config/credentials/staging.<region>.yml.enc`). Slack has no CapHive app or credentials: the test firm
   creates its own app in CapHive ([slack.md › section 3](slack.md#3-create-the-firms-slack-app)). Then run the
   readiness check until it shows no `[MISSING]`.
   Commit the credentials file and deploy: each release links it from the repository, so an edit made only on the
   server is lost at the next deploy.
3. **Switch it on for the test firm** in Admin › Entities. The firm needs the Integrations permission
   (`enable_integrations`) and this connector ticked under **Enabled integrations**.
4. **Connect for real** from Settings › Integrations, a portfolio company's page or a fund's Ledger page, as the guide says.
5. **Automated checks:** probe, then exercise (with `EXECUTE=1`), then the report.
6. **Manual tests:** the guide's table, including changes you make in the external system.
7. **Sign off.** Fill in the report's **Manual review** table, attach the report to the ticket and clean up.

## The rake tasks

Run them on the staging server with the app's environment, for example
`RAILS_ENV=staging bin/rails ...`. They never touch a simulated connection.

| Task | What it does | Writes to the external system? |
|---|---|---|
| `bin/rails "integrations:live:readiness[key]"` | Checks the app credentials, the redirect URI to register, sandbox credentials and the real connections. With no key it checks every connector. Exits non-zero if anything is `[MISSING]`. | No |
| `bin/rails "integrations:live:contracts[key]"` | Runs the connector's recorded requests (`app/packs/integrations/<key>/simulator/contracts.yml`) against the vendor's sandbox and reports any answer whose shape no longer matches. Needs `integrations.<key>.sandbox` credentials (below). | Yes: the contracts include writes, so use a sandbox account only |
| `bin/rails "integrations:live:connections[key]"` | Lists real connections and their ids. The key is optional. | No |
| `bin/rails "integrations:live:probe[id]"` | Read-only health check. Checks the connection's status and that the connector is enabled for the firm. Renews the sign-in (OAuth connectors) and runs the connector's GET requests with the connection's own credentials. | No (CapHive stores the renewed token) |
| `bin/rails "integrations:live:exercise[id]"` | Shows which actions would run (dry run). | No |
| `EXECUTE=1 bin/rails "integrations:live:exercise[id]"` | Runs every action that applies to the connector now, as the buttons on its page do: `test_message` (**Send test message**), `sync` (**Sync now**, run in-process so the result is printed), `send_all` (**Send all figures**, queued for Sidekiq) and `reconcile` (the **Reconcile** tab, Xero fund books only). | Yes |
| `EXECUTE=1 bin/rails "integrations:live:exercise[id,sync]"` | Runs one action only. | Yes |
| `bin/rails "integrations:live:report[id]"` | Writes a markdown report to `tmp/integration_live/<key>-<id>-<time>.md`: the connection, every Activity entry with counts and errors, linked records, review items and mappings, then a blank **Manual review** table. `SINCE=48` covers the last 48 hours (default 24). | No |

`USER_ID=<id>` runs the exercise actions as that user. By default they run as whoever connected the connection.

The report never prints credentials or connection settings. Copy it off the server for the ticket, for example
`scp staging:/path/to/app/tmp/integration_live/xero-42-*.md .`.

### Sandbox credentials for the contracts task

Optional, per connector, in the same credentials file:

```yaml
integrations:
  salesforce:
    client_id: ...
    client_secret: ...
    sandbox:                      # an account used only for contract runs
      external_account_id: "00D..."
      credentials:                # what a connection's credentials hold (access_token, refresh_token, ...)
        access_token: "..."
      settings:                   # what a connection's settings hold (instance_url, tenant_id, ...)
        instance_url: "https://yourorg.my.salesforce.com"
```

The easiest way to fill it is to connect a sandbox account once. Then copy that connection's credentials and
settings from a Rails console (`IntegrationConnection.find(id).credentials_hash` / `.settings_hash`). Access tokens
expire, so prefer the long-lived ones a connector supports, or refresh the block before a contract run.

## What "done" looks like

- Readiness is clean in the target environment.
- Probe shows no `[MISSING]`.
- Exercise reports each action as `[ok]`.
- The report shows the expected Activity, with no unexplained failures.
- Every manual test is recorded pass or fail, with notes for each failure.
- Clean-up is done: test records removed in the vendor system, test connections disconnected, app access
  revoked where the guide says so.

## Related

- The feature as a whole: [Integrations overview](../README.md) and [architecture](../architecture.md).
- Per-connector app registration detail: `../<key>_setup.md`, and `post_deploy_steps/*.md` for each deploy.
- How the connectors work: `openspec/changes/<change>/` (design, business rules, worked examples).
- Simulators and mock APIs: `../adding_a_mock_api.md`.
