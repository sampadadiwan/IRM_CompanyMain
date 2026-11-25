# Simulated Systems: Proposal

> **Audience:** Business team, product, QA, support. Non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)**: every action, in order, from start to the outcome.
> **Builds on:** [`integration-connections`](../integration-connections/proposal.md) phase 1 (connections, simulators D16, Simulators page D17).

> **Planning phase: no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- **We will rarely have a real Salesforce, Dynamics or HubSpot account to connect to.**
  Prospects won't hand us theirs for a demo, and our own sandboxes don't hold their data.
- **Today's simulators are placeholders.**
  - A simulated Slack connection can be connected, broken and reconnected, but nothing flows.
  - The CRM connectors will hold real logic: mapping fields, updating the right record, picking
    up only what changed, and never re-importing what CapHive wrote. A placeholder that skips
    the connector can't show or test any of it.
- **We need simulators that behave like the real system, down to its API.** A simulated system is
  a persistent stand-in for the other product, kept inside CapHive, that **answers CapHive's real
  API calls the way the vendor's API does**: the same addresses, request and response formats,
  error codes, rate limits and paging. Every call is logged, and people can look inside it and
  change it.
- This change builds that framework once and proves it with Slack (a simulated channel that
  receives CapHive's messages). The Salesforce, Dynamics and HubSpot connectors then ship with
  their simulated systems as part of the connector, not as an afterthought.

```mermaid
flowchart LR
    subgraph TODAY["Today: placeholder simulator"]
        C1["CapHive connector"] -.->|"skipped"| P["Simulator pretends<br/>it worked"]
    end
    subgraph AFTER["After: simulated system"]
        C2["CapHive connector<br/>(real logic runs)"] -->|"same operations<br/>as the real system"| S["Simulated system<br/>records, rules,<br/>faults, history"]
        U["Admin or staff"] -->|"look inside,<br/>change records,<br/>break it on purpose"| S
    end
```

## What Changes

> **The rule: CapHive's own code and APIs are always real; only the vendor's API is mocked.** That
> holds in both directions: when CapHive calls the vendor, a mock answers as the vendor; when the
> vendor calls CapHive, a mock caller sends the vendor's signed request to CapHive's real endpoint.

- Each simulated connection gets its own **simulated system**: a small store of records (Slack
  messages now; Salesforce Accounts and Opportunities with the CRM connectors) that keeps its
  state between calls.
- CapHive's connector **and its API client run unchanged**. They build the same API requests they
  would send to Slack or Salesforce. For a simulated connection those requests are answered by a
  **mock of the vendor's API** inside CapHive instead of going over the internet.
- **Signing in is simulated too:** a simulated connection signs in through a CapHive copy of the
  vendor's permission page (for Slack, the channel picker). CapHive's real sign-in code then
  completes it against the mock.
- **Every API call is logged:** what CapHive sent and what the "vendor" answered, with secrets
  masked, viewable next to the records.
- The simulated system **enforces the other product's rules**: required fields, maximum lengths,
  allowed values, record ids in the vendor's format. It answers with the vendor's kinds of errors.
- On the Simulators page each simulated connection gets a **console**:
  - see the records in the simulated system, one tab per kind of record
  - add, edit or delete records, e.g. mark an Opportunity "Closed Won"
  - **break it on purpose** for the next call: access refused, too many requests, temporarily down,
    or a field rejected
  - **reset** it to its starting data
- **Slack** is the first simulated system. Its **simulated channel** shows every message CapHive
  posted, as Slack would show it, and **Send test message** works on simulated connections.
- **Contract checks:** each mock has a list of real API requests with the expected response shape.
  The same requests run against the vendor's free sandbox when we have one, so a mock that drifts
  from the real API is caught.
- Who can use it is unchanged from the Simulators page: a firm's company admin for their own firm,
  and CapHive staff (super users for any firm, support users for their mapped firms).

### Key concepts

```mermaid
flowchart TB
    SC["Simulated connection<br/>(exists today)"] -->|"owns one"| SS["Simulated system<br/>a stand-in for Slack,<br/>Salesforce…"]
    SS -->|"holds"| R["Simulated records<br/>messages, Accounts,<br/>Opportunities"]
    SCH["Record rules<br/>fields, required,<br/>lengths, values"] -->|"checked on every change"| R
    F["Fault<br/>break the next call"] -->|"applied by"| SS
    SEED["Starting data"] -->|"loaded on create<br/>and on reset"| R
    K["Fidelity checks"] -->|"same operations against<br/>simulator and sandbox"| SS
```

| Concept | What it means for you | Example |
|---|---|---|
| **Simulated system** | A stand-in for the other product, kept in CapHive, one per simulated connection | "Simulated Slack workspace" behind "Slack · #simulated (simulated)" |
| **Mock API** | CapHive's stand-in for the vendor's API: same addresses, formats and errors | Slack's "post message" and "sign-in" endpoints |
| **API call log** | Every request CapHive sent to the mock and every answer, secrets masked | "POST …/services/TSIM/… → 200 ok, 3 ms" |
| **Simulated sign-in** | A CapHive copy of the vendor's permission page, used for simulated connections | "Allow CapHive to post to [#simulated ▾]" |
| **Simulated record** | One thing stored in it | A Slack message; later a Salesforce Account "Rhea Family Trust" |
| **Record type** | A kind of record, shown as a tab in the console | Message (Slack); Account, Opportunity (Salesforce) |
| **Record rules** | What the real product accepts for that record type | Account Name required, at most 255 characters |
| **Starting data** | The records a new simulated system begins with | Slack: an empty channel. Salesforce: 3 Accounts, 2 open Opportunities |
| **Fault** | A problem you switch on so the next call fails like the real product would | "Next call: access refused" |
| **Console** | The part of the Simulators page that shows and edits a simulated system | Message list for #simulated |
| **Contract checks** | Real API requests with the expected response shape, run against the mock and the vendor's sandbox | "Webhook with empty text → 400 no_text" |

#### Faults: breaking it on purpose

- **What:** a switch that makes the simulated system answer the next call (or every call until
  cleared) the way the real product does when something is wrong.
- **Why:** health states, alerts, retries and error messages can only be shown and tested if the
  other system can fail on demand.

| Fault | What CapHive sees | Example outcome |
|---|---|---|
| Access refused | The product refused CapHive's access | Connection → Needs reconnecting, one alert |
| Too many requests | Rate limited, with a wait time | CapHive retries later |
| Temporarily down | Server error or timeout | Retried; after 24 hours, Sync failing |
| Field rejected | The product rejected one field's value | Activity shows "Slack rejected the message" |

**What it does NOT cover:** network slowness, partial outages of one record type, or vendor-specific
oddities nobody has written down.

### Flow Diagram

**Demoing a connector to a prospect**

```mermaid
flowchart LR
    A["Need a demo"] --> B["Find a vendor sandbox,<br/>fill it with sample data,<br/>connect it for this firm"]
    B --> C["Demo"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B manual
```

```mermaid
flowchart LR
    A["Need a demo"] --> B["Simulators › Create simulated<br/>connection (starting data loaded)"]
    B --> C["Demo, changing records<br/>live in the console"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do |
|---|---|---|
| Meera Shah | Company admin, Alpha Capital | Tries Slack with a simulated connection before connecting the real one |
| Priya | CapHive support, mapped to Alpha | Prepares a demo; reproduces a problem |
| Raj Iyer | Fund ops | Approves calls as usual (later phases send them to Slack) |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start"]
        Z1["Integrations on;<br/>Simulators page exists"]
    end
    subgraph PA["Part A: once"]
        A1["A1 Simulators › Slack ›<br/>Create simulated connection"] --> A2["A2 Simulated system created<br/>with starting data"]
    end
    subgraph PB["Part B: every time"]
        B1["B1 Open the console"] --> B2["B2 Send test message"]
        B2 --> B3["B3 Message appears in<br/>the simulated channel"]
        B4["B4 Add or edit a record<br/>in the console"] --> B5["B5 CapHive's next exchange<br/>sees the change"]
    end
    subgraph PC["Part C: try failures"]
        C1["C1 Switch on a fault"] --> C2["C2 Next exchange fails<br/>like the real product"]
        C2 --> C3["C3 Health changes,<br/>alert sent"]
        C3 --> C4["C4 Clear fault, recover"]
        C5["C5 Reset to starting data"]
    end
    P0 --> A1
    A2 --> B1
    A2 --> B4
    A2 --> C1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2 once
    class B1,B2,B3,B4,B5 every
    class C1,C2,C3,C4,C5 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Integrations on for the firm | The Simulators page needs it (for firm admins) | CapHive support |
| A company admin, or CapHive staff | Who may use the Simulators page | Existing roles |

### Part A: once

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Meera | Integrations › **Simulators** › Slack tab | **Create simulated Slack connection** | Shows the simulated Slack permission page | "Simulated Slack — CapHive is requesting permission to post to a channel: [#simulated ▾]  Cancel · Allow" |
| A2 | Meera | Simulated permission page | Picks #simulated, **Allow** | CapHive's real sign-in code exchanges the code with the mock; creates the connection and its simulated system with Slack's starting data | Row "Slack · #simulated (simulated)", Connected, with **Open console** |

### Part B: every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Row › **Open console** | Opens | Lists the simulated system's record types and its API log | Tabs: **Channels**, **Messages**, **API log**, **Faults** |
| B2 | Meera | Connection page › **Send test message** | Clicks | CapHive's Slack connector posts through the same operation it would use for real Slack; the simulated system stores the message | "Test message sent"; Activity entry "Test message · Delivered" |
| B3 | Meera | Console › Messages, then API log | Looks | | "CapHive is connected to this channel." at 10:05, as Slack would show it; the API log shows "POST hooks.slack.com/services/TSIM/… → 200 ok" with the request body |
| B4 | Priya (CRM, later) | Console › Opportunities | Marks "Rhea Family Trust — 50L" as Closed Won | Stores the change with a new modified time | The row shows Closed Won |
| B5 | (CapHive, later) | — | Next scheduled fetch | The real connector asks "what changed since…" and gets that Opportunity | A draft investor and commitment to review |

### Part C: try failures

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Meera | Console › **Faults** | Picks "Access refused", "next call only", **Apply** | Remembers the fault | "Next call will be refused" |
| C2 | Meera | Connection page | **Send test message** | The simulated system refuses, the way Slack does when the app is removed | "Slack refused the message: CapHive's access was removed. Reconnect to fix this." |
| C3 | (CapHive) | | | Connection → Needs reconnecting; one alert to the firm's admins | Red banner |
| C4 | Meera | Connection page | **Reconnect** | Simulated reconnect; the fault was used up | Connected again |
| C5 | Meera | Console | **Reset to starting data** | Deletes this simulated system's records and reloads its starting data | Empty channel again |

### What you see

```
Simulators › Slack                                     Alpha Capital
┌──────────────────────────────────────────────────────────────────────┐
│ Slack · #simulated (simulated)  ● Connected   [Open console] [Remove]│
└──────────────────────────────────────────────────────────────────────┘

Console — Slack · #simulated (simulated)              [Reset to starting data]
 ( Messages )  ( Faults )
┌──────────────────────────────────────────────────────────────────────┐
│ 20/11/2026 10:05  CapHive is connected to this channel.              │
│ 20/11/2026 10:15  Capital call Q3 2026 Drawdown approved for Alpha … │
│                   (phase 3 of integration-connections)               │
└──────────────────────────────────────────────────────────────────────┘
Faults: next call  [ Access refused ▾ ]  ( ) every call  [Apply]   No fault set
```

### What goes wrong

- **A record breaks the rules** (e.g. an Account with no Name typed in the console): the console
  refuses it with the same rule the real product has: "Name is required."
- **A fault is left on "every call":** every exchange fails until it is cleared. The console shows
  a red "Fault on: access refused (every call)" until **Clear fault**.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Create a simulated connection | Admin or staff | Once per demo or test |
| 2 | Open the console to look or change records | Admin or staff | Whenever needed |
| 3 | Switch faults on and off | Admin or staff | When testing failures |

---

## User Stories

### US-1: A simulated system behind every simulated connection

**As an** admin, **I want** each simulated connection to have its own stand-in for the other product,
**so that** what CapHive sends and fetches is real, visible and repeatable.

**Acceptance criteria:**
- Creating a simulated connection creates its simulated system with the connector's starting data.
- Removing (disconnecting) a simulated connection keeps its records for viewing; Reset clears them.
- Two simulated connections never share records.

### US-2: CapHive's real connector code runs against it

**Acceptance criteria:**
- For a simulated connection, the connector uses the same operations as for the real product; only
  the transport differs.
- Slack: Send test message on a simulated connection stores the message in the simulated channel.

### US-3: Look inside and change records

**Acceptance criteria:**
- The console shows one tab per record type, newest first, 25 per page.
- Add, edit and delete use a form built from the record rules; refused values show the rule's message.
- Changes record who made them and when.

### US-4: Break it on purpose

**Acceptance criteria:**
- Faults: Access refused, Too many requests, Temporarily down, Field rejected (pick the field).
- "Next call only" or "Every call until cleared".
- The next exchange fails exactly as the real product's equivalent error would be handled.
- The console shows the active fault in red until it is used up or cleared.

### US-5: Reset

**Acceptance criteria:**
- **Reset to starting data** asks for confirmation, then deletes this simulated system's records and reloads the starting data. Faults are cleared.

### US-6: Fidelity checks

**As** CapHive engineering, **I want** each simulator checked against the real product's sandbox
when one is available, **so that** simulators don't drift.

**Acceptance criteria:**
- Each connector lists the operations CapHive uses with expected answers.
- The list always runs against the simulator in the test suite.
- It runs against a real sandbox only when sandbox credentials are present, and is skipped otherwise.

---

## UI Behavior

- **Simulators › connector tab:** each simulated connection row gains **Open console**.
- **Console page:** header (connection name, Simulated badge, **Reset to starting data**), pill
  tabs per record type plus **Faults**. Record tabs: table + **Add record**; each row **Edit** / **Delete**.
- **Connection page (simulated Slack):** **Send test message** button.
- Help as tooltips; no new styling.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Salesforce, Dynamics, HubSpot simulated systems | Their connector changes (each ships its simulator) |
| Slack event messages (call approved, payment received…) | integration-connections phase 3 (they will appear in the simulated channel) |
| Receiving from Slack ("Save to CapHive") in the simulator | slack-capture (will add "post as a user" in the console) |
| Network slowness, partial outages | Not planned |
| Simulating vendor query languages (SOQL, OData) | Not planned: CapHive's connectors use simple operations |

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Record fields | As the record rules say (required, max length, allowed values, type) | — |
| Unknown fields | Refused | — |
| Records per simulated system | At most 5,000 | — |
| Record size | At most 16 KB of field data | — |
| Fault | One active fault per simulated connection | None |

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Test message on a simulated Slack connection | "Test message sent"; message listed in the console |
| Record saved | "Record saved" |
| Record refused | The rule's message, e.g. "Name is required." / "Name is too long (at most 255 characters)." |
| Record deleted | "Record deleted" |
| Fault applied | "Next call will be refused" / "Every call will be refused until you clear the fault" |
| Fault active | Red "Fault on: <fault> (<next call / every call>)" |
| Fault cleared | "Fault cleared" |
| Reset | Confirmation "Reset Slack · #simulated (simulated)? Its records are deleted and the starting data loaded again. Faults are cleared." then "Reset to starting data" |
| Too many records | "This simulated system is full (5,000 records). Reset it or delete records." |
| Console for a real connection (crafted) | Refused |

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Where the simulation sits | At the vendor's API: CapHive's connector and API client run for real; only the network is replaced by a mock |
| 2 | How much of the vendor's API is mocked | Exactly the endpoints CapHive calls, with the vendor's formats and errors; query languages only for the query shapes CapHive sends |
| 3 | Storage | One store for all simulated systems, records as fields per record type |
| 4 | Who can use the console | Same as the Simulators page |
| 5 | Keeping simulators honest | Contract checks with real API requests, run against free vendor sandboxes when available |
| 6 | Sign-in | Simulated end to end through a copy of the vendor's permission page |
| 7 | Calls from the vendor into CapHive | A mock caller sends the vendor's signed request to CapHive's real endpoint; first used by slack-capture |

## Capabilities

### New Capabilities

- `integrations/simulated-systems`: simulated systems behind simulated connections: mock vendor APIs,
  simulated sign-in, records and record rules, starting data, API call log, faults, reset, console,
  and contract checks.

### Modified Capabilities

<!-- integration-connections' capabilities are not yet archived; this change adds alongside them. -->

## Impact

- Simulators page: **Open console** per simulated connection; new console page.
- Connection page: **Send test message** for simulated Slack connections (real Slack gets it in integration-connections phase 3).
- No change for real connections or for firms not using simulators.

## Benefits

1. Demos of every connector for any prospect, without vendor accounts.
2. Connector logic is really exercised, in demos and in automated tests.
3. Support can reproduce a firm's problem by recreating it in a simulated system.
4. Each new connector costs only its operations, rules and starting data.

## FAQ

| Question | Answer |
|---|---|
| Does a simulated system ever contact Slack or Salesforce? | No. |
| Can the console change a real connection's data? | No. Consoles exist only for simulated connections. |
| Is the data in a simulated system real? | It's whatever was typed or loaded as starting data. Use sample names, not real LPs. |
| What happens to a simulated system when its connection is removed? | Records stay for viewing until Reset; removed if the connection row is deleted. |
| Will the Salesforce simulator behave exactly like Salesforce? | For the API calls CapHive makes, yes: same formats and errors, checked by contract checks against a Salesforce sandbox. Calls CapHive never makes answer Salesforce's "not found". |
| Can I see what CapHive sent? | Yes, in the console's API log, with tokens and secrets masked. |
| Pricing? | None; part of Integrations. |

## Design Principle for the Next Phase

- **Simulate the other system's API, not our code.** The switch happens below CapHive's API client,
  at the network; every line of connector and client code runs.
- **One framework, many systems.** Record rules and starting data are per connector, as data files;
  the store, console, faults and fidelity harness are shared.
- **Reuse:** the Simulators page (D17), `IntegrationSimulatorPolicy`, the Activity log, health
  transitions, the record-type form pattern.
- **Risk:** simulators drifting from the real product. Mitigated by fidelity checks and by writing
  record rules from the vendor's documented limits.
