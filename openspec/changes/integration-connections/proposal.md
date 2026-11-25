# Integration Connections: Proposal

> **Audience:** Business team, product, QA, support. Non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)**: every action, in order, from start to the outcome, shown for each kind of system.

> **Planning phase: no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- **Our prospects already run CRMs (Salesforce, Microsoft Dynamics 365, HubSpot), accounting
  systems (Xero, QuickBooks) and team chat (Slack, Teams).** They ask whether CapHive connects
  to them. We have no connector we can show today.
- **Every system needs the same plumbing.** That means connecting, storing access safely,
  noticing when access breaks, keeping a history, and not creating duplicates. Zoho Sign
  already has its own copy, and the Xero and Granola proposals each design another.
- **We need demo connectors soon, and they must not be throw-away.** This change builds that
  plumbing **once**, for every kind of system: those we *send* to, those we *fetch* from, and
  those we do both with. It then proves it with Slack, the smallest real connector.
- Background: [Integration roadmap](../../../docs/modules/integrations/integration_roadmap.md)
  and the [systems catalogue](../../../docs/modules/integrations/third_party_systems_catalogue.md).

```mermaid
flowchart LR
    subgraph TODAY["Today: one copy per system"]
        Z["Zoho Sign<br/>own plumbing"]
        G["Granola (proposed)<br/>own plumbing"]
        X["Xero (proposed)<br/>own plumbing"]
    end
    subgraph AFTER["After: one foundation, many connectors"]
        F["Integrations foundation<br/>connect · health · history ·<br/>events · matched records"]
        F --- S["Slack<br/>(this change)"]
        F --- SF["Salesforce"]
        F --- D["Dynamics 365"]
        F --- H["HubSpot"]
        F --- XE["Xero"]
    end
```

## What Changes

- A new **Integrations** page under the firm's settings lists every system CapHive can connect
  to and every connection the firm has made, of any kind.
- A company admin **connects** a system by signing in to it on that system's own page.
  CapHive never sees a password. Each connection can then be **paused**, **resumed**,
  **reconnected** or **disconnected** the same way, whatever the system.
- Each connection shows its **health** (Connected, Sync failing, Needs reconnecting, Paused)
  and an **activity history** of every exchange: what was sent or fetched, when, and whether
  it worked.
- When a connection breaks, the firm's admins get **one alert**, not one per failure.
- CapHive starts announcing **business events** (capital call approved, an investor's payment
  received in full, distribution approved). A connection subscribes to the ones it needs.
- Connections that **fetch** data run on a **schedule**, one run at a time, with retries.
- CapHive remembers **matched records** (its investor Rhea Family Trust is Account 001Ax… in
  Salesforce), so connectors update instead of duplicating, and never re-import what CapHive
  itself wrote.
- **Built-in data feeds appear on the same page.** CapHive's market data feeds (ECB FX rates;
  NSE, BSE and AMFI prices; NSE F&O; NSE corporate actions) are listed with their latest run, so
  everything CapHive exchanges with the outside world is in one place. They keep working exactly
  as today: no sign-in, same settings page, same alerts.
- **Built in this change:** the foundation above, plus the **Slack** connector. Salesforce,
  Dynamics 365, HubSpot and Xero connectors are each a follow-up change that adds only what
  is special about that system. This proposal shows, for every action, how each of them will
  use the same foundation, so the foundation is designed for all of them and not just Slack.
- No change to existing screens or flows other than the new settings entry. Zoho Sign is unchanged.

### Key concepts

```mermaid
flowchart TB
    SYS["System<br/>Slack, Salesforce,<br/>Dynamics, HubSpot, Xero"] -->|"a firm signs in to it"| C["Connection<br/>firm ↔ one account<br/>in that system"]
    C -->|"has a"| H["Health"]
    E["Business event<br/>call approved,<br/>payment received…"] -->|"subscribed by"| C
    SCH["Scheduled fetch<br/>every hour / night"] -->|"runs for"| C
    C -->|"every exchange<br/>is an"| R["Activity entry"]
    C -->|"remembers"| L["Matched record<br/>CapHive ↔ its twin"]
```

| Concept | What it means for you | Slack example | Salesforce / CRM example | Xero example |
|---|---|---|---|---|
| **System** | Another product CapHive can connect to | Slack | Salesforce, Dynamics 365, HubSpot | Xero |
| **Direction** | Whether CapHive *sends*, *fetches*, or both | Sends | Both | Fetches |
| **Connection** | Your firm's signed-in link to one account there | Workspace "Alpha Capital", channel #fund-ops | Org "Alpha Capital" (alpha.my.salesforce.com) | Organisation "Alpha Growth Fund I Ltd" |
| **Belongs to** | Which part of CapHive the connection is for | The firm | The firm | One fund (its books) or one portfolio company (its KPIs) |
| **Business event** | Something in CapHive another system may want to know | Post "call approved" | Update each LP's called and unfunded figures | Not used (Xero only fetches) |
| **Scheduled fetch** | CapHive asking the system for news on a timer | Not used | Every hour: opportunities won since last time | Every night: last two periods' P&L |
| **Matched record** | CapHive remembering which record over there is which here | Not used | Rhea Family Trust ↔ Account 001Ax… | Xero account "400 Audit fees" ↔ entry type "Audit fees" |
| **Health** | Whether the connection works right now | Connected | Connected | Needs reconnecting |
| **Built-in data feed** | A public source CapHive reads on a schedule, with no sign-in | — | — | ECB · FX rates: "Healthy · last run Nov 19, 2026 · 14 rates" |
| **Activity entry** | One line of history | "Posted 'Call approved' · Delivered" | "Updated 20 LP accounts · Completed" | "Fetched Q3 P&L: 12 lines · Completed" |

#### Health: what each state means

- **What:** the one word that tells you whether to worry.
- **Why:** a broken connection otherwise looks exactly like "nothing happened".

| Health | What it means | Slack example | Salesforce / CRM example | Xero example | What you do |
|---|---|---|---|---|---|
| Connected | Working | | | | Nothing |
| Sync failing | Failing for over 24 hours for temporary reasons | Slack outage | Org hit its daily API limit for two days | Xero maintenance | Usually nothing; CapHive keeps retrying |
| Needs reconnecting | The system refused CapHive's access | App removed from the workspace | Salesforce admin revoked the connected app, or the connecting user was deactivated | Access unused for 60 days, or the organisation disconnected CapHive | Click **Reconnect** and sign in again |
| Paused | An admin paused it | | | | Click **Resume** |
| Disconnected | Removed; CapHive deleted its stored access | | | | Connect again to start fresh |

#### Business events

| Event | When it fires | Slack does | Salesforce / Dynamics / HubSpot will do | Xero |
|---|---|---|---|---|
| Capital call approved | A capital call is approved | Posts "Capital call **Q3 2026 Drawdown** approved for **Alpha Growth Fund I**: INR 25,00,00,000 due on Dec 15, 2026." | Updates every LP on the call: called to date, unfunded | — |
| Investor payment received in full | A remittance becomes Paid | Posts "…14 of 20 investors paid." (no investor named) | Updates that LP's paid-to-date on their Account | — |
| Distribution approved | A distribution is approved | Posts "Distribution **Q3 2026 Income** approved…" | Updates each LP's distributed-to-date | — |

- An event fires **once** per change. Editing an already-approved call does not fire again.
- **Investor data goes only where it belongs.** The event itself carries no investor names or
  amounts. A CRM connector looks up the investor figures itself, and only the fields that
  connector is declared to send.
- **Slack: investor details are the firm's choice.** By default Slack messages name only the
  fund and the call. A company admin can switch on **Include investor names and amounts** for
  one connection, after confirming a warning. The "payment received" message then names the
  investor and the amount paid.

#### Include investor names and amounts (Slack, per connection)

- **What:** a per-connection setting that adds the investor's name and amount to the "payment
  received in full" message.
- **Why it's off by default:**
  - Everyone in the channel sees it, including guests and members of shared channels, and
    CapHive's access rules don't apply there.
  - Messages stay in Slack after CapHive is disconnected.
  - LP agreements usually promise confidentiality. Copying LP data into a new system should be
    the firm's informed choice.

| Setting | "Payment received in full" message |
|---|---|
| Off (default) | "A payment was received in full on **Q3 2026 Drawdown** (Alpha Growth Fund I): 14 of 20 investors paid." |
| On | "**Rhea Family Trust** paid INR 1,25,00,000 in full on **Q3 2026 Drawdown** (Alpha Growth Fund I): 14 of 20 investors paid." |

- **What it does NOT change:** "Capital call approved" and "Distribution approved" stay
  fund-level either way, because listing every LP would make the message unreadable. Nothing is
  re-sent for past events when the setting changes.
- **Rules:**
  - Company admins only, and not while CapHive support is signed in as them.
  - Switching it on asks for confirmation: "Everyone in #fund-ops will see investor names and
    amounts, including guests and shared-channel members. Messages stay in Slack after you
    disconnect. Include them?"
  - Switching it on or off is recorded on Security Events, and the connection page shows
    "Investor names and amounts: On, switched on by Meera Shah on 20/11/2026".
  - It applies from the next message.

### Flow Diagram

**Keeping the CRM up to date when an LP pays** (Salesforce connector, follow-up)

```mermaid
flowchart LR
    A["Raj records Rhea's<br/>payment in CapHive"] --> B["IR team retypes paid-to-date<br/>into Salesforce"]
    B --> C["CRM is current<br/>(if someone remembered)"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B manual
```

```mermaid
flowchart LR
    A["Raj records Rhea's<br/>payment in CapHive"] --> B["CapHive updates Rhea's<br/>Account in Salesforce"]
    B --> C["CRM is current"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B new
```

**A new LP commits** (Salesforce / Dynamics / HubSpot connector, follow-up)

```mermaid
flowchart LR
    A["Opportunity marked<br/>Closed Won in the CRM"] --> B["Ops retypes the investor<br/>and commitment into CapHive"]
    B --> C["Investor in CapHive"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B manual
```

```mermaid
flowchart LR
    A["Opportunity marked<br/>Closed Won in the CRM"] --> B["Hourly fetch creates a<br/>draft investor and commitment"]
    B --> D{"Ops reviews<br/>the draft"}
    D -- "approve" --> C["Investor in CapHive"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B new
```

**The team hears about approvals and payments** (Slack, this change)

```mermaid
flowchart LR
    A["Call approved /<br/>LP pays"] --> B["Someone posts in<br/>team chat by hand"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B manual
```

```mermaid
flowchart LR
    A["Call approved /<br/>LP pays"] --> B["CapHive posts<br/>to #fund-ops"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B new
```

---

## Workflow Journey

The journey is the same for every system. Only the details differ, and each table shows them
side by side. **Built now** marks what this change delivers. Other columns show how the
follow-up connectors use the same steps.

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Priya | CapHive support | Switches Integrations on for Alpha Capital |
| Meera | Company admin at Alpha Capital | Connects systems, chooses what flows, fixes broken connections |
| Asha | Head of IR at Alpha, works in Salesforce | Sees LP figures appear in Salesforce; marks opportunities won |
| Raj | Fund ops employee | Approves calls, records payments, reviews drafts, as today |
| The other system's admin | Alpha's Slack / Salesforce / Microsoft / Xero admin | Approves CapHive on their side if their system asks |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Alpha uses CapHive and<br/>Slack / Salesforce / Xero"]
    end
    subgraph PA["Part A: once per system (setup)"]
        A1["A1 Priya switches on<br/>Integrations"] --> A2["A2 Meera opens<br/>Settings › Integrations"]
        A2 --> A3["A3 Meera clicks Connect<br/>on a system"]
        A3 --> A4{"A4 Signs in on that<br/>system and allows?"}
        A4 -- "cancels" --> A2
        A4 -- "allows" --> A5["A5 Connected"]
        A5 --> A6["A6 Chooses what flows:<br/>events, field and<br/>account mapping"]
        A6 --> A7["A7 Checks it works:<br/>test message or<br/>first fetch"]
    end
    subgraph PB["Part B: every time"]
        B1["B1 Something happens<br/>in CapHive"] --> B2["B2 CapHive sends it<br/>to subscribed systems"]
        B3["B3 Scheduled fetch<br/>runs"] --> B4["B4 New data arrives<br/>as drafts for review"]
        B2 --> B5["B5 Activity history<br/>shows each exchange"]
        B4 --> B5
    end
    subgraph PC["Part C: if something changes later"]
        C1["C1 The system refuses<br/>CapHive's access"] --> C2["C2 Needs reconnecting,<br/>one alert"]
        C2 --> C3["C3 Meera clicks Reconnect"]
        C3 --> A4
        C4["C4 Meera pauses<br/>or disconnects"]
    end
    P0 --> A1
    A7 --> B1
    A7 --> B3
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2,A3,A4,A5,A6,A7 once
    class B1,B2,B3,B4,B5 every
    class C1,C2,C3,C4 later
```

### Before you start

| Needed | Why | Slack (built now) | Salesforce | Dynamics 365 | Xero |
|---|---|---|---|---|---|
| Integrations switched on for the firm | Off by default | CapHive support | same | same | same |
| A CapHive company admin | Only admins connect systems | Meera | same | same | same |
| Permission on the other side | That system decides who may approve apps | May install apps in the workspace | Salesforce admin, or a user allowed to approve connected apps | Microsoft admin consent for the firm's tenant (often IT) | Adviser or Standard user on the Xero organisation |
| CapHive registered with that system | The system must know CapHive | Slack app per region | Salesforce connected app per region | Microsoft Entra app per region | Xero app per region (25-organisation cap until certified) |

### Part A: once per system (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Priya | Admin console › Entities › Alpha Capital | Ticks **Integrations** | Turns the feature on | Settings › Integrations appears for Alpha's admins |
| A2 | Meera | Settings › **Integrations** | Opens the page | Lists available systems and existing connections | System cards: Slack **Connect**; Salesforce, Dynamics 365, HubSpot, Xero "Coming soon" until their connectors ship |
| A3 | Meera | System card › **Connect** | Clicks | Sends her to that system's sign-in page with a one-time link valid for 10 minutes | See the A3 detail table below |
| A4 | Meera | The other system | Signs in and allows CapHive | The system sends her back to CapHive; CapHive checks the link is hers and fresh, and saves only the access granted | |
| A5 | Meera | Settings › Integrations | (arrives back) | Creates the connection (Connected); records a security event | "<System> connected to <account>", e.g. "Slack connected to #fund-ops" |
| A6 | Meera | Connection page | Chooses what flows | Saves the choices | See the A6 detail table below |
| A7 | Meera | Connection page | Checks it works | Runs one exchange and logs it | See the A7 detail table below |

**A3–A4: signing in, per system**

| | Slack (built now) | Salesforce | Dynamics 365 | HubSpot | Xero |
|---|---|---|---|---|---|
| Before sign-in | — | Choose Production or Sandbox | Type the environment address, e.g. `alpha.crm4.dynamics.com` | — | Choose which fund or portfolio company this is for |
| On the system's page | Pick the channel, Allow | Log in, Allow | Microsoft login; an IT admin may need to approve for the firm | Pick the HubSpot account, Connect app | Log in, pick the organisation |
| Connection is named | "Slack · #fund-ops" | "Salesforce · Alpha Capital" | "Dynamics · alpha.crm4" | "HubSpot · Alpha Capital" | "Xero · Alpha Growth Fund I Ltd" |
| Belongs to | Firm | Firm | Firm | Firm | Fund, or a portfolio company |

**A6: choosing what flows, per system**

| | Slack (built now) | Salesforce / Dynamics / HubSpot | Xero |
|---|---|---|---|
| Events tab | Tick which events to post; optional **Include investor names and amounts** (off by default, with a warning) | Tick which events update LP figures | — |
| Mapping | — | Which CRM field holds each CapHive figure (committed, called, paid, unfunded, distributed, KYC status); which CRM stage means "won" | Map each Xero account to a CapHive entry type, or Ignore |
| Who owns what | — | Contact details owned by the CRM **or** CapHive, never both | — |

**A7: checking it works, per system**

| | Slack (built now) | Salesforce / Dynamics / HubSpot | Xero |
|---|---|---|---|
| Button | **Send test message** | **Sync now** | **Sync now** |
| What happens | Posts "CapHive is connected to this channel." | Fetches won opportunities since go-live; pushes current LP figures for matched investors | Fetches the last two periods |
| What you see | "Test message sent" | "Sync started", then an Activity line "Completed: read 4, wrote 4" | Activity "Completed: 12 lines, 2 unmapped" |

### Part B: every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Raj | Capital call › **Approve** | Approves "Q3 2026 Drawdown" as today | Announces "Capital call approved" once, after the approval is saved | Nothing new in CapHive |
| B2 | (CapHive) | background, normally within a minute | | Sends it to each subscribed, healthy connection | See the B2 detail table below |
| B3 | (CapHive) | background, on each connection's timer | | Fetches what's new from systems that fetch | |
| B4 | Raj | Investors / KPIs, as today | Reviews drafts | New records arrive through CapHive's normal import checks, as drafts or unapproved | See the B4 detail table below |
| B5 | Meera | Connection › **Activity** | Opens | | One line per exchange: time, what, result |

**B2: when an event happens, per system**

| Event | Slack (built now) | Salesforce / Dynamics / HubSpot | Xero |
|---|---|---|---|
| Capital call approved | Message in #fund-ops | 20 LP Accounts updated: called to date, unfunded | — |
| Rhea's payment received in full | Default: "…14 of 20 investors paid."<br>With investor details on: "**Rhea Family Trust** paid INR 1,25,00,000 in full on …: 14 of 20 investors paid." | Rhea's Account: paid to date INR 1,25,00,000 | — |
| Distribution approved | Message in #fund-ops | Each LP's distributed to date updated | — |

**B3–B4: scheduled fetch, per system**

| | Slack (built now) | Salesforce / Dynamics / HubSpot | Xero |
|---|---|---|---|
| How often | — | Hourly | Nightly |
| What is fetched | — | Opportunities won since the last fetch | P&L and balance sheet for the two most recent periods |
| Lands in CapHive as | — | Draft investor + draft commitment, for Raj to review | Fund: fund-level account entries. Portco: KPIs waiting for approval |
| Duplicates prevented by | — | Matched records: an Account already linked updates the same investor | Matched accounts: a corrected figure updates the same entry |
| CapHive's own updates | — | Never fetched back as new | Journals CapHive posted (later phase) never fetched back |

### What you see

```
Settings › Integrations                                                       ⓘ
[ 4 connections ] [ 3 connected ] [ 1 needs attention ]
┌────────────┬───────────────────────────┬──────────────┬─────────────────────┬───────────┐
│ System     │ Connected to              │ Belongs to   │ Health              │           │
├────────────┼───────────────────────────┼──────────────┼─────────────────────┼───────────┤
│ Slack      │ #fund-ops · Alpha Capital │ Alpha Capital│ ● Connected         │ Actions ▾ │
│ Salesforce │ Alpha Capital (prod)      │ Alpha Capital│ ● Connected         │ Actions ▾ │
│ Xero       │ Alpha Growth Fund I Ltd   │ AGF I        │ ● Needs reconnecting│ Actions ▾ │
│ Xero       │ Nimbus Robotics Pvt Ltd   │ Nimbus (co.) │ ● Connected         │ Actions ▾ │
└────────────┴───────────────────────────┴──────────────┴─────────────────────┴───────────┘
(Salesforce and Xero rows appear once their connectors ship; this change ships Slack.)

Built-in data feeds                                                      ⓘ
┌──────────────────────────┬──────────────┬───────────┬──────────────────────────┬──────────┐
│ Feed                     │ Schedule     │ Last run  │ Status                   │          │
├──────────────────────────┼──────────────┼───────────┼──────────────────────────┼──────────┤
│ ECB · FX rates           │ Weekdays     │ 19/11/2026│ ● Healthy · 14 loaded    │ Settings │
│ NSE · Prices             │ Weekdays     │ 19/11/2026│ ● Partial · 2 missing    │ Settings │
│ AMFI · Prices            │ Weekdays     │ —         │ ○ Not run yet            │ Settings │
│ NSE · Corporate actions  │ Weekdays     │ 19/11/2026│ ● Healthy                │ Settings │
└──────────────────────────┴──────────────┴───────────┴──────────────────────────┴──────────┘

Salesforce · Alpha Capital (prod)            ● Connected        [Sync now] [Actions ▾]
 ( Events )  ( Mapping )  ( Activity )
 20/11/2026 10:42  Investor payment received  Completed  1 account updated
 20/11/2026 10:15  Capital call approved      Completed  20 accounts updated
 20/11/2026 10:00  Scheduled fetch            Completed  read 2, wrote 2 (2 drafts)
```

- "20 accounts updated" = one Account per remittance on the call that has a matched record (20 of 20).
- "14 of 20 investors paid" (Slack) = remittances with status Paid (14) ÷ all remittances on the call (20).

### What goes wrong

| What breaks | Slack (built now) | Salesforce / CRM | Xero | What everyone sees | Fix |
|---|---|---|---|---|---|
| Access removed | App removed in Slack | Connected app revoked, or the connecting user deactivated | Organisation disconnected CapHive, or 60 days unused | Next exchange refused → **Needs reconnecting**; one alert to company admins; Activity "Failed: <System> refused CapHive's access" | Meera clicks **Reconnect**, signs in; settings, mappings and history are kept |
| Temporary outage | Slack down | Daily API limit reached | Xero maintenance | Retried for about 30 minutes per exchange; after 24 hours without success → **Sync failing** and one alert | Usually none; recovers by itself |
| Data problem | — | An opportunity has no investor name | A new Xero account is not mapped | Activity "Completed: 1 skipped" with the reason; nothing guessed | Fix in the CRM, or map the account |

- Events that happened while a connection was broken are **not** re-sent to chat (no burst of
  stale messages). CRM connectors resend *current figures* on their next sync instead, so the
  CRM catches up.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Switch on Integrations | CapHive support | Once per firm |
| 2 | Connect a system | Company admin (+ that system's admin if it asks) | Once per system / account |
| 3 | Choose events and mappings | Company admin | Once, change any time |
| 4 | Review drafts from fetches | Fund ops | As they arrive (CRM, Xero) |
| 5 | Reconnect when alerted | Company admin | Only when access is removed |

---

## User Stories

### US-1: See what can be connected

**As a** company admin, **I want** one place listing every system CapHive connects to and my
firm's connections, **so that** I know what's possible and what's working.

**Acceptance criteria:**
- Settings › **Integrations** is visible only to company admins of firms with Integrations on.
- A card per system. Systems whose connector is built and configured in this region show
  **Connect**; others show "Coming soon".
- The table shows System, Connected to, Belongs to, Health and Actions for **every** kind of connection.
- With no connections: "No connections yet. Connect a system below to get started."

### US-2: Connect any system by signing in to it

**As a** company admin, **I want** to connect Slack, Salesforce, Dynamics or Xero by signing in to
that system, **so that** I never give CapHive a password.

**Acceptance criteria:**
- **Connect** sends me to the system's own page. On return I see "<System> connected to <account>".
- Systems that need something first (Dynamics: environment address; Xero: which fund or
  company) ask for it before sending me away.
- Cancelling there → "Connection cancelled. Nothing was saved."
- A return after 10 minutes, or one I didn't start → "That connection link has expired or isn't
  yours. Please click Connect again."
- The system rejects the sign-in → "<System> didn't accept the sign-in. Please click Connect again."
- A firm can have several connections to one system (two Slack channels; one Xero per fund).

### US-3: Choose what flows

**As a** company admin, **I want** to choose, per connection, which events it receives and (for
CRMs and accounting) how fields and accounts map, **so that** each system gets what it needs.

**Acceptance criteria:**
- The Events tab lists the events the connector supports, each with a toggle, all off at first.
- **Save** → "Events saved".
- Mapping tabs come with the connectors that need them (Salesforce, Dynamics, HubSpot: fields;
  Xero: accounts). Slack has no mapping.

### US-4: Systems are told when something happens

**As a** fund team member, **I want** subscribed systems updated when a call is approved, a
payment is received in full, or a distribution is approved, **so that** nobody retypes it.

**Acceptance criteria:**
- Each event is sent once, normally within a minute, to every healthy subscribed connection.
- Slack (built now): one message with an "Open in CapHive" link. Investor names and amounts
  appear only on connections where an admin switched them on (US-9).
- CRM connectors (follow-up): the affected LPs' figures updated on their matched records.
- Paused, Needs reconnecting and Disconnected connections receive nothing.

### US-5: New data is fetched on a schedule, safely

**As a** fund team member, **I want** new LPs won in the CRM, and figures from Xero, to arrive in
CapHive for review, **so that** I stop retyping them.

**Acceptance criteria:**
- Each fetching connection runs on its own timer, one run at a time.
- **Sync now** runs it immediately; if a run is already going, the new one is skipped with "Already running".
- New records arrive through CapHive's normal import checks, as drafts or unapproved.
- A record already matched is updated, not duplicated. Records CapHive itself wrote are never imported back.
- This change builds the scheduling and matching; the CRM and Xero connectors use them.

### US-6: Know when a connection breaks

**As a** company admin, **I want** one alert when any connection breaks, **so that** silence never
hides a problem.

**Acceptance criteria:**
- Needs reconnecting → one email and bell alert to every active company admin: "<Firm>'s <System> connection needs to be reconnected".
- Sync failing (24 hours of failures) → one alert: "<Firm>'s <System> connection has been failing since <date>".
- Returning to Connected sends nothing.

### US-7: Reconnect, pause, resume, disconnect

**As a** company admin, **I want** to fix or stop any connection the same way, **so that** I stay in control.

**Acceptance criteria:**
- **Reconnect** (when Needs reconnecting or Sync failing) repeats sign-in and keeps events, mappings, matched records and history.
- **Pause** stops all sending and fetching immediately; **Resume** restarts.
- **Disconnect** asks "Disconnect <System> (<account>)? CapHive will delete its access and stop
  all syncing. The activity history is kept." On confirm, CapHive asks the system to revoke its
  access where it can and deletes the stored access. Data already exchanged stays where it is
  (records in CapHive stay; figures written into the CRM stay there).

### US-8: See the activity history

**As a** company admin, **I want** to see each exchange with each system, **so that** I can answer "did that go?".

**Acceptance criteria:**
- Newest first, 25 per page: Time, What (event, test message or scheduled fetch), Result (Queued, Delivered or Completed, Failed, Skipped), Detail.
- Fetches show counts: read, written, skipped, failed.
- A Failed row shows the reason in plain words. History is kept after Disconnect.

### US-9: Choose whether Slack shows investor names and amounts

**As a** company admin, **I want** to decide per Slack connection whether payment messages name
the investor and amount, **so that** a private ops channel gets useful detail while wider
channels stay confidential.

**Acceptance criteria:**
- The Events tab has **Include investor names and amounts**, off for every new connection.
- Switching it on shows the confirmation text (see Behavior Rules). Cancel leaves it off.
- When on, the "payment received in full" message names the investor and the amount; the other two messages are unchanged.
- The page shows who switched it on and when; Security Events records each change.
- Refused while CapHive support is signed in as the admin.
- Switching it off returns messages to the default from the next one.

### US-10: See built-in data feeds alongside connections

**As a** company admin, **I want** the market data feeds my firm uses listed on the Integrations
page with their latest status, **so that** every outside source CapHive depends on is visible in one place.

**Acceptance criteria:**
- A **Built-in data feeds** section lists one row per feed the firm has switched on in Market
  Data settings: FX rates per FX provider; prices per price provider (NSE, BSE, AMFI); NSE F&O
  (when derivatives are on); NSE corporate actions (when NSE prices are on).
- Each row shows the feed, its schedule, the latest run date, a status (Healthy, Partial, No
  data, Failed, Running, or Not run yet), and loaded or missing counts.
- **Settings** opens the existing Market Data settings page. Nothing about the feeds is changed from this page.
- Feeds with a Partial, No data or Failed latest run count towards "need attention".
- A firm using market data without Integrations switched on still sees the page, with only this section.
- Feeds have no Connect, Pause or Disconnect actions. They are controlled from Market Data settings as today.

### US-11: Support switches the feature on, and cannot connect on a client's behalf

**Acceptance criteria:**
- The flag is in the admin console, off by default.
- While support is signed in as a client user, **Connect** and **Reconnect** are refused with
  "Connections can't be made while CapHive support is signed in as you." Viewing, pausing and
  disconnecting are allowed.

---

## UI Behavior

### Settings › Integrations (index)

See the mockup in [What you see](#what-you-see).

**Behavior notes:**
- Title ⓘ: "Connect CapHive to the other systems your firm uses. Each connection shows whether
  it's working and what it has sent or fetched."
- Stats: connections, connected, need attention (Needs reconnecting + Sync failing).
- Row Actions: Open, Pause / Resume, Reconnect (only when Needs reconnecting), Disconnect.
  Each updates the row in place.
- Badges: Connected green, Sync failing amber, Needs reconnecting red, Paused grey, Disconnected grey outline.

### Connection page

The tabs and buttons come from what the connector can do. The page is the same for every system.

| Connector can… | Header button | Tabs |
|---|---|---|
| receive events (Slack, CRMs) | Send test message (Slack) | **Events** |
| fetch on a schedule (CRMs, Xero) | **Sync now** | Events (if any), Mapping (connector-specific) |
| anything | Actions ▾ | **Activity** |

```
Settings › Integrations › Slack · #fund-ops
Slack · #fund-ops   ● Connected            [Send test message] [Actions ▾]
Connected by Meera Shah on 20/11/2026 · Workspace: Alpha Capital
 ( Events )  ( Activity )
 Capital call approved                [ on ]   Sent when a capital call is approved
 Investor payment received in full    [ on ]   Sent when an investor's remittance becomes Paid
 Distribution approved                [ off ]  Sent when a distribution is approved
                                                                   [ Save ]
```

**Behavior notes:**
- Tabs load lazily; Activity is paginated.
- Needs reconnecting: red banner "<System> refused CapHive's access on <date>. Reconnect to resume." + **Reconnect**.
- Paused: grey banner "Paused by <name> on <date>. Nothing is sent or fetched while paused." + **Resume**.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| The Salesforce, Dynamics 365, HubSpot and Xero connectors themselves (their sign-in details, mapping tabs, figures) | Follow-up changes `salesforce-connector`, `dynamics-connector`, `hubspot-connector`, `xero-pull-sync` (re-based on this) |
| Field mapping screens | The first CRM connector (Salesforce) |
| A public API, or webhooks to the client's own endpoints | Roadmap Phase 0 items 0.1–0.3 |
| Moving Zoho Sign onto this foundation | Later; Zoho Sign unchanged |
| Connecting with an API key instead of signing in (e.g. Affinity, Granola) | The first connector that needs it |
| Investor names in "call approved" / "distribution approved" messages | Deliberately excluded (fund-level only) |
| Investor details in chat by default | Off by default; opt-in per Slack connection (US-9) |
| Re-sending events missed while broken | Not planned (CRM connectors resend current figures on next sync) |
| Bulk updates that bypass normal saves | Not announced as events |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Integrations flag | Must be on for the firm to see or use anything | Off |
| Connect / Reconnect | Company admin only; not while support is signed in as them | n/a |
| Return from sign-in | One-time link started by the same user, within 10 minutes | n/a |
| Events | Only events the connector supports | All off |
| Include investor names and amounts (Slack) | Company admin; not while support is signed in as them; confirmation required | Off |
| Belongs to | Must be in the same firm; type allowed by the connector (Slack/CRMs: firm; Xero: fund or portfolio company) | Firm |
| Connections per firm | No limit | n/a |

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Connected | "<System> connected to <account>" (e.g. "Slack connected to #fund-ops") |
| Cancelled on the other system | "Connection cancelled. Nothing was saved." |
| Return link expired or not theirs | "That connection link has expired or isn't yours. Please click Connect again." |
| The other system rejects the sign-in code | "<System> didn't accept the sign-in. Please click Connect again." (e.g. "Slack didn't accept the sign-in. Please click Connect again.") |
| Support signed in as client clicks Connect | "Connections can't be made while CapHive support is signed in as you." |
| Events saved | "Events saved" |
| Switch on investor details (confirmation) | "Everyone in #fund-ops will see investor names and amounts, including guests and shared-channel members. Messages stay in Slack after you disconnect. Include them?" |
| Investor details switched on | "Investor names and amounts will be included in #fund-ops"; page shows "Investor names and amounts: On, switched on by Meera Shah on 20/11/2026" |
| Investor details switched off | "Investor names and amounts will no longer be included in #fund-ops" |
| Support signed in as client switches it on | "Investor details can't be switched on while CapHive support is signed in as you." |
| Test message posted (Slack) | "Test message sent" |
| Test message refused (Slack) | "Slack refused the message: CapHive's access was removed. Reconnect to fix this." |
| Sync now | "Sync started"; if running: Activity "Skipped: Already running" |
| Paused | Banner "Paused by <name> on <date>. Nothing is sent or fetched while paused." |
| Resumed | "<System> (<account>) resumed" |
| Disconnected | "<System> (<account>) disconnected. Its activity history is kept." |
| Needs reconnecting | Red badge; banner "<System> refused CapHive's access on <date>. Reconnect to resume."; alert "<Firm>'s <System> connection needs to be reconnected" |
| Sync failing | Amber badge; alert "<Firm>'s <System> connection has been failing since <date>" |
| Firm with neither Integrations nor market data opens the page by URL | Refused |
| Firm with market data but not Integrations | Page shows only "Built-in data feeds" |
| Feed never run | "Not run yet" |
| Feed's latest run partial | "Partial · <n> missing" (amber) |
| Feed's latest run failed | "Failed · provider unavailable" (red) |

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | One foundation or per-system plumbing? | One foundation for sending, fetching and both |
| 2 | First connector built | Slack: smallest real one. Salesforce, Dynamics, HubSpot, Xero follow, in the order sales needs |
| 3 | Who can connect | Company admins only |
| 4 | Investor data | Never in the shared event; CRMs send only the fields their connector declares; Slack sends investor name and amount only when an admin opts in per connection |
| 5 | Data fetched from other systems | Always through CapHive's import checks, as drafts or unapproved |
| 6 | Re-sending missed events | No; CRMs catch up by resending current figures |
| 7 | Can support connect for a client | No; can view, pause, disconnect |
| 8 | Keep history after Disconnect | Yes; stored access deleted |
| 10 | Market data feeds | Listed read-only on Integrations as built-in feeds; their architecture, settings and alerts unchanged. Paid data vendors (Bloomberg, LSEG, Morningstar), when added, become real connectors |
| 9 | Zoho Sign, Granola, Xero designs | Zoho unchanged; Granola and Xero, when built, use this foundation |

---

## Capabilities

### New Capabilities

- `integrations/connections`: the Integrations page, connecting by sign-in, health,
  pause / resume / reconnect / disconnect, alerts, per-firm switch, for any connector; and the
  read-only list of built-in market data feeds.
- `integrations/sync-runs`: activity history, scheduled fetches (one at a time, retries),
  and matched records between CapHive and any system.
- `integrations/events`: the business events CapHive announces and how connections subscribe.
- `integrations/slack`: the Slack connector, including the opt-in for investor names and amounts.

### Modified Capabilities

<!-- None: no existing spec's requirements change. -->

---

## Impact

- Settings: new **Integrations** entry and pages, for company admins of firms with the feature on,
  or with market data on (feeds section only).
- Market data: no change to feeds, settings or alerts; their status is also shown on Integrations.
- Admin console: new per-firm **Integrations** switch.
- Capital calls, remittances, distributions: no visible change; three transitions now also announce events.
- Notifications: two new admin alerts (needs reconnecting, sync failing).
- Security Events: entries for connecting, reconnecting and disconnecting any system.
- New dependency now: a CapHive Slack app per region. Later: a Salesforce connected app, a
  Microsoft Entra app and a Xero app per region, one per follow-up connector.

## Benefits

1. One foundation that Slack, Salesforce, Dynamics, HubSpot and Xero all use, so each new
   connector costs only what is special about it.
2. Demo now (Slack); the CRM and accounting demos follow without rework.
3. Systems stay in step without retyping: figures go out, new LPs and books come in for review.
4. Broken connections are flagged once, clearly, and fixed with one click, the same way for every system.
5. Every exchange is visible, so "did it go?" always has an answer.

## FAQ

| Question | Answer |
|---|---|
| Which systems can we connect after this change ships? | Slack. Salesforce, Dynamics 365, HubSpot and Xero follow as separate changes on the same foundation, and show "Coming soon" until then. |
| Why not build Salesforce first? | Slack proves the foundation fastest. Salesforce needs field mapping, which is best designed against a real org; it is the next change. |
| Does CapHive see our passwords? | No. You sign in on the other system's page; CapHive stores only the limited access granted, encrypted. |
| What will CapHive write into our CRM? | Only the LP figures and statuses its connector declares (e.g. committed, called, paid, unfunded, distributed, KYC status), on investors it has matched. |
| Will CRM data overwrite CapHive? | No. New LPs arrive as drafts for review; for each field one side is the owner. |
| Will investors' names appear in Slack? | Not by default. A company admin can switch on "Include investor names and amounts" for a connection; then payment messages name the investor and amount. |
| Can we turn investor details on for one channel only? | Yes. It is set per connection, i.e. per channel. |
| What if access is removed on the other side? | Syncing stops, the connection shows Needs reconnecting, admins get one alert. |
| Is history kept? | Yes, including after Disconnect. |
| Does this change Zoho Sign? | No. |
| Why are market data feeds on this page? | So everything CapHive exchanges with outside systems is in one place. They are built-in public feeds: no sign-in, managed in Market Data settings as before. |
| Can I pause a market data feed here? | No. Switch feeds on or off in Market Data settings, as today. |
| Pricing / billing? | No change in this phase; switched on per firm by CapHive. |
| Does it slow down approving a call? | No. Sending happens in the background after the approval is saved. |

---

## Design Principle for the Next Phase

- **One foundation, many connectors, both directions.** Everything common lives once. A
  connector adds only its sign-in details, its mapping and its data handling.
- **Design against all five examples, build one.** Every foundation part must fit Slack
  (send), Salesforce, Dynamics and HubSpot (both), and Xero (fetch, owned by a fund or company).
  The design shows each fitting.
- **The application does not know connectors exist.** Approving a call must not call any
  system. Events are announced from outside.
- **Reuse what exists:** Zoho Sign's alert-once pattern, the Xero and Granola designs' health
  states and one-run-at-a-time rule, existing notifiers, Security Events, the API-token rule
  on support sessions, and the import pipeline for anything fetched.
- **Risks of complexity:** building parts (scheduled fetch, matched records) that Slack doesn't
  use. Keep them small and test them with a stand-in connector, so the CRM and Xero connectors
  are their real users.
