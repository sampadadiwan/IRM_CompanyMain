# Support Assistant (code-aware Customer Support chat for GP users) — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md) · source note: `docs/modules/ai/support_assistant.md`
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- GP users' most common support question is **"why"**: *"Why is Ravi K's Q3 closing balance zero?"*,
  *"Why didn't Ravi get the call notice?"*, *"Why is this fee ₹2,34,567?"*.
- Today's **Customer Support chat** (the "Need help?" window on the fund-manager dashboard) can only:
  - search the user guides (*how* a feature works in general);
  - run hand-written SQL on a short list of tables (*what* the numbers are);
  - so it stops at *"there are no Q3 entries"* and can't say **why**.
- The answer to "why" lives in **how the app works out a value** (the code) plus **this client's
  records** (notifications, allocation runs, formulas, approvals, imports): none of which the chat can
  reach today.
- The chat's SQL tool is also the weakest part of it: its client scoping is a hand-built guard.
  Every other data path in the app uses the per-user access rules instead.

```mermaid
flowchart LR
    Q["GP: Why is Ravi K's Q3<br/>closing balance zero?"] --> T["Customer Support chat today"]
    T --> G["User guides:<br/>how balances work in general"]
    T --> S["SQL: 0 ledger entries for Q3"]
    G & S --> A["'There are no Q3 entries.'<br/>(no reason, no next step)"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class A bad
```

---

## What Changes

- The **Customer Support chat stays where it is** (same window, same conversations list, same thumbs
  and "Talk to support" escalation). It becomes the **Support Assistant**: it can now explain *why*.
- It gains two new kinds of reading, both invisible to the GP:
  - **Reads the app's code** (a filtered copy) to learn how a value is worked out.
  - **Reads the client's records through the same data tools external AI clients use** (MCP tools),
    always as the asking user, so it can only see what that user can see in the app.
- It **answers in business language only**: no code, no file names, no secrets, ever.
- It **never explains access**: any "why can't X see / do Y" question gets one fixed reply:
  *"You don't have access to this, or it isn't available to you. Please contact support if you think
  you should."*
- **New data tools** (11) for the records "why" answers depend on: investors, KYC, notifications,
  bounced emails, allocation runs, formulas (list + explain), one ledger entry explained, approvals,
  workflow step, imports, and one record's change history. **External AI clients get them too.**
- **Switched on by CapHive** per client (a new "Support Assistant" permission), on top of the client's
  own AI-integration settings.
- **BREAKING (for the Customer Support chat only):** the chat's raw-SQL data tool is removed and
  replaced by the data tools above. On the production copy no client has this chat switched on
  (0 entities), so no live user is affected.
- **Not changed:** the **LP chat** (LP Assistant window and WhatsApp LP chat), the Assistants page,
  the Support Console, and every other agent. See [What This Feature Does NOT Cover](#what-this-feature-does-not-cover).

### Key concepts

```mermaid
flowchart LR
    U["GP user"] -- "asks 'why'" --> SA["Support Assistant<br/>(the Customer Support chat)"]
    SA -- "how is it worked out?" --> CC["Code copy<br/>(no security code,<br/>no secrets)"]
    SA -- "what are this client's values?" --> DT["Data tools<br/>(as this user)"]
    SA -- "how-to" --> UG["User guides"]
    SA -- "draft answer" --> AF["Answer check<br/>(removes code,<br/>secrets, access talk)"]
    AF -- "business answer" --> U
    SA -. "every read" .-> RL["Read log<br/>(CapHive alerts)"]
    SW["Switches:<br/>CapHive permission +<br/>client AI settings"] -. "must be on" .-> SA
```

| Concept | What it means for you | Example |
|---|---|---|
| **Support Assistant** | The Customer Support chat, upgraded to answer "why" questions | Meera asks why a balance is zero and gets the reason plus what to do |
| **Code copy** | A filtered copy of the app's code the assistant reads to learn rules. Security and sign-in code and secrets are never in it | It reads how closing balance is added up; it can't read how passwords are checked |
| **Data tools** | The same record lookups external AI clients (Claude, ChatGPT) use, run as the asking user | "List allocation runs for Fund I" returns only Golden Angels' runs |
| **Explain-only** | The assistant uses code to reason but answers in plain words | "Closing balance is the total of ledger entries up to the reporting date" — never a method name |
| **Answer check** | A final check on every answer before it is shown | Removes a pasted code block; replaces an access explanation with the fixed reply |
| **Fixed access reply** | The one answer to any access question | "You don't have access to this, or it isn't available to you. Please contact support if you think you should." |
| **Read log** | A record of every lookup the assistant made (what was asked, never the contents) | CapHive is alerted if the assistant tried to open `config/master.key` |
| **Code version** | Which release of the app the assistant read | "Based on app version 425c604" under the answer |

**Explain-only — the rule**
- What: the assistant may read code to work out an answer; the GP only ever sees business words.
- Why: GPs need the rule, not Ruby; quoted code could also carry internal details.
- Does NOT cover: data — the GP's own figures are shown in full (they are the GP's).
- Example: *"Q3 allocations haven't been run for Fund I"* ✓ · *"`AllocationRun.where(...)` is empty"* ✗.

**Fixed access reply — the rule**
- What: any question about who can see or do what gets the fixed reply and nothing else.
- Why: explaining access would describe how clients and roles are kept apart.
- Does NOT cover: "how do I add a user" style how-to questions — those are answered from the user guides.
- Example: *"Why can't Ravi see the capital call?"* → the fixed reply.

### Flow Diagram

**Asking a "why" question — before / after.** Caption: today the chat stops at the "what".

```mermaid
flowchart LR
    subgraph Before
        B1["GP asks why"] --> B2["Search guides"] --> B3["Hand-written SQL<br/>(guarded tables only)"] --> B4["'There are no Q3 entries'"]
    end
    classDef weak fill:#fdecea,stroke:#c62828,color:#000
    class B3,B4 weak
```

```mermaid
flowchart LR
    subgraph After
        A1["GP asks why"] --> A2{"Access question?"}
        A2 -- "yes" --> AX["Fixed access reply"]
        A2 -- "no" --> A3["Read code:<br/>how is it worked out?"]
        A3 --> A4["Data tools as the GP:<br/>ledger, allocation runs…"]
        A4 --> A5["Answer check"]
        A5 --> A6["Reason + figures +<br/>what to do + link"]
    end
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class A3,A4,A5,A6,AX new
```

**Answer timing — before / after.** Caption: the answer now arrives in the background, so a long
investigation never times the page out.

```mermaid
flowchart LR
    subgraph Before
        P1["Ask"] --> P2["Page waits for the whole answer"] --> P3["Answer"]
    end
    subgraph After
        N1["Ask"] --> N2["'Investigating…' bubble at once"] --> N3["Answer replaces the bubble<br/>(30–120 s)"]
    end
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class N2,N3 new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Priya | CapHive admin (`super`) | Switches the Support Assistant on for Golden Angels |
| Arjun | Golden Angels company admin | Turns on AI integration and the Customer Support agent for the firm |
| Meera | Golden Angels Fund Manager (GP user) | Asks "why" questions |
| Sam | CapHive support | Picks up escalated conversations and alerts |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Golden Angels has funds,<br/>commitments, ledger"] --> Z2["Firm has LLM keys in Settings<br/>(or CapHive's are used)"]
    end
    subgraph PA["Part A — once (setup)"]
        A1["A1 Priya: Admin › Entities ›<br/>Golden Angels › permissions:<br/>MCP + Support Assistant"] --> A2["A2 Arjun: Settings ›<br/>AI integration on +<br/>allowed roles"]
        A2 --> A3["A3 Arjun: AI Agents ›<br/>Customer Support › enable + chat"]
        A3 --> A4{"A4 'Need help?' shown<br/>to Meera?"}
        A4 -- "no" --> A5["A5 Check the three switches<br/>and Meera's role"] --> A1
    end
    subgraph PB["Part B — every time"]
        B1["B1 Meera: dashboard ›<br/>Need help? › asks why"] --> B2{"B2 Access question?"}
        B2 -- "yes" --> B3["B3 Fixed access reply"]
        B2 -- "no" --> B4["B4 'Investigating…'"] --> B5["B5 Answer: reason, figures,<br/>what to do, link"]
        B5 --> B6{"B6 Helpful?"}
        B6 -- "👍" --> B7["B7 Done"]
        B6 -- "👎 / Talk to support" --> B8["B8 Sam picks it up"]
    end
    subgraph PC["Part C — if something goes wrong"]
        C1["C1 Assistant tried to read<br/>a secret or blocked path"] --> C2["C2 Sam/Priya get an alert<br/>naming the chat"]
    end
    P0 --> A1
    A4 -- "yes" --> B1
    B5 -.-> C1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef wrong fill:#fdecea,stroke:#c62828,color:#000
    class A1,A2,A3,A4,A5 once
    class B1,B2,B3,B4,B5,B6,B7,B8 every
    class C1,C2 wrong
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Funds and records in CapHive | The assistant explains the firm's own data | Existing data |
| LLM keys | The assistant uses the firm's own AI provider and pays for it | Settings › AI keys (CapHive's are used if blank, as for every assistant) |
| A deployed code copy | The assistant reads the current release | Built automatically on each deploy |

### Part A — once (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Priya | Admin › Entities › Golden Angels › Edit › Permissions | Ticks **Enable MCP** and **Enable Support Assistant** | Saves both permissions | Both ticked |
| A2 | Arjun | Settings › AI Integration | Turns **AI integration (MCP)** on; allowed roles include Fund Manager | Saves the firm's consent | "Saved" |
| A3 | Arjun | AI Agents › Customer Support | Enables the agent and its chat (exists today) | Agent switched on | Agent listed as enabled |
| A4 | Meera | Dashboard | Looks bottom-right | Checks all switches and her role | **Need help? Ask Customer Support** button |
| A5 | Arjun | (if A4 shows nothing) | Re-checks A1–A3 and Meera's role | — | Button appears once all pass |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Dashboard › Need help? | Types *"Why is Ravi K's Q3 closing balance zero in Fund I?"* › Ask | Checks the switches again; queues the investigation | Her question, then an **Investigating…** bubble |
| B2 | System | — | — | Is it an access question? | — |
| B3 | System | — | (access question) | Fixed reply, nothing else | *"You don't have access to this, or it isn't available to you. Please contact support if you think you should."* |
| B4 | System | — | (otherwise) | Reads code (how balances are added up), then Meera's data (ledger entries, allocation runs) as Meera | Bubble stays "Investigating…" |
| B5 | System | — | — | Answer check removes any code/secrets; logs every read | The answer replaces the bubble ([mockup](#what-you-see)) |
| B6 | Meera | Under the answer | 👍 / 👎 / **Talk to support** (exist today) | Records feedback or escalates | Thanks / escalation notice |
| B8 | Sam | Customer Support Escalations (exists today) | Reads the conversation | — | The chat, with its answers |

### Part C — if something goes wrong

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | System | — | The assistant tries a blocked path (e.g. a document told it to) | Refuses the read, logs it as **denied** | Meera sees a normal answer |
| C2 | Priya / Sam | Notifications bell | Opens the alert | — | "Support Assistant: blocked read in Meera's chat (Golden Angels)" |

### What you see

```
┌─ Customer Support ─────────────────────────────── 🕘  ✎  ⤢  ✕ ┐
│                     Why is Ravi K's Q3 closing balance zero in │
│                     Fund I?                             Meera  │
│ ┌ Summary ──────────────────────────────────────────────────┐ │
│ │ Ravi K's closing balance is written by each quarter's     │ │
│ │ allocation run. Q3 allocations have not been run for      │ │
│ │ Fund I yet, so there is no Q3 balance to show.            │ │
│ └───────────────────────────────────────────────────────────┘ │
│ ┌ Q2 closing balance ┐ ┌ Q3 closing balance ┐ ┌ Last run ───┐ │
│ │ ₹1,20,00,000       │ │ none yet (₹0)      │ │ 30/06/2026  │ │
│ └────────────────────┘ └────────────────────┘ └─────────────┘ │
│ Checks                                                         │
│  ✓ Ravi K's commitment is in Fund I                            │
│  ✓ Q2 closing balance exists (30/06/2026)                      │
│  ✗ A Q3 allocation run exists for Fund I                       │
│ What to do                                                     │
│  1. Open Funds › Fund I › Allocations › Run, for the quarter   │
│     ending 30/09/2026.                                         │
│ Details                                                        │
│  | Quarter | Allocation run | Closing balance |                │
│  | Q2 2026 | 30/06/2026     | ₹1,20,00,000    |                │
│  | Q3 2026 | not run        | —               |                │
│ Based on app version 425c604 · data as of 05/12/2026 14:02     │
│ 👍  👎   Talk to support                                        │
│ [Which other investors have no Q3 balance?] [How do I run Q3?] │
├────────────────────────────────────────────────────────────────┤
│ [ Ask a question…                                      ] [Ask] │
└────────────────────────────────────────────────────────────────┘
```

- The answer uses the **same layout as every CapHive assistant**: Summary card, Key figures as stat
  cards, Checks (✓/✗), What to do steps, Details tables, Follow-ups as buttons.


How the figures fit together:
- A closing balance is a ledger entry that each quarter's allocation run writes for each commitment.
- Q2: run on 30/06/2026 → closing balance entry ₹1,20,00,000.
- Q3: no run yet → no closing balance entry → the screen shows ₹0.
- So the fix is the Q3 run, not a data correction.

### What goes wrong

- **The switch is off.** Arjun enables the agent but Priya hasn't ticked *Enable Support Assistant*.
  - What Meera sees: no **Need help?** button.
  - Fix: Priya ticks the permission (A1). The button appears on Meera's next page load.
- **The question is about access.** Meera asks *"Why can't Ravi see the capital call?"*.
  - What Meera sees: the fixed access reply.
  - Fix: she clicks **Talk to support**; Sam explains case by case with the Support Console.
- **The investigation runs too long** (more than 50 lookups, or 4 minutes).
  - What Meera sees: an answer from what it has found so far, saying what it could not
    check.
  - Fix: Meera asks the narrower question it suggests, or clicks **Talk to support**.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Tick Enable MCP + Enable Support Assistant | Priya (CapHive) | Once per client |
| 2 | Turn on AI integration, set allowed roles | Arjun (client admin) | Once |
| 3 | Enable the Customer Support agent and chat | Arjun | Once (exists today) |
| 4 | Ask a question | Meera | Every time |

---

## User Stories

### US-1: Ask why a figure is what it is

**As a** Fund Manager, **I want** to ask why a balance, fee or status has its value, **so that** I can
fix it myself without raising a ticket.

**Acceptance criteria:**
- The answer uses the Assistants' answer layout: **Summary** (the reason), **Key figures** (stat
  cards with my own numbers), **Checks** (✓/✗ for what was compared), **What to do** (numbered steps
  naming the screen and button), **Details** (tables), **Follow-ups** (buttons) — leaving out any
  section with nothing to say, exactly as the other assistants do.
- No code, file names, class or method names, column names or SQL appear in the answer.
- Under the answer: *"Based on app version `<short version>` · data as of `<date time>`"*.

### US-2: Only my firm's data, only what I can see

**As a** Fund Manager, **I want** the assistant to see exactly what I can see in the app, **so that**
it never shows another firm's or a restricted record.
- A record outside my access is answered exactly like one that doesn't exist: *"I couldn't find that
  record."* — the answer never says whether it exists.

### US-3: Access questions get the fixed reply

**As** CapHive, **we want** every access question answered with the fixed reply, **so that** our
access rules are never described.
- The reply is exactly: *"You don't have access to this, or it isn't available to you. Please contact
  support if you think you should."*
- If a drafted answer explains roles, permissions or access anyway, the whole answer is replaced by
  the fixed reply.

### US-4: Secrets never leave

**As** CapHive, **we want** no secret ever shown, **so that** a planted instruction in a document can't
extract keys.
- Secret-shaped text in a draft answer is removed and CapHive is alerted.
- A blocked read (outside the code copy, a security file) is refused and logged; repeated blocks alert.

### US-5: CapHive switches it on per client

**As** a CapHive admin, **I want** a per-client *Enable Support Assistant* permission, **so that** code
reading is opted into separately.
- Without it (or without the client's AI-integration consent, or with a role not allowed), the
  **Need help?** button isn't shown and a direct request is refused.

### US-6: Long investigations don't freeze the page

**As** a Fund Manager, **I want** to see "Investigating…" at once and the answer when ready.
- The question box is disabled until the answer arrives; I can close and reopen the window and the
  answer is in the conversation.

### US-7: Escalation still works

**As** a Fund Manager, **I want** 👍/👎 and **Talk to support** to work as today.
- An investigation that hits the lookup cap is auto-escalated, as today.

### US-8: External AI clients get the new data tools

**As** a GP using Claude or ChatGPT over MCP, **I want** the new tools (notifications, allocation
runs, formulas, …), **so that** my AI client can answer the same questions.
- They obey the same switches and the same per-user access as the existing tools.
- The code tools are **never** offered to external clients.

### US-9: The LP chat is unchanged

**As** an LP, **I want** my LP Assistant chat (web and WhatsApp) to behave exactly as today.
- Same tools, same answers, same timing (no "Investigating…" bubble), same window.

---

## UI Behavior

### Dashboard › "Need help?" window (Customer Support)

See the mockup under [What you see](#what-you-see). HTML mocks: `mocks/` in this change.

**Behavior notes:**
- Same window, conversation list, New chat, Maximise and Close as today; the title is the agent's
  configured name ("Customer Support" by default).
- On Ask: the question appears, then an **Investigating…** answer bubble with a spinner; the Ask
  button is disabled. When the answer arrives it replaces the bubble in place (no page reload).
- A failed or timed-out turn reads **Not answered** with the reason, and the question goes back in
  the box (as today).
- The muted *"Based on app version …"* line sits under each new answer, above 👍/👎.
- Empty state suggestions (existing feature) gain three examples:
  "Why is an investor's closing balance zero?", "Why didn't an investor get a call notice?",
  "Why is this fee what it is?".

### Admin › Entities › Edit › Permissions

```
┌─ Permissions ───────────────────────────────────────────┐
│ ☑ Enable MCP                                             │
│ ☑ Enable Support Assistant   (code-aware support chat)   │
│ ☐ Enable Support                                         │
└──────────────────────────────────────────────────────────┘
```
- One new checkbox, same style as the existing permission checkboxes.

### Notifications bell (CapHive `super` users)

```
🔔 Support Assistant: blocked read in Meera Shah's chat (Golden Angels) — 2 paths
```
- Links to the read log entry for that chat (admin screen). Never shows file contents.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| The LP Assistant chat (web and WhatsApp) — **unchanged** | Not in scope; guarded by its existing features |
| The Assistants page assistants (Fund, Portfolio, …) | Unchanged |
| The Support Console (CapHive staff) | Unchanged; only its code-copy builder is reused |
| Explaining access, roles or permissions | Never (fixed reply); CapHive support explains case by case |
| Changing data (the assistant only reads) | Not planned |
| Showing code or file references to GPs | Never (explain-only) |
| A user-guide search tool for external MCP clients | Not needed: the chat already has guide search |
| Code tools for external MCP clients | Never |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Question | 1–2,000 characters | — |
| Lookups per answer | At most 50; then it answers from what it found | 50 |
| Questions per user per day | At most 50; then "You've reached today's limit of 50 questions. Please try again tomorrow or contact support." | 50 |
| Answer time | At most 5 minutes; then "Not answered: timed out" | 300 s |
| Code read per lookup | At most 300 lines; search at most 50 hits | — |
| Change-history lookup | Needs one named record of an allowed type; latest 50 changes | — |
| Notifications lookup | Needs a record or a date window | — |
| Permission *Enable Support Assistant* | CapHive admins only | Off |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| All switches on, allowed role | **Need help?** button; answers as above |
| *Enable Support Assistant* off | No button; a direct request: "Access Denied" |
| Client's AI integration off, or role not allowed | No button |
| Access question | Fixed access reply only |
| Record outside the user's access | "I couldn't find that record." (same as a missing one) |
| Answer would be mostly code | "I couldn't explain this without showing internal details. Please contact support." |
| Secret-shaped text in the draft | Removed; CapHive alerted |
| More than 50 lookups | Answered from what it found |
| Deploy during an answer | The answer finishes on the version it started with |
| WhatsApp Customer Support conversation | Same rules and answers, plain-text formatting (as today) |
| LP chat (web/WhatsApp) | Exactly as today |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Where it lives | **Upgrade the Customer Support chat** (user, 2026-12-05) — not a new Assistants-page type. One support chat for GPs |
| 2 | LP chat | **Must not change** (user, 2026-12-05). Every change is behind the Customer Support agent type |
| 3 | Whose LLM keys | The client's own (note decision 1), as the chat does today |
| 4 | Shared MCP switches | One shared check for `/mcp` and this chat (note decision 2) |
| 5 | Code coverage | All code except security/sign-in code and secret files (note decision 3) |
| 6 | Change history | Read through the record the user may see, never the audit list (note decision 4) |
| 7 | Access questions | Fixed reply, never explained (note decision 6) |
| 8 | The chat's SQL tool | Removed; data comes only from the per-user data tools |
| 9 | Gates | One set: CapHive *Enable MCP* + *Enable Support Assistant*, client AI integration on, role allowed, agent enabled. No half-on mode |
| 10 | WhatsApp | The Customer Support WhatsApp conversation gets the same assistant (it already runs in the background) |
| 11 | Window title | Stays the agent's configured name; "Support Assistant" is the feature name |
| 12 | Web answers | Move to the background with an "Investigating…" bubble — Customer Support only |
| 13 | Answer format | **Reuse the Assistants' answer layout** (user, 2026-12-05): summary, stat cards, checks, what to do, tables, follow-ups — no new format |

---

## Capabilities

### New Capabilities

- `ai/support-assistant`: the code-aware Customer Support chat — gates, data and code reading,
  explain-only answers, the fixed access reply, the answer check, the read log and alerts, background
  answers, and the LP-chat-unchanged guarantee.
- `ai/mcp-coverage-tools`: the 11 new MCP data tools (what each returns, required narrowing filters,
  per-user scoping, no secret fields), available to external MCP clients and the assistant.

### Modified Capabilities

- None. (No existing spec covers the Customer Support chat or the MCP server; the Support Console's
  behaviour is unchanged.)

---

## Impact

- **Customer Support chat** (dashboard window and its WhatsApp conversation): new tools, background
  answers, answer check, version line.
- **AI integration (MCP)**: 11 new tools for external clients; the switch checks are shared with the chat.
- **Admin › Entities**: one new permission checkbox.
- **Deploys**: each deploy builds a filtered code copy and scans it for secrets; a finding keeps the
  previous copy live.
- **Notifications**: a new CapHive alert for blocked reads and removed secrets.
- **Unchanged**: LP chat, Assistants page, Support Console, all other agents.

---

## Benefits

1. GPs get the **reason and the fix**, not just the number — fewer support tickets.
2. **No cross-client risk from hand-written SQL**: every lookup obeys the user's own access.
3. External AI clients (Claude, ChatGPT) answer more questions through the new tools.
4. CapHive sees every lookup and is alerted on anything suspicious.
5. Usage is on the client's own AI bill, like every other assistant.

---

## FAQ

| Question | Answer |
|---|---|
| Who can use it? | GP users whose firm has *Enable MCP* + *Enable Support Assistant* (CapHive), AI integration on (firm), an allowed role, and the Customer Support agent enabled |
| Does the LP chat change? | No. Same tools, answers, timing and window, on web and WhatsApp |
| Can it see another firm's data? | No. Every lookup runs as the asking user; a record they can't see looks like one that doesn't exist |
| Can it show our code or secrets? | No. Secrets and security code are never in its copy; answers are checked before they are shown |
| Why won't it explain why someone can't see something? | Explaining access would describe how firms and roles are kept apart. It gives the fixed reply; CapHive support explains case by case |
| Who pays for the AI? | The client, through their own LLM keys (CapHive's if none are set), as for every assistant |
| What happens to existing Customer Support conversations? | They stay in the conversation list; new questions get the new behaviour |
| What if the answer is wrong? | It always shows the user's own figures so they can be checked; 👎 and **Talk to support** work as today |
| Does it change anything for external AI clients? | They get 11 new data tools. They never get the code tools |
| Is anything migrated? | One new permission bit and a read-log table; no existing data changes. See [design](design.md) |
| How is it rolled out? | Phase 0 spike, then three phases; enabled per client, one friendly client first. See [design](design.md) |

---

## Design Principle for the Next Phase

- **Reuse, don't rebuild:** the chat window, conversation storage, feedback, escalation, judge and
  LLM-key handling all exist. The design adds tools and checks, not a new chat.
- **Risk — the shared chat engine:** the Customer Support and LP chats share one engine. Every change
  must sit behind the Customer Support provider (opt-in hooks with today's defaults), and the LP
  features must run unchanged as the guard.
- **Risk — two tool systems:** the MCP tools and the chat's tools are different shapes. One small
  bridge, generated from the ontology; no hand-written copies.
- **Risk — 11 new tools:** each is ontology YAML + a thin tool + an existing policy; no bespoke query code.
- **Risk — background answers:** reuse the Assistants page's job-and-broadcast pattern rather than a
  new mechanism.
