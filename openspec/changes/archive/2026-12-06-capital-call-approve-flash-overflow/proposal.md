# Capital Call Approve — No Error Page on Long Warnings — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- Approving some capital calls shows an **error page (500)**, yet the call **does get approved**.
  - Reported on True North Fund VII 2, call 6 (call id 2080), while loading historical data.
- It only happens on calls whose **"Review Before Approving" warning is very long**.
  - The "Call notices have not been generated for: …" warning names every investor with no notice.
  - On an imported call that is every investor. Call 2080 listed 53 names for 24 investors:
    most appear twice, one appears five times (one name per remittance).
- After approving, CapHive repeats the warnings in the green success message on the next page.
  - That message travels with the user's sign-in cookie, which can only hold about 4,000 characters.
  - A long warning overflows it, so the next page fails, after the approval is already saved.
- The user cannot tell whether the approval worked, and may approve again or raise a ticket.

```mermaid
flowchart LR
    A["Confirm & Save"] --> B["Call approved<br/>(saved)"]
    B --> C["Success message =<br/>'approved' + every warning"]
    C --> D{"Fits in the<br/>sign-in cookie?"}
    D -- "yes" --> E["Call page with<br/>green message"]
    D -- "no (long list)" --> F["Error page 500<br/>call IS approved"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class F bad
```

## What Changes

- The "call notices not generated" warning names **each investor once**, in name order.
- It names **at most 10 investors**, then "and N more".
  - The "nobody subscribed to notifications" warning already works this way.
- Every message shown after Approve is **kept short**: at most 500 characters, ending in "..." if cut.
  - This covers messages an entity has reworded, and warnings it has turned into blockers.
- Approving such a call **never shows an error page**. The user lands on the call page with the
  success message.
- Nothing else changes. Warnings stay warnings, blockers stay blockers, and the dialog asks for
  confirmation as before.

### Key concepts

```mermaid
flowchart LR
    R["Approval check<br/>(rule)"] -->|fires| W["Warning<br/>(may still approve)"]
    R -->|fires| B["Blocker<br/>(cannot approve)"]
    W --> D["Review Before<br/>Approving dialog"]
    B --> D
    W --> M["Message after Approve<br/>(green / red bar)"]
    B --> M
    L["Name list<br/>max 10 + 'and N more'"] --> W
```

| Concept | What it means for you | Example |
|---|---|---|
| Approval check | A check CapHive runs when you click Approve on a capital call | "Call notices have not been generated" |
| Warning | A check that tells you something but still lets you approve | Notices missing on an imported call |
| Blocker | A check that stops approval until fixed | Generated notices not yet approved |
| Review Before Approving dialog | The popup listing warnings before Confirm & Save | Screenshot from call 2080 |
| Message after Approve | The coloured bar at the top of the call page after Approve | "Capital call was successfully approved. Warning: …" |
| Name list | The investors a warning names | "Anselm Julius Desouza, BNM Finserv LLP … and 14 more" |

**Entity wording of a check**
- **What:** an entity admin can reword a check's message, or turn a warning into a blocker.
- **Why it matters here:** a reworded message can be any length, so the 500-character limit
  applies to it too.
- **Not covered:** the admin's wording is not changed. Only the copy shown after Approve is cut.
- **Example:** an entity turns "notices not generated" into a blocker. Approve is refused, and the
  red bar shows the first 500 characters.

### Flow Diagram

Approving a call with missing notices, **before**:

```mermaid
flowchart LR
    A["Click Approve"] --> B["Dialog lists 53 names<br/>(24 investors)"]
    B --> C["Confirm & Save"] --> D["Call approved"]
    D --> E["Error page 500"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class B,E bad
```

**After**:

```mermaid
flowchart LR
    A["Click Approve"] --> B["Dialog lists 10 names<br/>+ 'and 14 more'"]
    B --> C["Confirm & Save"] --> D["Call approved"]
    D --> E["Call page, green bar<br/>(500 chars max)"]
    classDef good fill:#d4edda,stroke:#2e7d32,color:#000
    class B,E good
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Aseem | Fund admin with the approver role | Uploads historical calls, then approves them |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Historical call uploaded,<br/>24 investors, no notices"]
    end
    subgraph PB["Every time - approving a call"]
        B1["B1 Open the call page"] --> B2["B2 Actions > Approve"]
        B2 --> B3{"B3 Any blocker?"}
        B3 -- "yes" --> B4["B4 Fix it, e.g. approve<br/>generated notices"]
        B4 --> B2
        B3 -- "no" --> B5["B5 Read the warnings<br/>(10 names + 'and N more')"]
        B5 --> B6["B6 Confirm & Save"]
        B6 --> B7["B7 Call page: green bar,<br/>call shows Approved"]
    end
    Z1 --> B1
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class B1,B2,B3,B4,B5,B6,B7 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| An unapproved capital call with remittances | Something to approve | Call upload or Generate Remittances |
| The approver role | Approve is only offered to approvers | Entity admin › Users |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Aseem | Funds › True North Fund VII 2 › Call 6 | Open the call | Shows the call | Call page, Unapproved |
| B2 | Aseem | Call page › Approve | Click Approve | Runs the approval checks | Review Before Approving dialog |
| B3 | — | Dialog | — | A blocker hides Confirm & Save | "Cannot Approve — Issues Found" |
| B4 | Aseem | Documents | Fix the blocker | — | Try Approve again |
| B5 | Aseem | Dialog | Read the warnings | Each warning names at most 10 investors | "… Lesslabs and 14 more. Please generate documents before approving." |
| B6 | Aseem | Dialog › Confirm & Save | Confirm | Approves the call | Dialog closes |
| B7 | — | Call page | — | Shows the success message, cut to 500 characters | Green bar; call Approved |

### What you see

The dialog for call 2080 (53 remittances, 24 investors, no notices; True North's own wording of the message):

```
+------------------------------------------------------------------+
| ! Review Before Approving                                     x  |
|------------------------------------------------------------------|
| | Call notices have not been generated for: Anselm Julius       |
| | Desouza, BNM Finserv LLP, Dooj Ramchandani, Doshi Invest,     |
| | G Anbarasan, HDFC AMC Select AIF FOF - I, a scheme of HDFC    |
| | AMC AIF - II, HDFC Asset Management Company Limited, Indranil |
| | Basu, Kirit V Valia and Kalpana Kirit Valia, Lesslabs and 14  |
| | more. Please generate documents before approving.             |
|                                                                  |
| These are warnings only. You may still proceed by clicking       |
| Confirm & Save.                                                  |
|                                              [Go Back] [Confirm & Save] |
+------------------------------------------------------------------+
```

- 53 remittances without a notice → 24 different investors.
- 10 names shown; 24 − 10 = **14 more**.

The call page after Confirm & Save:

```
+------------------------------------------------------------------+
| Capital call was successfully approved. Warning: Call notices    |
| have not been generated for: Anselm Julius Desouza, ... and 14   |
| more. Please generate documents before approving. ...            |
+------------------------------------------------------------------+
| Funds > True North Fund VII 2 > Call 6            [Approved]     |
```

- If the warnings together run past 500 characters, the bar stops at 500 and ends in "...".

### What goes wrong

- **Before this change:** Confirm & Save → error page. The call was approved anyway. Reloading
  the call page showed Approved, but the user could not know that.
- **After:** if a check is a blocker (for example, generated notices awaiting approval), the dialog
  shows "Cannot Approve — Issues Found" with no Confirm & Save. Fix it on the Documents screen
  and click Approve again. If a blocker is only caught after the dialog (for example, the entity
  turned "notices not generated" into a blocker while the page was open), the call page shows a
  red bar of at most 500 characters and the call stays Unapproved, still with no error page.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Click Approve, read the warnings, Confirm & Save | Approver | Every call |

---

## User Stories

### US-1: Approve a call with many missing notices

**As an** approver,
**I want** approving a call to finish on the call page however many investors lack a notice,
**So that** I know the approval worked.

**Acceptance criteria:**
- Approving a call with 24 investors (53 remittances) and no notices shows the call page, never an error page.
- The call shows Approved and the green bar starts "Capital call was successfully approved.".
- The green bar is at most 500 characters long.

### US-2: Readable warning

**As an** approver,
**I want** the missing-notices warning to name each investor once and stop after ten,
**So that** I can read it.

**Acceptance criteria:**
- An investor with two remittances missing notices appears once.
- Names are in alphabetical order.
- With 13 investors: the first 10 names, then "and 3 more".
- With exactly 10 investors: all 10, no "more".

### US-3: Entity wording cannot break Approve

**As an** entity admin who reworded a check or turned it into a blocker,
**I want** Approve to keep working,
**So that** my wording cannot cause error pages.

**Acceptance criteria:**
- A reworded warning of 5,000 characters: Approve succeeds and the green bar is cut to 500 characters.
- A warning turned into a blocker: Approve is refused, the red bar is at most 500 characters, and the call stays Unapproved.

---

## UI Behavior

### Review Before Approving dialog

- Same dialog, title and buttons as today. Only the name list in the missing-notices warning is
  shorter (see [What you see](#what-you-see)).

### Call page message after Approve

```
+------------------------------------------------------------------+
| Capital call was successfully approved. Warning: <warnings>      |
|  -- cut to 500 characters, ending in "..." --                    |
+------------------------------------------------------------------+
```

**Behavior notes:**
- A short message (under 500 characters) is shown in full, exactly as today.
- Bulk approve (fund page › Capital Calls › Approve selected) is unchanged. It reports results
  by email and alert, so it never had this error.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Uploading "verified" payments to an unapproved call (why historical calls are approved by hand) | Separate GitHub issue, in testing |
| Skipping the missing-notices warning for uploaded (historical) calls | Possible follow-up (see FAQ) |
| A screen listing every investor without a notice | Not planned; the call's Remittances tab lists every remittance |
| Long messages after other actions (fund, valuation saves) | Not reported; same limit could be reused later |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Missing-notices name list | Each investor once, alphabetical, max 10, then "and N more" | 10 names |
| Message after Approve (green or red bar) | At most 500 characters; longer is cut with "..." | 500 |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| 3 investors without notices | "… not been generated for: A, B, C. Please generate documents …" |
| Same investor, two commitments, no notices | Name appears once |
| 13 investors without notices | First 10 names, then "and 3 more" |
| Approve with warnings totalling 2,000 characters | Call page, green bar of 500 characters ending "...", call Approved |
| Warning turned into a blocker by the entity | Red bar (max 500 characters), call stays Unapproved, no error page |
| Short warnings | Green bar exactly as today |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Show every name, or cap the list? | Cap at 10, as the subscribers warning already does |
| 2 | Keep repeating warnings after Approve? | Yes, cut to 500 characters. The user has already seen them in full in the dialog |
| 3 | Change how CapHive stores the sign-in session? | No: it affects every user and page; out of scope for a bug fix |

---

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `funds/capital-call-journey`: adds a requirement that approve-time warnings stay short and that
  Approve never fails on a long message.

---

## Impact

- The capital call **Approve** action on the call page (single call).
- The **"call notices not generated"** approval check's investor list.
- No change to bulk approve, the import, notices, emails or stored data.

---

## Benefits

1. Approvers never see an error page for an approval that went through.
2. The warning is readable: 10 names instead of 80.
3. Entity wording of a check can no longer break Approve.

---

## FAQ

| Question | Answer |
|---|---|
| Were the calls that showed an error approved? | Yes. The approval was saved before the error. No clean-up is needed. |
| Who sees this? | Anyone with the approver role who approves a single call. |
| How do I see all 24 investors without a notice? | The call's Remittances tab lists every remittance. |
| Does bulk approve change? | No. It never put warnings in the message bar. |
| Should uploaded historical calls warn about notices at all? | Not decided here. The journey already treats notices as not applicable for imported calls; a follow-up could skip the check for them. |
| Any data migration or settings to change? | None. |
| Any emails or notifications affected? | No. Approve sends nothing; Send Notification is separate. |

---

## Design Principle for the Next Phase

- Keep it small: reuse the existing 10-name cap from the subscribers warning, and share one
  helper rather than writing a second one.
- The 500-character limit belongs on the Approve action only. Do not change the session store
  or the rule engine.
