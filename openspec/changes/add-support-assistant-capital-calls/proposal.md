# Support Assistant: capital calls from start to end — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- The Support Assistant can already troubleshoot allocation runs end to end. For capital calls it can only
  **list** records, plus answer two narrow questions: "did the notice go out?" and "why is this remittance Pending?".
- The questions fund teams actually ask about a call go unanswered today, or get a guess:
  - "What's left to do on Drawdown 3?"
  - "Why is Ravi called ₹4,20,000 and not ₹5,00,000?"
  - "Why isn't Ravi in this call at all?"
  - "Why did Ravi get no units?"
  - "If we call 10% next month, who gets capped?"
- Every answer already exists in CapHive. The journey step bar knows the step, the call stores each investor's
  working, and the unit engine lists its skip reasons. The assistant just can't read any of it.
- Why now: the allocation work proved the pattern (lookups do the reasoning, a guide tells the assistant the order,
  and the assistant only relays). Capital calls are the busiest GP workflow.

```mermaid
flowchart LR
  Q["Meera: 'What's left on Drawdown 3?'"] --> T["Today: assistant lists remittances,<br/>counts by itself, may miss a blocker"]
  T --> X["Meera checks 4 tabs by hand"]
  classDef bad fill:#fdecea,stroke:#c62828,color:#000
  class T,X bad
```

## What Changes

- The assistant gets **five new read-only lookups**, one for each kind of capital-call question:
  1. **Preview a call** before it is created: who would pay what, who is capped, and what would block it later.
  2. **Diagnose a call**: the step it is on, what blocks the next step, which investors are the exception, and the
     button to press.
  3. **Explain one investor's amount**: the working, line by line.
  4. **Why an investor has no remittance** in a call.
  5. **Why an investor got no units.**
- A new **capital calls guide** tells the assistant which lookup to use for which question, and how to answer.
- The assistant stays **read-only** (decided 2026-12-15). It never creates, approves, sends, verifies or allocates.
  It names the button and links the screen.
- Existing lookups (notice status, fees, payments) are reused, not rewritten.
- No screen changes. Answers appear in the existing **Need help?** chat window.
- Nothing about how calls are created, approved or computed changes.

### Key concepts

```mermaid
flowchart TD
  F["Fund"] --> CL["Closes<br/>(first close, second close…)"]
  F --> C["Commitment (folio)<br/>what an investor promised"]
  CC["Capital call"] -->|"one per investor"| R["Remittance"]
  C --> R
  R --> N["Call notice"]
  R --> P["Payments"]
  P --> V["Verified"]
  V --> U["Fund units"]
  CC --> J["Journey<br/>12 steps"]
  CC -.->|"left out"| EX["Excluded investor"]
  C -.->|"nothing left to call"| CAP["Capped"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Capital call | A demand for money from a fund's investors | "Drawdown 3": 10% of commitments, due 15 Jan |
| Remittance | One investor's share of one call, with their notice, payments and status | Ravi Shah, Drawdown 3: ₹4,20,000 |
| Call basis | How the amounts are worked out | Percentage of Commitment / Upload / Investable Capital Percentage |
| Close | A group of investors admitted together; a call can cover some closes only | Drawdown 3 covers "First Close" only |
| Excluded investor | Someone deliberately left out of a call | A defaulting investor |
| Cover shortfall | Whether the others make up what an excluded or capped investor doesn't pay | On: the others pay ₹80,000 more between them |
| Capped (cap at undrawn) | Nobody is called more than what is left uncalled on their commitment | Ravi has ₹4,20,000 left, so 10% (₹5,00,000) is cut to ₹4,20,000 |
| Notifiable | A remittance that gets a notice and an email (the commitment isn't set to Skip Doc Gen) | 40 of 42 are notifiable |
| Verified | The team confirmed the money arrived; only verified money counts as collected | Paid but not verified: still "Pending" |
| Journey | The call's 12-step tracker on its page (Create remittances → … → Allocate units) | Step 8 of 12: Send notices |
| Lookup | A question the assistant asks CapHive; it returns facts, never guesses | "Diagnose Drawdown 3" |

**Journey (step tracker)**
- What: the step bar on the call page. It works out from the call's own data which of 12 steps is done.
- Why it matters here: the assistant reads the **same** checks, so it can never disagree with the bar.
- Not covered: it does not move a call forward; people still press the buttons.
- Example: "Generate notices: 38 of 40 generated, 2 investors have unverified KYC."

**Cap and cover shortfall**
- What: a call never asks for more than an investor has left. With cover on, the gap is spread over the others.
- Why: explains why an investor's amount differs from "10% of their commitment".
- Not covered: calls created before the cap existed (they have no stored working; the assistant says so).
- Example: Ravi: 10% of ₹50,00,000 = ₹5,00,000. Already called ₹45,80,000, so he has ₹4,20,000 left and is cut by ₹80,000.

### Flow Diagram

Asking "what's left on this call?" — before and after:

```mermaid
flowchart LR
  A["Meera asks"] --> B["Assistant lists remittances"] --> C["Meera opens Remittances,<br/>Documents, Notification tabs"] --> D["Works out the blocker herself"]
  classDef manual fill:#fdecea,stroke:#c62828,color:#000
  class C,D manual
```

```mermaid
flowchart LR
  A["Meera asks"] --> B["Assistant diagnoses the call<br/>(same checks as the step bar)"] --> C["Answer: step, blocker,<br/>who, which button (link)"]
  classDef new fill:#d4edda,stroke:#2e7d32,color:#000
  class B,C new
```

"Why is this investor's amount X?" — before and after:

```mermaid
flowchart LR
  A["Meera asks"] --> B["Assistant reads the remittance,<br/>does the maths itself"] --> C["May be wrong:<br/>misses the cap"]
  classDef manual fill:#fdecea,stroke:#c62828,color:#000
  class B,C manual
```

```mermaid
flowchart LR
  A["Meera asks"] --> B["Assistant reads the stored working"] --> C["Answer: each line,<br/>no maths by the assistant"]
  classDef new fill:#d4edda,stroke:#2e7d32,color:#000
  class B,C new
```

---

## Workflow Journey

One call, Golden Angels Fund I, from planning to units, with the questions Meera asks at each stage.

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera Iyer | GP fund operations, Support Assistant switched on | Runs the call, asks the assistant at each stage |
| Arjun Rao | GP approver (maker–checker) | Approves the call; not the person who prepared it |
| Ravi Shah | Investor (folio GA-17), ₹50,00,000 committed | Pays; never talks to the assistant |
| Support Assistant | Read-only helper in the Need help? window | Answers, names the button, links the screen |

### The journey on one page

```mermaid
flowchart TD
  subgraph P0["Before you start (exists today)"]
    Z1["Fund with commitments in closes"]
    Z2["Support Assistant switched on for Meera"]
  end
  subgraph PA["Part A — planning (before the call exists)"]
    A1["A1 Ask: 'what if we call 10%?'"] --> A2["A2 Assistant previews:<br/>amounts, capped, warnings"]
    A2 --> A3{"A3 Warnings to fix first?"}
    A3 -- "yes" --> A4["A4 Fix KYC / subscribers / template"] --> A1
    A3 -- "no" --> A5["A5 Create the call (New Capital Call)"]
  end
  subgraph PB["Part B — every call: remittances to notices"]
    B1["B1 Ask: 'what's left?'"] --> B2["B2 Assistant diagnoses:<br/>step + blocker + button"]
    B2 --> B3["B3 Meera presses the named button"]
    B3 --> B1
    B2 --> B4["B4 Ask: 'why is Ravi ₹4.2L?' / 'why no Ravi?'"]
  end
  subgraph PC["Part C — every call: money to units"]
    C1["C1 Ask: 'who hasn't paid?'"] --> C2["C2 Verify, Allocate Units"]
    C2 --> C3["C3 Ask: 'why no units for Ravi?'"]
  end
  subgraph PD["Part D — if something changes later"]
    D1["D1 Commitment edited after the call"] --> D2["D2 Assistant: 'Recompute Call would change it'"]
  end
  P0 --> A1
  A5 --> B1
  B2 -->|"all notices sent"| C1
  C3 --> D1
  classDef plan fill:#e3f2fd,stroke:#1565c0,color:#000
  classDef every fill:#d4edda,stroke:#2e7d32,color:#000
  classDef later fill:#fff3cd,stroke:#b8860b,color:#000
  class A1,A2,A3,A4,A5 plan
  class B1,B2,B3,B4,C1,C2,C3 every
  class D1,D2 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Support Assistant on for the firm and Meera's role | The chat must be available | CapHive support switches it on (existing) |
| Fund with commitments | Calls are made against them | Existing fund setup |
| Journey switched on (optional) | The step bar on the page | Existing; the assistant diagnoses a call either way |

### Part A — planning (before the call exists)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Meera | Fund page › Need help? | "If we call 10% of First Close on 1 Jan, who gets capped?" | Assistant previews the call: works out every investor's amount exactly as the New Capital Call form would | — |
| A2 | Assistant | Chat | Answers | Nothing is saved | 42 investors, ₹2,10,00,000 called; 1 capped (Ravi −₹80,000, spread over 41 others); warnings |
| A3 | Meera | Chat | Reads the warnings | — | "2 investors have unverified KYC: notices won't be generated for them"; "1 investor has nobody subscribed" |
| A4 | Meera | Investor KYC / Investor access | Fixes them | Existing screens | — |
| A5 | Meera | Fund › Capital Calls › New | Creates the call | Existing | Drawdown 3 |

### Part B — every call: remittances to notices

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Drawdown 3 › Need help? | "What's left to do?" | Assistant diagnoses the call: runs the 12 journey checks and the firm's approval rules | — |
| B2 | Assistant | Chat | Answers | — | Step, done steps, blocker, investors affected, button as a link |
| B3 | Meera | Call page | Presses the named button (e.g. Generate Documents) | Existing | — |
| B3′ | Arjun | Call page | Approves (Meera can't: maker–checker) | Existing | Assistant had said "needs an approver who did not prepare it" |
| B4 | Meera | Chat | "Why is Ravi ₹4,20,000?" | Assistant reads the stored working | Lines: base, cap cut, result |
| B4′ | Meera | Chat | "Why isn't Priya in the call?" | Assistant finds the first reason | "Priya's commitment is in Second Close; this call covers First Close only" |

### Part C — every call: money to units

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Meera | Chat | "Who hasn't paid?" | Existing payments guide and remittance list | 3 investors, amounts due, links |
| C2 | Meera | Call page | Verify Pending Remittances, then Allocate Units | Existing | — |
| C3 | Meera | Chat | "Why did Ravi get no units?" | Assistant reads the unit rules for Ravi's remittance | "Not verified" or "No unit price for Class A on this call" |

### Part D — if something changes later

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| D1 | Meera | Commitment page | Raises Ravi's commitment to ₹60,00,000 after the call | Existing; the remittance keeps its amount | — |
| D2 | Meera | Chat | "Why is Ravi still ₹4,20,000?" | Assistant compares the commitment at the call with today's | "Committed ₹50,00,000 when the call was made, ₹60,00,000 now. Recompute Call would work it out again" |

### What you see

Diagnosis (B2):

```
┌ Need help? ──────────────────────────────────────────────────────────┐
│ Summary                                                              │
│  Drawdown 3 is approved. 2 notices are not sent yet.                 │
│                                                                      │
│ Checks                                                               │
│  ✓ 42 remittances created                                            │
│  ✓ 42 notices generated   ✓ 42 notices approved                      │
│  ✓ Call approved (Arjun Rao, 12 Dec)                                 │
│  ✗ Send notices — 2 of 40 notices not yet sent                       │
│  ⚠ 1 investor has nobody subscribed to Capital Call emails:          │
│    Ravi Shah                                                         │
│                                                                      │
│ What to do                                                           │
│  1. Give a contact of Ravi Shah the Capital Call notification        │
│  2. Then press Send Notification on [Drawdown 3]                     │
└──────────────────────────────────────────────────────────────────────┘
```

Why 42 created but 40 notices: 2 commitments have Skip Doc Gen set, so they are not notifiable (42 − 2 = 40).

Explaining an amount (B4):

```
┌ Need help? ──────────────────────────────────────────────────────────┐
│ Summary                                                              │
│  Ravi is called ₹4,20,000 because only that much of his commitment   │
│  was left uncalled.                                                  │
│                                                                      │
│ Details                                                              │
│  10% of ₹50,00,000 committed (First Close)        ₹5,00,000          │
│  Cut to what is left uncalled                     −₹80,000           │
│  Capital called                                    ₹4,20,000          │
│  Capital fee                                           ₹0            │
│  Called on the remittance                          ₹4,20,000          │
│                                                                      │
│  The ₹80,000 was spread over the other 41 investors (cover           │
│  shortfall is on).   [Ravi Shah – GA-17]  [Allocation tab]           │
└──────────────────────────────────────────────────────────────────────┘
```

Arithmetic: 50,00,000 × 10% = 5,00,000. Already called 45,80,000, so 50,00,000 − 45,80,000 = 4,20,000 left.
Cap cut = 5,00,000 − 4,20,000 = 80,000. All of it is worked out by CapHive; the assistant copies the lines.

### What goes wrong

**The call can't be approved.**
- Meera: "Why can't Drawdown 3 be approved?"
- The assistant diagnoses and finds the firm's own approval rule: "3 investors' remittances have no generated
  notice: Priya Nair, Ankit Das, Sara Iqbal". This is a **blocker** set by the firm.
- It also notes: "2 of them have unverified KYC, which is why their notices weren't generated."
- Fix: verify those two KYCs, press Generate Documents, then ask again. The assistant now says "ready for approval:
  it needs an approver who did not prepare it".
- If Meera's **role** cannot approve, the assistant gives the fixed reply ("access denied, contact support") and
  does not explain access rules (existing decision).

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Ask "what if we call X%?" (optional) | Meera | Before each call |
| 2 | Ask "what's left on this call?" and press the named button | Meera / Arjun | As often as useful, each call |
| 3 | Ask why about any investor's amount, missing remittance or units | Meera | When something looks off |

---

## User Stories

### US-1: Know where a call is

**As a** fund operations user,
**I want** to ask "what's left on this call?",
**So that** I know the next button to press without opening every tab.

**Acceptance criteria:**
- The answer names the current step with the same wording and counts as the step bar on the call page.
- Each blocker lists up to 5 investors by name (as links) and says how many more.
- The answer ends with the button name and a link to the call.
- Works for calls whose firm has not switched journeys on (the same checks still run).
- An imported call is described as "recorded only": no approval or notice steps.

### US-2: Understand one investor's amount

**As a** fund operations user,
**I want** to ask why an investor is called a given amount,
**So that** I can answer the investor without rebuilding the sum.

**Acceptance criteria:**
- Shows the call basis and each line: base share, share of excluded investors, cap cut, rounding, fees, currency
  conversion. Lines that are zero are left out.
- Every amount comes from CapHive; the assistant does no arithmetic.
- If the commitment changed after the remittance was made, it says both figures and that Recompute Call would work
  the amount out again.
- A call made before stored workings existed: the assistant gives the remittance's stored percentage, committed
  amount and fees, and says the line-by-line working is not stored for that call.
- An Upload call: says the amount was uploaded, and from which upload.

### US-3: Know why an investor is missing

**As a** fund operations user,
**I want** to ask why an investor has no remittance in a call,
**So that** I can tell whether it is deliberate.

**Acceptance criteria:**
- Gives the first reason that applies, in this order: excluded from the call; commitment not in the call's closes;
  committed amount is zero; no remittances created yet (still running or failed); commitment added after the
  remittances were generated (Generate Remittances adds it).
- Upload calls: gives the upload's failed rows and their errors (an upload's errors name rows, not investors).
- Says plainly when the investor **does** have a remittance, with the link.

### US-4: Know why units are missing

**As a** fund operations user,
**I want** to ask why an investor has no units for a call,
**So that** I know what to fix before pressing Allocate Units again.

**Acceptance criteria:**
- Uses the same reasons the unit engine records: not verified; nothing collected; no unit prices on the call; no
  unit type on the commitment; no price for that unit type; already allocated.
- Says when the fund has no unit types at all.

### US-5: Preview a call

**As a** fund operations user,
**I want** to ask "what if we call X%?" before creating a call,
**So that** I find caps and blockers before investors see anything.

**Acceptance criteria:**
- Uses the same calculation as the New Capital Call form's allocation preview.
- Returns total called, number of investors, the capped and excluded investors and the shortfall.
- Warns about: investors with unverified KYC (no notice will be generated), nobody subscribed, the fund has no
  call notice template, a missing exchange rate.
- Nothing is saved. Refused if the user may not create a call in that fund.

### US-6: Understand an approval blocker

**As a** fund operations user,
**I want** to ask why a call can't be approved,
**So that** I fix the right thing.

**Acceptance criteria:**
- Lists the firm's approval rules that fire, as blocker or warning, in their own message.
- Says when maker–checker needs a different approver.
- A role question gets the fixed access reply.

---

## UI Behavior

### Need help? chat window (existing, unchanged)

```
┌ Need help? ───────────────────────────────────────────────────── ✕ ┐
│ You: What's left to do on Drawdown 3?                              │
│                                                                    │
│ Assistant  (Summary / Checks / What to do — existing layout)       │
│ ...                                                                │
│ How this was worked out: Capital call check · Journey checks       │
│                                                                    │
│ [ Ask a follow-up…                                       ] [Ask]   │
└────────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- No new screen, button or setting.
- Asked from a call, remittance or commitment page, the capital-call lookups are ready from the first question.
- Links in answers open the call, remittance, commitment or tab named.
- "How this was worked out" names the lookups in plain words, never code.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Doing anything: creating, approving, sending, verifying, allocating | Not planned (read-only decision, 2026-12-15) |
| Why a bank-statement deposit did not match an investor | Later phase |
| Distributions | Later change, same pattern |
| Explaining who may do what (roles, access) | Fixed reply, existing decision |
| An investor (LP) asking about their own call | LP chat, unchanged |
| Amounts from before a call was recomputed | Not stored; the assistant says so |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Preview: fund | A fund the user may create calls in | — (asked for) |
| Preview: percentage or amount | One of the two; percentage 0–100 | — |
| Preview: closes | Closes of that fund, or "All" | All |
| Preview: call date | A date | Today |
| Diagnose / explain: call | A call the user may open | The page's call |
| Investor | Name or folio; several matches → the assistant asks which | — |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Call fully done (units allocated) | "Drawdown 3 is complete", with the last step's date |
| Imported call | "Recorded only": the 4 light steps, no approval or notice steps |
| Call with no remittances yet, generation running | "Remittances are still being created", no blocker list |
| Notices switched off on the call | Notice steps reported "not applicable" |
| Firm has no journey switched on | Same diagnosis; no mention of the step bar |
| Investor has two folios | One answer per folio, or the assistant asks which |
| Commitment changed after the call | Both amounts; "Recompute Call would work it out again" |
| Preview when an exchange rate is missing | "No exchange rate for USD→INR on 1 Jan"; no amounts |
| User asks the assistant to approve or send | "I can't do that; press Approve on [Drawdown 3]" |
| Role-based "why can't I approve?" | Fixed access reply |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Should the assistant act (approve, send) or only explain? | Only explain, read-only (user, 2026-12-15) |
| 2 | Write new rules for "what step is the call on"? | No: reuse the journey's own checks, so the answer always matches the step bar |
| 3 | Work out an investor's amount again? | No: read the stored working; only the preview calculates, using the form's own calculation |
| 4 | Diagnose calls of firms without journeys? | Yes: the checks only read the call's data |
| 5 | Bank-statement matching in this change? | No: later phase |
| 6 | Change the capital call screens or engine? | No |

---

## Capabilities

### New Capabilities

- `ai/support-assistant-capital-calls`: the Support Assistant explains a capital call at every stage (preview,
  diagnosis, an investor's amount, a missing remittance, missing units), read-only, through new lookups and a guide.

### Modified Capabilities

_None._ The Support Assistant's own spec (`add-support-assistant`) is not yet archived. This change adds a capability
beside it and does not alter its requirements.

---

## Impact

- **Support Assistant chat**: new capital calls guide, five new lookups in its "calls" topic.
- **External AI clients (MCP)**: the five lookups are also offered there, under the same access rules, like every
  Support Assistant lookup.
- **Capital call screens, journey, calculations, emails**: unchanged.
- **Documentation**: Support Assistant design note (new section), release notes.

---

## Benefits

1. One question replaces opening 4 tabs to find out where a call stands.
2. Answers about amounts match the Allocation tab line for line: no "the assistant's maths was off".
3. Caps and blockers found **before** the call is created, not after investors are emailed.
4. Support answers "why didn't Ravi get units / a remittance" without a ticket to engineering.

---

## FAQ

| Question | Answer |
|---|---|
| Who can use this? | Anyone who has the Support Assistant today. Each lookup only shows calls the user can already open |
| Can it approve or send for me? | No. It names the button and links the page |
| Can it be wrong about the step? | It runs the same checks as the step bar, so the two agree |
| Does it email anyone? | No. Nothing is sent, saved or changed |
| Does preview create a draft call? | No. Nothing is saved |
| Old calls? | Diagnosis works for all. The line-by-line amount working exists only for calls created since excluded investors shipped; older ones get the stored figures |
| Does it cost more AI usage? | About the same per question. Only the capital-call lookups are sent when the question is about calls |
| Rollout? | Ships switched on wherever the Support Assistant is on; no setup. See [design](design.md) |

---

## Design Principle for the Next Phase

- **Reuse, never copy**: the journey checks, the warnings panel, the firm's approval rules, the allocation plan and
  the unit engine's skip reasons already answer these questions. A lookup that re-implements any of them will drift.
- **Risk: the diagnosis gets big.** Keep it to one service that calls the existing checks in order and shapes
  their results. No new "rules" layer.
- **Risk: the preview runs a calculation.** It must call the exact code the New Capital Call form's preview uses, and
  never save. A missing exchange rate becomes a message.
- **Risk: large calls.** 5,000-remittance calls exist. Return counts and at most 5 names per finding; never load
  every remittance.
- **Risk: wrong-way-round wording** (learned from the allocation work's second review). Plan a dedicated review pass.
