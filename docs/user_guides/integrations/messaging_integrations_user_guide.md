# Messaging Integrations User Guide

Messaging integrations post CapHive's business events (a capital call approved, an investor payment received in full, a distribution approved) to a Slack channel, a Microsoft Teams channel or your own HTTPS receiver as they happen. With Slack, your team can also save Slack messages into CapHive as notes, tasks or calendar events on a stakeholder (investor).

> **Where to find it:** Company menu (the house icon at the top right) → [**Integrations**](/integration_connections) → **Available systems** → **Slack** (**Connect**), **Microsoft Teams** (**Add channel**) or **Webhook** (**Add endpoint**). An existing connection is on the **Connections** tab; its **Events** tab chooses what it posts. You need the company admin role, and the system must be enabled for your firm.

## Contents

1. [Which system to use](#which-system-to-use)
2. [The events](#the-events)
3. [Slack](#slack)
4. [Microsoft Teams](#microsoft-teams)
5. [Webhook](#webhook)
6. [Choosing events and funds](#choosing-events-and-funds)
7. [Investor names and amounts](#investor-names-and-amounts)
8. [Saving Slack messages into CapHive](#saving-slack-messages-into-caphive)
9. [When a message doesn't arrive](#when-a-message-doesnt-arrive)
10. [Frequently Asked Questions](#frequently-asked-questions)
11. [Related Guides](#related-guides)

---

## Which system to use

| System | Posts to | Connected by | Extras |
|---|---|---|---|
| **Slack** | One Slack channel per connection | Signing in to Slack and picking the channel | Investor names and amounts (optional); saving Slack messages into CapHive |
| **Microsoft Teams** | One Teams channel per connection | A form: a name and the channel's Workflows address | Investor names and amounts (optional) |
| **Webhook** | Any HTTPS address your developers run | A form: a name and the address | Signed messages, a signing secret you can rotate, an example of each message |

Connect a system once per channel or address: two Slack channels are two connections. All three are general-purpose: they belong to your firm, not to a fund.

## The events

| Event | When it is sent | What the message says |
|---|---|---|
| **Capital call approved** | A capital call is approved | The call's name, fund, amount and due date |
| **Investor payment received in full** | An investor's remittance becomes **Paid** | The call, the fund and how many investors have paid (for example "14 of 20 investors paid") |
| **Distribution approved** | A distribution is approved | The distribution's title, fund and gross amount |

Each message ends with an **Open in CapHive** link. Amounts show the currency code, such as `INR 2,00,00,000`. An event is sent once, after the change is saved; if the save is undone, nothing is sent.

## Slack

1. On **Available systems**, click **Connect** on **Slack**.
2. Slack asks you to sign in and approve CapHive, and to choose **where CapHive should post**: pick the channel. Your Slack workspace may need an admin to approve the app.
3. You come back to the connection's page with "Slack connected to #channel".
4. On the **Events** tab, switch on the events you want and click **Save events**. A new Slack connection has no events on.
5. Click **Send test message**. "CapHive is connected to this channel." appears in the channel.

To post to another channel, connect Slack again and pick that channel.

## Microsoft Teams

Microsoft retired the old Teams connectors, so CapHive posts through a Teams **Workflows** address.

1. In Teams, open the channel → **•••** → **Workflows** → **Post to a channel when a webhook request is received**, and follow the steps. Copy the address it gives you.
2. In CapHive, on **Available systems**, click **Add channel** on **Microsoft Teams**.
3. Give a **Name** (how the connection is listed in CapHive and in alerts, for example `#fund-ops`) and paste the **Address**, then click **Add channel**.
4. On the **Events** tab, choose the events and click **Save events**, then click **Send test message**.

The address works like a password: anyone who has it can post to the channel. CapHive keeps it encrypted and shows only its host and the end of its path, never the full address. CapHive accepts only Teams and Power Automate workflow addresses; anything else is refused with "That isn't a Teams Workflows address."

## Webhook

For any system CapHive has no connector for. Your developers run a receiver at an HTTPS address; CapHive sends each event to it as a signed JSON message.

1. On **Available systems**, click **Add endpoint** on **Webhook**.
2. Give a **Name** and the **Address**. It must start with `https://`, be on the public internet, and be the final address (CapHive never follows redirects).
3. Click **Add endpoint**. CapHive shows the endpoint's **signing secret once**: **Copy** it and give it to the developer who runs the receiver. The page also explains how the receiver checks a message.
4. Click **Choose events**, switch on the events, **Save events**, then **Send test message**. The receiver should answer 200.

The **Events** tab has an **Example message** under each event: the exact headers and JSON a receiver gets. Webhook messages carry figures and counts, never investor names or amounts.

**Rotate secret** (on the connection's page) issues a new secret, shown once. The old secret keeps signing messages for 24 hours, so no event is missed while the receiver switches.

## Choosing events and funds

On the connection's **Events** tab:

- Switch each event on or off, then click **Save events**.
- Under **Funds**, choose **All funds** or **Only these funds** and pick them. Events of other funds are not sent to this connection.

Changes apply to events that happen from then on.

## Investor names and amounts

By default, a payment message says only how many investors have paid. On a Slack or Teams connection's **Events** tab, the **Investor names and amounts** switch adds the investor's name and the amount paid, for example "Rhea Family Trust paid INR 1,25,00,000 in full on Q3 2026 Drawdown (Alpha Growth Fund I): 14 of 20 investors paid."

Switching it on asks for confirmation: everyone in the channel sees the names and amounts, including guests and shared-channel members, and the messages stay in the chat after you disconnect. The switch shows who turned it on and when, and the change is recorded in [Security Events](/security_events). Only a company admin in their own session can switch it on; anyone who can manage the connection can switch it off.

## Saving Slack messages into CapHive

People in your Slack workspace can save a message into CapHive as a **note**, a **task** or a **calendar event** on a stakeholder (investor), without leaving Slack.

**Switch it on:** open the Slack connection → **Capture** tab → switch on **Allow saving from Slack**, choose which kinds (**Notes**, **Tasks**, **Calendar events**) and click **Save**. It is off until a company admin switches it on. A Slack connection made before this feature existed shows "Reconnect Slack to allow saving messages into CapHive.": click **Reconnect** first.

**In Slack:**

- On a message: **More actions** (the three dots) → **Save to CapHive**. A form opens with the message text; choose the investor and the kind, and save.
- `/caphive note <investor>: <text>`
- `/caphive task <investor>: <text> due Nov 28 @name`: the due date and the person it is assigned to are optional.
- `/caphive event <investor>: <title> Nov 25 15:00-15:30`: a date alone makes an all-day event.
- `/caphive help` shows these.

**Who it is saved as:** CapHive matches the Slack user's email to an active CapHive user of your firm, and saves the record as that user, with their access. Someone without a matching CapHive user, or without access to the investor, is refused with a short reply only they see. The record ends with a "Saved from Slack: <channel>, posted by <name>, <date>" line linking back to the message.

**Saving the same message again** updates the record it created, unless the record has been edited in CapHive since; then it is left alone ("That note was edited in CapHive, so it wasn't changed."). Every save, and every refusal, is an entry on the connection's **Activity** tab.

## When a message doesn't arrive

Open the connection's **Activity** tab. Each event has an entry: **Delivered**, **Failed** with the reason, or **Skipped** (for example "Paused"). Expand **Message** to see what was sent.

| What you see | What it means | What to do |
|---|---|---|
| No entry at all | The event wasn't switched on, its fund isn't in **Only these funds**, or the connection needs reconnecting or is disconnected | Check the **Events** tab and the connection's health |
| **Skipped** "Paused" | The connection was paused when the event happened | **Resume**; use **Replay events…** to send the date range again |
| **Failed** "<System> was unavailable" | The channel or receiver didn't answer after retries for about half an hour | **Retry** when it is back |
| **Failed** "The endpoint rejected it (400)" | The receiver answered with an error | Ask the receiver's developer; **Retry** after it is fixed |
| **Failed** "The endpoint redirected; give CapHive the final address" | The address redirects | Add a new endpoint with the final address |
| Health **Needs reconnecting** | Slack revoked access or the channel was archived or deleted; a Teams workflow was deleted; a webhook receiver answered 401, 403 or 410 | **Reconnect** (Slack signs in again; Teams and webhook check the address again) |

---

## Frequently Asked Questions

### Navigation and getting there

**Where do I connect Slack, Microsoft Teams or a webhook?**
Open the Company menu (house icon, top right) → [**Integrations**](/integration_connections). On **Available systems**, click **Connect** on Slack, **Add channel** on Microsoft Teams or **Add endpoint** on Webhook. You need the company admin role.

**Where do I choose which events a channel receives?**
Open the connection from the **Connections** tab on [**Integrations**](/integration_connections) and go to its **Events** tab. Switch each event on or off, choose the funds, and click **Save events**.

**Where do I switch on saving Slack messages into CapHive?**
Open the Slack connection from the **Connections** tab on [**Integrations**](/integration_connections) and go to its **Capture** tab. Switch on **Allow saving from Slack**, choose notes, tasks or calendar events, and click **Save**.

**Where do I see what was posted to a channel or webhook?**
Open the connection and go to its **Activity** tab. Each event has an entry with its result; expand **Message** to see the text a channel got, or the JSON a webhook receiver got.

**Why don't I see Slack, Microsoft Teams or Webhook on the Integrations page?**
The Integrations page is for company admins of firms where CapHive support has switched Integrations on. A system marked **Not enabled for your firm** is switched off for your firm: click **Ask to enable**.

### Creating, updating and managing messaging integrations

**How do I post CapHive alerts to a Slack channel?**
On [**Integrations**](/integration_connections) → **Available systems**, click **Connect** on **Slack**. Sign in, approve CapHive and pick the channel. Then switch on events on the **Events** tab, click **Save events**, and use **Send test message** to check.

**How do I post CapHive alerts to a Microsoft Teams channel?**
In Teams, open the channel → **•••** → **Workflows** → **Post to a channel when a webhook request is received** and copy its address. In CapHive, click **Add channel** on **Microsoft Teams**, give a name and paste the address. Then choose events and send a test message.

**How do I send CapHive events to our own system with a webhook?**
Click **Add endpoint** on **Webhook**, give a name and the receiver's HTTPS address, and click **Add endpoint**. Copy the signing secret it shows once and give it to your developer. Then choose events and use **Send test message**: the receiver should answer 200.

**How do I post to more than one Slack channel?**
Connect Slack again and pick the other channel. Each channel is its own connection, with its own events, funds and Activity.

**How do I send events for only some funds?**
On the connection's **Events** tab, under **Funds**, choose **Only these funds**, select the funds and click **Save events**. Events of other funds are no longer sent to that connection. **All funds** sends every fund's events.

**How do I check that a channel or webhook is working?**
Open the connection and click **Send test message**. Slack and Teams get "CapHive is connected to this channel."; a webhook gets a signed test message (type `ping`). The result is an entry on the **Activity** tab, and a failure says why.

**How do I rotate a webhook's signing secret?**
Open the webhook connection and click **Rotate secret**, then confirm. CapHive shows the new secret once: copy it to the receiver. The old secret keeps signing messages for 24 hours, so nothing is missed while the receiver switches.

**I lost the webhook signing secret. How do I get it back?**
You can't: CapHive shows a secret only once and keeps it encrypted. Open the webhook connection and click **Rotate secret** to get a new one. The old secret keeps working for 24 hours while the receiver changes.

**How do I see exactly what a webhook receiver will get?**
On the webhook connection's **Events** tab, expand **Example message** under an event. It shows the headers and the JSON body with sample figures. For a message already sent, expand **Message** on its **Activity** entry.

**How do I send events again for a period?**
On the connection's **Activity** tab, open **Replay events…**, give **From** and **To** dates and click **Replay**. Every event delivered or failed in that range is sent once more, up to 500 events and 92 days. Webhook receivers can tell a replay by its header.

**How do I include investor names and amounts in payment messages?**
On a Slack or Teams connection's **Events** tab, switch on **Investor names and amounts** and confirm with **Include them**. Payment messages then name the investor and the amount paid. Only a company admin in their own session can switch it on.

**How do I save a Slack message as a note on an investor?**
In Slack, on the message, open **More actions** → **Save to CapHive**, choose the investor and **note**, and save. Or type `/caphive note <investor>: <text>`. Saving must be switched on in the Slack connection's **Capture** tab.

**How do I create a CapHive task from Slack?**
Type `/caphive task <investor>: <text> due Nov 28 @name`; the due date and the assignee are optional, and the assignee can be a Slack mention. Or use **Save to CapHive** on a message and choose **task**. The task is created on that stakeholder (investor).

**How do I add a calendar event from Slack?**
Type `/caphive event <investor>: <title> Nov 25 15:00-15:30`, or give a date alone for an all-day event. Or use **Save to CapHive** on a message and choose **event**. Calendar events must be switched on in the connection's **Capture** tab.

### Why use messaging integrations

**Why post capital call and payment alerts to Slack or Teams?**
So the fund team sees approvals and payments as they happen, in the channel they already use, without checking CapHive or forwarding emails. Each message links back to the record with **Open in CapHive**.

**Why use a webhook instead of Slack or Teams?**
A webhook sends each event as signed JSON to any system your developers run, such as an internal dashboard, a data warehouse loader or a workflow tool CapHive has no connector for. The signature lets the receiver check that the message really came from CapHive.

**Why are investor names left out of payment messages by default?**
Chat channels often include guests, shared-channel members and people outside the fund team, and messages stay in the chat after you disconnect. So payment messages give only a count until a company admin deliberately switches on **Investor names and amounts**.

**Why save Slack messages into CapHive?**
Conversations about investors happen in Slack, but the record belongs in CapHive. Saving a message as a note, task or calendar event keeps the stakeholder's history complete, with a link back to the original message.

### What happens when I …

**What happens when I connect Slack?**
CapHive gets permission to post to the channel you picked, and creates a **Connected** connection named after it. Nothing is posted until you switch on events. The connect is recorded in [Security Events](/security_events).

**What happens when a capital call is approved?**
Every messaging connection of your firm that has **Capital call approved** switched on, and includes that call's fund, gets one message with the call's name, fund, amount and due date. Each delivery is an entry on the connection's **Activity** tab.

**What happens when an investor pays a remittance in full?**
When the remittance becomes **Paid**, connections with **Investor payment received in full** switched on get a message naming the call and fund and how many investors have paid. With **Investor names and amounts** on, Slack and Teams messages also name the investor and the amount.

**What happens when I switch on Investor names and amounts?**
From then on, payment messages in that channel name the investor and the amount paid. The switch shows your name and the date, and the change is recorded in Security Events. Messages already posted don't change. Switch it off to go back to counts only.

**What happens when I add a webhook endpoint?**
CapHive checks the address, creates the connection and shows its signing secret once. Every message it sends is a POST of JSON, signed with that secret, with headers naming the event, a delivery id and the attempt number. Nothing is sent until you switch on events.

**What happens when the channel or receiver is down?**
CapHive retries each message for about half an hour (after 1, 2, 5, 10 and 15 minutes). If it still fails, the entry is **Failed** "<System> was unavailable" and you can **Retry** it. After 24 hours without any success, the connection moves to **Sync failing** and company admins get an email.

**What happens when someone saves a Slack message into CapHive?**
CapHive matches their Slack email to an active CapHive user of your firm and saves the note, task or calendar event on the investor as that user, if they have access. The record ends with a link back to the message, and the save is an entry on the connection's **Activity** tab.

**What happens when the same Slack message is saved twice?**
The second save updates the record the first one created, instead of making a new one. If someone edited that record in CapHive in between, it is left alone and Slack replies "That note was edited in CapHive, so it wasn't changed."

**What happens to Slack messages after I disconnect?**
They stay in Slack: CapHive can't delete them. CapHive asks Slack to revoke its access, so nothing more is posted and saving from Slack stops. The connection's Activity history is kept in CapHive.

### Troubleshooting and edge cases

**Why didn't an event reach my Slack or Teams channel?**
Open the connection's **Activity** tab. No entry means the event isn't switched on, its fund is outside **Only these funds**, or the connection needs reconnecting. **Skipped** "Paused" means it was paused; **Failed** gives the reason. **Retry** sends a failed one again.

**Why is my Slack connection Needs reconnecting?**
Slack refused CapHive's access: the app was removed from the workspace, its access was revoked, or the channel was archived or deleted. Click **Reconnect** and sign in to Slack again, picking an existing channel. The connection keeps its events and history.

**Why does Microsoft Teams say "That isn't a Teams Workflows address"?**
CapHive accepts only addresses from a Teams workflow (Microsoft's Logic Apps or Power Platform hosts). In Teams, use the channel's **Workflows** → **Post to a channel when a webhook request is received**, and paste the address it gives, not a channel link.

**Why does my webhook address get refused?**
It must start with `https://`, have no user name or password in it, be at most the allowed length, and resolve to a public internet address. Private network addresses are refused. Give the final address too: CapHive never follows redirects.

**Why does my webhook show "The endpoint redirected"?**
Your receiver answered with a redirect, and CapHive never follows redirects. Add a new endpoint with the final address the redirect points to, and disconnect the old one.

**Why did my webhook move to Needs reconnecting?**
Your receiver answered 401, 403 or 410, which CapHive takes as "stop sending". Fix the receiver, then click **Reconnect**: CapHive checks the address again and resumes. The signing secret is kept; rotate it if the receiver lost it.

**Why can't I switch on Investor names and amounts?**
It is only for Slack and Microsoft Teams, it needs the company admin role, and it can't be switched on while CapHive support is signed in as you. Webhook messages never carry investor names or amounts.

**Why does Slack say saving isn't switched on for this workspace?**
A company admin hasn't switched on **Allow saving from Slack** on the Slack connection's **Capture** tab, or hasn't allowed that kind (notes, tasks or calendar events). Ask them to switch it on.

**Why does Slack say my email doesn't match an active CapHive user?**
CapHive saves as the CapHive user with the same email as your Slack account. Ask a company admin to check that your CapHive user is active and uses the same email as your Slack profile.

**Why does Slack say I don't have access to that investor?**
A message is saved with your own CapHive access, so you can only save onto stakeholders (investors) you can see in CapHive. Ask a company admin for access, or save it onto another investor.

**Why does the Capture tab say to reconnect Slack?**
The Slack connection was made before saving from Slack existed, so it doesn't have the permissions saving needs. Click **Reconnect** on the tab and approve again in Slack; then switch saving on.

**Why are events from a paused period missing after I resume?**
Events that happen while a connection is paused are recorded as **Skipped** "Paused" and not sent later. On the **Activity** tab, use **Replay events…** with the dates of the pause to send them now.

---

## Related Guides

- [Integrations](integrations_user_guide): the Integrations page, connection health, Activity, alerts and disconnecting.
- [Capital Calls](../capital_calls_user_guide): approving a call and recording remittance payments, which trigger the alerts.
- [Capital Distributions](../capital_distributions_user_guide): approving a distribution, which triggers its alert.
- [Tasks](../tasks_user_guide): the tasks created from Slack.
- [Events Calendar](../events_calendar_user_guide): the calendar events created from Slack.
- [Security Events](../security_events_user_guide): where connects, secret rotations and the investor-details switch are recorded.
- [CRM integrations](crm_integrations_user_guide): sending investor figures to Salesforce, HubSpot or Dynamics 365.
