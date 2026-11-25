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
| Slack | `slack` | [slack.md](slack.md) | A Slack workspace where you can install apps | | |
| Microsoft Teams | `teams` | [teams.md](teams.md) | A Microsoft 365 tenant with Teams | | |
| Webhook | `webhook` | [webhook.md](webhook.md) | None (a test HTTPS receiver) | | |
| Salesforce | `salesforce` | [salesforce.md](salesforce.md) | Salesforce Developer Edition org | | |
| HubSpot | `hubspot` | [hubspot.md](hubspot.md) | HubSpot developer account and test portal | | |
| Dynamics 365 | `dynamics` | [dynamics.md](dynamics.md) | Dynamics 365 trial with an Entra tenant | | |
| Xero (portfolio company books) | `xero` | [xero.md](xero.md) | Xero developer account and the Demo Company | | |
| Xero · fund books | `xero_ledger` | [xero_ledger.md](xero_ledger.md) | The same Xero app; a second Xero organisation | | |
| QuickBooks Online | `quickbooks` | [quickbooks.md](quickbooks.md) | Intuit developer account and sandbox company | | |
| Zoho Books | `zoho_books` | [zoho_books.md](zoho_books.md) | Zoho Books trial organisation | | |
| Tally | `tally` | [tally.md](tally.md) | TallyPrime (educational mode is enough) | | |
| SharePoint / OneDrive | `sharepoint` | [sharepoint.md](sharepoint.md) | Microsoft 365 tenant (developer program) | | |
| Google Drive | `google_drive` | [google_drive.md](google_drive.md) | Google Workspace test domain with a shared drive | | |
| Box | `box` | [box.md](box.md) | Box developer account | | |

## Development or staging

Every guide works on either. Set up **development** on your own machine to build and debug a connector.
Use **staging** for the test sign-off. Each guide's section 0 lists what differs for that connector.

| | Development (your machine) | Staging |
|---|---|---|
| CapHive address | Your tunnel, for example `https://yourname.ngrok-free.app`. See below. | `https://dev.altconnects.com` (`staging.in`) or `https://dev.altconnects.us` (`staging.us`) |
| `BASE_URL` | `.env.development` | `.env.staging.in` / `.env.staging.us` (already set) |
| App credentials | `config/credentials/development.yml.enc`. The key, `config/credentials/development.key`, is not in git; ask the team for it. | `config/credentials/staging.in.yml.enc` / `staging.us.yml.enc`, committed and deployed |
| Edit credentials | `EDITOR=nano bin/rails credentials:edit --environment development` | `RAILS_ENV=staging EDITOR=nano bin/rails credentials:edit --environment staging.in` (needs the staging key), then commit and `cap staging_in deploy` |
| Vendor app | **One per developer.** Each app's URLs point at your own tunnel. | One per region, named for example `CapHive staging`. Never the production app. |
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

1. **Readiness.** Register CapHive's app with the vendor and put its credentials in the environment's credentials
   file (`config/credentials/staging.<region>.yml.enc`). Then run the readiness check until it shows no `[MISSING]`.
   Commit the credentials file and deploy: each release links it from the repository, so an edit made only on the
   server is lost at the next deploy.
2. **Switch it on for the test firm** in Admin › Entities. The firm needs the Integrations permission
   (`enable_integrations`) and this connector ticked under **Enabled integrations**.
3. **Connect for real** from Settings › Integrations, a portfolio company's page or a fund's Ledger page, as the guide says.
4. **Automated checks:** probe, then exercise (with `EXECUTE=1`), then the report.
5. **Manual tests:** the guide's table, including changes you make in the external system.
6. **Sign off.** Fill in the report's **Manual review** table, attach the report to the ticket and clean up.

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
