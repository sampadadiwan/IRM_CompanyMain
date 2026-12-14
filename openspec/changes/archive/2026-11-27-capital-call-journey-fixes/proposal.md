# Capital Call Journey Fixes — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- **Step 1 gets stuck for good.** When a call deliberately leaves an investor out (their remittance was deleted), "Create remittances" shows "11 of 12 remittances created" forever. Nobody can say "that's correct".
- **Step 1's button doesn't do what it says.** It offers "Recompute Call", and its help text claims that creates missing remittances. It doesn't: Recompute only recalculates remittances that already exist. Users click it and nothing changes.
- **After a call's figures are edited, step 1 has no button at all.** It says "…recompute" but offers nothing to click.
- **"Approve call" fails silently.** For someone who can't approve, the journey's Approve button just reloads the page, with no reason and no way to ask someone else.
- **The remittance list can't show "Notification Sent".** The column isn't offered in the column picker.

```mermaid
flowchart LR
    A["Remittance deleted:<br/>investor not in this call"] --> B["Step 1: 11 of 12 created"]
    B --> C["Click Recompute Call"]
    C --> D["Still 11 of 12"]
    D --> C
    classDef stuck fill:#fdecea,stroke:#c62828,color:#000
    class C,D stuck
```

---

## What Changes

1. **Mark reviewed on a failing "Create remittances"**: accept the remittances as they are, with a short reason.
2. **New "Generate Remittances" action** in the call's Actions menu. It creates any missing remittances, and its confirmation says how many will be created.
3. **Step 1 shows the right button for the situation**: Generate Remittances when remittances are missing, Recompute Call after a figures edit, and Upload Remittances for upload calls (as today). The help text is corrected.
4. **The journey's "Approve call" / "Approve distribution" step shows what this person can actually do**: Approve, a greyed Approve with the reason, and/or Request approval.
5. **"Notification Sent" can be added as a column** on remittance lists.

Recompute Call itself is **unchanged**.

### Key concepts

```mermaid
flowchart LR
    S1["Step 1:<br/>Create remittances"] -->|"remittances missing"| GR["Generate Remittances"]
    S1 -->|"missing on purpose"| MR["Mark reviewed<br/>+ reason"]
    S1 -->|"call figures edited"| RC["Recompute Call"]
    MR --> L{"Review lapses?"}
    L -->|"figures edited or<br/>new remittance created"| S1
    L -->|"no"| N["Journey moves on"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Missing remittance | An investor in the call's closes with no remittance | 12 investors, 11 remittances: 1 missing |
| Mark reviewed (step 1) | You accept the remittances as they are, although some are missing | "Rohan Capital is not in this call" |
| Review reason | Required note saying why it's acceptable | Shown on hover and in history |
| Review lapse | The acceptance stops counting, and step 1 asks again | A late investor joins: 12 of 13 |
| Generate Remittances | Creates a remittance for every missing investor | "This will create 1 missing remittance" |
| Recompute Call | Recalculates amounts and fees on existing remittances (unchanged) | After changing the call % |

**Mark reviewed on step 1**
- What: a person with edit rights on the call accepts step 1 while it is failing.
- Why: some calls legitimately have fewer remittances than investors.
- Not covered: choosing who is in a call (that's the future "subset remittances" feature).
- Example: Meera reviews "11 of 12" with "Rohan Capital not in this call" → step 1 passes as "Reviewed by Meera".

**Review lapse**
- The review stops counting when the **call's figures are edited**, or when **any new remittance is created** on the call after the review.
- Deleting another remittance after the review does **not** lapse it.
- If the missing remittances get created (12 of 12), the step passes on its own, so the review no longer matters.
- Example: reviewed at 11 of 12, then a new commitment's remittance is created (12 of 13) → step 1 is current again.

### Flow Diagram

Step 1 when an investor is deliberately left out. **Before:**

```mermaid
flowchart LR
    A["Delete Rohan's remittance"] --> B["Step 1: 11 of 12"]
    B --> C["Panel button: Recompute Call"]
    C --> D["Nothing created,<br/>still 11 of 12"]
    D --> E["Journey stuck at step 1"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class C,D,E manual
```

**After:**

```mermaid
flowchart LR
    A["Delete Rohan's remittance"] --> B["Step 1: 11 of 12"]
    B --> Q{"Is Rohan meant<br/>to be in the call?"}
    Q -- "no" --> M["Mark reviewed +<br/>reason"]
    Q -- "yes" --> G["Generate Remittances<br/>(confirm: creates 1)"]
    M --> N["Step 1 passed:<br/>Reviewed by Meera"]
    G --> P["12 of 12: step 1 passed"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class M,G,N new
```

Step 1 after the call's figures are edited. **Before → After:**

```mermaid
flowchart LR
    A["Edit call %"] --> B["Step 1: 'recompute'"]
    B --> C["No button"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class C manual
```

```mermaid
flowchart LR
    A["Edit call %"] --> B["Step 1: 'recompute'"]
    B --> C["Panel button: Recompute Call"]
    C --> D["Step 1 passed"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class C new
```

"Approve call" step for someone who can't approve. **Before → After:**

```mermaid
flowchart LR
    A["Panel: Approve"] --> B["Page reloads,<br/>nothing happens"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B manual
```

```mermaid
flowchart LR
    A{"Who is looking?"} -- "approver, may approve" --> B["Approve"]
    A -- "approver who prepared it<br/>(second approver required)" --> C["Greyed Approve + reason<br/>+ Request approval"]
    A -- "not an approver<br/>(second approver required)" --> D["Request approval"]
    A -- "not an approver<br/>(setting off)" --> E["Greyed Approve:<br/>Needs the Approver role"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class C,D,E new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | Fund operations: edits calls, no Approver role | Prepares the call, reviews step 1, requests approval |
| Arjun | Approver who didn't prepare this call | Approves the call |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Fund with 12 commitments in Close 1"]
        Z2["Capital call journeys set up"]
    end
    subgraph PB["Part B — every call"]
        B1["B1 Meera creates the call (10%)"] --> B2["B2 System creates 12 remittances"]
        B2 --> B3["B3 Meera deletes Rohan's remittance"]
        B3 --> B4{"B4 Step 1: 11 of 12"}
        B4 -- "Rohan is out" --> B5["B5 Mark reviewed + reason"]
        B4 -- "Rohan should be in" --> B6["B6 Generate Remittances"]
        B6 --> B7
        B5 --> B7["B7 Notice steps, CFO sign-off"]
        B7 --> B8{"B8 Approve call:<br/>can Meera approve?"}
        B8 -- "no" --> B9["B9 Meera: Request approval"]
        B9 --> B10["B10 Arjun approves"]
        B10 --> B11["B11 Send notices, payments, units"]
    end
    subgraph PC["Part C — if something changes later"]
        C1["C1 Late investor joins:<br/>remittance auto-created"] --> C2["C2 Review lapses: 12 of 13"]
        C2 --> B4
        C3["C3 Meera edits the call %"] --> C4["C4 Step 1: recompute"]
        C4 --> C5["C5 Recompute Call"] --> B4
    end
    P0 --> B1
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class B1,B2,B3,B4,B5,B6,B7,B8,B9,B10,B11 every
    class C1,C2,C3,C4,C5 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| A fund with commitments | Remittances are per commitment | Commitments tab / import |
| Capital call journeys set up | Step bar and panel | Set up journeys (exists today) |
| An approver other than the preparer | Only if "second approver" is on | Users › roles |

### Part B — every call

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Fund › New Call | Create a 10% call | Creates the call, starts the journey | Call page with step bar |
| B2 | System | — | — | Creates 12 remittances | "12 remittances created" |
| B3 | Meera | Remittances tab › Delete | Delete Rohan Capital's remittance | Removes it | 11 remittances |
| B4 | System | Call page | — | Step 1 fails | "11 of 12 remittances created" + **Mark reviewed** + **Generate Remittances** |
| B5 | Meera | Journey panel › Mark reviewed | Types "Rohan Capital not in this call" | Records the review | Step 1 ✓ "Reviewed by Meera: 11 of 12" |
| B6 | Meera | Journey panel › Generate Remittances | Confirms "This will create 1 missing remittance" | Creates it | 12 of 12, step 1 ✓ |
| B7 | Meera, CFO | as today | Notices, review, sign-off | as today | as today |
| B8 | Meera | Journey panel on "Approve call" | — | Checks what Meera may do | **Request approval** (and greyed Approve when she is an approver who prepared it) |
| B9 | Meera | Journey panel › Request approval | Confirms | Emails Arjun | "Approval requested from Arjun" |
| B10 | Arjun | Call page › Approve | Approves | Call approved | Step "Approve call" ✓ |
| B11 | Meera | as today | Send, collect, verify, allocate | as today | Journey complete |

### Part C — if something changes later

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | System | — | A new commitment joins Close 1 | Creates its remittance | 12 remittances, 13 expected |
| C2 | System | Call page | — | Meera's review lapses | Step 1 current: "12 of 13 remittances created" |
| C3 | Meera | Edit call | Change 10% → 12% | Marks step 1 stale (and creates any missing remittances, as today) | — |
| C4 | System | Call page | — | Step 1 current | "Remittances were calculated before the call figures changed — recompute" + **Recompute Call**, and the note "Mark reviewed is available after Recompute Call" |
| C5 | Meera | Journey panel › Recompute Call | Confirms | Recalculates every remittance | Step 1 ✓ |

### What you see

```
+-- Journey: Capital Call - Full: Notify Investors ---------------- [View] --+
|  (1)  (2)  (3)  (4)  (5)  (6)  (7)  (8)  (9)  (10)  (11)  (12)            |
|   *    .    .    .    .    .    .    .    .    .     .     .             |
|                                                                           |
|  What's needed now                                                        |
|  Create remittances: 11 of 12 remittances created                         |
|  [Step 1 of 12] [Meera] [2 days here]                                     |
|                         [ Mark reviewed ]  [ Generate Remittances -> ]    |
+---------------------------------------------------------------------------+
  expected = 12 investors in Close 1 with a commitment
  created  = 11  ->  missing = 12 - 11 = 1 (Rohan Capital, Folio 12)

+-- Mark reviewed ---------------------------------------------------------+
|  Accept 11 of 12 remittances?                                            |
|  Reason (required): [ Rohan Capital not in this call__________ ]         |
|                                          [ Cancel ]  [ Mark reviewed ]   |
+--------------------------------------------------------------------------+
```

### What goes wrong

- **Meera edits the call % after reviewing.** As today, editing the figures creates any missing remittances, so **Rohan's remittance comes back**, and step 1 asks for a recompute.
- **Fix:** Recompute Call. Then delete Rohan's remittance again, and Mark reviewed again.
- This is a known gap (see [What This Feature Does NOT Cover](#what-this-feature-does-not-cover)). Recording "out of this call" properly belongs to the future subset-remittances feature.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Mark reviewed with a reason (only when an investor is left out) | Meera | Per such call, again if it lapses |
| 2 | Request approval (only when she can't approve) | Meera | Per call |
| 3 | Approve | Arjun | Per call |

---

## User Stories

### US-1: Accept a deliberate shortfall on step 1

**As a** fund operations user, **I want** to accept "11 of 12 remittances created" with a reason, **so that** the journey can move on when an investor is deliberately left out.

**Acceptance criteria:**
- Mark reviewed shows on "Create remittances" only while it is current **and failing** because remittances are missing.
- Clicking it asks for a reason; it can't be saved empty.
- The step then shows as done with "Reviewed by <name>: 11 of 12 remittances created". The reason shows on hover and in the journey history.
- It is not offered when step 1 is waiting for a recompute after a figures edit. The panel says so: "Mark reviewed is available after Recompute Call".

### US-2: The review lapses when things change

**As a** fund operations lead, **I want** a review to stop counting when the remittances or figures change, **so that** an old acceptance doesn't hide a new problem.

**Acceptance criteria:**
- Editing the call's figures (%, amount, closes, call date) after the review makes step 1 current again.
- A remittance created on the call after the review makes step 1 current again.
- Deleting a remittance after the review does not.
- The history shows the step moving back and why.

### US-3: Create missing remittances

**As a** fund operations user, **I want** a Generate Remittances action that creates the missing ones, **so that** step 1's button actually fixes step 1.

**Acceptance criteria:**
- Actions › Generate Remittances shows on generated calls (not upload calls) for users who may edit the call.
- The confirmation says how many remittances will be created, e.g. "This will create 1 missing remittance". With none missing it says so and creates nothing.
- Existing remittances are not changed.
- The journey's step 1 button runs this action when remittances are missing.

### US-4: Step 1 offers the right button

**As a** user, **I want** step 1's button to match the problem, **so that** clicking it fixes the step.

**Acceptance criteria:**
- Missing remittances on a generated call → Generate Remittances (plus Mark reviewed).
- Stale after a figures edit → Recompute Call.
- Upload call → Upload Remittances (unchanged).
- The step's help popup no longer says Recompute Call creates missing remittances.

### US-5: Approve step shows what I can do

**As a** user on the journey's approve step, **I want** to see whether I can approve and what to do otherwise, **so that** the button never silently does nothing.

**Acceptance criteria:**
- A user who may approve sees Approve (as today).
- An approver who prepared the call, with "second approver" on, sees a greyed Approve with the same reason as the Actions menu, plus Request approval.
- A non-approver with "second approver" on sees Request approval.
- A non-approver with "second approver" off sees a greyed Approve with the tooltip "Needs the Approver role".
- The same applies to "Approve distribution" on capital distributions.

### US-6: See "Notification Sent" on remittance lists

**As a** fund operations user, **I want** to add a Notification Sent column, **so that** I can see who has been sent the call notice.

**Acceptance criteria:**
- "Notification Sent" appears in the column picker for remittance lists.
- It shows Yes / No, and it is sortable.

---

## UI Behavior

### Call page › Actions

```
+-- Actions ---------------------------+
|  Generate Documents                  |
|  View Generated Documents            |
|  Generate Remittances        <- new  |
|  --------------------------------    |
|  Approve                             |
|  ...                                 |
|  Recompute Call                      |
+--------------------------------------+
```

**Behavior notes:**
- Generate Remittances: generated calls only, and only for users who may edit the call.
- Its confirmation says how many remittances will be created ("This will create 3 missing remittances"), or that none are missing.
- It runs in the background with the same "Generating remittances…" progress line as call creation.

### Journey panel on step 1 after the call's figures are edited

```
|  What's needed now                                                       |
|  Create remittances: Remittances were calculated before the call         |
|  figures changed - recompute                                             |
|  Mark reviewed is available after Recompute Call                         |
|                                              [ Recompute Call -> ]       |
```

**Behavior notes:**
- No Mark reviewed button in this state; the note explains why.
- After Recompute Call, if remittances are still missing, step 1 shows Mark reviewed + Generate Remittances again.

### Journey panel on "Approve call" (setting on, viewer is an approver who prepared the call)

```
|  What's needed now                                                       |
|  Approve call: The call is not approved yet - it needs an approver       |
|  who did not prepare it                                                  |
|                          [ Approve ] (greyed)   [ Request approval ]     |
```

**Behavior notes:**
- Each viewer sees the panel for their own rights (the panel already reloads per viewer).
- The greyed Approve's tooltip is the same text as the Actions menu's.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Choosing a subset of investors for a call | Future subset-remittances feature |
| Remembering that a deleted remittance's investor is "out of this call" | Future subset-remittances feature |
| Recompute Call creating missing remittances | Not planned: Generate Remittances does that |
| Greyed Approve on the call page's Actions menu for non-approvers | Not planned (hidden, as today) |
| Changing who counts as a preparer | Not planned |
| Ignoring a journey | Exists today: Archive on the journey's workflow page |

### Known gaps (parked)

- **A deleted remittance can come back.** Nothing records that its investor is out of the call, so three things recreate it:
  - editing the call's %, amount or closes (creates missing remittances, today);
  - a commitment import in "Update Only" mode that includes that investor (creates remittances in every generated call of the fund where they're missing);
  - Generate Remittances (deliberate; its confirmation says how many will be created, not who).
- **Deleting a remittance counts as preparing the call.** The person is recorded as a preparer. With "second approver" on and the call approved, the approval is withdrawn and they can no longer approve that call.
- **Root cause found during discovery:** Recompute Call only recalculates existing remittances; it never created missing ones, despite step 1's button and help text.
- **Preparers are recorded even while "second approver" is off.** Switching it on applies to everyone who already prepared a call. This is by design.

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Review reason | Required, max 250 characters | — |
| Mark reviewed (step 1) | Step 1 current and failing because remittances are missing; user may edit the call | — |
| Generate Remittances | Generated (non-upload) call; user may edit the call | — |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| 11 of 12 created, nobody reviewed | Step 1 current: Mark reviewed + Generate Remittances |
| Reviewed with a reason | Step 1 ✓ "Reviewed by Meera: 11 of 12 remittances created" |
| Reviewed, then another remittance deleted | Step 1 stays ✓ |
| Reviewed, then a remittance created | Step 1 current again |
| Reviewed, then call % edited | Step 1 current: "…recompute" + Recompute Call + "Mark reviewed is available after Recompute Call" |
| Generate Remittances with nothing missing | Confirmation says none are missing; nothing changes |
| Upload call, no remittances | Upload Remittances (unchanged); no Mark reviewed |
| Approve step, non-approver, setting off | Greyed Approve: "Needs the Approver role" |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | When is Mark reviewed offered on step 1? | Only while the step is failing because remittances are missing |
| 2 | Reason required? | Yes |
| 3 | When does a review lapse? | Call figures edited, or a new remittance created on the call |
| 4 | Does it reach calls already stuck today? | Yes: it is part of the step's check, not a template setting |
| 5 | Can admins turn it off per template? | No |
| 6 | Make Recompute Call create missing remittances? | No: a separate Generate Remittances action, so a routine recompute never brings back a deliberately deleted remittance |
| 7 | Non-approver on the journey's approve step, setting off | Greyed Approve, "Needs the Approver role" |
| 8 | Non-approver on the call page's Actions menu | Unchanged (hidden) |
| 9 | What does the Generate Remittances confirmation show? | How many will be created, not who |
| 10 | Mark reviewed while step 1 waits for a recompute? | Not offered; the panel says "Mark reviewed is available after Recompute Call" |
| 11 | Review reason length | Max 250 characters |
| 12 | How Generate Remittances runs | In the background, with the call-creation progress line |

---

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `funds/capital-call-journey`: step 1 review, lapse rules, step 1 buttons and help text, approve-step buttons per viewer, Generate Remittances.
- `funds/capital-distribution-journey`: approve-step buttons per viewer.
- `workflows/evaluated-workflow-steps`: a system step's check may allow a reviewed override while failing, with a reason and lapse rules.

---

## Impact

- Call page: new Actions item (Generate Remittances).
- Journey panel on calls and distributions: Mark reviewed with a reason on step 1; approve-step buttons.
- Journey step 1 ("Create remittances") rules and help text.
- Remittance lists: one more column option.
- Capital Calls user guide: the step 1 section and FAQs (the guide documents every step).
- No change to Recompute Call, investor emails, approval rules, or existing data.

---

## Benefits

1. Calls that deliberately leave an investor out can finish their journey.
2. Every step 1 button fixes what step 1 complains about.
3. Nobody clicks an Approve that silently does nothing; they see why and can ask an approver.
4. Ops can see notice-sent status in the remittance list.

---

## FAQ

| Question | Answer |
|---|---|
| Who can Mark reviewed? | Anyone who may edit the call |
| Will calls stuck today get the button? | Yes, as soon as this ships |
| Is anyone emailed when step 1 is reviewed? | No |
| Does Generate Remittances change existing amounts? | No, only missing remittances are created |
| Does it email investors? | No, notices are only sent on Send Notification |
| Will a deleted remittance stay deleted? | Until the call's figures are edited, an "Update Only" commitment import includes that investor, or someone clicks Generate Remittances |
| Does this change who can approve? | No, only what the journey panel shows |
| Any data migration? | None expected; see [design](design.md) |

---

## Design Principle for the Next Phase

- **Reuse the existing "Mark reviewed"** confirmation (same button, same record of who confirmed), not a new mechanism.
- **Reuse the existing remittance generator** behind Generate Remittances, unchanged, including its progress line.
- **Reuse the Actions menu's approve controls and tooltip text** in the journey panel; don't duplicate the approval rules.
- **Risk:** the panel is shared by calls, distributions, KYC and KPI journeys. Keep the approve-step buttons a per-type hook so other journeys render exactly as today.
- **Risk:** keep "failing but reviewed" generic (a property a check opts into) without changing how other system steps behave.
- **Risk:** the lapse check must stay cheap (one query on the call's remittances), per the rule that checks use counts and existence queries.
