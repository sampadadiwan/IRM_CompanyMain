# Slack: each firm uses its own Slack app

Each firm (entity) creates **its own** Slack app, in its own workspace, from a description CapHive generates for it.
CapHive keeps that app's keys for that firm only. There is no shared CapHive Slack app and no Slack keys per region.

Why: a firm's messages and saves can only travel through an app the firm owns, at an address that belongs to that
firm, signed with a secret only that firm's app has. One firm's mistake or leaked key can't reach another firm.

| | |
|---|---|
| Who creates the Slack app | The firm, once, from CapHive's prefilled description |
| What CapHive stores | Client ID, Client Secret, Signing Secret (encrypted), the workspace it was first connected to |
| Workspaces per firm | One. The first **Connect** fixes it; a sign-in from another workspace is refused |
| Channels | Any number: one connection per channel, each with its own events, fund filter and settings |
| Events to a channel | Yes |
| Capture (`/caphive`, **Save to CapHive**) | Yes |
| Name the messages come from | "CapHive" (the firm can rename its app in Slack) |
| Free Slack plan | The app takes one of the 10 app slots |
| Firm's IT approval | Not for an outside app: it is the firm's own app. The workspace may still require an admin to approve installs |

---

## How Slack works, in brief

- Slack only lets software into a workspace through an **app**: a registration with its name, permissions (scopes)
  and the addresses Slack sends things to. CapHive's code runs on CapHive's servers.
- To post into a channel CapHive needs that channel's **incoming webhook URL**, which Slack issues when the app is
  installed and a channel picked. It is a secret.
- For `/caphive` and **Save to CapHive**, Slack sends each use to the app's **request URL**, signed with the app's
  **Signing Secret**. CapHive checks the signature before reading anything.

---

## What's stored where

```
  Per firm, slack_apps (encrypted)                Per channel, integration_connections (encrypted)
  +-------------------------------------+         +---------------------------------------+
  | entity_id (one row per firm)        | Connect | entity_id                             |
  | client_id, client_secret            | ------> | bot token, webhook URL                |
  | signing_secret                      |         | workspace (team id), channel          |
  | inbound address token               |         | events, fund filter, capture settings |
  | workspace (fixed on first connect)  |         +---------------------------------------+
  | last verified / last failed request |
  +-------------------------------------+
```

- **The firm's address.** Slack's requests go to `https://<host>/integrations/inbound/slack/<token>`. The token is
  random and belongs to one firm. CapHive looks the firm up by it, checks the signature with that firm's Signing
  Secret only, and only looks at that firm's connections in the app's workspace. An unknown address gets a 404.
- `https://<host>/integrations/inbound/slack` without a token only accepts the **simulated** Slack (Simulators).
- **Same-firm check on alerts.** Before anything is sent, the delivery checks that the event, its Activity entry and
  the connection all belong to the same firm. If not, nothing is sent, the entry fails "Not sent: this event belongs
  to another firm", and CapHive's developers get an alert. This applies to every connector, not only Slack.

---

## What the firm does

A company admin, signed in directly (support signed in as them can view but not save):

1. **Integrations** › Slack card › **Set up your Slack app**. This opens **Your Slack app**.
2. **1. Create the app in Slack.** **Create app in Slack** opens Slack's create-app page with CapHive's description
   filled in. Pick the workspace and click **Create**. (Or **Copy description** / **Download (.yaml)** and paste it
   into **Create New App** › **From an app manifest**.)
3. **2. Paste the app's keys.** From Slack's **Basic Information** › **App Credentials**, paste the Client ID, Client
   Secret and Signing Secret, then **Save app details**: "Slack app details saved. Next: connect a channel."
4. **3. Connect a channel.** **Connect a channel** › pick the channel on Slack's page › **Allow**. CapHive posts a
   welcome message there: "CapHive is connected to this channel. Alerts for <firm> will appear here. To save Slack
   messages to CapHive, a company admin first switches it on in CapHive: Settings › Integrations › Slack · #<channel>
   › Capture. Then type /caphive help".
5. **Switch saving on.** Saving from Slack starts off on every channel. Your Slack app lists each channel as "saving
   from Slack is off: switch it on"; the link opens its **Capture** tab › **Allow saving from Slack**.
6. **4. Check saving from Slack.** Type `/caphive help` in Slack. The page then shows "Saving from Slack: working ·
   checked <date time>".
7. On the connection: **Events** tab (tick events, pick funds), optional **Investor names and amounts**.

The **Save to CapHive** form shows only what the chosen kind needs: a note has Date; a task has Due date and Assign to
(the CapHive user with the same email; empty means the person saving); a calendar event has Day, Starts and Ends.

Repeat **Connect a channel** for each further channel. They all use the same app and workspace.

### Changing or removing the app

- **Replace secrets:** paste a new Client Secret and/or Signing Secret and click **Replace secrets**. A blank field
  keeps the saved value. The Saving check goes back to "not checked yet"; type `/caphive help` again.
- **A different app** (another Client ID) is only accepted when no channels are connected: "Disconnect your Slack
  channels before switching to a different Slack app." It needs both new secrets.
- **Remove app** disconnects every Slack channel (revoking CapHive's access in Slack) and deletes the app's keys.
  Messages already posted stay in Slack. The old address stops working at once.

Saving, replacing secrets and removing are recorded as security events.

### The Saving check

CapHive can only test the Signing Secret when Slack sends it a request. The page (and each connection's Capture tab)
shows:

| Shows | Meaning |
|---|---|
| "Saving from Slack: not checked yet." | No request from Slack since the keys were saved or replaced |
| "Saving from Slack: working · checked <date time>" | The last request was correctly signed |
| "Slack's last request couldn't be verified (<date time>). The Signing Secret saved here is probably wrong — replace it." | A request reached the firm's address with a bad signature after the last good one |

The time updates at most once a minute.

---

## CapHive's setup per region

None in Slack. Per region:

1. Make sure `BASE_URL` is the region's public host: the description CapHive generates uses it for every address.
2. Switch Slack on per firm: Admin › Entities › the firm › **Enable Integrations** and **Slack** under **Enabled
   integrations**.
3. `bin/rails "integrations:live:readiness[slack]"` prints "no region keys: each firm sets up its own Slack app" and
   how many firms have saved app details.

The firm's app never needs **Activate Public Distribution**: it is only installed in the workspace that created it.

---

## Limits and caveats

- **One workspace per firm.** A firm that needs another workspace removes the app and sets up a new one there.
- **Several firms in one workspace** each create their own app. Each app has its own address, so Slack sends each
  app's requests to the firm that owns it, and CapHive only looks at that firm's connections.
- **Disconnect** revokes the token Slack gave for that install. Channels of the same app share it, so check the
  others afterwards.

---

## Sources

- [Slack: create apps from a manifest](https://docs.slack.dev/app-manifests/configuring-apps-with-app-manifests)
- [Slack: verifying requests from Slack](https://docs.slack.dev/authentication/verifying-requests-from-slack)
- [Slack: usage limits for free workspaces](https://slack.com/help/articles/115002422943-Slack-Free-plan) (10 apps)
- Code: `app/packs/integrations/slack/` (`SlackApp`, `SlackAppManifest`, `SlackAppsController`),
  `app/packs/integrations/capture/controllers/integration_inbound_controller.rb` (the firm's address),
  `app/packs/integrations/connections/jobs/integration_delivery_job.rb` (same-firm check)
