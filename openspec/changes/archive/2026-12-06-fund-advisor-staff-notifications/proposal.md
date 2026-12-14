# Fund Advisors Count as Staff — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md) · [Tasks](tasks.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.
> **Source:** gap G28 in [the Meritage onboarding plan](../../../docs/gtm/clients/meritage_accounting_group_onboarding_plan.md#9-gaps-and-effort-grading),
> checked in code and on the dev DB on 2026-11-23.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- Fund administrators (Meritage Accounting Group, "MAG") work inside several fund managers' companies as
  **Fund Advisors**: one login each, switched into one company at a time.
- CapHive treats a Fund Advisor as that company's staff **only while they are switched into it**. A MAG
  reviewer working in Birch Capital is invisible to Acme Ventures at that moment:
  - Acme's **Request approval** for a capital call never asks them.
  - Acme's **workflow steps** and **task assignments** addressed to them send no email.
  - Acme's **weekly task digest** skips them.
  - Acme's task and workflow screens don't offer them as assignee or actor.
- Nothing errors. The call simply waits, and the fund manager thinks the administrator is slow.
- Investor-side emails (KYC, notices for an investor they advise) already reach advisors wherever they are
  switched. Only these internal, staff emails are affected.

```mermaid
flowchart LR
    F["Frank, MAG reviewer<br/>switched into Birch"] -. "invisible" .- A["Acme Ventures<br/>Request approval · task · workflow · digest"]
    F -- "sees" --> B["Birch Capital<br/>everything"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class A bad
```

## What Changes

- A Fund Advisor whose grant on a company includes a **staff role** (employee, approver or company admin)
  counts as **staff of that company all the time**, not only while switched in.
- As staff they are:
  - **offered** as task assignee and workflow actor/owner on that company's screens and imports;
  - **asked** by that company's Request approval when their grant has the approver role (and they can edit
    the fund);
  - **emailed** that company's task, workflow and maker–checker notices, and its weekly task digest, wherever
    they are switched at the time.
- **What they can open does not change.** A link in the email still needs them to switch into that company
  (the existing **Switch to Acme** button on the Access Denied page). They get the same internal emails the
  company's employees get, no more.
- Their **roles in a company come from their grant there**. Approver in Birch does not make them an approver
  in Acme.
- GP employees, investors and investor-side emails: no change.

### Key concepts

```mermaid
flowchart TD
    MAG["Advisor firm<br/>(MAG)"] -->|"employs"| P["Advisor<br/>(Frank)"]
    P -->|"holds a"| G["Fund Advisor grant<br/>on Acme: roles + funds"]
    G -->|"staff role?"| S{"employee / approver /<br/>company admin"}
    S -- "yes" --> ST["Acme staff<br/>(always)"]
    S -- "no, e.g. investor only" --> NS["not staff"]
    E["Acme employee<br/>(Priya)"] --> ST
    ST --> N["Acme's tasks, workflows,<br/>approvals, digest"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Fund Advisor | Someone from another firm allowed to work inside your company, with chosen roles and funds | Frank of MAG, approver on Acme Fund I |
| Grant | The record that lets them in: the company, the roles, the funds | Acme → Frank: employee + approver, Acme Fund I (edit) |
| Switched into | Which company an advisor is working in right now (top-bar persona dropdown) | Frank is in Birch this morning |
| Staff role | A grant role that makes the advisor part of your team | employee, approver, company admin |
| Staff of a company | Employees, plus advisors whose grant there has a staff role | Acme staff = Priya, Raj, Frank, Bob, Maggie |

**Staff of a company**
- **What:** everyone the company's internal screens and emails treat as its team.
- **Why:** an administrator's reviewer must get every client's approval requests, not only the one they
  happen to be switched into.
- **Does NOT cover:** what anyone may open or change. Access is decided as today, by switching in.
- **Example:** Frank is staff of Acme (approver) and of Birch (employee). Acme's request goes to him; Birch's
  doesn't, because he isn't an approver there.

### Flow Diagram

**Request approval** (maker–checker on a capital call)

```mermaid
flowchart LR
    A["Bob prepares<br/>Acme Call #7"] --> B["Request approval"]
    B --> C{"Who is asked?"}
    C --> D["Acme approvers<br/>switched into Acme now"]
    C -. "missed" .-> E["Frank: switched<br/>into Birch"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class E bad
```
*Before: Frank is asked only if he happens to be in Acme.*

```mermaid
flowchart LR
    A["Bob prepares<br/>Acme Call #7"] --> B["Request approval"]
    B --> C{"Who is asked?"}
    C --> D["Acme approver employees"]
    C --> E["Acme advisors with an<br/>approver grant (Frank)"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class E new
```
*After: Frank is asked wherever he is switched.*

**Task assignment and workflow emails**

```mermaid
flowchart LR
    A["Task / workflow step<br/>for Frank"] --> B{"Frank in Acme<br/>right now?"}
    B -- "yes" --> C["Email sent"]
    B -- "no" --> D["Email dropped"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class D bad
```
*Before: delivery checks where Frank is switched.*

```mermaid
flowchart LR
    A["Task / workflow step<br/>for Frank"] --> B{"Is Frank staff<br/>of Acme?"}
    B -- "yes" --> C["Email sent"]
    B -- "no" --> D["Not sent"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B new
```
*After: delivery checks that Frank is Acme staff, as it does for employees.*

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Priya | Acme Ventures company admin (GP employee) | Grants MAG people access; second approver |
| Bob | MAG preparer · Fund Advisor on Acme (employee) | Prepares the call, requests approval |
| Frank | MAG senior reviewer · Fund Advisor on Acme (employee, approver) and Birch (employee) | Approves Acme's call; workflow actor |
| Maggie | MAG IR · Fund Advisor on Acme (employee), tagged "Tasks" | Gets Acme's weekly digest |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["MAG logins exist<br/>with the advisor role"]
    end
    subgraph PA["Part A — once per company"]
        A1["A1 Priya adds grants<br/>for Bob, Frank, Maggie"] --> A2["A2 Priya grants<br/>Acme Fund I access"]
        A2 --> A3["A3 Workflow template:<br/>Frank as actor"]
    end
    subgraph PB["Part B — every call"]
        B1["B1 Bob creates Call #7,<br/>assigns a task to Frank"] --> B2["B2 Bob: Request approval"]
        B2 --> B3["B3 Frank, in Birch,<br/>gets the email"]
        B3 --> B4{"B4 Link opens?"}
        B4 -- "Access Denied" --> B5["B5 Switch to Acme"]
        B5 --> B6["B6 Frank approves"]
        B4 -- "already in Acme" --> B6
    end
    subgraph PC["Part C — every Friday"]
        C1["C1 Maggie gets Acme's<br/>digest, wherever she is"]
    end
    P0 --> A1
    A3 --> B1
    B6 --> C1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class A1,A2,A3 once
    class B1,B2,B3,B4,B5,B6,C1 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| MAG logins with the Investor Advisor role | Only such users can be granted | CapHive support, once |
| Maker–checker on at Acme | Request approval exists only then | Company Profile › Approvals |
| Workflow templates enabled at Acme | For the workflow part | CapHive support |

### Part A — once per company

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Priya | Company menu › Advisors › New Investor Advisor | Adds Frank: roles employee, approver | Saves the grant | Frank listed under Advisors |
| A2 | Priya | Advisor › Fund Access | Ticks Acme Fund I with edit | Records Frank's fund access | "Access granted" |
| A3 | Priya | Workflow Templates › step › Actors | Picks Frank | **New:** Frank is in the list though he is switched into Birch; save passes | Step shows Frank as actor |

### Part B — every call

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Bob | Tasks › New Task › Assigned to | Picks Frank | **New:** Frank offered and accepted; email queued | Task saved |
| B2 | Bob | Call #7 › Actions › Request approval | Clicks | **New:** asks Priya and Frank | "Approval requested from Priya Shah and Frank Stevens." |
| B3 | — | Frank's inbox (he is in Birch) | — | **New:** task, workflow and approval emails delivered | "Acme Capital Call #7 (Acme Fund I) needs your approval" |
| B4 | Frank | Email › link | Opens the call | Same as today: he is in Birch | "Access Denied: You can view this as an advisor for Acme Ventures. Switch your persona to Acme Ventures to view it." + **Switch to Acme Ventures** |
| B5 | Frank | Access Denied › Switch to Acme Ventures | Clicks | Switches, returns to the call | Call #7 |
| B6 | Frank | Call #7 › Actions › Approve | Clicks | Approves (he is not the preparer) | Call approved |

### Part C — every Friday

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | — | Maggie's inbox | — | **New:** Acme's digest goes to Maggie wherever she is switched; one digest per company | "Your tasks at Acme Ventures: 2 delayed, 3 due next week" |

### What you see

```
┌ Request approval ─────────────────────────────────────────────┐
│ Acme Capital Call #7 · Acme Fund I · USD 870,000.00           │
│ ✔ Approval requested from Priya Shah and Frank Stevens.       │
│   Frank Stevens — Fund Advisor (Meritage Accounting Group)    │
└───────────────────────────────────────────────────────────────┘
```

### What goes wrong

- **Frank is approver in Birch but only employee in Acme** → Acme's request doesn't ask him.
  - Fix: Priya adds "approver" to Frank's Acme grant (Advisors › Edit).
- **Frank has no edit access to Acme Fund I** → not asked. If nobody else qualifies, Bob sees "No one else can
  approve this call. Ask a company admin to give the Approver role to a colleague with access to this fund, or
  turn off maker–checker in Settings."
  - Fix: Fund Access › tick Acme Fund I with edit.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Add the grant with the right roles | Priya | Once per person per company |
| 2 | Grant fund access | Priya | Once per fund |
| 3 | Switch to the company from the email link | Frank | Each time he acts |

---

## User Stories

### US-1: Approval requests reach the administrator's reviewer

**As** Bob (preparer), **I want** Request approval to ask Frank wherever he is working,
**so that** Acme's call doesn't wait for him to happen to switch in.

**Acceptance criteria:**
- Frank is asked when his Acme grant has approver and he can edit the fund, and he didn't prepare the call.
- Not asked when his Acme grant lacks approver, even if he is approver in another company.
- The flash names him: "Approval requested from Priya Shah and Frank Stevens."
- "Approval withdrawn" and "maker–checker turned off" reach him the same way.

### US-2: Tasks and workflow steps can be given to advisors

**As** Priya, **I want** Frank in the assignee and actor lists, **so that** MAG's review steps are set up once.
- Advisors with a staff role on Acme appear in Assigned to, workflow Actors and Owner, and the task import's
  Assignee Email, whatever company they are switched into.
- Advisors without a staff role (investor-only), from a deleted grant, of an inactive company, or deactivated
  don't appear and are refused.

### US-3: Emails arrive wherever the advisor is switched

**As** Frank, **I want** Acme's task, workflow and approval emails while I work in Birch.
- Delivered as to an Acme employee; a named contact's own email opt-out still wins.
- One email per notice, even if he is switched into Acme at the time.
- The workflow's "Send WhatsApp" reaches him like an employee.

### US-4: The weekly digest covers advisors

**As** Maggie, **I want** Acme's Friday digest while I'm in another company: one digest per company I'm
tagged for, listing that company's tasks.

---

## UI Behavior

### Assigned to / Actors / Owner pickers

```
Assigned to  [ Frank Stevens (Fund Advisor) ▾ ]
             Priya Shah
             Raj Mehta
             Bob Lee (Fund Advisor)
             Frank Stevens (Fund Advisor)
             Maggie June (Fund Advisor)
```

**Behavior notes:**
- Advisors carry "(Fund Advisor)" after their name so the company can tell them from its employees.
- Order: by first name, as today.
- No new screens, buttons or settings.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Opening the record without switching | Not planned. Access stays per switch |
| One combined view of all companies an advisor works for | G29 in the onboarding plan |
| Auto-switch to the first grant, persona list cache, email links that switch | G30 |
| The bell list while switched elsewhere | G30 |
| Investor-side emails | Already work today |
| Advisors acting for an investor (investor-only grants) | Unchanged; not staff |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Task › Assigned to | Must be staff of the task's company | — |
| Workflow step › Actors | Every actor must be staff of the template's company | — |
| Workflow step › Owner | Must be staff of the template's company | — |
| Task import › Assignee Email | Must be the email of a staff member of the company | blank = unassigned |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Task saved with a non-staff assignee (direct request) | "Assigned to must be in this record's firm" (unchanged) |
| Step saved with a non-staff actor | "All actors must be staff of this organisation (employees or Fund Advisors)" |
| Step saved with a non-staff owner | "Owner user must be staff of this organisation (employees or Fund Advisors)" |
| Request approval, Frank qualifies | "Approval requested from Priya Shah and Frank Stevens." |
| Request approval, nobody qualifies | "No one else can approve this call. Ask a company admin to give the Approver role to a colleague with access to this fund, or turn off maker–checker in Settings." (unchanged) |
| Advisor opens an email link while switched elsewhere | Access Denied with **Switch to Acme Ventures** (unchanged) |
| Grant deleted after a task was assigned | No further emails for that task; the task still shows the name |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Which grant roles make an advisor staff? | employee, approver, company admin. Not rm-only, not investor-only |
| 2 | Whose roles count in a company? | The grant's roles for that company only |
| 3 | Does access change? | No. Same internal emails as employees; opening still needs the switch (changed during the build from "only what a switch could open", design D4) |
| 4 | Switch per company? | No setting. A grant with a staff role already means "part of the team" |
| 5 | WhatsApp? | Same as email for workflow WhatsApp |

---

## Capabilities

### New Capabilities

- None. This change opts out of specs (`skip_specs: true`); its behaviour is fixed by the worked examples in
  [design.md](design.md#worked-examples).

### Modified Capabilities

- None.

---

## Impact

- Task form, task filters and the task import (assignee lists).
- Workflow Templates (actor and owner lists and their checks), workflow emails and WhatsApp.
- Maker–checker emails (request, withdrawn, switched off).
- Weekly task digest.
- The email-delivery check shared by every notification.

---

## Benefits

1. Approval requests and review steps reach an administrator's reviewers wherever they are working.
2. One setup per company: advisors are listed with the company's own team.
3. No new access: nobody can open more than today.

---

## FAQ

| Question | Answer |
|---|---|
| Will advisors get more access? | No. They get the emails the company's employees get. Opening still needs the switch |
| Do investors notice anything? | No |
| What about advisors who act for an investor? | Unchanged. Their grant has only the investor role, so they are not staff |
| Do existing grants need editing? | No. Any grant with employee, approver or company admin counts from release |
| Can a company turn it off? | Remove the staff roles from the grant, or delete it |
| Will MAG get one digest or many? | One per company where they are tagged "Tasks" and have open items |
| Rollout? | Everywhere at release; no setting ([design](design.md#post-deploy-steps)) |

---

## Design Principle for the Next Phase

- One place decides "staff of a company"; every picker, check and recipient list uses it.
- Delivery reuses the existing switched-persona check the Access Denied hint already uses, rather than changing
  the task and workflow access rules themselves.
- No new tables, settings or screens.
