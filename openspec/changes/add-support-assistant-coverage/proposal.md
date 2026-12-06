# Support Assistant Coverage — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **Builds on:** [add-support-assistant](../add-support-assistant/proposal.md) (the Support Assistant itself)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- The Support Assistant answers "why" questions from the firm's own records — but today it can only
  look up funds, calls, distributions, commitments, portfolio, documents, investors, KYC and a few more.
- Questions about **deals, open-ended (evergreen) funds, side letters, fees, the fund ledger and
  statements, tasks and notes, and email templates** get "I couldn't find that" or a guess from the
  user guides — the security sweep of 2026-12-06 listed these as gaps.
- The assistant is offered every lookup the user's role allows, **whether or not the firm uses that
  part of CapHive**. A firm without Deals still gets deal lookups; the AI wastes steps on them and can
  suggest screens the firm cannot open.
- Now: the Support Assistant is going live firm by firm; closing the gaps before wider rollout avoids
  a "it can't help with half the app" first impression.

```mermaid
flowchart LR
    Q["Meera asks:<br/>why is this deal stuck?"] --> A["Support Assistant"]
    A --> T{"A lookup for<br/>deals?"}
    T -- "no (today)" --> G["Guesses from<br/>the user guides"]
    T -- "yes (after)" --> R["Reads the deal's<br/>pipeline and answers"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    classDef good fill:#d4edda,stroke:#2e7d32,color:#000
    class G bad
    class R good
```

## What Changes

- **New lookups** (read-only, as the asking user) for eight areas:
  1. Deals and the deal pipeline
  2. Open-ended (evergreen) funds — NAVs, subscriptions and redemptions, dealing days, fund terms
  3. Side letters and their obligations
  4. Fund fees — fee rates per unit class, fees on a capital call, how a remittance's fee was added up
  5. Fund ledger journals and financial statements
  6. Tasks and notes (with their reminders)
  7. Email templates (custom notifications) — which template a notice used
  8. More record types for "who was notified", "what changed" and "where is its workflow" questions
- **Lookups follow the firm's features**: a lookup for an area the firm has not switched on — or the
  user has not been given — is never offered to the assistant, nor to external AI clients (Claude,
  ChatGPT) connected over MCP. This applies to the existing lookups too.
- **Three existing list rules are tightened** so the new lookups cannot inherit a gap (tasks, notes,
  dealing days — see [Resolved Design Decisions](#resolved-design-decisions) D4). The matching
  screens list the same or fewer rows; nobody loses access to their own firm's records.
- Nothing is ever changed by the assistant: every new lookup only reads.

### Key concepts

```mermaid
flowchart TD
    F["Firm feature<br/>(switched on by CapHive)"] --> P["User's module access<br/>(set by the firm's admin)"]
    P --> L["Lookups offered<br/>to the assistant"]
    R["The user's own<br/>visibility rules"] --> L
    L --> A["Answer from the<br/>firm's records"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Lookup | One question the assistant can ask CapHive's records, e.g. "list this deal's investors" | "Show the pipeline of Nova Robotics Series B" |
| Firm feature | A part of CapHive CapHive switches on per firm (Deals, Open-ended funds, Fund ledger…) | Golden Angels has Deals on, Open-ended funds off |
| Module access | Which switched-on parts a user may open, set per user by the firm's admin | Kiran may open Funds but not Deals |
| Feature gate | The rule that offers a lookup only when the firm has the feature AND the user has the module | Kiran's assistant has no deal lookups |
| Visibility rules | What a user may see inside a module (their funds, their deals) — unchanged by this proposal | Meera sees only deals she has access to |
| Record type | The kind of record a "who was notified / what changed" question is about | A Deal, a Task, a Subscription order |

**Feature gate** — its own rules:
- **What:** before every question, the assistant is given only the lookups for areas that are on for
  the firm AND open to the user — the same switches that show or hide the sidebar menus and tabs.
- **Why:** the assistant should never look in, or point the user to, a part of CapHive they don't have.
- **Does NOT cover:** which records inside an area the user sees — that stays with the visibility rules.
- **Example:** Golden Angels has Deals on. Meera has Deals in her module access → deal lookups offered.
  Kiran does not → for Kiran the assistant answers deal questions from the guides only.

### Flow Diagram

How the assistant gets its lookups — before and after:

```mermaid
flowchart LR
    subgraph Before
        B1["Meera asks"] --> B2["Every lookup her<br/>role allows"] --> B3["AI may look in<br/>areas firm lacks"]
    end
    subgraph After
        A1["Meera asks"] --> A2{"Area on for firm<br/>and for Meera?"}
        A2 -- "yes" --> A3["Lookup offered"]
        A2 -- "no" --> A4["Lookup left out"]
    end
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B3 manual
    class A2,A3,A4 new
```

How a "why" question about an uncovered area is answered — before and after:

```mermaid
flowchart LR
    subgraph Before
        B1["Why is this deal<br/>stuck?"] --> B2["No deal lookup"] --> B3["Answer from guides<br/>or escalate"]
    end
    subgraph After
        A1["Why is this deal<br/>stuck?"] --> A2["Reads the deal's<br/>pipeline rows"] --> A3["Answer with the<br/>real figures"]
    end
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B2,B3 manual
    class A2,A3 new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Priya | CapHive admin | Switches firm features on or off (exists today) |
| Arjun | Golden Angels company admin | Sets each user's module access (exists today) |
| Meera | Golden Angels fund manager; has Funds and Deals | Asks the assistant "why" questions |
| Kiran | Golden Angels employee; has Funds, not Deals | Asks the assistant a deal question |
| Sam | CapHive support | Receives escalated conversations |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Support Assistant on<br/>for Golden Angels"]
    end
    subgraph PA["Part A — once (setup, exists today)"]
        A1["A1 Priya sets firm features:<br/>Deals on, Open-ended off"] --> A2["A2 Arjun sets module access:<br/>Meera Deals yes, Kiran no"]
    end
    subgraph PB["Part B — every question"]
        B1["B1 Meera asks a question"] --> B2["B2 Assistant gets lookups<br/>for areas on for her"]
        B2 --> B3{"B3 Lookup for<br/>this area?"}
        B3 -- "yes" --> B4["B4 Reads her records,<br/>shows the working"]
        B3 -- "no" --> B5["B5 Says it can't look that up;<br/>offers support"]
        B5 --> B6["B6 Sam picks up<br/>the escalation"]
    end
    subgraph PC["Part C — if something changes later"]
        C1["C1 Priya turns Open-ended on"] --> C2["C2 Next question has<br/>open-ended lookups"]
        C3["C3 Arjun removes Kiran's Deals"] --> C4["C4 Kiran's next question<br/>has no deal lookups"]
    end
    P0 --> A1
    A2 --> B1
    B4 --> C1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2 once
    class B1,B2,B3,B4,B5,B6 every
    class C1,C2,C3,C4 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Support Assistant switched on for the firm | The assistant itself | add-support-assistant (Admin › Entities › Permissions) |
| Firm features set | Decide which areas exist for the firm | Admin › Entities › Permissions (CapHive) |
| Users' module access set | Decide which areas each user may open | Settings › Users › Edit (firm admin) |
| Records in the area | Something to explain | Normal use of CapHive |

### Part A — once (setup; nothing new)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Priya | Admin › Entities › Golden Angels › Permissions | Ticks Deals, leaves Open-ended funds unticked | Saves the firm's features | Deals menu appears for the firm |
| A2 | Arjun | Settings › Users › Kiran › Edit | Leaves Deals unticked for Kiran | Saves Kiran's module access | Kiran has no Deals menu |

### Part B — every question

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Any page › Support Assistant (S) | Asks "Why is Nova Robotics Series B stuck?" | Saves the question; starts the answer | "Investigating…" |
| B2 | — | (background) | — | Builds the lookups for areas on for the firm AND Meera: Funds, Deals, Documents… not Open-ended | "Looking up deal investors" |
| B3 | — | (background) | — | The AI picks the deal pipeline lookup | Progress label updates |
| B4 | — | (background) | — | Reads only the deal's pipeline rows Meera may see | The answer with the pipeline table (below) |
| B5 | Kiran | Support Assistant | Asks the same question | Kiran has no deal lookups; the AI answers from the user guides, says it cannot look up deal records, offers to pass it on | "I can't look up deal records for you here. Want me to pass this to CapHive support?" |
| B6 | Sam | CapHive support inbox | Picks up Kiran's escalation | (exists today) | The conversation and its summary |

### Part C — if something changes later

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Priya | Admin › Entities › Permissions | Ticks Open-ended funds | Saves the feature | — |
| C2 | Meera | Support Assistant | Asks "Why was Ravi's redemption only part-filled?" | The next question's lookups include open-ended ones | An answer from the dealing day's gate |
| C3 | Arjun | Settings › Users › Kiran | Unticks Funds for Kiran | Saves module access | — |
| C4 | Kiran | Support Assistant | Asks about a capital call | No fund lookups for Kiran now | "I can't look up fund records for you here…" |

- A conversation already open picks up the change on its **next question** — never mid-answer.

### What you see

Meera's answer to B1:

```
┌─ Support Assistant ──────────────────────────────────────────── ✕ ┐
│ You: Why is Nova Robotics Series B stuck?                         │
│                                                                   │
│ Nova Robotics Series B has 12 investors in its pipeline; 5 have    │
│ not moved for over 7 days, all at "Term sheet sent".               │
│                                                                   │
│ ▸ Details                                                         │
│   Stage              Investors   Amount (₹ Cr)   Idle > 7 days     │
│   Term sheet sent        5          9.0              5             │
│   Due diligence          4          6.5              0             │
│   Committed              3          3.0              0             │
│   ─────────────────────────────────────────────────                │
│   Total                 12         18.5    (target 25.0)          │
│                                                                   │
│   18.5 of 25.0 Cr is in the pipeline: 9.0 + 6.5 + 3.0 = 18.5       │
│   The deal is "stuck" because the 9.0 Cr at Term sheet sent has   │
│   had no step completed since 22 Nov 2026.                         │
│                                                                   │
│ Based on app version 4f1c2e0 · data as of 06/12/2026 14:05         │
└───────────────────────────────────────────────────────────────────┘
```

A fee question (fees lookup, item 4):

```
You: Why is Ravi Menon's fee on Capital Call 3 ₹1,18,000?

  Commitment                               ₹1,00,00,000
  Management fee rate (Class A)            2% a year
  Period the call covers                   1 Apr – 30 Sep 2026 = 6 months
  Fee      1,00,00,000 × 2% × 6/12       = ₹1,00,000
  GST      1,00,000 × 18%                = ₹18,000
  Fee on the call     1,00,000 + 18,000  = ₹1,18,000
```

### What goes wrong

- **Kiran asks about a deal (B5).** Kiran's module access has no Deals, so the assistant has no deal
  lookups. It says it cannot look up deal records here and offers escalation — it never guesses
  figures and never explains the access rule (the fixed access reply from add-support-assistant).
- **Fix:** if Kiran should see deals, Arjun ticks Deals on Kiran's user (Settings › Users). Kiran's
  next question has deal lookups.
- **Meera asks about a deal she has no access to.** The lookup returns nothing for that deal; the
  answer is the same as for a deal that does not exist ("I couldn't find that record").

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Switch firm features on | Priya | Once (exists today) |
| 2 | Give users module access | Arjun | Once per user (exists today) |
| 3 | Ask a question | Meera | Every time |

---

## User Stories

### US-1: Ask about a deal's pipeline

**As** Meera, **I want** to ask why a deal is stuck, **so that** I see which investors have stalled and
at which step.

**Acceptance criteria:**
- The answer names the deal, counts investors by step, sums amounts by step, and lists investors idle
  more than the deal's idle threshold.
- Only deals and pipeline rows Meera may open are read; another firm's deal reads as "not found".

### US-2: Ask about an open-ended fund

**As** Meera, **I want** to ask why a redemption was part-filled or what a NAV was, **so that** I can
answer the investor without opening five tabs.

**Acceptance criteria:**
- The answer shows the order's requested and dealt units, the dealing day's gate, and the NAV per unit used.
- Draft NAVs are labelled "draft"; payment instructions (bank details) are never returned.

### US-3: Ask about a side-letter obligation

**As** Meera, **I want** to ask what is due under an investor's side letter, **so that** nothing is missed.

**Acceptance criteria:**
- The answer lists the obligation, its type, next due date, owner team, review and fulfilment status.
- Only firms with the side-letter feature get these lookups.

### US-4: Ask why a fee is what it is

**As** Meera, **I want** to ask why an investor's fee on a call is the amount it is, **so that** I can
explain it to the investor.

**Acceptance criteria:**
- The answer shows the rate for the unit class, the period, the base amount and the arithmetic, and
  names the fee lines added together on the remittance.

### US-5: Ask about the fund ledger or a statement

**As** Meera, **I want** to ask why a statement failed its checks or why a journal is not approved,
**so that** I know what to fix.

**Acceptance criteria:**
- The answer lists the statement's failed checks, or the journal's status, preparer and imbalance.
- Ledger lookups are offered only when the firm has the fund ledger; statement lookups only when it has
  financial statements.

### US-6: Ask about tasks and notes

**As** Meera, **I want** to ask what is overdue for an investor, **so that** I can follow up.

**Acceptance criteria:**
- The answer lists tasks (status, due date, assignee) and notes (date, author, first lines) Meera may see.
- Reminder email addresses are never shown.

### US-7: Ask which email template a notice used

**As** Meera, **I want** to ask why a call notice email said what it said, **so that** I can fix the template.

**Acceptance criteria:**
- The answer names the template that applies (the call's own, else the fund's), its subject, whether it
  is enabled, and the first lines of its text.
- The attachment-password setting is never shown.

### US-8: Only the areas we use

**As** Arjun, **I want** the assistant to offer only the parts of CapHive our firm and each user have,
**so that** it never points anyone to a screen they cannot open.

**Acceptance criteria:**
- A firm without Deals: no deal lookups for anyone. A user without Deals: no deal lookups for them.
- The same holds for external AI clients connected over MCP: they are not even listed.

---

## UI Behavior

### Support Assistant window

No new screen. The window is unchanged; answers use the new lookups.

```
┌─ Support Assistant ──────────────────────────────────── ✕ ┐
│ You: What's overdue for Ravi Menon?                        │
│ ⟳ Looking up tasks                                         │
│ ⟳ Looking up notes                                         │
│                                                            │
│ 2 tasks for Ravi Menon are overdue:                        │
│  • "Collect FATCA form" — due 28/11/2026, Meera, To do     │
│  • "Send Q3 statement"  — due 30/11/2026, Kiran, In progress│
│ Last note: 01/12/2026, Meera — "Called Ravi about the ..."  │
└────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- Progress labels name the kind of lookup ("Looking up tasks"), never a table or code name (as today).
- When an area is off, no progress label for it ever appears.

### Settings › Users › Edit (existing; reference only)

- Module access ticks (Funds, Deals, Investors…) now also decide the assistant's lookups. No change
  to the screen.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Secondaries (interests, offers, sales) and their advisor fees | Gap list item 2 — not requested |
| Investor onboarding, maker-checker, investor notices, payments, integrations | Gap list items 7, 8, 11, 12, 13 — not requested |
| Background job and app error logs | Gap list item 16 — not requested |
| Kanban boards | Deals pipeline steps cover the same stages |
| Any change, approval or send from the assistant | Never — the assistant only reads |
| Explaining why a user can't see something | add-support-assistant (one fixed access reply) |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Fund (open-ended, ledger, statements, fees lookups) | A fund the user may open | Required where a fund is the subject |
| Date window (journals, NAVs, dealing days, tasks) | At most 366 days | Last 90 days |
| Rows returned | At most 100 per lookup | 50 |
| Note and template text | First 300 / 500 characters | — |
| Record type (who was notified / what changed / workflow) | One of the listed types; its area must be on | — |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Firm has the area on, user has the module | Lookups offered; answer from records |
| Firm has the area off | No lookups; answer from guides, offer to escalate |
| User lacks the module | Same as area off, for that user only |
| Record of another firm, or one the user can't see | "I couldn't find that record" (same as missing) |
| Area switched off mid-conversation | Takes effect on the next question |
| Draft NAV | Shown, labelled "draft" |
| External AI client (MCP) for a user without Deals | Deal lookups not listed; calling one by name is "unknown tool" |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| D1 | Which switch decides a lookup? | The same switch the screens use: the user's module access (which already requires the firm feature); firm-only switches (Open-ended funds, Fund ledger, Financial statements, Workflows) where no user switch exists; the side-letter agent switch for side letters |
| D2 | Existing lookups too? | Yes — every lookup, old and new, declares its area |
| D3 | What does the assistant say when an area is off? | That it can't look up those records here, and offers escalation; it does not name switches or explain access |
| D4 | Gaps found in existing list rules | Fixed in the rules themselves (screens and lookups alike): tasks "assigned to me" stay within the firm; a non-admin's notes stay within the firm; dealing days are not listed to investors |
| D5 | Records with no search support | New lookups use fixed filters (fund, status, dates); no model gains new search fields in this change |
| D6 | What "fees" means | Fund fees (rates per unit class, call fees, a remittance's fee lines, fee formulas and entries) — not secondary-sale advisor fees |
| D7 | Sensitive text | Notes and template text are cut to their first lines; reminder email lists, payment instructions and attachment-password settings are never returned |
| D8 | Financial statements list | Limited to funds the user may open (today the list is firm-wide; opening one already checks the fund) |
| D9 | Order of delivery | Phase 1 gate + record types; 2 deals, tasks/notes, templates; 3 open-ended, side letters, fees; 4 ledger and statements |

---

## Capabilities

### New Capabilities

- `ai/mcp-feature-gating`: every MCP lookup (in-app Support Assistant and external clients) is offered
  only when its area is on for the firm and open to the user; record-type lookups refuse a type whose
  area is off.
- `ai/mcp-domain-tools`: read-only lookups for deals, open-ended funds, side letters, fund fees, fund
  ledger and statements, tasks and notes, and email templates; more record types for notifications,
  history and workflow lookups.

### Modified Capabilities

- None in `openspec/specs/` (the Support Assistant's own specs are still in the unarchived
  add-support-assistant change; this change adds alongside them).

---

## Impact

- **The Support Assistant and external AI clients (MCP):** new lookups; lookups filtered by features.
- **Tasks list, notes list, open-ended dealing days list, financial statements list:** list rules
  tightened (D4, D8) — same or fewer rows, never more.
- **No new screens, no data changes, no new settings.**
- **Tests:** the existing MCP drift check gains the new lookups; new security scenarios for each area.

---

## Benefits

1. Meera gets real answers about deals, open-ended funds, side letters, fees, ledger, tasks and templates.
2. The assistant never looks in, or points to, a part of CapHive the firm or user does not have.
3. Three list gaps found during the sweep are closed for the screens too.
4. External AI clients see the same, smaller, relevant set of lookups.

---

## FAQ

| Question | Answer |
|---|---|
| Who gets the new lookups? | Users of firms with the Support Assistant (or MCP) on, for areas their firm has and they may open |
| Do we need to configure anything? | No — the existing feature and module switches decide |
| Can the assistant change a deal, approve a journal or send a notice? | No. Every lookup only reads |
| Will a user see a record they couldn't see on screen? | No. Each lookup uses the same visibility rules as the screens |
| Why did my colleague get a deal answer and I didn't? | Your module access has no Deals; your admin can add it |
| Does anything change on screens? | Only four lists show the same or fewer rows (D4, D8) |
| Does this change pricing or notifications? | No |
| What about secondaries or onboarding? | Not in this change |

---

## Design Principle for the Next Phase

- **One gate, one place:** the area check belongs in the single list both the assistant and MCP use —
  no per-tool checks, no second list.
- **Areas as data:** each lookup's area is declared next to its description (the lookup catalogue),
  not in code branches.
- **Reuse visibility rules:** every lookup reads through the existing screen rules; where a rule is
  missing or wrong (no rule for ledger journal lines, a settings lookup that fails, the D4 gaps), fix
  or reuse the parent record's rule — never write a lookup-only rule.
- **Risk — size:** ~20 new lookups. Keep each one a thin description plus a call; share one list helper.
- **Risk — records without search fields (D5):** fixed filters only; resist adding search fields to
  existing models.
- **Risk — evergreen settings and ledger lines** have no usable list rule: read them through their fund
  or journal, which the user must be able to open.
