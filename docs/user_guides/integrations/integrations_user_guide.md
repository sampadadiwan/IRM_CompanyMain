# Integrations User Guide

Integrations connect CapHive to the other systems your firm uses: chat tools such as Slack and Microsoft Teams, your CRM, accounting systems and document storage. Each connection shows whether it is working and keeps a history of everything it has sent or fetched.

> **Where to find it:** Company menu (the house icon at the top right) → [**Integrations**](/integration_connections). The page opens on **Available systems**; your firm's connections are on the **Connections** tab. You need the company admin role, and CapHive support must have switched Integrations on for your firm.

## Contents

1. [Who can use Integrations](#who-can-use-integrations)
2. [The Integrations page](#the-integrations-page)
3. [Connecting a system](#connecting-a-system)
4. [A connection's page](#a-connections-page)
5. [Health: what each status means](#health-what-each-status-means)
6. [Activity: the history of a connection](#activity-the-history-of-a-connection)
7. [Pause, resume, reconnect and disconnect](#pause-resume-reconnect-and-disconnect)
8. [Alerts to company admins](#alerts-to-company-admins)
9. [Simulated connections](#simulated-connections)
10. [Frequently Asked Questions](#frequently-asked-questions)
11. [Related Guides](#related-guides)

---

## Who can use Integrations

- **Company admins only.** Every connection action needs the company admin role in your own firm. Other employees don't see the **Integrations** item in the Company menu.
- **Integrations must be switched on for your firm** by CapHive support. On top of that, each system (Slack, Salesforce, Xero …) is switched on per firm. A system that is off still appears in **Available systems**, marked **Not enabled for your firm**, with an **Ask to enable** button.
- **Firms that only use market data** (FX rates, prices or derivatives) also see the Integrations page, but only its **Built-in data feeds** section.
- **Not while CapHive support is signed in as you.** Support can look at your connections, but new connections, reconnects, webhook endpoints, instant-sync tokens, investor details in messages and similar grants are refused with "Connections can't be made while CapHive support is signed in as you." A grant made then would outlast the support session, so you make it yourself.

## The Integrations page

At the top, three counts: **Connections** (every connection that isn't disconnected), **Connected** (working right now) and **Need attention** (connections that need reconnecting or keep failing, plus data feeds whose latest run was partial, empty or failed).

**Available systems** (the first tab) has one card per system CapHive can connect to. Click a system's name or its info icon for its **About** page: what it does, which way data flows, whether it belongs to the firm, a fund or a portfolio company, how often it fetches, whether it is set up in your region, and your firm's connections of it. A card shows one of:

| On the card | Meaning |
|---|---|
| **Connect** | Sign in to the other system to connect it. Dynamics 365 first asks for your organisation's address. |
| **Connect** on Granola | Paste an API key instead of signing in. See [Connecting Granola](#connecting-granola). |
| **Add endpoint** / **Add channel** | Webhook and Microsoft Teams are added by a form (a name and an address), not a sign-in. |
| **Connect from a portfolio company's page** | Accounting systems (Xero, QuickBooks Online, Zoho Books, Tally) connect per portfolio company. **Portfolio companies** sends connect links to many companies at once. |
| **Connect from a fund's page** | Xero · fund books connects per fund, from the fund's Ledger page. |
| **Connect from a USD fund's capital call** | Plaid · bank feed (US site) connects a fund's own bank account from any of its calls: **Reconciliation** tab › **Bank feed** card. See the [Remittance Reconciliation guide](../agents/remittance_reconciliation_agent_user_guide#10-bank-feed-plaid-us-funds). |
| **Not enabled for your firm** | CapHive hasn't switched this system on for you. Use **Ask to enable**. |
| **Not set up in this region** | The system is built but CapHive hasn't registered it in your region yet. You can still try a simulated connection. |
| **Coming soon** | Not available yet. |

**Connections** (the second tab) lists your firm's connections: **System**, **Connected to** (the channel, organisation or account), **Belongs to** (your firm, a fund or a portfolio company), **Health**, and **Last activity**. Connections that need attention are listed first, with the last error under the health badge. Below the table, **Built-in data feeds** lists the public market data CapHive reads on a schedule (FX rates, prices, corporate actions). They need no sign-in; their **Settings** button opens [**Market Data**](/market_data/settings).

## Connecting a system

1. Open [**Integrations**](/integration_connections) and find the system on **Available systems**.
2. Click **Connect**. CapHive sends you to the other system's own sign-in and consent page; sign in with an account that may grant access for your organisation and approve.
3. You come back to the new connection's page with "<System> connected to <account>". If you cancel on the other system's page you see "Connection cancelled. Nothing was saved."
4. Finish the set-up the system needs: choose events, match records, map accounts or choose a folder. The guide for each family of systems explains it.

Each family has its own guide: [Messaging integrations](messaging_integrations_user_guide) (Slack, Microsoft Teams, Webhook), [CRM integrations](crm_integrations_user_guide) (Salesforce, HubSpot, Dynamics 365), [Portfolio company accounting](portfolio_accounting_integrations_user_guide) (Xero, QuickBooks Online, Zoho Books, Tally), [Xero · fund books](fund_books_xero_user_guide), [Plaid · bank feed](../agents/remittance_reconciliation_agent_user_guide#10-bank-feed-plaid-us-funds) (a US fund's bank account, matched to capital calls), and [Document storage](document_storage_integrations_user_guide) (SharePoint / OneDrive, Google Drive, Box).

### Connecting Granola

Granola gives out API keys rather than a sign-in page. CapHive only reads from Granola; it never changes anything there.

1. In Granola, as a workspace admin on a Business or Enterprise plan, open **Connect › Workspace API keys** and create a key.
2. In CapHive, open [**Integrations**](/integration_connections), find **Granola** and click **Connect**.
3. Paste the key and click **Connect**. CapHive checks it with Granola first; if Granola refuses it, nothing is saved.

The key is stored encrypted, and only its last 4 characters are shown again. A firm has one workspace connection at a time. If Granola later refuses the key, the connection shows **Needs reconnecting** with Granola's reason: click **Reconnect** and paste a new key. The meetings missed meanwhile are read at the next sync.

#### Connecting your own Granola account

Anyone who works at the firm can connect their own Granola, without being a company admin:

1. In Granola, open **Connect › API keys** and create a key (Business or Enterprise plan).
2. In CapHive, open **My profile**, find the **Granola** card and click **Connect**.
3. Read **What colleagues can see**, paste the key and click **Connect**.

| | Workspace key | Your own key |
|---|---|---|
| Who connects it | A company admin | You |
| Meetings read | Those shared with the workspace | Yours |
| Your private notes | Not included | Included in the note |
| Who sees its meetings | Company admins | You and company admins |
| Who gets its alerts | Company admins | You |

Company admins can sync, pause or disconnect your connection, but only you can put a new key in it.

#### How meetings are matched

CapHive reads meetings that have a summary: those of the last 90 days first, then new and changed ones about every 15 minutes. It compares the attendees' email addresses with your approved investor contacts and your investors' primary emails.

| Who was on the meeting | What happens |
|---|---|
| Contacts of one investor | A note is filed on that investor |
| Contacts of two or more investors | Waits under **To review**, with those investors suggested |
| Nobody known, but an address with an investor's own email domain | Waits under **To review**, with that investor suggested |
| Contacts of an investor the note's author can't open | Waits under **To review** |
| Only your own team, or nobody your firm knows | **Ignored**; its summary is not kept |

The note has the title, the summary, the meeting's date, the contact and a link to Granola, and is tagged `granola`. Its author is the meeting's owner in Granola, or the person who connected Granola when the owner has no login in your firm.

#### Reviewing meetings

Open **Stakeholders › [Granola Meetings](/integrations/granola/meetings)**, or the **Meetings** tab of the Granola connection.

- **To review:** click **File** when the suggestion is right, or **Choose…** to pick one or more investors. Each gets its own note. **Discard** drops the meeting for good.
- **Ignored:** after adding a missing contact, click **Re-match** on the meeting, or **Re-match all**.
- **Filed** and **Discarded** show what was done and by whom.

#### When Granola changes a meeting

A filed note follows its meeting in Granola until someone edits the note's text or date in CapHive. From then on it stays as it is. A note you delete doesn't come back.

Every connect, reconnect and disconnect is recorded in [Security Events](/security_events).

## A connection's page

Open a connection from the **Connections** tab (click the **Connected to** link, or **Actions → Open**). The page shows:

- **Cards:** **Health**, **Last success**, then a card that depends on the system (**Events subscribed** for messaging, **Next sync** for systems CapHive fetches from, **Documents copied** for storage, **Books arrive: By upload** for Tally) and **Activity entries**.
- **A banner** when something is wrong: needs reconnecting (with **Reconnect**), failing since a date, paused by someone, or not enabled for your firm.
- **The connection card:** **System**, **Connected to**, **Belongs to**, **Connected on**, **Connected by**, and an **Attributes** list (health, simulated or not, last success, failing since, paused, disconnected).
- **Buttons**, shown only when they apply: **Reconnect**, **Sync now**, **Send all figures**, **Resend all figures**, **Send test message**, **Rotate secret**, **Disconnect**, and **Actions** with **Pause** / **Resume** and **Back to Integrations**.
- **Tabs**, depending on the system: **Events**, **Capture**, **Matches**, **Review**, **Fields**, **Mapping**, **Reconcile**, **Storage**, **Instant sync**, and always **Activity**.

## Health: what each status means

| Health | What it means | What runs |
|---|---|---|
| **Connected** | Working. | Everything. |
| **Sync failing** | Nothing has worked for 24 hours since the first failure, usually because the other system is down or busy. CapHive keeps retrying, and the first success puts it back to **Connected** by itself. | Everything, still retrying. |
| **Needs reconnecting** | The other system refused CapHive's access: the sign-in was revoked or expired, the app was removed, or a webhook receiver answered 401, 403 or 410. Nothing recovers until someone reconnects. | Nothing. |
| **Paused** | A company admin paused it. | Nothing. Events that happen while paused are recorded in Activity as **Skipped** "Paused" and are not sent later. |
| **Disconnected** | Someone disconnected it. Its history is kept. | Nothing, ever. Connect again for a fresh connection. |
| **Not enabled** | CapHive has switched this system off for your firm. Its settings and history are kept. | Nothing. |

## Activity: the history of a connection

The **Activity** tab lists every exchange, newest first, 25 to a page (**Older** for more): event messages, test messages, syncs (scheduled, **Sync now** and instant), and messages saved from Slack. Each row shows the **Time**, **Event**, **Result** (**Delivered**, **Completed**, **Saved**, **Failed**, **Skipped**) and a plain-words **Detail**: counts read, written, skipped and failed for a sync, the reason for a failure or skip, and a **View import** link when a sync created a KPI import. For messaging systems, **Message** shows what was sent.

- Filter with **All results / Failed / Delivered / completed / Skipped**.
- **Retry** sends one failed event message again, as a new entry. **Retry all failed (n)** does it for every failed delivery of the last 7 days that hasn't gone through since (up to 100).
- **Replay events…** (messaging connections) sends every event of a date range again, at most 92 days and 500 events.
- Entries are history: they are never edited or deleted, and they are kept after you disconnect.

## Pause, resume, reconnect and disconnect

- **Pause** (Actions, on the row or the page) stops everything at once: no messages, no fetches. **Resume** sets it back to **Connected**.
- **Reconnect** appears when a connection is **Needs reconnecting** or **Sync failing**. You sign in again (a webhook or Teams address is checked again instead). The connection keeps its settings, events, matches and history. For some systems you must sign in to the same account; a different one is refused.
- **Disconnect** asks for confirmation, then CapHive asks the other system to revoke its access, deletes the access it stored and stops all syncing. Data already exchanged stays where it is, and the Activity history is kept. A disconnected connection can't be reconnected: connect again to start fresh.

## Alerts to company admins

Every active company admin of your firm gets an email and an in-app notification, once per change of state, never once per failure:

| When | Email subject |
|---|---|
| A connection moves to **Needs reconnecting** | Action required: reconnect <firm>'s <system> connection |
| A connection moves to **Sync failing** (24 hours without a success) | <firm>'s <system> connection is failing |
| A CRM fetch brings in won deals to review | <n> won opportunities (or deals) to review in <system> |
| Matched CRM accounts were deleted or merged in the CRM | <n> <system> accounts (or companies) to match again |
| A bank feed's consent ends within a week | Reconnect <connection> before <date> |
| A bank feed deposit already recorded as a payment is withdrawn by the bank | <bank> withdrew a deposit already recorded as payment #<n> — check it |

Each email has an **Open the connection** button. A connection that recovers by itself sends no email. **Ask to enable** emails CapHive support, not your admins.

## Simulated connections

A simulated connection runs the real connector against a copy of the other system inside CapHive: nothing is sent to or fetched from the real system. Use it to see how a system works before you have an account, or for demos. Company admins of firms with Integrations on open **Simulators** at the top of the Integrations page, or use **Try a simulated connection** on a card. Simulated connections are marked **Simulated** everywhere and have an **Open console** button.

---

## Frequently Asked Questions

### Navigation and getting there

**Where do I find Integrations in CapHive?**
Click the house icon at the top right to open the Company menu, then [**Integrations**](/integration_connections). The page opens on **Available systems**, the systems you can connect; your firm's connections are on the **Connections** tab. Only company admins see the menu item.

**Why don't I see Integrations in my Company menu?**
The item is shown only to company admins, and only when CapHive support has switched Integrations (or a market data feature) on for your firm. Ask a company admin to give you the role, or ask CapHive support to switch Integrations on for your firm.

**Why do I only see Built-in data feeds on the Integrations page?**
Your firm uses market data (FX rates, prices or derivatives) but doesn't have Integrations switched on. The page then shows only the market data feeds CapHive reads for you. Ask CapHive support to switch Integrations on to connect other systems.

**Where do I see my firm's connections?**
Open [**Integrations**](/integration_connections) and click the **Connections** tab. Each row shows the system, what it is connected to, who it belongs to (your firm, a fund or a portfolio company), its health and its last activity. Connections that need attention are listed first.

**How do I open one connection?**
On the **Connections** tab, click the name in **Connected to**, or use the row's **Actions → Open**. The connection's page has its health, details, buttons such as **Sync now** or **Send test message**, and tabs such as **Events** and **Activity**.

**Where can I read what an integration does before connecting it?**
On **Available systems**, click the system's name or the info icon next to it. Its About page explains what it does, which way data flows, who it belongs to, how it connects, how often it fetches, whether it is set up in your region, and lists your firm's connections of it.

**Why is there no Connect button on Xero, QuickBooks Online, Zoho Books or Tally?**
These connect a portfolio company's own books, so they are connected from the company's page (**Misc → Connect <system>**), or by sending the founder a connect link. Use **Portfolio companies** on the card to send links to many companies. See [Portfolio company accounting](portfolio_accounting_integrations_user_guide).

### Creating, updating and managing integrations

**How do I connect a system such as Slack or Salesforce?**
Open [**Integrations**](/integration_connections), find the system on **Available systems** and click **Connect**. Sign in on the other system's page and approve CapHive's access. You come back to the new connection's page; then finish its set-up, such as choosing events or matching records.

**How do I add a webhook or Microsoft Teams channel?**
On **Available systems**, click **Add endpoint** on Webhook or **Add channel** on Microsoft Teams. Give a name and the address, then save. These don't use a sign-in. See [Messaging integrations](messaging_integrations_user_guide).

**What does "Not enabled for your firm" mean, and how do I ask for it?**
CapHive switches each system on per firm. A system that is off is still listed, marked **Not enabled for your firm**. Click **Ask to enable**: CapHive support gets an email, and the card shows who asked and when. For a week after a request the card shows the request instead of the button.

**What does "Not set up in this region" mean?**
The system is built, but CapHive hasn't registered its app with that system for your region yet, so real connections can't be made. You can still try a simulated connection. Ask CapHive support when it will be available.

**How do I pause a connection?**
On the **Connections** tab use the row's **Actions → Pause**, or on the connection's page use **Actions → Pause**. Nothing is sent or fetched while it is paused. Use **Resume** in the same menu to start it again.

**How do I reconnect a connection that needs reconnecting?**
Open the connection and click **Reconnect** (in the red banner, the buttons row, or the row's **Actions**). Sign in to the other system again. The connection keeps its settings, events, matches and history, and goes back to **Connected**.

**How do I disconnect a system from CapHive?**
Open the connection and click **Disconnect**, or use the row's **Actions → Disconnect**, then confirm. CapHive asks the other system to revoke its access, deletes what it stored and stops syncing. The Activity history is kept.

**How do I fetch from a system now instead of waiting for the next sync?**
Open the connection and click **Sync now** (some systems label it differently). The sync is queued at once and its result appears at the top of the **Activity** tab. The button is shown for systems CapHive fetches from, when the connection is **Connected** or **Sync failing**.

**How do I send a failed message again?**
Open the connection's **Activity** tab and click **Retry** on the failed entry. It is sent again as a new entry at the top. **Retry all failed (n)** resends every failed delivery of the last 7 days that hasn't gone through since, up to 100.

**How do I see only the failures in a connection's Activity?**
On the connection's **Activity** tab, change the filter from **All results** to **Failed**. You can also show only **Delivered / completed** or **Skipped** entries.

**Are there bulk actions on the Integrations page?**
No. The Connections list has no Bulk Actions menu; each connection is managed from its row's **Actions** or its own page. The only many-at-once action is **Portfolio companies** on an accounting system's card, which sends connect links to many portfolio companies.

**How do I connect Granola for the whole firm?**
As a company admin, create a workspace API key in Granola (**Connect › Workspace API keys**). Then open [**Integrations**](/integration_connections), find **Granola**, click **Connect** and paste the key. CapHive checks it with Granola before saving anything.

**How do I connect my own Granola account?**
Open **My profile**, find the **Granola** card and click **Connect**, then paste an API key from your Granola (**Connect › API keys**). You don't need to be a company admin. Your private notes are then included in the notes CapHive files, so read **What colleagues can see** on that page first.

**How do I file a Granola meeting that is waiting for review?**
Open **Stakeholders › [Granola Meetings](/integrations/granola/meetings)**. Under **To review**, click **File** to accept the suggested investor, or **Choose…** to pick one or more investors. Each chosen investor gets its own note.

**How do I file a Granola meeting that was ignored?**
Add the attendee as a contact of the investor and have the contact approved. Then open **Granola Meetings › Ignored** and click **Re-match** on the meeting, or **Re-match all**. It is filed if one investor matches now.

### Why use integrations

**Why would I connect my own Granola when the firm already has?**
The workspace key reads only meetings shared with the workspace, and never your private notes. Your own key reads your meetings with your private notes. When both read the same meeting there is still one note, and your connection keeps it up to date.

**Why did a Granola meeting go to To review instead of being filed?**
CapHive files a meeting by itself only when its attendees point to one investor. It waits when they belong to several investors, when only the email domain matches, or when the note's author can't open that investor. The reason is shown on the meeting's row.

**Why connect CapHive to other systems?**
So your team doesn't copy data by hand: capital call and distribution alerts reach your chat channels, investor figures reach your CRM, portfolio companies' books arrive as KPIs, and fund documents are copied into your document storage. Each connection shows whether it works and what it did.

**Why does each connection keep an Activity history?**
So you can check what was sent or fetched, when, and why something failed or was skipped, without asking CapHive support. The history is kept after you disconnect, so you can still answer "did that alert go out?" later.

**Why would I use a simulated connection?**
To see how a system behaves before your firm has an account with it, to train staff, or for a demo. A simulated connection uses a copy of the system inside CapHive and never contacts the real one.

**Why are some systems connected per fund or per portfolio company rather than for the firm?**
Because the data belongs to them: each portfolio company has its own books, and a fund can keep its own Xero. The connection's **Belongs to** shows which. Chat tools, CRMs and document storage belong to the firm.

### What happens when I …

**What happens when I connect a system?**
CapHive stores the access the other system granted, encrypted, and creates a **Connected** connection named after the account or channel. The connect is recorded in [Security Events](/security_events) with your name. Nothing is sent until you set the connection up, such as choosing its events.

**What happens when I pause a connection?**
It stops at once: no messages and no fetches. Events that happen while it is paused appear in Activity as **Skipped** "Paused" and are not sent when you resume. The page shows who paused it and when.

**What happens when I resume a connection?**
It goes back to **Connected**, its failure clock is cleared and it carries on from now. Events skipped while it was paused are not sent; use **Replay events…** on the **Activity** tab to send a date range again.

**What happens when I disconnect a connection?**
CapHive asks the other system to revoke its access (if that fails, it disconnects anyway), deletes the stored access and stops all syncing. Data already exchanged stays where it is and the Activity history is kept. The disconnect is recorded in Security Events.

**Can I undo a disconnect?**
No. A disconnected connection can't be reconnected. Connect the system again from **Available systems**; that creates a new connection, so you set up its events, matches or mappings again. The old connection stays in the list with its history.

**What happens when a connection keeps failing?**
CapHive retries each message for about half an hour. If nothing succeeds for 24 hours after the first failure, the connection moves to **Sync failing** and every company admin gets one email. CapHive keeps retrying, and the first success puts it back to **Connected** without another email.

**What happens when the other system refuses CapHive's access?**
The connection moves to **Needs reconnecting** at once, nothing more is sent or fetched, and every company admin gets one email: "Action required: reconnect <firm>'s <system> connection". Click **Reconnect** and sign in again to resume.

**Who gets the integration alert emails?**
Every active company admin of your firm, by email and in-app notification. For a person's own Granola connection, only that person. Each alert is sent once per change of state, such as moving to **Needs reconnecting**, not once per failure. A connection that recovers by itself sends nothing.

**How often does CapHive fetch from a connected system?**
CRMs (Salesforce, HubSpot, Dynamics 365) and document storage run every hour; accounting systems (Xero, QuickBooks Online, Zoho Books, Xero · fund books) once a day; a Plaid bank feed every 6 hours and whenever Plaid reports new transactions; Granola about every 15 minutes. Fetches run only while the connection is **Connected** or **Sync failing**, and the **Next sync** card shows when the next is due. Tally's books arrive by upload.

**What happens when CapHive switches a system off for my firm?**
Its connections show **Not enabled** and nothing is sent or fetched, but their settings and history are kept. When the system is switched back on, they carry on. You can use **Ask to enable** from the connection's banner.

**What happens when a meeting changes in Granola after it was filed?**
The note in CapHive is updated at the next sync, unless someone edited its text or date in CapHive. An edited note is never overwritten, and a deleted note is never created again.

**Does CapHive change anything in Granola?**
No. CapHive only reads from Granola. Editing or deleting a note in CapHive changes nothing there, and disconnecting only erases the key in CapHive; revoke the key in Granola yourself.

**What happens to imported notes when Granola is disconnected?**
They stay on the investors, and so does the Activity history. If the firm has another Granola connection that can read the same meetings, it takes them over at its next sync. Meetings held by no working connection can't be filed or re-matched.

**What happens when someone with their own Granola connection leaves the firm?**
CapHive stops reading it as soon as their login is switched off; Activity shows **Skipped**. Their notes stay. A company admin should open the connection and click **Disconnect**, which erases the key.

### Troubleshooting and edge cases

**Why is a Granola meeting missing from CapHive?**
Check that it has a summary in Granola, was created in the 90 days before you connected or later, and can be read by the connected key. Then look under **Ignored** on [**Granola Meetings**](/integrations/granola/meetings): nobody on it was a known contact. A new meeting can take about 20 minutes to arrive; **Sync now** reads at once.

**Why didn't my note change when the summary changed in Granola?**
Someone edited the note's text or date in CapHive, so it is kept as it is, or its contact is no longer a contact of that investor. A note with a partner's private notes is updated only by that partner's own connection.

**Why don't I see the Granola card on My profile?**
Granola must be switched on for your firm, and you must be working in your own firm, not as an investor or as an advisor visiting another firm. It is also hidden while CapHive support is signed in as you.

**Why can't I connect while CapHive support is signed in as me?**
A connection is a lasting grant to another system, so CapHive only lets you make it in your own session. You see "Connections can't be made while CapHive support is signed in as you." Support can look at connections and pause or disconnect them, but you connect and reconnect yourself.

**Why is the Sync now or Send test message button missing?**
They are shown only for systems that support them, and only when the connection is **Connected** or **Sync failing** and the system is enabled for your firm. A paused, disconnected or needs-reconnecting connection doesn't show them: resume or reconnect it first.

**Why is the Reconnect button missing?**
**Reconnect** appears only when a connection is **Needs reconnecting** or **Sync failing**, and not while CapHive support is signed in as you. A disconnected connection can't be reconnected: connect the system again from **Available systems**.

**I clicked Sync now but nothing changed. What happened?**
The sync runs in the background. Open the **Activity** tab: the top entry shows **Completed** with counts read, written, skipped and failed, or **Failed** with a reason. If a sync was already running, the new one is **Skipped** with "Already running"; wait for the first to finish.

**Why does Reconnect say the sign-in is for a different account?**
Some systems must be reconnected to the same account, organisation or portal they were first connected to, so a reconnect can't quietly switch your data to another one. Sign in to the account named in the message, or connect the other account as a new connection.

**Why does a connection say "Not enabled" when it worked before?**
CapHive has switched that system off for your firm. Nothing is sent or fetched, but the settings and history are kept. Use **Ask to enable** on the banner, or contact CapHive support.

**Why can't I retry a failed entry?**
**Retry** is offered only on failed event messages, only while the connection can deliver, and only when a later entry for the same event hasn't already gone through. Failed syncs aren't retried this way: use **Sync now** instead.

**What does "Simulated" next to a connection mean?**
It was created by a CapHive simulator: nothing is sent to or fetched from the real system. Simulated connections are for trying a system out and for demos. Disconnect it when you no longer need it.

---

## Related Guides

- [Messaging integrations](messaging_integrations_user_guide): Slack, Microsoft Teams and webhook alerts, and saving Slack messages into CapHive.
- [CRM integrations](crm_integrations_user_guide): Salesforce, HubSpot and Dynamics 365 figures, matches and won deals.
- [Portfolio company accounting](portfolio_accounting_integrations_user_guide): Xero, QuickBooks Online, Zoho Books and Tally books as KPIs.
- [Xero · fund books](fund_books_xero_user_guide): a fund's own Xero ledger.
- [Remittance Reconciliation](../agents/remittance_reconciliation_agent_user_guide): the Plaid bank feed that matches a US fund's deposits to its capital calls.
- [Document storage](document_storage_integrations_user_guide): copying documents to SharePoint / OneDrive, Google Drive or Box.
- [Market Data](../market_data_user_guide): the built-in data feeds listed on the Integrations page.
- [Security Events](../security_events_user_guide): where connects, disconnects and other grants are recorded.
- [User Role Management](../user_role_management_user_guide): giving someone the company admin role.
