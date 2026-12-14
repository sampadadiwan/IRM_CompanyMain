# Microsoft Teams — real connection: setup and testing

Microsoft Teams posts CapHive's business events (capital call approved, investor payment received in full,
distribution approved) to a Teams channel as Adaptive Cards, through a Teams **Workflows** address ("Post to a
channel when a webhook request is received"). No app is registered with Microsoft: the address is the credential.
CapHive keeps it encrypted and only ever shows its host and the end of its path.

**You deliver**

- [ ] A Workflows address for a test channel, added to the test firm as a real connection
- [ ] `integrations:live:readiness[teams]` with no `[MISSING]`; probe and exercise green
- [ ] Every row in [section 7](#7-manual-tests) passed or failed, with notes
- [ ] The `integrations:live:report` file attached to the ticket, its **Manual review** table filled in

## 0. Development or staging

Shared set-up for both environments, including the tunnel, credentials, restarts and commands, is in
[README › Development or staging](README.md#development-or-staging). For Microsoft Teams:

- **Tunnel on development:** No. CapHive only posts to Teams. The **Open in CapHive** button in each card uses `BASE_URL`; on development it opens your local address, which is fine.
- **Vendor app:** No app registration. A Teams channel's Workflows address works the same from development and staging.
- On development, cards need Sidekiq running.

Below, commands are written for staging (`RAILS_ENV=staging` on the server). On development, run them in your
checkout without `RAILS_ENV`, and edit `development` credentials instead of `staging.in`.

## 1. What you need

| Item | Detail |
|---|---|
| Microsoft 365 tenant | A test tenant with Teams, for example a Microsoft 365 Developer Program tenant. Never a client's tenant. |
| Teams | A team you own with two channels, for example `CapHive test` and `CapHive test 2`. |
| Workflows | The Workflows app allowed for your account. It is part of Microsoft 365 business licences (standard connectors). |
| CapHive | Staging (`staging.in` or `staging.us`), a test firm with a fund, a capital call with remittances and a distribution. |
| CapHive users | A company admin of the test firm (your own sign-in, not support's "Login as"). |
| Admin access | A CapHive super-admin login for Admin › Entities. |
| Cost | None: a developer sandbox, or a trial cancelled in time (below). |
| Approval | The tenant's Teams admin, if Workflows or third-party webhooks are blocked by policy. |

### Set up the Microsoft side (free)

**Get a Microsoft 365 test tenant.** Make **one** test tenant and use it for Teams, SharePoint/OneDrive and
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

**Then set up Teams in it:**

5. Sign in at teams.microsoft.com as the tenant admin. **Teams** › **+** (Join or create a team) › **Create team** ›
   **From scratch** › **Public** › name `CapHive test`. Teams makes a **General** channel. Add a channel `CapHive test`
   (team **•••** › **Add channel**) and another `CapHive test 2`.
6. Check that **Workflows** is allowed: in Teams, **Apps** › search "Workflows". If it is blocked, open the Teams admin
   centre (admin.teams.microsoft.com) › **Teams apps** › **Manage apps** › Workflows › **Allow**. Then wait up to a few
   hours for the policy to apply.
7. Add the second user to the team (team **•••** › **Add member**), so the manual tests can check what another
   member sees.

## 2. Get a Teams Workflows address

There is no CapHive app to register with Microsoft. Do this once per test channel.

1. In Teams, open the team › the channel `CapHive test` › **•••** (More options) next to the channel name ›
   **Workflows**.
2. Pick the template **Post to a channel when a webhook request is received**.
3. Name it `CapHive staging`, sign in to the connection if asked, **Next**.
4. Check the **Team** and **Channel**, then **Add workflow**.
5. Copy the address it shows. Treat it as a secret: anyone with it can post to the channel (it carries `sig=`).
6. Check the host. CapHive accepts only `*.logic.azure.com`, `*.api.powerplatform.com` and `*.webhook.office.com`.
   A typical one is `https://prod-00.westeurope.logic.azure.com:443/workflows/…/triggers/manual/paths/invoke?…`.

If you open the flow in Power Automate, keep its trigger's **Who can trigger the flow?** at **Anyone**. CapHive sends
no Microsoft sign-in. Workflows posts the card as the flow owner ("via Workflows"). The flow stops working if that
account is removed.

Repeat for `CapHive test 2` (TM-M8) and, if you run contracts, for a third channel.

## 3. Add credentials to CapHive

Teams needs **no** app credentials in any region. `readiness` has nothing to fail on except the sandbox line, which
is optional.

**Optional sandbox for `contracts`.** It posts one card ("Contract check") to the address you give it. Use a
separate channel's workflow:

```bash
EDITOR=vim bin/rails credentials:edit --environment staging.in   # or staging.us
```

```yaml
integrations:
  teams:
    sandbox:
      credentials:
        url: "https://prod-00.westeurope.logic.azure.com:443/workflows/…/paths/invoke?api-version=2016-06-01&sp=…&sv=1.0&sig=…"
```

The `url` must sit under `credentials:`. A bare `sandbox: { url: … }` (as the comment in
`teams/simulator/contracts.yml` suggests) leaves the request address empty and the contract fails. Each release links
the credentials file from the repo, so it reaches staging with a deploy, which restarts Puma and Sidekiq. After a
hand change on the box: `sudo systemctl restart puma_IRM_staging sidekiq_IRM_staging`.

Readiness, on the server:

```
[info]    Microsoft Teams (teams) — guide: docs/modules/integrations/live_testing/teams.md
[ok]      connector reports configured? = true
[info]    connected by a form (an address the firm pastes in); no app registration
[info]    no integrations.teams.sandbox credentials (integrations:live:contracts will skip)
[info]    real connections: none yet
```

Readiness does not show `BASE_URL` for Teams, but the cards' **Open in CapHive** button is built from `BASE_URL`
and `BASE_DOMAIN` (with the firm's sub-domain). Check both in `.env.staging.<region>`.

## 4. Switch it on for the test firm

As a super-admin: **Admin › Entities** › the test firm › **Edit**.

1. Under **Permissions**, tick **Enable Integrations**.
2. Under **Enabled integrations**, tick **Teams**.
3. Save.

With **Teams** unticked, the card shows **Not enabled for your firm** and **Ask to enable**, and the form refuses
with "Microsoft Teams isn't enabled for your firm. A company admin can ask CapHive to enable it from the Integrations
page."

## 5. Connect for real

Sign in as the test firm's company admin (support's "Login as" is refused: "Webhook endpoints can't be added while
CapHive support is signed in as you.").

1. Company menu › **Integrations** › **Available systems** › Microsoft Teams card › **Add channel**.
2. Page **Add a Microsoft Teams channel**. **Name**: `#caphive-test`. **Address**: paste the Workflows address.
   Click **Add channel**.
3. Expect "#caphive-test added. Choose its events, then send a test message." The page shows **Address** as
   `host/…/<last two path parts>`, never the `sig`. Health **Connected**, **Simulated** No.
4. **Events** tab: tick all three events, leave **All funds**, **Save events** ("Events saved").
5. Note the connection id from the URL (`/integration_connections/<id>`).

Messages that name the connection in brackets, such as "Microsoft Teams (…) paused", show the address's host
(for example `prod-00.westeurope.logic.azure.com`), not the name you gave. Below, `<host>` means that.

## 6. Automated checks

On the staging server, from `/home/ubuntu/IRM/current`:

```bash
RAILS_ENV=staging bin/rails "integrations:live:readiness[teams]"
RAILS_ENV=staging bin/rails "integrations:live:connections[teams]"
RAILS_ENV=staging bin/rails "integrations:live:probe[<id>]"
RAILS_ENV=staging bin/rails "integrations:live:exercise[<id>]"            # dry run
RAILS_ENV=staging EXECUTE=1 bin/rails "integrations:live:exercise[<id>]"  # posts a card
RAILS_ENV=staging bin/rails "integrations:live:contracts[teams]"           # only with the sandbox block
```

| Command | Good output | What it proves |
|---|---|---|
| `readiness` | No `[MISSING]`; `real connections: {"connected" => 1}` after section 5 | The connector is available in this region |
| `connections` | `<id> teams connected #caphive-test <firm> (<entity id>)` | The connection is real |
| `probe` | `[ok] status connected`, `[ok] Microsoft Teams switched on for <firm>`, `[info] no renewable sign-in…`, `[info] no read-only contracts for Microsoft Teams; use exercise (test_message) instead` | Status and the firm's switch only. Teams has no read-only call, so probe never contacts Microsoft |
| `exercise` (EXECUTE=1) | `[ok] test_message: sent (Activity entry <n>). Check it arrived in Microsoft Teams.` | Teams answered 202 Accepted. Check the channel shows a card "CapHive is connected to this channel." |
| `contracts` | `[ok]   an Adaptive Card message is accepted`, `1/1 contracts match` | Microsoft still answers 202 to CapHive's card format |

**202 is not proof the card posted.** Workflows accepts the request first and runs the flow afterwards. Always check
the channel, and on a missing card check Power Automate › **My flows** › the flow › **Run history**.

On a refusal `exercise` prints `[MISSING] test_message: Refused — HTTP 404` and, like the button, moves the
connection to **Needs reconnecting** (TM-M11). It refuses to run while Teams is switched off for the firm.

**Report**, after the manual tests:

```bash
RAILS_ENV=staging SINCE=8 bin/rails "integrations:live:report[<id>]"
scp <staging host>:/home/ubuntu/IRM/current/tmp/integration_live/teams-<id>-*.md .
```

Check: **Status** `connected`, **Enabled for the firm** `yes`; Activity has `test_message` (trigger `manual`) and
`event_delivery` (trigger `event`) entries for `capital_call.approved`, `capital_remittance.paid` and
`capital_distribution.approved`; one `skipped` entry "Paused" (TM-M9); the failed entries from TM-M11 read
"Microsoft Teams refused CapHive's access". Teams has no linked records, review items or mappings. The report never
prints the address.

## 7. Manual tests

"Activity" means the connection's **Activity** tab. Each entry's **Message** shows the card's text.

| ID | Do this | Expect | Where to look |
|---|---|---|---|
| TM-M1 | Click **Send test message** | Flash "Test message sent"; a card "CapHive is connected to this channel." | Teams; Activity **Test message** · **Delivered** |
| TM-M2 | Approve a capital call in the test fund | A card "Capital call **<call>** approved for **<fund>**: <CCY> <amount> due on <Mon dd, yyyy>." with an **Open in CapHive** button that opens the call | Teams; Activity **Capital call approved** · **Delivered** |
| TM-M3 | Mark one remittance Paid in full | "Investor payment received in full on **<call>** (<fund>): <n> of <total> investors paid." No investor name or amount | Teams; Activity |
| TM-M4 | Approve a distribution | "Distribution **<title>** approved for **<fund>**: <CCY> <gross>." | Teams; Activity |
| TM-M5 | Events tab › **Investor names and amounts** on › **Include them**. Mark another remittance Paid. Switch it off | "Investor names and amounts will be included in <host>"; card "**<investor>** paid <CCY> <amount> in full on **<call>** (<fund>): …". After off, count only | Teams; Security Events "Investor details sent to an integration" |
| TM-M6 | Rename the fund to `[Alpha](https://evil.example) <b>*Co*</b>`. Approve a call. Rename it back | The name shows literally in bold: no link, no HTML, no italics | Teams |
| TM-M7 | Events tab › **Only these funds** › another fund › **Save events**. Approve a call in the test fund. Then pick the test fund | No card and no Activity entry; then the next call posts | Teams; Activity |
| TM-M8 | Add a second channel (`CapHive test 2`'s address) with **Capital call approved** ticked. Approve a call | One card in each channel; one **Delivered** entry on each connection | Teams; both Activity tabs |
| TM-M9 | **Actions** › **Pause**. Approve a call. **Actions** › **Resume** | Banner "Paused by <you> on <date>. Nothing is sent or fetched while paused."; no **Send test message**; Activity **Skipped** "Paused"; no card. After resume: "Microsoft Teams (<host>) resumed"; the skipped event is not resent | Connection page; Teams |
| TM-M10 | Activity › **Replay events…** › today › **Replay** | "Replaying <n> events from … to …"; each card posts again; entries carry **Replay** | Teams; Activity |
| TM-M11 | In Teams (Workflows app, or Power Automate), **turn off** the flow. Click **Send test message** | If Teams answers 401/403/404/410: "Microsoft Teams refused the message: CapHive's access was removed. Reconnect to fix this."; health **Needs reconnecting**; banner "The endpoint refused CapHive's messages on <date> (…). When the receiver is fixed, reconnect to resume."; each company admin gets one email "Action required: reconnect <firm>'s Microsoft Teams connection" and one bell alert. Record the actual answer if it differs | Connection page; email; bell |
| TM-M12 | Approve a call while TM-M11's connection is **Needs reconnecting** | No card, no new Activity entry, no second alert | Activity; email |
| TM-M13 | Turn the flow back on. Click **Reconnect** on the banner | "<name> reconnected. Send a test message to check the receiver."; **Connected**; Security Events "Integration reconnected". **Send test message** delivers | Connection page; Teams |
| TM-M14 | **Delete** the second channel's workflow. Approve a call | That connection: Activity **Failed** "Microsoft Teams refused CapHive's access"; **Needs reconnecting**. **Reconnect** cannot help: it keeps the deleted address. The fix is **Add channel** with the new workflow's address, then **Disconnect** the old one | Connection page |
| TM-M15 | **Add channel** with `https://hooks.example.com/caphive` | "That isn't a Teams Workflows address. In Teams use Workflows › “Post to a channel when a webhook request is received”."; nothing added | Form |
| TM-M16 | **Add channel** with `http://…` (not https) or a blank name | "The address must start with https://" / "Give the endpoint a name" | Form |
| TM-M17 | Admin › Entities › untick **Teams**. Open the connection; approve a call | Health **Not enabled**; banner "Microsoft Teams isn't enabled for your firm, so nothing is sent or fetched. Its settings and history are kept."; no Activity entry. Status is unchanged (not paused). **Send test message** is not offered. Tick **Teams** again; the next call posts | Connection page; Teams |
| TM-M18 | **Disconnect** the second channel › **Disconnect** | "Microsoft Teams (<host>) disconnected. Its activity history is kept."; no more cards; the workflow itself is untouched in Teams | Connection page; Security Events "Integration disconnected" |

Note on TM-M17: while Teams is off for the firm, **Send test message** is not offered and nothing is posted.

Note on TM-M5: the confirmation modal says "Messages stay in Slack after you disconnect" for Teams too. That is a
copy defect; record it, don't fail the row for it.

## 8. Clean up

1. **Disconnect** every test connection.
2. Delete the test workflows in Teams. Disconnect does not touch them, and their addresses still accept posts.
3. Restore any renamed fund; delete test calls and distributions if the firm is shared.
4. Remove the `integrations.teams.sandbox` block if you added one.
5. Leave **Enable Integrations** and **Teams** as the ticket says.

## 9. Sign-off

1. Run the report with `SINCE` covering your session.
2. Fill in its **Manual review** table: one row per TM-M id, pass or fail, notes.
3. Attach the report and the `readiness` / `probe` / `exercise` (and `contracts`) output to the ticket.

## Troubleshooting

| You see | Cause | Fix |
|---|---|---|
| "That isn't a Teams Workflows address. …" | The host is not under `logic.azure.com`, `api.powerplatform.com` or `webhook.office.com` | Use the Workflows template in section 2 |
| "That address is on a private network; CapHive only posts to public internet addresses" | The host resolves to a private IP from staging | Use a public Workflows address; check staging DNS |
| "CapHive couldn't find that address (DNS)" | The host doesn't resolve from staging | Check the address; check staging DNS |
| "The address can be at most 500 characters" | A very long address | Copy the address again without extra text |
| "Microsoft Teams isn't enabled for your firm. …" | **Teams** unticked under **Enabled integrations** | Section 4 |
| "Webhook endpoints can't be added while CapHive support is signed in as you." | Support's Login as | Sign in as the admin directly |
| "Microsoft Teams rejected the message" (button) / Activity "The endpoint rejected it (400)" | Workflows refused the body (for example the flow was changed to expect another schema) | Recreate the flow from the template |
| "Microsoft Teams refused the message: CapHive's access was removed. Reconnect to fix this." / Activity "Microsoft Teams refused CapHive's access" | Teams answered 401/403/404/410: flow deleted, turned off, or its trigger no longer allows **Anyone** | Fix the flow and **Reconnect**, or add the new address as a new channel |
| "Microsoft Teams was unavailable. Try again shortly." / Activity "Microsoft Teams was unavailable" | 429/5xx or no answer in 10 s, after about 33 minutes of retries for events | Check Microsoft status and staging egress (`curl` from the Sidekiq host); **Retry** the entry |
| Activity "CapHive couldn't reach the endpoint" | Staging cannot open HTTPS to Microsoft | Open egress on 443 for the Sidekiq host |
| Activity "The endpoint's HTTPS certificate wasn't accepted" | TLS failure from staging (proxy or CA store) | Fix the host's CA bundle or proxy |
| Activity **Delivered** but no card | The flow accepted (202) then failed | Power Automate run history; recreate the flow from the template |
| Activity **Skipped** "Microsoft Teams not enabled for your firm" | The switch was turned off after the event was queued | Section 4 |
| `integrations:live — Connection <id> is simulated; …` | A simulated connection's id | Use `integrations:live:connections[teams]` |
