# Slack — real connection: setup and testing

Slack posts CapHive's business events (capital call approved, investor payment received in full, distribution
approved) to one channel per connection, picked on Slack's consent page. It also lets people in the workspace save
Slack messages into CapHive as notes, tasks or calendar events on an investor (**Capture**), using the
**Save to CapHive** message shortcut or `/caphive`.

**You deliver**

- [ ] A staging Slack app with the scopes, redirect URL, slash command, shortcut and interactivity URLs below
- [ ] `integrations:live:readiness[slack]` with no `[MISSING]`; probe and exercise green
- [ ] Every row in [section 7](#7-manual-tests) passed or failed, with notes
- [ ] The `integrations:live:report` file attached to the ticket, its **Manual review** table filled in

## 0. Development or staging

Shared set-up for both environments, including the tunnel, credentials, restarts and commands, is in
[README › Development or staging](README.md#development-or-staging). For Slack:

- **Tunnel on development:** Yes. Slack sends the browser back after **Connect**, and posts every `/caphive` command, shortcut and Investor search to CapHive.
- **Vendor app:** Create **one Slack app per developer** (for example `CapHive dev – <you>`) and one per staging region (`CapHive staging`). A Slack app has one request URL, so two people can't share one. Create each from the manifest with `<host>` set to that address.
- On development, run Sidekiq: event messages are delivered by it.

Register these with the vendor. `readiness` prints them from `BASE_URL`.

| URL | Development | Staging |
|---|---|---|
| Redirect URL (OAuth & Permissions) | `https://yourname.ngrok-free.app/integrations/oauth/slack/callback` | `https://dev.altconnects.com/integrations/oauth/slack/callback` (and `.us`) |
| Slash command, Interactivity request URL, Select menus options URL | `https://yourname.ngrok-free.app/integrations/inbound/slack` | `https://dev.altconnects.com/integrations/inbound/slack` (and `.us`) |

Below, commands are written for staging (`RAILS_ENV=staging` on the server). On development, run them in your
checkout without `RAILS_ENV`, and edit `development` credentials instead of `staging.in`.

## 1. What you need

| Item | Detail |
|---|---|
| Slack workspace | A test workspace where you can create and install apps. A free workspace is enough. Never a client's workspace. |
| Slack members | You, plus one more member whose email is **not** a CapHive user (for the no-match test). |
| Channels | Two public channels, for example `#caphive-test` and `#caphive-test-2`. |
| CapHive | Staging (`staging.in` or `staging.us`), a test firm with a fund, a capital call with remittances and a distribution. |
| CapHive users | A company admin of the test firm whose email is also your Slack email. An employee user with access to only some investors. |
| Admin access | A CapHive super-admin login for Admin › Entities. |
| Cost | None. |
| Approval | The workspace owner, if the workspace restricts app installs. Ask whoever owns credentials for the region before adding keys. |

### Set up the Slack side (free)

1. Go to **slack.com/get-started** › **Create a new workspace**. Sign in with the team test mailbox, or a
   `+slack` alias of it, for example `qa+slack@…`. Don't use your own work Slack.
2. Name the workspace `CapHive test <yourname>` and skip inviting teammates. The **free plan** is enough. If Slack
   offers a Pro trial, it doesn't need a card, and the tests don't depend on it.
3. Create the channels: sidebar › **Channels** › **+** › **Create channel** › `caphive-test`, **Public**. Do the same
   for `caphive-test-2`.
4. Invite the second member: the workspace name › **Invite people to …** › an address that is **not** a CapHive user,
   for example `qa+slack2@…`. Accept the invite in a private window and finish the profile.
5. You created the workspace, so you are its **Workspace Owner**, and the app installs in section 2 won't wait for
   approval.
6. Free plan limits that matter here:
   - At most **10 apps and integrations** can be installed. Remove old test apps (workspace name › **Tools & settings** ›
     **Manage apps**) if section 2 refuses the install.
   - Only the last **90 days** of history is visible. That doesn't affect the tests.
7. Make your CapHive company admin's email the same as your Slack login email (or add it as a second address), so
   the user match in the manual tests finds you.

## 2. Register CapHive with Slack

One app per region. Its URLs point at that region's host.

1. Get the host and redirect URI from the server (section 6 shows how to run it):
   `RAILS_ENV=staging bin/rails "integrations:live:readiness[slack]"`. The line
   `register this redirect URI with the vendor app:` gives it, for example
   `https://dev.altconnects.com/integrations/oauth/slack/callback`. If `BASE_URL` shows `[warn]`, stop: fix
   `BASE_URL` in `.env.staging.<region>` first.
2. Go to <https://api.slack.com/apps> › **Create New App** › **From an app manifest**. Pick the test workspace.
3. Paste the manifest from [`slack_app_manifest.md`](../slack_app_manifest.md) with `<host>` set to the staging
   host. Name it `CapHive staging` so nobody mixes it up with production.
4. Check the manifest has `message_menu_options_url` under `settings.interactivity`. The **Investor** search in the
   **Save to CapHive** form calls it. (In the Slack UI: **Interactivity & Shortcuts** › **Select Menus** › **Options Load URL**.)
5. Create the app. Check **OAuth & Permissions** › **Redirect URLs** has the redirect URI, and **Bot Token Scopes**
   has `incoming-webhook`, `commands`, `users:read`, `users:read.email`.
6. Check **Slash Commands** has `/caphive` and **Interactivity & Shortcuts** has the request URL and the
   **Save to CapHive** message shortcut (callback id `save_to_caphive`). Every Slack URL is
   `https://<host>/integrations/inbound/slack`.
7. Copy from **Basic Information** › **App Credentials**: **Client ID**, **Client Secret**, **Signing Secret**.

Do not click **Install to Workspace** in Slack's app settings. CapHive's **Connect** button installs the app and
keeps the token. An install made from Slack's side gives CapHive nothing.

The app can only be installed into the workspace that created it unless you activate public distribution
(**Manage Distribution**). Keep it in one workspace for testing.

## 3. Add credentials to CapHive

On your machine, in the repo:

```bash
EDITOR=vim bin/rails credentials:edit --environment staging.in   # or staging.us
```

```yaml
integrations:
  slack:
    client_id: "1234567890.1234567890"
    client_secret: "..."
    signing_secret: "..."
```

Each release links `config/credentials/staging.<region>.yml.enc` from the repo, so the change reaches staging with a
deploy. Never copy values between regions. Deploys restart Puma and Sidekiq. If you changed anything on the box by
hand, restart both:

```bash
sudo systemctl restart puma_IRM_staging sidekiq_IRM_staging
```

Then on the server, `readiness` must show no `[MISSING]`:

```
[info]    Slack (slack) — guide: docs/modules/integrations/live_testing/slack.md
[ok]      credentials integrations.slack.client_id
[ok]      credentials integrations.slack.client_secret
[ok]      credentials integrations.slack.signing_secret
[ok]      connector reports configured? = true
[ok]      BASE_URL = https://dev.altconnects.com
[info]    register this redirect URI with the vendor app: https://dev.altconnects.com/integrations/oauth/slack/callback
[info]    no integrations.slack.sandbox credentials (integrations:live:contracts will skip)
[info]    real connections: none yet
```

The signing secret is what lets capture requests in. Without it, every `/caphive` and shortcut gets a 401 back.

## 4. Switch it on for the test firm

As a super-admin: **Admin › Entities** › the test firm › **Edit**.

1. Under **Permissions**, tick **Enable Integrations**.
2. Under **Enabled integrations**, tick **Slack**.
3. Save.

A company admin of the firm now sees **Integrations** in the company (settings) menu. With **Slack** unticked, the
Slack card shows **Not enabled for your firm** and **Ask to enable**.

## 5. Connect for real

Sign in as the test firm's company admin. Do not use support's "Login as": connecting is refused with
"Connections can't be made while CapHive support is signed in as you."

1. Company menu › **Integrations** › **Available systems** › Slack card › **Connect**.
2. On Slack's page pick `#caphive-test` and click **Allow**. Do it within 10 minutes.
3. Back in CapHive: "Slack connected to #caphive-test". The page is the connection, named `Slack · #caphive-test`,
   health **Connected**, **Simulated** No.
4. **Events** tab: a new connection is subscribed to nothing. Tick all three events, leave **All funds**, click
   **Save events** ("Events saved").
5. **Capture** tab: switch **Allow saving from Slack** on, keep **Notes**, **Tasks**, **Calendar events** ticked,
   click **Save**. Expect "People in <firm>'s Slack can now save messages to CapHive."
6. Note the connection id from the URL (`/integration_connections/<id>`).

## 6. Automated checks

Run on the staging server, from the app directory (`/home/ubuntu/IRM/current`):

```bash
RAILS_ENV=staging bin/rails "integrations:live:readiness[slack]"
RAILS_ENV=staging bin/rails "integrations:live:connections[slack]"
RAILS_ENV=staging bin/rails "integrations:live:probe[<id>]"
RAILS_ENV=staging bin/rails "integrations:live:exercise[<id>]"            # dry run
RAILS_ENV=staging EXECUTE=1 bin/rails "integrations:live:exercise[<id>]"  # posts to the channel
```

| Command | Good output | What it proves |
|---|---|---|
| `readiness` | No `[MISSING]`; `real connections: {"connected" => 1}` after section 5 | The region's app credentials and BASE_URL are in place |
| `connections` | `<id> slack connected Slack · #caphive-test <firm> (<entity id>)` | The connection is real, not simulated |
| `probe` | `[ok] status connected`, `[ok] Slack switched on for <firm>`, `[info] no renewable sign-in for Slack`, `[ok] GET users.info answers user_not_found for an unknown user` | The stored token reaches Slack's API. **It does not prove the token still works**: a revoked token answers in the same shape, so probe stays green. Use `exercise` for that. |
| `exercise` (dry run) | `dry run: would run test_message on Slack · #caphive-test. Re-run with EXECUTE=1.` | Slack has one step, `test_message` |
| `exercise` (EXECUTE=1) | `[ok] test_message: sent (Activity entry <n>). Check it arrived in Slack.` | The incoming webhook works. Check the channel shows "CapHive is connected to this channel." |

If the test message is refused, `exercise` prints `[MISSING] test_message: Refused — <Slack code>` and, like the
button, moves the connection to **Needs reconnecting** (SL-M27). `exercise` refuses to run while Slack is switched
off for the firm.

**Contracts (optional, destructive).** `integrations:live:contracts[slack]` needs
`integrations.slack.sandbox.credentials.access_token` and `.webhook_url`. It calls `auth.revoke`, so the token you
give it is dead afterwards. Its `views.open` contract uses a made-up trigger id, so expect that one to fail against
real Slack. If you run it, use a throwaway connection's values and run it last:

```bash
RAILS_ENV=staging bin/rails runner 'puts IntegrationConnection.find(<throwaway id>).credentials_hash.to_yaml'
```

**Report.** After the manual tests:

```bash
RAILS_ENV=staging SINCE=8 bin/rails "integrations:live:report[<id>]"
# Report written: tmp/integration_live/slack-<id>-<time>.md
scp <staging host>:/home/ubuntu/IRM/current/tmp/integration_live/slack-<id>-*.md .
```

Check the report:

- Header: **Status** `connected`, **Enabled for the firm** `yes`.
- Activity has `test_message` entries (trigger `manual`), `event_delivery` entries (trigger `event`) with **Event**
  `capital_call.approved`, `capital_remittance.paid`, `capital_distribution.approved`, and `capture` entries (trigger
  `inbound`). Every status matches what you saw in section 7.
- One `skipped` event entry with `Paused` (SL-M10). Skipped `capture` entries carry the refusal sentence.
- **Linked records**: `User | User | external` (senders matched by email) and `Note | Message:note | external`,
  `Task | Message:task`, `Event | Message:event` for each saved message.

## 7. Manual tests

Tick events and capture as in section 5 first. "Activity" means the connection's **Activity** tab.

| ID | Do this | Expect | Where to look |
|---|---|---|---|
| SL-M1 | Click **Send test message** | Flash "Test message sent"; "CapHive is connected to this channel." in `#caphive-test` | Slack; Activity: **Test message** · **Delivered** |
| SL-M2 | Approve a capital call in the test fund | One message: "Capital call **<call>** approved for **<fund>**: <CCY> <amount> due on <Mon dd, yyyy>." with an **Open in CapHive** link that opens the call | Slack; Activity: **Capital call approved** · **Delivered**, **Message** shows the text |
| SL-M3 | Mark one remittance of that call Paid in full | "Investor payment received in full on **<call>** (<fund>): <n> of <total> investors paid." No investor name or amount | Slack; Activity |
| SL-M4 | Approve a distribution | "Distribution **<title>** approved for **<fund>**: <CCY> <gross>." | Slack; Activity |
| SL-M5 | Events tab › switch **Investor names and amounts** on › read the modal › **Include them**. Mark another remittance Paid | Flash "Investor names and amounts will be included in #caphive-test"; state "On, switched on by <you> on <date>"; message "**<investor>** paid <CCY> <amount> in full on **<call>** (<fund>): …". Switch it off again | Slack; Security Events: "Investor details sent to an integration" |
| SL-M6 | Events tab › **Only these funds** › pick a different fund › **Save events**. Approve a call in the test fund | No message, no Activity entry. Pick the test fund again: the next call is posted | Slack; Activity |
| SL-M7 | **Only these funds** with none picked › **Save events** | "Choose at least one fund, or All funds." Nothing changes | Events tab |
| SL-M8 | Connect a second time, picking `#caphive-test-2`, tick **Capital call approved**. Approve a call | One message in each channel; one **Delivered** entry on each connection | Slack; both Activity tabs |
| SL-M9 | Rename a test investor to `<b>Rhea</b> *Co*` and repeat SL-M5 | The name shows literally, not bold, no HTML | Slack |
| SL-M10 | **Actions** › **Pause**. Approve a call | Banner "Paused by <you> on <date>. Nothing is sent or fetched while paused."; no **Send test message**; Activity **Skipped** "Paused"; nothing in Slack | Connection page |
| SL-M11 | **Actions** › **Resume** | "Slack (#caphive-test) resumed"; health **Connected**; the event skipped while paused is not resent | Connection page |
| SL-M12 | Activity › **Replay events…** › today › **Replay** | "Replaying <n> events from … to …"; each event posted once more; entries carry a **Replay** badge | Slack; Activity |
| SL-M13 | In Slack, in the channel: More actions on a message › **Save to CapHive**. Search **Investor**, pick one, **Save** | The form opens within about 2 s, with the text, today's date and "Posted by <name> in #caphive-test"; investors appear as you type; view "Saved to <investor> as a note dated …" with **Open in CapHive**. The note is on the investor, tagged `slack`, ending "Saved from Slack: #caphive-test, posted by …" | Slack; investor page; Activity **Saved from Slack** · **Saved** "Note saved · <investor> · by <you>" |
| SL-M14 | Same shortcut on the same message | Form says "Already saved to <investor> on <date>. Saving again updates that note."; saving updates the one note | Slack; investor page |
| SL-M15 | `/caphive note <investor>: met at the AGM` | Private reply "Saved to <investor> as a note dated <Mon dd, yyyy>. Open in CapHive" | Slack; investor page |
| SL-M16 | `/caphive task <investor>: send the K-1 due Dec 28` and `/caphive event <investor>: AGM follow-up Dec 2 15:00-15:30` | "Saved to <investor> as a task for <you>, due Dec 28, 2026." and "Saved to <investor>'s calendar: AGM follow-up, Dec 02, 2026 15:00-15:30." | Slack; investor page |
| SL-M17 | `/caphive help`; then `/caphive note <investor> no colon` | Help text listing the shortcut and three commands; then "Use /caphive note <investor>: <text> (or task / event). /caphive help shows more." | Slack |
| SL-M18 | `/caphive note Zeta: hello` (no such investor) | The form opens with the hint "No investor you can access matches “Zeta”." | Slack |
| SL-M19 | As the employee (Slack email = employee's CapHive email): `/caphive note <investor they can't see>: hi` | Form hint "No investor you can access matches “…”."; their own investors save | Slack |
| SL-M20 | As the Slack member with no CapHive user: `/caphive note <investor>: hi` | "Your Slack email (<email>) doesn't match an active CapHive user at <firm>." | Slack; Activity **Skipped** "no CapHive user for <email>" |
| SL-M21 | Capture tab › switch off, **Save**. Run `/caphive note …` | "Saving from Slack is switched off."; Slack replies "Saving from Slack isn't switched on for this workspace. Ask a CapHive company admin to switch it on in Settings › Integrations." Switch it back on | Capture tab; Slack |
| SL-M22 | Capture tab › untick **Tasks** › **Save**. Run `/caphive task …` | "Saving tasks from Slack isn't switched on for this workspace." | Slack |
| SL-M23 | Pause the connection, run `/caphive note …`, then resume | "CapHive's Slack connection needs attention. Ask a CapHive company admin to check Settings › Integrations." | Slack |
| SL-M24 | Admin › Entities › untick **Slack** under **Enabled integrations**. Open the connection; approve a call; run `/caphive note …` | Health **Not enabled**; banner "Slack isn't enabled for your firm, so nothing is sent or fetched. Its settings and history are kept."; no Activity entry for the call; Slack replies "CapHive integrations are switched off for your firm." The catalogue card shows **Not enabled for your firm** and **Ask to enable**. The connection's status is unchanged (not paused). Tick **Slack** again: the next event is delivered | Connection page; Activity; Slack |
| SL-M25 | Archive `#caphive-test-2` in Slack. Approve a call | That connection: Activity **Failed** "Slack refused CapHive's access"; health **Needs reconnecting**; red banner with **Reconnect**. Each company admin gets one email "Action required: reconnect <firm>'s Slack connection" and one bell alert. A second call adds no entry and no alert | Connection page; email; bell |
| SL-M26 | Unarchive the channel. Click **Reconnect** on the banner, pick the channel, **Allow** | Same connection back to **Connected**; events and history kept; Security Events "Integration reconnected" | Connection page |
| SL-M27 | In Slack, remove the app (**Workspace settings** › **Manage apps** › CapHive staging › **Remove App**). Click **Send test message** | "Slack refused the message: CapHive's access was removed. Reconnect to fix this."; **Needs reconnecting**; one alert. `/caphive` now answers "CapHive's Slack connection needs attention…". Reconnect as SL-M26 | Connection page; email; Slack |
| SL-M28 | On Slack's consent page click **Cancel** (start from **Connect**) | "Connection cancelled. Nothing was saved."; no new connection | Integrations |
| SL-M29 | **Disconnect** on `#caphive-test-2` › read the modal › **Disconnect** | "Slack (#caphive-test-2) disconnected. Its activity history is kept."; Activity still readable; no **Reconnect**; further events get no entry. Then **Send test message** on `#caphive-test`: both connections hold the same workspace bot token, which Disconnect revoked, so record whether the other channel still works | Connection page; Security Events "Integration disconnected" |

Rows needing a backdated clock (Sync failing after 24 hours, a stuck Queued entry) are covered by Cucumber; skip
them here unless the ticket asks.

## 8. Clean up

1. **Disconnect** every test connection (this revokes CapHive's token in Slack).
2. Rename any investor you changed back; delete test notes, tasks and events if the firm is shared.
3. In Slack, remove the app from the workspace if nobody else is testing. Keep the app itself if staging will keep
   offering Slack.
4. Remove any `integrations.slack.sandbox` block you added.
5. Leave **Enable Integrations** and **Slack** as the ticket says (usually on for the test firm only).

## 9. Sign-off

1. Run the report (section 6) with `SINCE` covering your whole session.
2. Fill in its **Manual review** table: one row per SL-M id, pass or fail, notes (a failing row names the defect).
3. Attach the report and the `readiness` / `probe` / `exercise` output to the ticket.

## Troubleshooting

| You see | Cause | Fix |
|---|---|---|
| Slack card shows **Not set up in this region** | `client_id` or `client_secret` missing for this region | Section 3, then deploy and restart |
| **Not enabled for your firm** on the card, or "Slack isn't enabled for your firm. A company admin can ask CapHive to enable it from the Integrations page." | **Slack** unticked under **Enabled integrations** | Section 4 |
| No **Integrations** in the company menu | Not a company admin, or **Enable Integrations** off | Sign in as a company admin; section 4 |
| Slack page: `redirect_uri did not match any configured URIs` | The redirect URL in the Slack app differs from readiness's | Copy it exactly from readiness into **OAuth & Permissions** |
| "That connection link has expired or isn't yours. Please click Connect again." | More than 10 minutes on Slack's page, a reused return URL, or another user's link | Click **Connect** again |
| "Slack didn't accept the sign-in. Please click Connect again." | The code exchange failed: wrong client secret, or the code was already used | Check `client_secret`; connect again |
| "Connections can't be made while CapHive support is signed in as you." | Using support's Login as | Sign in as the admin directly |
| `/caphive` fails in Slack; log has `[integrations] inbound refused provider=slack reason=signature` | `signing_secret` missing or from another app | Fix the credential, deploy, restart |
| Log reason `stale` | Server clock more than 5 minutes off | Fix NTP on the box |
| "This Slack workspace isn't connected to CapHive." | The workspace has no live connection (team id not matched) | Connect from CapHive, not from Slack's Install button |
| "CapHive needs extra Slack permissions to save messages. Ask a CapHive company admin to reconnect Slack." | The connection was granted only `incoming-webhook` | Add the scopes to the app; **Reconnect** from the Capture tab |
| "This Slack workspace is connected to more than one CapHive firm, so CapHive can't tell where to save. Ask CapHive support." | Two firms connected the same workspace with capture on | Switch capture off on one |
| Investor search in the form shows no options | No **Options Load URL** in the Slack app | Section 2 step 4 |
| "Slack is busy, try again in a moment." | `users.info` or `views.open` took over ~1.2 s or Slack answered 429/5xx | Retry; check egress latency from staging |
| "Something went wrong saving to CapHive." | An unexpected error in the capture; log line `[integrations] inbound error provider=slack …` | Read the log line and the exception notification |
| Activity **Failed** "Slack refused CapHive's access" | Slack answered 403/404/410 (app removed, channel archived or deleted, token revoked) | Fix the cause in Slack, then **Reconnect** |
| Activity **Failed** "Slack was unavailable" | Slack answered 429/5xx or timed out for about 33 minutes of retries | Check Slack status and staging egress; **Retry** the entry |
| Activity **Skipped** "Integrations switched off" / "Slack not enabled for your firm" / "Not connected" | The firm or connection changed after the event was queued | Section 4, or reconnect |
| Events approved but no Activity entry at all | Event not ticked, the fund is filtered out, Slack off for the firm, or the connection is Needs reconnecting / Disconnected | Events tab; section 4; reconnect |
| `integrations:live — Connection <id> is simulated; live checks need a real connection` | You passed a simulated connection's id | Use `integrations:live:connections[slack]` for real ids |
