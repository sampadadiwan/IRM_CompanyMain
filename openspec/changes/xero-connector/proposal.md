# Xero Connector (portfolio-company books → KPIs): Proposal

> **Audience:** Business team, product, QA, support. Non-technical.
> **Companion document:** [Design](design.md) · [Business rules](business-rules.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey).**
> **Milestone:** M3 of the [integration showcase](../integration-showcase/proposal.md). Builds on
> [`integration-connections`](../integration-connections/proposal.md), [`integration-simulated-systems`](../integration-simulated-systems/proposal.md) and
> [`salesforce-connector`](../salesforce-connector/proposal.md) (scheduled fetch, review list).
> **Replaces** part B (portfolio-company KPIs) of [`xero-pull-sync`](../xero-pull-sync/proposal.md); its part A
> (fund books → account entries) stays there, to be re-based on the same foundation.

> **Planning phase: no code changes.**

---

## Why

- Fund teams chase portfolio companies every quarter for their numbers, then retype the replies
  into CapHive as KPIs. Many early-stage companies keep their books in **Xero**.
- If a company connects its Xero once, CapHive can read its monthly profit and loss and cash every
  day: no chase email, no retyping, and monthly instead of quarterly figures.
- The figures still need a person's eye: books get corrected, and early months are often draft. So
  pulled figures arrive **unapproved**, and the fund team approves them the way it approves uploaded
  KPIs today.
- Founders aren't CapHive users. They need a simple, safe way to connect their Xero without an account.

## What Changes

- **Connect a company's Xero**, two ways:
  - a fund admin sends the founder a **connect link** (valid 7 days); the founder opens it, signs in
    to Xero and allows read access — no CapHive account needed;
  - or an admin with access to the company's Xero connects it directly.
- **Pick the organisation:** Xero lets a person see several organisations; CapHive asks which one is
  this company's.
- **Map accounts to KPIs once:** each Xero account (Sales, Cost of goods sold, Wages, Business bank
  account…) is mapped to one of the company's KPIs, or ignored. CapHive suggests the obvious ones
  from the account type; several accounts can add up to one KPI.
- **Every day** CapHive reads the last three closed months and fills a **monthly KPI report** for each,
  with the KPIs **unapproved** and marked "from Xero". The fund team approves them as today.
- **Corrections:** if the accountant changes a month in Xero, an unapproved figure simply updates;
  an **already approved** figure is never changed silently — the difference goes to the **Review**
  list ("Revenue for Oct 2026 changed in Xero: 12,40,000 → 12,90,000"), where an admin applies it
  (it becomes unapproved again) or dismisses it.
- **No chase:** a company whose Xero has filled the period counts as having reported.
- **Health:** an expired or removed Xero connection shows **Needs reconnecting**, admins are told, and
  the admin can send a fresh connect link.
- **Simulated Xero** with a chart of accounts and monthly amounts that can be edited in its console,
  and the showcase demo "Portco books → KPIs".

### Key concepts

```mermaid
flowchart LR
    L["Connect link<br/>(for the founder)"] --> C["Xero connection<br/>(one company, one organisation)"]
    C --> M["Account mapping<br/>Xero account → KPI"]
    C --> F["Daily fetch<br/>last 3 closed months"]
    M --> F
    F --> R["Monthly KPI report<br/>KPIs unapproved"]
    R -->|"Approve (as today)"| A["Approved KPIs"]
    F -->|"approved figure<br/>changed in Xero"| V["Review list"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Connect link | A one-time web address the founder opens to connect Xero | valid until Nov 28, 2026 |
| Organisation | The company's books in Xero | "Rhea Tech Pvt Ltd" |
| Account mapping | Which Xero accounts make up which KPI | Sales + Other revenue → Revenue |
| Monthly KPI report | The month's KPIs for the company, as today | Oct 2026: Revenue 12,40,000 (from Xero, unapproved) |
| Changed after approval | An approved month that Xero now shows differently | Revenue Oct 2026: 12,40,000 → 12,90,000 |

**Connect link**
- What: a signed address for one company, from one fund, valid 7 days, used once.
- Why: founders connect their own Xero without a CapHive account.
- Does NOT: show any fund or company data, or let anyone into CapHive.
- Example: Meera sends it to Rhea Tech's CFO; the CFO connects in 2 minutes.

**Account mapping**
- What: every Xero account the company uses is mapped to a KPI, ignored, or left to decide.
- Why: every company's chart of accounts is different; the fund's KPIs are the same.
- Does NOT: change Xero, or invent KPIs the fund hasn't set up (an admin can add the standard set).
- Example: 200 Sales → Revenue; 310 Cost of goods sold → COGS; 477 Wages + 493 Travel → Operating expenses; 090 Business bank → Cash.

### Flow Diagram

*A company's monthly figures reaching CapHive.*

```mermaid
flowchart LR
    subgraph Before
        A1["Quarter ends"] --> A2["Fund sends<br/>KPI request"] --> A3["Founder fills<br/>the template"] --> A4["Fund checks<br/>and approves"]
    end
    subgraph After
        B1["Month closes<br/>in Xero"] --> B2["CapHive reads it<br/>next morning"] --> B4["Fund checks<br/>and approves"]
    end
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    classDef new fill:#e8f5e9,stroke:#2e7d32,color:#000
    class A2,A3 manual
    class B2 new
```

---

## Workflow Journey

**Who is involved**

| Person | Role | What they do here |
|---|---|---|
| Meera Shah | Alpha Capital, company admin | Sends the connect link, maps accounts, applies corrections |
| Raj Iyer | Alpha, portfolio team | Approves KPIs (as today) |
| Kiran | Rhea Tech, CFO (not a CapHive user) | Opens the link, connects Xero |
| Rhea Tech's accountant | In Xero | Closes the books each month |

```mermaid
flowchart TD
    subgraph SA["Part A — once"]
        A1["A1 Meera: Connect Xero<br/>on Rhea Tech › Send link"] --> A2["A2 Kiran opens the link,<br/>signs in to Xero, allows"]
        A2 --> A3{"Several<br/>organisations?"}
        A3 -->|"yes"| A4["A4 Kiran picks Rhea Tech Pvt Ltd"]
        A3 -->|"no"| A5
        A4 --> A5["A5 Connected"]
        A5 --> A6["A6 Meera maps accounts<br/>(suggestions, Confirm)"]
    end
    subgraph SB["Part B — every day, automatic"]
        B1["B1 CapHive reads the last<br/>3 closed months"] --> B2["B2 Monthly KPI reports,<br/>KPIs unapproved"]
    end
    subgraph SC["Part C — every month, by a person"]
        C1["C1 Raj reviews and approves<br/>(as today)"]
    end
    subgraph SD["Part D — if the books change later"]
        D1["D1 Accountant corrects Oct"] --> D2{"Oct approved?"}
        D2 -->|"no"| D3["D3 Figure updates"]
        D2 -->|"yes"| D4["D4 Review: Apply or Dismiss"]
    end
    A6 --> B1
    B2 --> C1
    C1 --> D1
```

**Before you start**
- Integrations on for Alpha; Rhea Tech is a portfolio company with KPIs set up (or the admin adds
  the standard set during mapping).
- The simulated Xero needs nothing.

**Part A — once**

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Meera | Rhea Tech › KPIs › **Connect Xero** › Send link | Enters Kiran's email | Emails a 7-day link | "Connect link sent to kiran@rheatech.in (valid until Nov 28, 2026)" |
| A2 | Kiran | The link | **Connect Xero**, signs in, **Allow** | Xero asks Kiran to approve read access | — |
| A4 | Kiran | Back on CapHive | Picks "Rhea Tech Pvt Ltd" | Saves the connection for Rhea Tech | "Rhea Tech's Xero is connected. You can close this page." |
| A6 | Meera | Integrations › Xero · Rhea Tech › **Mapping** › Suggest | Confirms 6 suggestions | Saves the mapping | "6 accounts mapped" |

**Part B — automatic:** every morning CapHive reads Aug, Sep, Oct (the last three closed months) and fills
those months' KPI reports. Activity: "Sync · read 3 months · written 18 · skipped 0".

**Part C — by a person:** Raj opens Rhea Tech's Oct 2026 KPI report and approves the unapproved
figures, exactly as for an upload.

**Part D — corrections:** the accountant changes Oct revenue. If Oct wasn't approved yet, the
figure updates. If it was, Review shows "Revenue · Oct 2026 · 12,40,000 → 12,90,000"; **Apply** sets
12,90,000 as an unapproved figure for Raj to approve again; **Dismiss** keeps 12,40,000.

**What the user sees**

```
 Xero · Rhea Tech Pvt Ltd                                   [Sync now] [Send connect link]
 [ Mapping ] [ Review (1) ] [ Activity ]

 Mapping                                                     [Suggest] [Add standard KPIs]
 Xero account                   Type          Maps to                  Oct 2026
 200 Sales                      Revenue       Revenue          ▾        11,90,000
 260 Other revenue              Revenue       Revenue          ▾            50,000
 310 Cost of goods sold         Direct cost   COGS             ▾         4,10,000
 477 Wages and salaries         Expense       Operating expenses ▾       3,20,000
 493 Travel                     Expense       Operating expenses ▾          45,000
 090 Business bank account      Bank          Cash             ▾        58,00,000
                                                                Revenue = 11,90,000 + 50,000 = 12,40,000
```

**What goes wrong**
- **Link expired:** Kiran sees "This link has expired. Ask Alpha Capital for a new one." Meera sends another.
- **Kiran removes CapHive in Xero:** the next fetch is refused; the connection shows Needs reconnecting,
  admins are told once; Meera sends a new link.
- **Xero's renewal lapses after 60 days without use:** cannot happen while the daily fetch runs; if
  the connection was paused for longer, it shows Needs reconnecting.
- **Unmapped account:** its figures are not imported; the Mapping tab lists it as "Not mapped" with
  this month's amount, so nothing is silently lost.

**Summary: the minimum actions**

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Send a connect link | Company admin | Once per company |
| 2 | Connect Xero | Founder / CFO | Once |
| 3 | Map accounts | Company admin | Once, then when a new account appears |
| 4 | Approve KPIs | Portfolio team | Monthly (as today) |
| 5 | Apply or dismiss corrections | Company admin | When Xero changes an approved month |

---

## User Stories

- As a **fund admin**, I send a founder one link and their numbers arrive every month.
- As a **founder**, I connect Xero in two minutes without creating an account.
- As the **portfolio team**, I approve monthly figures I didn't have to type.
- As a **fund admin**, I'm told when an approved month changes in Xero and decide what to do.
- As **sales**, I demo all of this with the simulated Xero.

## UI Behavior

- **Portfolio company › KPIs:** a "Connect Xero" button (send link / connect myself), and the
  connection's health once connected.
- **Connection page:** Mapping, Review, Activity tabs; Sync now; Send connect link.
- **Mapping tab:** every account seen (code, name, type, latest month's amount), a KPI picker per
  account (or Ignore), Suggest, Add standard KPIs, and the sum per KPI for the latest month.
- **KPI reports:** Xero-sourced KPIs show "from Xero"; approval is unchanged.
- **Founder pages:** the link page, Xero's sign-in, the organisation picker, a "connected" page —
  CapHive branding, no menus, no data.

## What This Feature Does NOT Cover

- Fund books → account entries (`xero-pull-sync` part A).
- Writing anything to Xero.
- Budgets, forecasts or tracking categories from Xero (actuals only).
- Currency conversion: figures are stored in the organisation's currency; a company reporting in
  another currency is flagged on the Mapping tab (KPI currency handling stays as today).
- AI-suggested mappings (rule-based suggestions only in this change).
- QuickBooks (a later connector on the same shape).

## Validation Rules

- A connect link is valid for 7 days and works once; a used or expired link says so.
- One Xero organisation can be connected to one company per firm: "That Xero organisation is already
  connected to <company>."
- A mapping targets a KPI of that company; an account maps to at most one KPI.

## Behavior Rules

- Only closed months are read (never the current month); the last three each day.
- Unapproved KPIs from Xero are updated when Xero changes; approved ones never are (Review instead).
- A KPI with no mapped account is not created; a mapped account with no amount counts as 0.
- Uploaded KPIs (not from Xero) are never changed by a fetch; a month already reported by upload
  shows a Review item for each differing figure instead.
- Paused / Needs reconnecting / Disconnected connections don't fetch.

## Resolved Design Decisions

| Question | Decision |
|---|---|
| Who connects? | The founder through a link, or an admin directly |
| Which months? | The last 3 closed months, daily |
| Approved months changed in Xero? | Review list, never silent |
| Monthly or quarterly reports? | Monthly reports (CapHive's existing cumulation builds quarters on approval) |
| Owner of the connection | The portfolio company |

## Capabilities

### New Capabilities

- `integrations/xero`: the Xero connector — connect link, sign-in and organisation choice, account
  mapping, daily fetch into monthly KPI reports, corrections, and the simulated Xero.
- `integrations/field-mapping`: mapping another system's fields or accounts to CapHive targets, with
  suggestions, ignore and sums — first used by Xero accounts → KPIs.

### Modified Capabilities

- `integrations/crm-matching` (from `salesforce-connector`, not yet archived): the review list gains a
  second kind of item, "changed after approval", with Apply / Dismiss.
- `integrations/showcase` (from `integration-showcase`): the M3 scenario becomes available.

## Impact

- Portfolio company KPI pages gain Connect Xero; Settings › Integrations lists Xero connections.
- KPI reports may now be created by the daily fetch (monthly, Actual, from Xero).
- Two founder-facing pages without sign-in (the link page and the organisation picker).
- A new email: the connect link to the founder.

## Benefits

- No quarterly chase for connected companies; monthly figures for free.
- No retyping; corrections in the books are visible, never silent.
- The mapping is done once per company and reused.

## FAQ

**Q: Does CapHive see everything in the company's Xero?**
It asks Xero for read access to the accounting reports and the chart of accounts only, and stores only
the mapped monthly totals as KPIs.

**Q: Can a founder take access back?**
Yes, in Xero (Settings › Connected apps). CapHive then shows Needs reconnecting.

**Q: What does the founder's link reveal?**
Only the fund's and the company's names. It can't be used to sign in to CapHive.

**Q: Is anything emailed to investors?**
No. The only new email is the connect link to the founder, sent by the admin.

**Q: Xero's limits?**
Each organisation has its own limits (60 calls/minute, 5,000/day); a daily fetch uses about 5 calls.
Xero limits uncertified apps to 25 connected organisations — certification is a business step before
wide rollout (post-deploy note).

## Design Principle for the Next Phase

- **Reuse M1/M2:** connection, health, scheduled fetch, review list, simulator framework, KPI approval
  and KPI reports already exist.
- **Watch for:** the userless founder flow (signed link, its own sign-in state), Xero's rotating renewal
  token (renew under a lock, store the new one every time), organisation choice after sign-in,
  and keeping the mapping table generic (Salesforce field mapping later).
- **Keep it DRY:** one session-renewal service for Salesforce and Xero.
