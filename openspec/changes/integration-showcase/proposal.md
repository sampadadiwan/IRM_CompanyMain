# Integration Showcase: Proposal

> **Audience:** Business team, product, QA, support. Non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey).**
> **Umbrella over:** [`integration-connections`](../integration-connections/proposal.md), [`integration-simulated-systems`](../integration-simulated-systems/proposal.md), [`slack-capture`](../slack-capture/proposal.md), and the CRM and accounting connectors to come.

> **Planning phase: no code changes.**

---

## Why

- We have designed a lot: Slack messages for approvals and payments, saving Slack messages as notes,
  tasks and events, CRM sync, accounting pulls, health and reconnects. We need to **show** it to
  prospects and **prove** it works, without any vendor accounts.
- A simulator only plays the vendor. It can show only what CapHive really does. So the showcase is
  built **feature by feature**, each with its vendor mock and a **scripted scenario** that runs it end
  to end.
- The same scenarios are the automated tests, so a demo can't silently break.

## What Changes

- **Showcase seed:** one action (or command) sets up a firm for demos. It creates:
  - a demo fund "Showcase Fund I" with 20 sample LPs and their commitments
  - a portfolio company
  - a simulated Slack connection whose simulated users are the firm's own CapHive users, so
    "who did this in Slack" maps to real people

  It runs in any environment, for any firm, after a clear confirmation.
- **Scenarios tab** on the Simulators page: one card per scenario, marked with its milestone and
  whether it's ready. Each scenario runs **step by step**, while presenting, or **all at once**. It
  shows two columns side by side: **CapHive** (what happened in the app, with links) and **the
  vendor** (what Slack, Salesforce or Xero received or sent).
- **Scenarios only touch showcase data**, never the firm's real funds or investors. Each run creates
  what it needs, e.g. a fresh capital call in Showcase Fund I.
- **The milestones:**

| Milestone | Scenarios | Built by |
|---|---|---|
| **M1: Slack both ways** | Call approved → Slack · LP pays → Slack · Slack message → note / task / event · Access removed → reconnect | this change + simulated-systems console + integration-connections events + slack-capture |
| **M2: CRM** | LP pays → CRM updated · Opportunity won → draft LP | Salesforce connector + mock (HubSpot, Dynamics follow) |
| **M3: Accounting** | Portco books → KPIs · Fund expenses → ledger | Xero connector + mock |

### Key concepts

```mermaid
flowchart LR
    SEED["Showcase seed<br/>demo fund, LPs,<br/>simulated Slack"] --> SC["Scenario<br/>a scripted story"]
    SC -->|"steps"| CH["CapHive side<br/>real actions"]
    SC -->|"steps"| V["Vendor side<br/>simulated"]
    SC --> T["Same scenario<br/>= automated test"]
```

| Concept | What it means for you | Example |
|---|---|---|
| **Showcase seed** | Sample data and a simulated connection set up in a firm for demos | Showcase Fund I, 20 LPs, Slack · #simulated |
| **Scenario** | A short scripted story across CapHive and a vendor | "LP pays → channel told" |
| **Step** | One action and what it should cause | "Record Rhea's full payment" → "message in #simulated" |
| **Milestone** | When a scenario becomes available | M1, M2, M3 |
| **Ready check** | What a scenario needs before it can run, with a one-click fix | "Needs the showcase seed: Prepare" |

## Workflow Journey

### Who is involved

| Person | Role | What they do |
|---|---|---|
| Priya | CapHive support (or the firm's admin) | Prepares the showcase, runs scenarios in a demo |
| Prospect | Watching | Sees both sides at once |

### The journey on one page

```mermaid
flowchart TD
    A1["A1 Simulators › Scenarios"] --> A2{"A2 Showcase<br/>prepared?"}
    A2 -- "no" --> A3["A3 Prepare showcase<br/>(confirm)"]
    A3 --> A4["A4 Seed created"]
    A2 -- "yes" --> B1
    A4 --> B1["B1 Pick a scenario"]
    B1 --> B2{"B2 Step through<br/>or run all?"}
    B2 -- "step" --> B3["B3 Next step: CapHive and<br/>vendor columns update"]
    B3 --> B3
    B2 -- "all" --> B4["B4 All steps run;<br/>each shows pass or fail"]
    B3 --> B5["B5 Open links: the call, the note,<br/>the Slack console"]
    B4 --> B5
```

### Part A: once

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Priya | Simulators › **Scenarios** | Opens | Lists scenarios by milestone with ready checks | M1 cards; M2 and M3 "Coming" |
| A3 | Priya | **Prepare showcase** | Confirms "Create Showcase Fund I with 20 sample LPs in Alpha Capital? It appears in the firm's funds list." | Creates the fund, LPs, commitments, portfolio company, simulated Slack connection and simulated Slack users | "Showcase prepared" |

### Part B: every demo

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Priya | Scenario "Call approved → Slack" | **Step** | Creates call "Showcase Q4 Drawdown" | CapHive column: "Created call Showcase Q4 Drawdown" (link) |
| B3 | Priya | same | **Step** | Approves it with CapHive's normal approval | CapHive: "Approved". Slack: "Capital call Showcase Q4 Drawdown approved for Showcase Fund I…" in #simulated |
| B4 | Priya | Scenario "Slack message → task" | **Run all** | A simulated Slack user (Raj) types `/caphive task Rhea Family Trust: send KYC docs due Nov 28 @Raj` | Slack: CapHive's private reply. CapHive: a task for Raj due Nov 28 (link). Every step shows ✓ |

### What you see

```
Simulators › Scenarios                                   Alpha Capital · Showcase prepared ✓
┌ M1 · Call approved → Slack ─────────────────────────── [Step] [Run all] [Reset run] ┐
│ #  CapHive                                   │ Slack (simulated)                     │
│ 1 ✓ Created call Showcase Q4 Drawdown ↗      │                                       │
│ 2 ✓ Approved (Raj Iyer)                      │ ✓ #simulated: "Capital call Showcase  │
│                                              │   Q4 Drawdown approved for Showcase   │
│                                              │   Fund I: INR 5,00,00,000 due …" ↗    │
└──────────────────────────────────────────────┴───────────────────────────────────────┘
┌ M2 · LP pays → CRM updated ──────────────────────────────────── Coming in M2 ───────┐
```

### What goes wrong

- **A step fails** (e.g. a message didn't arrive): the step shows ✗ with what was expected and what
  happened. Later steps don't run. Reset run starts again.
- **Not prepared:** scenario cards show "Needs the showcase seed" with **Prepare**.

## User Stories

- **US-1 Prepare:** As support or a firm admin, I prepare a firm for demos with one confirmed action,
  and can run it again safely (nothing duplicated).
- **US-2 Scenarios:** I see every scenario with its milestone and readiness; unavailable ones say when
  they arrive.
- **US-3 Step or run:** I step through a scenario while presenting, or run it all; each step shows
  both sides and links.
- **US-4 Safe:** Scenarios only create and change showcase records; the firm's real data is untouched.
- **US-5 Tests:** Every available scenario runs in the automated suite and must pass.

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| The features the scenarios exercise | Their own changes (M1–M3 table) |
| Removing the showcase fund | Not planned (fund deletion is a normal admin action) |
| Scheduling demos, recording videos | Not planned |

## Validation Rules

| Field | Rule |
|---|---|
| Prepare | Firm admin (own firm) or CapHive staff (Simulators rule); Integrations on |
| Scenario run | Showcase prepared; the scenario's milestone available; its ready checks pass |
| One run at a time | Per scenario and firm |

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Prepare confirmation | "Create Showcase Fund I with 20 sample LPs in <firm>? It appears in the firm's funds list." |
| Prepared | "Showcase prepared" |
| Prepare again | "Showcase already prepared (Showcase Fund I)" |
| Step passed | ✓ with the step's result and links |
| Step failed | ✗ "Expected: <…> · Got: <…>"; later steps don't run |
| Scenario not available | "Coming in M2" (or M3) |
| Run in progress | "This scenario is running for <name>; Reset run to start again" |

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Where scenarios run | On a seeded showcase fund in the firm, never on real records |
| 2 | Demo vs test | One scenario definition used by the Scenarios tab and Cucumber |
| 3 | Slack users | Mirror the firm's CapHive users (same emails) so actions map to real people |
| 4 | Order | M1 Slack both ways, M2 CRM, M3 accounting |

## Capabilities

### New Capabilities

- `integrations/showcase`: showcase seed, scenario catalogue, runner (step / run all / reset), the
  Scenarios tab, and scenario-as-test.

## Impact

- Simulators page: new **Scenarios** tab.
- Firms that prepare a showcase get "Showcase Fund I" in their funds list.

## Benefits

1. A repeatable demo of every integration story, on any environment, without vendor accounts.
2. Every demo story is also an automated test.

## FAQ

| Question | Answer |
|---|---|
| Will prospects see real client data? | Only the showcase fund and sample LPs created by Prepare. |
| Can we use it on production? | Yes, for a demo firm: Prepare asks for confirmation and only creates showcase data. |
| What if a step fails during a demo? | It shows exactly what was expected and what happened; Reset run and go again. |

## Design Principle for the Next Phase

- Scenarios call the **same services users trigger** (approve a call, record a payment), never
  shortcuts, and observe the vendor side only through the simulated systems.
- The runner is generic; each scenario is a small class with steps.
