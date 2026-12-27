# Compliance: trust, daily use and on-screen help — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion documents:** [Design](design.md) · [Business rules](business-rules.md) · [Screen mocks](mocks/index.html)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- **Some requests can't be approved.** Six kinds of request need a second person. Only one (explaining a breach) has Approve and Reject buttons.
- **An accepted breach can hide a new one.** Investor A's small commitment is accepted. Investor B then arrives with another small commitment, and nobody is told.
- **Compliance looks back, not ahead.** A fund at 24.07% of a 25% limit shows the same green "Pass" as a fund at 5%.
- **Screens assume you know the subject.** Most columns and buttons don't say what they mean, or what will happen when you click.

## What Changes

| Area | Today | After |
|---|---|---|
| Approvals | 1 of 6 request kinds can be decided on screen | One **Approvals** list for all six, showing now → after |
| Accepted breaches | Reopen only if the worst figure gets worse | Also reopen for a **new name**, a worse accepted name, or on a **review date** |
| Open and overdue counts | Include accepted breaches | Accepted breaches have their own **Explained** tab |
| Checks that stop working | Not in the daily email | Named in the email and on Home |
| Home | Setup steps, counts, grid | Starts with **Needs you**: what to do, one button each |
| Limits | Pass or breach | **Room left**, and **Close to limit** from 90% of a maximum |
| Failures | "2 of 48 below the limit" | Each one **named**, with its shortfall and a link to fix it |
| Emails | Plain lines | Every line links to its record |
| Help | One-line tooltip on the title | A help standard on **every compliance screen, old and new** |
| Asking the assistant | Can answer only what is due | Can answer what is failing, who, why, and how much room is left (final phase) |

### Key concepts

```mermaid
flowchart LR
    C["Check"] --> R["Result<br/>+ room left"]
    R -- "outside limit" --> B["Breach<br/>+ failing names"]
    B --> O["Open"]
    O -- "approver accepts" --> X["Explained<br/>+ review date"]
    X -- "new name, worse,<br/>or review date" --> O
    B -- "a run passes" --> D["Closed"]
    R -- "90% or more<br/>of a maximum" --> N["Close to limit"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Request | A change that needs a second person | Meera asks to tighten 25% to 20% |
| Failing name | The investor, company or record that fails a check | Arun Mehta: ₹0.60 cr, short by ₹0.40 cr |
| Explained | An approver accepted the breach, for the names listed that day | Kavya Rao accepted on 12/11/2026 |
| Review date | The day an accepted breach comes back for another look | 10/02/2027 |
| Reopened | An accepted breach that needs attention again, and why | "New: Arun Mehta" |
| Room left | How far a figure is from its limit | ₹2.50 cr |
| Close to limit | Passing, but 90% or more of a maximum is used | 24.07% of a 25% limit |
| Stopped check | A check that worked before and now can't run | No USD rate for 27/12/2026 |
| Needs you | Your list: yours, or nobody's yet | "3 requests wait for your decision" |
| Lookup (MCP tool) | A question CapHive's assistants, or your own AI app, can ask. It reads only | "Which funds are close to a limit?" |
| Ontology | The dictionary that tells an assistant what each word and field means | "Explained = accepted, not fixed" |

**Close to limit, in brief**
- It is a prompt, not a result: the check still **passes**, and no register item opens.
- It applies to **maximum** limits only. Sponsors usually commit exactly the minimum, so flagging minimums would always be on.
- Example: 25% limit × 90% = 22.50%. Nila Foods at 24.07% is flagged; at 22.49% it isn't.

### Flow Diagram

**Before: a request to change a limit**

```mermaid
flowchart LR
    A["Meera asks to<br/>tighten a limit"] --> B["Rahul gets a notice"] --> C["Notice opens<br/>Compliance Home"] --> D["No request,<br/>no Approve button"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class C,D bad
```

**After**

```mermaid
flowchart LR
    A["Meera asks to<br/>tighten a limit"] --> B["Rahul gets a notice"] --> C["Notice opens<br/>the request"] --> D["Sees 25% → 20% and<br/>'this fund would breach'"] --> E{"Decision"}
    E -- "approve" --> F["Applies from<br/>the next run"]
    E -- "reject + reason" --> G["Meera sees why"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class C,D,F,G new
```

**Before and after: a new name under an accepted breach**

```mermaid
flowchart LR
    A["Kavya Rao accepted"] --> B["Arun Mehta added<br/>below the minimum"]
    B -- "before" --> C["Stays Explained,<br/>nobody told"]
    B -- "after" --> D["Reopens:<br/>'New: Arun Mehta'"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class C bad
    class D new
```

### On-screen help: the standard for every compliance screen

| Kind | Answers | Where |
|---|---|---|
| **Page guide** (popup) | What is this page, what do I do, show me an example | "How this page works" beside every title |
| **Tooltip** | What does this column, card or field mean | Every column header, card and form label |
| **Meanings** (popup) | What does each result or status mean, and what next | Beside every Result and Status column |
| **Info message** | Why does it look like this | Only when something is empty, stale, waiting or blocked |
| **Before-you-click** (popup) | What will happen, and can I undo it | Every button that changes something |

- Popups open when asked for; none opens by itself.
- Long text stays in popups and tooltips, so screens stay uncluttered.
- Existing screens keep their layout: help is added, the page isn't redesigned.

---

## Workflow Journey

### Who is involved

| Person | Role | What they do |
|---|---|---|
| Meera | Compliance owner, can edit | Fixes breaches, asks for approvals |
| Rahul | Approver (company admin) | Approves or rejects |
| Arjun | Fund operations | Has items assigned to him |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Packs attached,<br/>monitoring on"]
    end
    subgraph PA["Part A — every morning"]
        A1["A1 Open Home"] --> A2["A2 Read Needs you"] --> A3{"A3 Anything<br/>for me?"}
        A3 -- "no" --> A4["A4 Check<br/>Close to limit"]
    end
    subgraph PB["Part B — when a check fails"]
        B1["B1 Open the item"] --> B2["B2 See who fails"] --> B3{"B3 Can the data<br/>be fixed?"}
        B3 -- "yes" --> B4["B4 Fix it from the link"]
        B3 -- "no" --> B5["B5 Explain, with<br/>a review date"]
        B5 --> B6["B6 Approver decides"]
        B6 -- "rejected" --> B2
    end
    subgraph PC["Part C — later"]
        C1["C1 New name, worse,<br/>or review date"] --> C2["C2 Item reopens"]
    end
    Z1 --> A1
    A3 -- "yes" --> B1
    B6 -- "approved" --> C1
    C2 --> B1
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#e3f2fd,stroke:#1565c0,color:#000
    class A1,A2,A3,A4,B1,B2,B3,B4,B5,B6 every
    class C1,C2 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Compliance switched on | Opens the screens | Already in place |
| A pack attached to the fund | Nothing is checked without one | Home › Attach |
| Two people who can approve | A person can't approve their own request | User permissions |

### Part A — every morning

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Rahul | Compliance › Home | Opens the page | Lists what is his, or nobody's | "Needs you (5)" |
| A2 | Rahul | Needs you | Reads the rows | Orders by urgency | What, fund, since when, one button |
| A3 | Rahul | Needs you › Review | Clicks | Opens that record or list | The request, not Home |
| A4 | Rahul | Funds grid | Scans "Close to limit" | — | Growth Fund II: 1 close to limit |

### Part B — when a check fails

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Register › item | Opens it | — | "Reopened: Arun Mehta is new" |
| B2 | Meera | Who fails | Reads the table | Marks each name New or Accepted | Arun: ₹0.60 cr, short ₹0.40 cr |
| B3 | Meera | Who fails | Decides | — | A fix link on each row |
| B4 | Meera | Open commitment | Corrects a typing error | The next run checks again | Item closes: "Cleared by data" |
| B5 | Meera | Request explanation | Reason + review date | Sends to Rahul, not to herself | "Pending approval" |
| B6 | Rahul | Approvals › Review | Approves, or rejects with a reason | Records who, when and which names | "Explained until 27/03/2027" |

### Part C — if something changes later

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | — | Nightly run | — | Compares tonight's names with the accepted ones | — |
| C2 | Meera | Email or Needs you | Clicks the line | Reopens with a fresh fix-by date | "New: Arun Mehta" |

### What you see

The mocks are the reference: [Home](mocks/home.html), [Approvals](mocks/approvals.html), [Fund](mocks/fund.html), [Register](mocks/register.html), [Item](mocks/item.html), [Setup](mocks/setup.html), [Help on every screen](mocks/help.html), [Emails](mocks/emails.html).

```
Needs you (5)
  Overdue 22 days  Single-investee concentration · Growth Fund I     [Open]
  Reopened         Minimum investment: Arun Mehta is new             [Open]
  Waiting 2 days   3 requests wait for your decision                 [Review]
  Stopped          Minimum investment: no USD rate · GIFT            [Fix]
  Waiting 4 days   1 document has facts to confirm                   [Check]
```

How the figures add up:
- Growth Fund I: ₹72.00 cr ÷ ₹270.00 cr = **26.67%**; 25% of ₹270.00 cr = ₹67.50 cr; over by **₹4.50 cr**
- Growth Fund II: ₹65.00 cr ÷ ₹270.00 cr = **24.07%**; ₹67.50 cr − ₹65.00 cr = **₹2.50 cr** left

### What goes wrong

- Rahul opens a request to explain a breach, but last night's run passed.
- He sees "No longer needed: the breach cleared on 27/12/2026". Approve isn't offered.
- The request is marked withdrawn, and Meera sees the same reason.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Read Needs you | Everyone in compliance | Each morning |
| 2 | Decide requests | Approver | When asked |
| 3 | Fix or explain each open item | Owner or assignee | When one opens |
| 4 | Look again at accepted breaches | Owner | On the review date |

---

## User Stories

### US-1: Decide every request

**As an** approver, **I want** one list of requests, **so that** none is stuck.

- All six kinds appear, oldest first, only for funds I can see.
- Each shows who asked, why, and now → after.
- Rejecting needs a reason. I can't approve my own, unless I'm the only approver.

### US-2: Never miss a new failure

**As a** compliance owner, **I want** an accepted breach to reopen for a new name, **so that** one approval doesn't cover everything after it.

- The item says why it reopened and marks the new name.
- It gets a fresh fix-by date; the first-seen date is kept.

### US-3: See trouble coming

**As a** fund manager, **I want** to see how much room is left, **so that** I act before a breach.

- Each limit shows its room in the limit's own terms.
- Close to limit is never counted as a breach.

### US-4: Know what to do today

**As a** team member, **I want** a short list for me, **so that** I don't search six tabs.

### US-5: Understand any screen without training

**As a** new user, **I want** each screen to explain itself, **so that** I don't need to ask.

- Every page has "How this page works", with a real example.
- Every column, card and field has a tooltip.
- Every button that changes something says what will happen first.

### US-6: Ask in plain words (final phase)

**As a** fund manager, **I want** to ask an assistant about compliance, **so that** I get the answer without opening six screens.

- It answers questions such as "Who is failing the minimum investment in Growth Fund I?"
- It shows only what I could open myself, and links to the record.
- It can't approve, explain, assign or change anything.

---

## UI Behavior

- **Home:** Needs you is first once setup is complete. Before that, Getting started stays first.
- **Approvals:** a new pill after Register, with a count of requests you can decide.
- **Register tabs:** Open, **Explained**, Closed, All.
- **Fund results:** open breaches, then could not check, needs review, close to limit, explained, pass.
- **Item:** "Who fails" lists 20 names, then "Show all".
- **No page reload** for approve, reject, assign and explain.

## What This Feature Does NOT Cover

| Excluded | Covered in |
|---|---|
| "Can we do this?" investment preview | Next change |
| SEBI report linked to its duty; evidence pack | Next change |
| Suggested NAV, expenses and packs | Later change |
| One-row-per-fund grid, item timeline, duty grouping | Next change |
| Changing any SEBI or IFSCA limit | Counsel's review |
| Blocking a save | Not planned |
| A compliance score, or AI deciding a result | Not planned |
| Anything investors can see | Not planned |

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Review date | Required; after today; at most 12 months ahead | 90 days ahead |
| Reason for a request | At least 10 characters (as today) | — |
| Reason for rejecting | Required | — |
| New classification | Chosen from the pack's own list | — |

## Behavior Rules

| Scenario | What the user sees |
|---|---|
| Same names, no worse | Stays Explained |
| New name fails | "Reopened: Arun Mehta is new" |
| Review date arrives | "Reopened: review date reached" |
| Accepted before this change | "No review date"; new names still reopen it |
| Breach clears while a request waits | "No longer needed" |
| Nothing to do | "Nothing needs you" and when the next run is |
| Check can't run | "Stopped", what is missing, and a link to add it |

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | New word for accepted breaches? | No. Keep "Explained" and explain it better |
| 2 | Can firms set the 90% themselves? | No. One rule for all; revisit if asked |
| 3 | Do popups open by themselves? | No |
| 4 | Remind about old accepted breaches with no review date? | No forced date; it is shown as missing |

---

## Capabilities

### New Capabilities

- `compliance/approvals`: one list to decide every request, with its effect shown first
- `compliance/on-screen-help`: the help standard for every compliance screen
- `compliance/assistant-lookups`: read-only lookups and their ontology, for the assistants and `/mcp`

### Modified Capabilities

- `compliance/compliance-monitoring`: accepted breaches, reopening, room left, failing names, record-time checks, digest and Home
- `compliance/onboarding-guidance`: page intros become page guides; Needs you sits with Getting started
- `compliance/fund-pack-setup`: classification is chosen from a list

## Impact

- All compliance screens and the fund page's Compliance tab.
- The fund calendar: accepted breaches no longer appear as deadlines.
- Compliance emails: links added in the compliance emails only; other emails are untouched.
- Staging draws some lists with the Rust app, so the Register list must be matched there.

## Benefits

1. No request is stuck without a decision.
2. A new breach can't hide behind an old approval.
3. The fund sees a limit approaching while it can still act.
4. New team members can use the screens without training.
5. Questions about compliance get answered in plain words, with links.

## FAQ

| Question | Answer |
|---|---|
| Who can use this? | The same people as today; no new permission |
| Do existing accepted breaches change? | They stay accepted and move to the Explained tab |
| Will we get more emails? | No new email; the daily one has more useful lines |
| Does Close to limit mean non-compliant? | No. The check passes |
| Is anything shown to investors? | No |
| Can an assistant approve something? | No. The lookups only read |
| Who can use the lookups? | People who can open Compliance, in firms where AI client access is on |

## Design Principle for the Next Phase

- Reuse stored results: no second calculation of a figure.
- One place each for "what is open", "who fails" and "how much room".
- One help pattern for all screens, with its words in one file.
