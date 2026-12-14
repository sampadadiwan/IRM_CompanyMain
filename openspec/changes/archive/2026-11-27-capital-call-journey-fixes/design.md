# Capital Call Journey Fixes — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/) · [Business rules](business-rules.md) · [LLD](lld.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.
> Do not edit application code while writing it; implementation happens later, in the tasks phase.

> **Design, not code.** Real class, method, table and path names live in the diagrams and tables.

> **Zoom one picture.** Part 1 draws the idea in plain words. Part 2 redraws the same picture with real
> names. Part 3 has one card per box. The numbers ①②③ mean the same box everywhere.

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds)
  - [The idea in one picture](#the-idea-in-one-picture)
  - [Key concepts](#key-concepts)
  - [Walkthrough: one example, start to finish](#walkthrough-one-example-start-to-finish)
  - [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture)
  - [What each box does](#what-each-box-does)
  - [One run, end to end](#one-run-end-to-end)
  - [Lifecycles](#lifecycles)
  - [What users see](#what-users-see)
  - [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
  - [① Remittances](#①-remittances)
  - [② Create remittances check](#②-create-remittances-check)
  - [③ Review](#③-review)
  - [④ Engine](#④-engine)
  - [⑤ Journey panel](#⑤-journey-panel)
  - [⑥ Approval rules](#⑥-approval-rules)
  - [⑦ Generate Remittances](#⑦-generate-remittances)
  - [⑧ Remittance list column](#⑧-remittance-list-column)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Notifications](#notifications)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- A system step can now be **accepted while failing**. Its check marks the failure reviewable, and a person records a review with a reason. This reuses the acknowledge steps' "Mark reviewed" machinery (`WorkflowAcknowledge`, `WorkflowActorResponse`).
- A **Generate Remittances** action reuses the existing remittance generator (`CapitalCallJob "Generate"`). Step 1's buttons now match the problem.
- The journey panel's approve step reuses the **maker–checker rules** the Actions menu already uses, so each viewer sees what they can actually do.

### The idea in one picture

```mermaid
flowchart LR
    R["① Remittances<br/>the call's rows"]
    C["② Create remittances check<br/>11 of 12? reviewable?"]
    V["③ Review<br/>Mark reviewed + reason"]
    E["④ Engine<br/>which step are we on?"]
    P["⑤ Journey panel<br/>what's needed now"]
    A["⑥ Approval rules<br/>may this viewer approve?"]
    G["⑦ Generate Remittances<br/>creates missing rows"]
    L["⑧ Remittance list<br/>Notification Sent column"]
    R -- "counts,<br/>newest row" --> C
    C -- "pass or<br/>reviewable fail" --> E
    V -- "review + reason" --> E
    E -- "status of<br/>every step" --> P
    A -- "approve options" --> P
    P -- "Mark reviewed" --> V
    P -- "Generate button" --> G
    G -- "new rows" --> R
    R -- "notification<br/>sent" --> L
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph CHECK["What the check says"]
        F["Failing result<br/>11 of 12"] --> RF["Reviewable failure<br/>some exist, some missing"]
        RA["Refresh action<br/>Recompute Call"]
    end
    subgraph PERSON["What a person does"]
        RV["Review<br/>Mark reviewed + reason"]
    end
    subgraph TIME["What ends it"]
        LP["Lapse<br/>invalidation or new row"]
    end
    RF --> RV --> LP
    LP --> RF
    RA -. "shown while stale" .-> RV
```

- The top box is what the check reports. It never writes anything.
- The middle box is the person's acceptance, stored like an acknowledge confirmation.
- The bottom box is the time-based rule that makes an old acceptance stop counting.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Expected remittance | A participating commitment of the call | 12 in Close 1 | Not stored (`CapitalCall#participating_commitments`) |
| Missing remittance | An expected commitment with no remittance | Rohan Capital, Folio 12 | Not stored (derived) |
| Reviewable failure | A failing check result a person may accept | "11 of 12 remittances created" | `step_results` (`reviewable: true`) |
| Review | A person's acceptance of a reviewable failure, with a reason | Meera: "Rohan Capital not in this call" | `workflow_actor_responses` (`note`) |
| Evidence changed at | When the check's data last changed in a way that ends a review | Newest remittance `created_at` | Not stored (derived per evaluation) |
| Lapse | A review that no longer counts | Late investor joins → 12 of 13 | Not stored (derived) |
| Invalidation | An undoing action marking a step stale | Call % edited | `workflow_state_changes` (`invalidated`) |
| Stale step | Invalidated, with no refresh since | After the % edit, before Recompute | Derived from `workflow_state_changes` |
| Refresh action | The button that renews a stale step's evidence | Recompute Call | Code (`WorkflowChecks::Base#refresh_action`) |
| Preparer | Someone who created or changed a call's figures | Priya created Drawdown 3 | `approval_makers` + create audit |
| Second approver required | The firm's maker–checker setting | On at Northwind | `entity_settings.approval_maker_checker` |
| Approve step | The journey step that waits for approval | "Approve call", "Approve distribution" | Snapshot step with `check_key` `*.approve_*` |

#### Review — accepting a failing system step

- **What:** a person accepts a system step whose check fails, with a reason. The step then counts as passed.
- **Why:** some calls legitimately have fewer remittances than investors (an investor deliberately left out). Today step 1 blocks the whole journey forever.

| Kind / trigger | What it does | Example |
|---|---|---|
| Mark reviewed on a reviewable failure | Records a review; the step passes | 11 of 12 + "Rohan Capital not in this call" |
| New remittance after the review | Review lapses; the step is current | Late commitment → 12 of 13 |
| Invalidation after the review | Review lapses; the step is stale | Call % edited |
| Remittance deleted after the review | Nothing; the review holds | 10 of 12, still reviewed |
| Missing rows created | Step passes on data; the review is irrelevant | 12 of 12 |

**What it does NOT cover:**
- Failures the check doesn't mark reviewable (0 of 12; upload calls; failed imports).
- Acknowledge steps and human steps.
- Recording that an investor is "out of this call". That's parked for the subset-remittances feature.

```mermaid
sequenceDiagram
    actor M as Meera
    participant P as Journey panel
    participant V as Review
    participant E as Engine
    M->>P: opens Drawdown 3 (11 of 12)
    P-->>M: Mark reviewed + Generate Remittances
    M->>V: Mark reviewed, "Rohan Capital not in this call"
    V->>E: evaluate
    E-->>P: step 1 passed (Reviewed by Meera)
    Note over E: 3 days later a late commitment's remittance is created
    E-->>P: step 1 current, 12 of 13
```

**Rules**
- Who: anyone with `update?` on the record (same as Mark reviewed today).
- A reason of 1–250 characters is required.
- A review counts only if it was given after the last invalidation and after the evidence last changed.
- Re-reviewing replaces the earlier review (it is archived).
- While the step is stale, no review is offered. When a remittance is still missing, the panel says "Mark reviewed is available after Recompute Call" (B9).

#### Second approver required (maker–checker) — reused

- **What:** an existing firm setting. When it's on, a call's preparers can't approve it ([archived design](../archive/2026-11-10-capital-call-distribution-maker-checker/design.md)).
- **Why it matters here:** the approve step's buttons depend on it.

| Viewer | Setting | Panel shows |
|---|---|---|
| Approver, not a preparer | either | Approve |
| Approver and preparer | on | Greyed Approve + reason, Request approval |
| Editor, not an approver | on | Request approval |
| Editor, not an approver | off | Greyed Approve, "Needs the Approver role" |
| No update rights | either | Nothing |

**What it does NOT cover:** who counts as a preparer (unchanged), or the Actions menu (unchanged).

```mermaid
sequenceDiagram
    actor M as Meera (editor)
    participant P as Journey panel
    participant A as Approval rules
    actor R as Arjun (approver)
    M->>P: opens call on "Approve call"
    P->>A: request_approval? approve? ...
    A-->>P: request approval only
    M->>P: Request approval
    P-->>R: email + bell (existing)
    R->>P: Approve
```

**Rules**
- The rules live only in the policy (`MakerCheckerPolicyMethods`). The panel just asks.

### Walkthrough: one example, start to finish

Setup: Northwind Capital, Growth Fund I, Close 1 with 12 commitments. "Drawdown 3" calls 10% on the Full journey. Meera edits calls (no Approver role). Arjun is an approver. "Second approver required" is on.

Legend: ✓ done · **●** we are here: waiting on this, not done yet · ○ not yet · ↺ moved back.

```mermaid
timeline
    title Drawdown 3
    Day 1 : Call created, 12 remittances
          : Rohan's remittance deleted
          : Mark reviewed (11 of 12)
    Day 2 : Notices, sign-off
          : Request approval, Arjun approves
    Day 5 : Late commitment joins, review lapses
          : Mark reviewed again (12 of 13)
    Day 6 : Call % edited, step 1 stale
          : Recompute Call, Mark reviewed
```

**Phase 1 — accept the shortfall**

| # | When | What happens | Behind the scenes | Result&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; |
|---|---|---|---|---|
| 1 | Day 1 | Meera creates Drawdown 3 | the generator (⑦'s job) fills the remittances (①) | ✓&nbsp;Create&nbsp;remittances<br>**●&nbsp;Add&nbsp;call&nbsp;notice&nbsp;template**<br>○&nbsp;the&nbsp;rest |
| 2 | Day 1 | Meera deletes Rohan Capital's remittance | the check (②) sees 11 of 12, reviewable; the engine (④) moves back | **●&nbsp;Create&nbsp;remittances&nbsp;↺**<br>○&nbsp;the&nbsp;rest |
| 3 | Day 1 | Meera clicks Mark reviewed, types a reason | the review (③) records it; the engine (④) passes step 1 | ✓&nbsp;Create&nbsp;remittances&nbsp;(reviewed)<br>**●&nbsp;Add&nbsp;call&nbsp;notice&nbsp;template** |

**Phase 2 — approval**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 4 | Day 2 | Notices generated, approved, reviewed; CFO signs off | existing steps | ✓&nbsp;steps&nbsp;1–6<br>**●&nbsp;Approve&nbsp;call** |
| 5 | Day 2 | Meera opens the call | the panel (⑤) asks the approval rules (⑥): request only | Same as row 4; panel shows Request approval |
| 6 | Day 2 | Meera clicks Request approval; Arjun approves | existing request and approve | ✓&nbsp;Approve&nbsp;call<br>**●&nbsp;Send&nbsp;notices** |

**Phase 3 — things change (undo and stall)**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 7 | Day 5 | A late commitment joins Close 1; its remittance is auto-created | the check (②) reports newer evidence; the engine (④) lapses the review | **●&nbsp;Create&nbsp;remittances&nbsp;↺**&nbsp;(12&nbsp;of&nbsp;13)<br>✓&nbsp;later&nbsp;steps&nbsp;keep&nbsp;their&nbsp;sign-offs |
| 8 | Day 5 | Meera reviews again: "Rohan Capital not in this call" | the review (③) archives the old review, records the new one | ✓&nbsp;Create&nbsp;remittances<br>**●&nbsp;Send&nbsp;notices** |
| 9 | Day 6 | Meera edits the call to 12% | the call's update invalidates step 1; the generator recreates Rohan's remittance | **●&nbsp;Create&nbsp;remittances&nbsp;↺**&nbsp;(stale)<br>panel: Recompute Call + "Mark reviewed is available after Recompute Call" |
| 10 | Day 6 | Meera clicks Recompute Call | a "recomputed" marker; the check (②) passes, 13 of 13 | ✓&nbsp;Create&nbsp;remittances<br>**●&nbsp;Generate&nbsp;notices** |

Snapshot at row 2:

```
+-- Journey: Capital Call - Full: Notify Investors ---------------- [View] --+
|  What's needed now                                                        |
|  Create remittances: 11 of 12 remittances created                         |
|  [Step 1 of 12] [Meera] [0 days here]                                     |
|        [ Mark reviewed v ]  [ Generate Remittances -> ]                   |
|        +- Reason (required, max 250) ------------------------+            |
|        | Rohan Capital not in this call                     |  [Save]    |
|        +----------------------------------------------------+            |
+---------------------------------------------------------------------------+
  expected 12 - created 11 = missing 1
```

**What to notice**
- The review is just another active response on step 1, judged by timestamps: no new table, no migration.
- Lapse rules read data the check already has (newest `created_at`) and the existing invalidation history.
- Row 9 shows the parked gap: a figures edit recreates Rohan's remittance, as it does today.
- The panel decides per viewer, so Meera and Arjun see different buttons on the same step.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | The check marks a failure reviewable | Only "some exist, some missing" on generated calls | [②](#②-create-remittances-check) |
| 2 | A review is a response on a system step | Reuses `WorkflowAcknowledge` and the response row | [③](#③-review) |
| 3 | Lapse by timestamps | After the last invalidation and the newest remittance | [④](#④-engine) |
| 4 | Stale steps show their refresh action | Recompute Call, with the "available after" note | [④](#④-engine) |
| 5 | The approve step asks the policy | Same rules and tooltip as the Actions menu | [⑥](#⑥-approval-rules) |
| 6 | Generate Remittances reuses the generator | One new action, no new job | [⑦](#⑦-generate-remittances) |

**FAQ**

| Question | Answer |
|---|---|
| Does anything block users that didn't before? | No. Reviews only unblock; approval rules are unchanged. |
| Do existing stuck calls get Mark reviewed? | Yes. It lives in the check's code, and snapshots store only the check key. |
| Can a review hide a real problem? | It needs a reason, and it lapses as soon as a new remittance appears or figures change. |
| Why not make Recompute create missing remittances? | Recompute is clicked routinely; it would silently bring back a deliberately deleted remittance (proposal decision 6). |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    R["① CapitalRemittance<br/><i>the call's rows</i>"]:::reuse
    C["② WorkflowChecks::CapitalCall::CreateRemittances<br/>+ WorkflowChecks::Result / Base<br/><i>says 11 of 12, reviewable, changed_at</i>"]:::mod
    V["③ WorkflowAcknowledge<br/>+ WorkflowInstancesController#acknowledge<br/><i>records the review</i>"]:::mod
    E["④ WorkflowEvaluator#judge_system<br/><i>passed, reviewed, stale or current</i>"]:::mod
    P["⑤ workflow_instances/_journey_panel<br/>+ _journey_review_form<br/><i>buttons for this viewer</i>"]:::mod
    A["⑥ MakerCheckerPolicyMethods<br/>+ maker_checker/_journey_approve_actions<br/><i>approve options</i>"]:::mod
    G["⑦ CapitalCallsController#generate_remittances<br/>+ CapitalCallJob Generate<br/><i>creates missing rows</i>"]:::new
    L["⑧ CapitalRemittance::ADDITIONAL_COLUMNS<br/>+ CapitalRemittanceDecorator<br/><i>Notification Sent column</i>"]:::mod
    R -- "count,<br/>maximum<br/>(:created_at)" --> C
    C -- "Result<br/>(reviewable,<br/>changed_at)" --> E
    V -- "WorkflowActor<br/>Response(note)" --> E
    E -- "step_results<br/>JSON" --> P
    A -- "policy<br/>predicates" --> P
    P -- "POST acknowledge<br/>+ note" --> V
    P -- "click generate<br/>remittances btn" --> G
    G -- "CapitalRemittance<br/>Create" --> R
    R -- "notification<br/>_sent" --> L
    click R "#①-remittances" "Open card ①"
    click C "#②-create-remittances-check" "Open card ②"
    click V "#③-review" "Open card ③"
    click E "#④-engine" "Open card ④"
    click P "#⑤-journey-panel" "Open card ⑤"
    click A "#⑥-approval-rules" "Open card ⑥"
    click G "#⑦-generate-remittances" "Open card ⑦"
    click L "#⑧-remittance-list-column" "Open card ⑧"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in the
[lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Remittances | `capital_remittances` | Holds the rows | — | — | [card ①](#①-remittances) |
| ② | Check | `CreateRemittances`, `Result`, `Base` | Counts expected vs created; marks the failure reviewable | Every evaluation | Reviewable? Evidence changed when? Refresh action? | [card ②](#②-create-remittances-check) |
| ③ | Review | `WorkflowAcknowledge`, `#acknowledge` | Stores the review and its reason | Mark reviewed click | Allowed now? Reason valid? | [card ③](#③-review) |
| ④ | Engine | `WorkflowEvaluator#judge_system` | Turns check + review + history into a status | Page view, tick, hooks | Passed / reviewed / stale / current | [card ④](#④-engine) |
| ⑤ | Panel | `_journey_panel`, `_journey_review_form` | Renders buttons per viewer | Page view, frame reload | Which buttons and notes | [card ⑤](#⑤-journey-panel) |
| ⑥ | Approval rules | `MakerCheckerPolicyMethods`, `_journey_approve_actions` | Approve options for the viewer | Panel render | Approve / greyed / request / none | [card ⑥](#⑥-approval-rules) |
| ⑦ | Generate | `#generate_remittances`, `CapitalCallJob` | Creates missing remittances | Confirmed click | Allowed? How many missing? | [card ⑦](#⑦-generate-remittances) |
| ⑧ | List column | `ADDITIONAL_COLUMNS`, decorator | Offers and renders Notification Sent | Grid render | — | [card ⑧](#⑧-remittance-list-column) |

### One run, end to end

```mermaid
sequenceDiagram
    actor M as Meera
    participant Pn as Panel (⑤)
    participant Ct as Controller (③)
    participant Ak as WorkflowAcknowledge (③)
    participant Ev as WorkflowEvaluator (④)
    participant Ck as CreateRemittances (②)
    participant Db as capital_remittances (①)
    M->>Pn: Mark reviewed, reason
    Pn->>Ct: POST /workflow_instances/:id/acknowledge (step_position, note)
    Ct->>Ct: authorize instance show?, call update?
    Ct->>Ak: call(instance, step_position, user, note)
    Ak->>Ak: step current? stored result reviewable? reason 1-250?
    Ak->>Ak: archive earlier responses on the step
    Ak->>Ak: create WorkflowActorResponse(state Passed, note)
    Ak->>Ev: call(instance, actor)
    Ev->>Ck: call(call)
    Ck->>Db: participating count, missing count, maximum(created_at)
    Ck-->>Ev: fail(11 of 12, reviewable, changed_at)
    Ev->>Ev: review after invalidation and changed_at → passed
    Ev-->>Ct: results
    Ct-->>Pn: turbo_stream replace journey frame
```

### Lifecycles

Step 1 ("Create remittances") as the engine sees it. Every state is **derived** per evaluation and cached in `workflow_instances.step_results`; only reviews (`workflow_actor_responses`) and invalidations (`workflow_state_changes`) are stored.

```mermaid
stateDiagram-v2
    [*] --> Missing: some rows<br/>missing
    Missing --> Reviewed: Mark reviewed<br/>+ reason
    Missing --> Passed: rows created
    Reviewed --> Missing: new remittance<br/>created
    Reviewed --> Stale: figures edited
    Reviewed --> Passed: rows created
    Passed --> Missing: row deleted<br/>(no review)
    Passed --> Stale: figures edited
    Stale --> Passed: Recompute Call,<br/>nothing missing
    Stale --> Missing: Recompute Call,<br/>still missing
```

- "Reviewed" is shown as passed (✓) with "Reviewed by …".
- From Passed, a deletion goes to Reviewed instead of Missing when a still-valid review exists.

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Call page › journey step 1 | Recompute Call button, stuck | Mark reviewed + Generate Remittances, or Recompute Call + note | Users with update rights |
| Call page › Actions | — | Generate Remittances (generated calls) | Users with update rights |
| Call / distribution page › approve step | Approve link that may do nothing | Approve / greyed / Request approval | Each viewer by rights |
| Remittance lists › column picker | No Notification Sent | Notification Sent offered | Everyone who configures grids |

**Main journey (step 1 review)**

```
+-- What's needed now ------------------------------------------------------+
|  Create remittances: 11 of 12 remittances created            (1)          |
|        [ Mark reviewed v ] (2)   [ Generate Remittances -> ] (3)           |
|        Reason: [ Rohan Capital not in this call     ] [Save] (4)          |
+---------------------------------------------------------------------------+
```

| Step | The user… | They see |
|---|---|---|
| (1) | opens the call | the status line from the check |
| (2) | clicks Mark reviewed | the reason field opens in place |
| (3) | or clicks Generate Remittances | the Actions item's confirmation "This will create 1 missing remittance" |
| (4) | types a reason, Save | the frame reloads: step 1 ✓, next step current |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help (title ⓘ intro, field tooltips, empty state, What's next) | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Journey panel (calls, distributions) | journey | workflow_instances/_journey_panel | unchanged | none | Mark reviewed → turbo_stream replace `<frame_id>` (existing `render_journey_frame`) | n/a | n/a | panel buttons only | tooltip on greyed Approve; "available after" note as `text-muted small` | unchanged |
| Call show › Actions | show | capital_calls/show | unchanged | unchanged | Generate → HTML redirect (job; live progress line already streams) | unchanged | n/a | new dropdown item with `confirm#popup` | tooltip on the item | unchanged |
| Remittance grid | index | capital_remittances/_index | unchanged | unchanged | unchanged | unchanged | unchanged | unchanged | column header help via `COLUMN_HELP` | unchanged |

- Mark reviewed answers `format.turbo_stream` (replace the journey frame), with the existing HTML redirect fallback.
- Generate Remittances does a full redirect back to the call: the existing progress line shows the job, and the journey reloads by broadcast.
- Help text is a tooltip; the "available after" note is one muted line, not a coloured box.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | The check marks a failure reviewable in its result | Only the check knows "some missing" from "none yet" |
| D2 | A review is a `WorkflowActorResponse` on the system step | Reuses the Mark reviewed path, history and uniqueness |
| D3 | Lapse by timestamps: last invalidation and `changed_at` | No migration, cheap, matches the agreed rule |
| D4 | A new review archives earlier ones on that step | Lets the same person re-review after a lapse |
| D5 | Checks may name a refresh action for stale steps | Fixes the "no button" bug, generically |
| D6 | The reason goes into the passed message | Hover and history show it with no new UI |
| D7 | Generate Remittances = new member action + existing job | One route; the generator is already idempotent |
| D8 | Approve steps render a shared maker-checker partial | One set of rules for menu and panel |
| D9 | Inline reason form, not a modal | Fits the panel; no new JS |
| D10 | Notification Sent via `ADDITIONAL_COLUMNS` + decorator | The grid's existing extension point |
| D11 | Help text and user guide corrected with the code | The guide documents every step (UserGuideLint) |

#### D1. The check marks a failure reviewable in its result

- **Problem:** step 1 fails for several reasons (0 of 12 while generating, 11 of 12 on purpose, an upload in progress). Only "some exist, some missing" should be reviewable.
- **Decision:** `WorkflowChecks::Result.fail` gains `reviewable:` and `changed_at:`. `CreateRemittances#generated` sets them only when `created > 0 && missing > 0`. A class attribute `Base.reviewable_failures` (true on `CreateRemittances`) lets the engine show the "available after" note while the step is stale.
- **Why:**
  - The check already computes the counts; the engine stays generic.
  - Old snapshots get it, because checks are looked up by key at run time (proposal decision 4).
  - Other checks don't set it, so their results stay byte-identical.
- **Not chosen:** a template step setting (doesn't reach stuck calls; live lookup by position is unsafe); a class flag alone (can't tell 0 of 12 from 11 of 12).
- **Where:** `WorkflowChecks::Result`, `WorkflowChecks::Base`, `WorkflowChecks::CapitalCall::CreateRemittances`.

#### D2. A review is a `WorkflowActorResponse` on the system step

- **Problem:** where to store who reviewed, when, and why.
- **Decision:** `WorkflowAcknowledge` accepts a current **system** step whose stored result has `reviewable: true`. It creates a response with `state` = the step's passing state ("Passed"), `note` = the reason, `channel: :ui`.
- **Why:**
  - Same route, controller action, policy checks and Turbo refresh as Mark reviewed today.
  - `History#last_response` already loads responses once per walk.
  - `state` passes the existing allowed-states validation ("Passed" is the system step's only state).
- **Not chosen:** a new table or a `reviewed` state change (more code, a second history path).
- **Where:** `WorkflowAcknowledge`, `WorkflowInstancesController#acknowledge`, `workflow_actor_responses`.

#### D3. Lapse by timestamps

- **Problem:** a review must stop counting after a figures edit or a new remittance, but not after a deletion.
- **Decision:** the engine counts the review if `responded_at > last invalidated_at` (existing `acknowledgement` rule) **and** `responded_at > result.changed_at` (newest remittance `created_at`).
- **Why:**
  - Both inputs already exist (history, and the check's `maximum(:created_at)`).
  - Deletion doesn't move `maximum(:created_at)`, so it doesn't lapse a review, as agreed.
  - No migration.
- **Not chosen:** a fingerprint of the missing set (needs a column; the user chose creation-based lapse).
- **Where:** `WorkflowEvaluator#judge_system`, `#acknowledgement`.

#### D4. A new review archives earlier ones on that step

- **Problem:** responses are unique per (instance, step, actor) among unarchived rows, so Meera couldn't re-review after a lapse.
- **Decision:** before recording a review on a system step, `WorkflowAcknowledge` archives that step's active responses.
- **Why:** keeps the uniqueness rule; archived rows stay for audit; one place.
- **Not chosen:** archiving on lapse inside the engine (the engine only writes history, never responses, except the undo reset); archiving in `WorkflowStepInvalidate` (not needed: timestamps already ignore old reviews).
- **Where:** `WorkflowAcknowledge#record_confirmation`.

#### D5. Checks may name a refresh action for stale steps

- **Problem:** a stale step borrows the button from its check's *passing* result. `CreateRemittances` passes with none, so the panel says "…recompute" with nothing to click.
- **Decision:** `WorkflowChecks::Base#refresh_action(record)` (default `nil`) returns `{label, path, target}`. The engine's stale branch uses it before the result's own action. `CreateRemittances` returns Recompute Call (`RECOMPUTE_BTN`). For a check with `reviewable_failures`, a stale step is judged stale even when failing, so no review is offered and the note shows.
- **Why:** fixes the bug generically; checks with no refresh action behave as today.
- **Not chosen:** putting the Recompute action on the passing result (the failing-and-stale case would still show Generate).
- **Where:** `WorkflowChecks::Base`, `CreateRemittances`, `WorkflowEvaluator#judge_system`.

#### D6. The reason goes into the passed message

- **Problem:** the reason must show on hover and in history.
- **Decision:** the engine's reviewed outcome message is `"Reviewed by <name>: <check message> — <reason>"`. The step tooltip and the "passed" history row already show the message.
- **Why:** no helper or view change for display.
- **Not chosen:** a separate reason field in `step_results` and the tooltip (more surface, same result).
- **Where:** `WorkflowEvaluator` (new `reviewed_failure` helper beside `reviewed`).

#### D7. Generate Remittances = new member action + existing job

- **Problem:** step 1 needs a button that creates missing remittances, without changing Recompute.
- **Decision:** `PATCH /capital_calls/:id/generate_remittances` → `CapitalCallsController#generate_remittances` → `CapitalCallJob.perform_later(id, "Generate", current_user.id)`. Policy `generate_remittances?` = `update? && call_basis != "Upload"`. The Actions item's confirmation uses `CapitalCall#missing_remittance_commitments.count`, the same scope the check uses.
- **Why:**
  - The job is idempotent (skips existing commitments), runs on the `serial` queue, and already streams progress and calls `journey_progress!`.
  - One shared scope keeps the count and the check in step.
- **Not chosen:** making Recompute create (rejected); a new job.
- **Where:** `CapitalCallsController`, `CapitalCallPolicy`, `CapitalCall`, `capital_calls/show.html.erb`, `config/routes/fund.rb`.

#### D8. Approve steps render a shared maker-checker partial

- **Problem:** the panel's approve link silently reloads for someone who can't approve.
- **Decision:** `ApproveCall` and `ApproveDistribution` failing results set `approval_step: true`. When the current step has it, the panel renders `maker_checker/_journey_approve_actions` (record, frame) instead of the generic button. The partial asks `approve?`, `awaiting_second_approver?`, `request_approval?` and a new `approve_needs_role?`, and reuses `maker_checker_approve_disabled_reason`.
- **Why:**
  - Results are shared by all viewers, so the viewer decision belongs in the render. The panel already re-renders per viewer.
  - Live Approve still clicks the Actions menu's button, so its rule-validation modal runs.
- **Not chosen:** per-type partial overrides (duplicated for calls and distributions); deciding in the check (viewer-independent).
- **Where:** `WorkflowChecks::CapitalCall::ApproveCall`, `WorkflowChecks::CapitalDistribution::ApproveDistribution`, `MakerCheckerPolicyMethods`, new partial.

#### D9. Inline reason form, not a modal

- **Problem:** the review needs a reason field.
- **Decision:** a small partial `workflow_instances/_journey_review_form`: a toggle button opens a `textarea` (`required`, `maxlength: 250`) and Save, posting to the existing acknowledge route inside the frame.
- **Why:** no new Stimulus controller (Bootstrap collapse); same Turbo frame response as today.
- **Not chosen:** a modal (more JS, focus handling).
- **Where:** `_journey_panel`, new `_journey_review_form`.

#### D10. Notification Sent via `ADDITIONAL_COLUMNS` + decorator

- **Problem:** the column picker never offers `notification_sent`.
- **Decision:** add `"Notification Sent; text-col" => "notification_sent; text-col"` to `CapitalRemittance::ADDITIONAL_COLUMNS`, plus `CapitalRemittanceDecorator#notification_sent` → `display_boolean`, and a `COLUMN_HELP` entry.
- **Why:** `GridColumnOptions` already merges `ADDITIONAL_COLUMNS`; the attribute is already ransackable (sortable).
- **Not chosen:** `STANDARD_COLUMNS` (would change everyone's default grid).
- **Where:** `CapitalRemittance`, `CapitalRemittanceDecorator`.

#### D11. Help text and user guide corrected with the code

- **Problem:** `CreateRemittances.how` and the guide say Recompute creates missing remittances.
- **Decision:** rewrite `how`/`effects` and the header comment; update the guide's step table, the journey section and the FAQ.
- **Why:** the guide is the support team's source; UserGuideLint keeps the step list in step.
- **Not chosen:** a guide-only follow-up (it would drift).
- **Where:** `CreateRemittances`, `docs/user_guides/capital_calls_user_guide.md`.

**Changed during the build**

| Log # | What changed | Why |
|---|---|---|
| B1 | `WorkflowChecks::Base#reviewable_for?(record)` (default: `reviewable_failures`) decides the stale-first order and the "available after" note; `CreateRemittances` narrows it to generated calls | An upload call's failures are never reviewable, so a stale upload call must not say "Mark reviewed is available after Recompute Call" (E14). Refines D1 and D5 |
| B2 | The approve partial is passed into the shared panel as the `approve_partial:` local by `capital_calls/_journey` and `capital_distributions/_journey` | `core/workflow_templates` never names a `funds/maker_checker` view (D8, LLD Review Summary) |
| B3 | `MakerCheckerNotices.checkers` is memoised per request in `ApprovalMakerCache` (`checker_lists`) | The call page asks for the checkers twice (Actions menu and the panel's Request approval popup); measured 48 queries with or without the panel's approve options |
| B4 | A refused review answers with a `user_alert` Turbo stream ("A reason is required (max 250 characters).", "This step is not waiting for a review.") beside the panel's frame | X1–X3, X5: the user must be told why nothing happened |
| B5 | The review's response state is the step's own passing state ("Passed"); `WorkflowStepInvalidate` is unchanged | Timestamps already ignore reviews given before an invalidation (D3, D4) |
| B6 | Business rules E12 (no button on a stale Generate notices, as before), E14 (no review note on upload calls) and E15 (distribution's "Mark payments completed" step, tested in `journey_approve_step.feature`) were corrected | They now say what the code does, which is what the existing journeys already did |
| B7 | Call page query budget set to 64 (measured 62 with 4 investors; 63 after B8) | `features/fund/capital_call_journey_review.feature` asserts it |
| B8 | A review also lapses when a commitment that is still missing a remittance changes: `changed_at` is the later of the newest remittance and the newest `updated_at` among the missing commitments | Code review: a late joiner whose remittance was never created left the review standing (E24). Edits to investors who have a remittance don't count, so the journey isn't thrown back to step 1 by unrelated edits (E25). Refines D3 |
| B9 | "Mark reviewed is available after Recompute Call" shows only when the current data is a reviewable shortfall | Code review: it promised a review at 12 of 12 (H5) and after an edit that recreated the missing remittance (E2), where none would come |
| B10 | Recording a review clears the step's `reviewable` flag inside the same locked transaction | Code review: a second request waiting on the lock still saw the flag before the first one's after-commit evaluation, and replaced the first review (X17) |

**FAQ**

| Question | Answer |
|---|---|
| Why two knobs (`reviewable:` on the result and `reviewable_failures` on the class)? | The result says whether *this* failure is reviewable; the class flag lets a stale step show "available after …" even when it currently passes. |
| Why does a deletion not lapse a review? | Agreed rule: deletions are what the review accepts; only new remittances and figure edits end it. |
| Does a review change sign-off resets? | No. `reset_later_sign_offs` skips system steps, so reviews are never reset by undo; they lapse only by D3. |
| Could someone review 0 of 12 to skip generation? | No. `reviewable` is false when nothing exists (E rows in business rules). |

---

## 3. One card per box

> Same order and numbers as the picture.

### ① Remittances

The call's `capital_remittances` rows. They are unchanged. The check reads them with counts and one `maximum(:created_at)`.

| Owns | Reads / receives | Produces |
|---|---|---|
| nothing new | rows created by ⑦ or the existing generator | counts and timestamps for ②, `notification_sent` for ⑧ |

**Worked examples:** used by every group; see [business rules § 1](business-rules.md#1-review-on-create-remittances--phase-1).

**FAQ**

| Question | Answer |
|---|---|
| Are deleted remittances soft-deleted? | No (`CapitalRemittance` is not paranoid), so deletions leave no timestamp, which is why they can't lapse a review. |

### ② Create remittances check

New to reviews? Read [Review](#review--accepting-a-failing-system-step) first.

| Owns | Reads / receives | Produces |
|---|---|---|
| The reviewable decision, `changed_at`, refresh action, help text | `participating_commitments`, the call's remittances | `Result.fail(reviewable:, changed_at:)` / `Result.pass`; `refresh_action` |

```mermaid
flowchart TD
    S["call_basis?"] -->|"Upload"| U["unchanged:<br/>upload results"]
    S -->|"generated"| X["expected = participating<br/>missing = expected without row"]
    X --> Z{"expected 0<br/>or missing > 0?"}
    Z -- "no" --> P["pass: N created"]
    Z -- "yes" --> C{"created > 0 and<br/>missing > 0?"}
    C -- "yes" --> R["fail: K of N created<br/>reviewable, changed_at<br/>action Generate"]
    C -- "no" --> F["fail: 0 of N created<br/>not reviewable<br/>action Generate"]
```

- `changed_at` = the call's remittances `maximum(:created_at)`, already queried for `done`.
- The failing action becomes Generate Remittances (`GENERATE_REMITTANCES_BTN` = `capital_call_generate_remittances_btn`), path `call_path(call)`.
- `refresh_action(call)` → Recompute Call (`RECOMPUTE_BTN`) for every call.
- `missing_remittance_commitments` moves to `CapitalCall` so ⑦'s confirmation uses the same rule.

**Worked examples:** H1–H3, E1–E11, X1–X3 ([§ 1](business-rules.md#1-review-on-create-remittances--phase-1)); H4–H6, E12–E15 ([§ 2](business-rules.md#2-step-1-buttons-and-help--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Why is 0 of N not reviewable? | It usually means generation is still running or failed; accepting "nothing" is never the intent. |
| Why not use `updated_at`? | Recompute updates every row; that's not "a new remittance". |
| Does this add queries? | No: the failing path already counts; `maximum(:created_at)` replaces nothing on pass and adds one on fail. |

### ③ Review

New to reviews? Read [Review](#review--accepting-a-failing-system-step) first.

| Owns | Reads / receives | Produces |
|---|---|---|
| The rule for when a review may be recorded | `step_position`, `note`, current user, stored `step_results` | archived old responses, a new `WorkflowActorResponse`, then an evaluation |

```mermaid
flowchart TD
    A["POST acknowledge"] --> B{"show? on instance<br/>update? on record"}
    B -- "no" --> R1["403 (Pundit)"]
    B -- "yes" --> C{"step current?"}
    C -- "no" --> R2["'This step is not waiting for a review.'"]
    C -- "yes" --> K{"kind"}
    K -- "acknowledge" --> OLD["today's path (no note needed)"]
    K -- "system" --> D{"stored result<br/>reviewable?"}
    D -- "no" --> R2
    D -- "yes" --> E{"note 1-250 chars?"}
    E -- "no" --> R3["'A reason is required (max 250 characters).'"]
    E -- "yes" --> F["archive step's active responses<br/>create response(Passed, note)<br/>evaluate"]
```

- `reviewable` is read from `instance.step_result(pos)`, the last evaluation, so it matches what the user saw. The evaluation right after re-checks the data anyway.
- Controller: `#acknowledge` permits `note` (`params[:note]`, plain text). Authorization is unchanged (`show?` on the instance, `update?` on the record).
- Transaction: `WorkflowAcknowledge` wraps archive + create in one transaction, then evaluates outside it (the evaluator's rule: never wrap it).
- Double submit: the second request finds the step passed (not current) and is refused with the same message.

**Worked examples:** H1, H2, E4, E5, X1–X5 ([§ 1](business-rules.md#1-review-on-create-remittances--phase-1)); X12–X14 ([§ 6](business-rules.md#6-security--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Why read `reviewable` from the stored result, not re-run the check? | One source of truth with the panel; the following evaluation re-runs the check and won't pass a stale review. |
| Is the reason escaped? | Yes: it renders through ERB in tooltips and history (no `html_safe`). |

### ④ Engine

| Owns | Reads / receives | Produces |
|---|---|---|
| passed / reviewed / stale / current for a system step | check `Result`, `History` (invalidations, markers, responses), `refresh_action` | step result hash with `reviewable`, `review_note`, action fields |

```mermaid
flowchart TD
    A["run check"] --> ST{"stale?<br/>invalidated, no newer<br/>evidence or marker"}
    ST -- "yes, check has<br/>reviewable_failures" --> S1["current: invalidation note<br/>refresh action<br/>review_note"]
    ST -- "no / other checks" --> P{"passed?"}
    P -- "yes" --> ST2{"stale?"}
    ST2 -- "yes" --> S2["current: invalidation note<br/>refresh action or result's"]
    ST2 -- "no" --> OK["passed"]
    P -- "no" --> RV{"reviewable and a review<br/>after invalidation<br/>and after changed_at?"}
    RV -- "yes" --> REV["passed: Reviewed by X:<br/>message — reason"]
    RV -- "no" --> CUR["current: message, action<br/>reviewable flag"]
```

- Only checks with `reviewable_failures` take the new first branch, so others keep today's order.
- `review_note` = `"Mark reviewed is available after #{refresh_action[:label]}"`, set only on the S1 branch.
- The reviewed outcome passes `response:` so the history row names the reviewer and channel (existing behaviour).
- `passed_since` for a reviewed step = the review's `responded_at`.

**Worked examples:** E1–E9 ([§ 1](business-rules.md#1-review-on-create-remittances--phase-1)); H5, E12–E14 ([§ 2](business-rules.md#2-step-1-buttons-and-help--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| What if a review exists but the failure is no longer reviewable (0 of 12)? | It doesn't count; the step is current with no Mark reviewed. |
| Does the 15-minute tick need changes? | No: it calls the same evaluator. |
| Does a lapse email anyone? | No. A system step becoming current sends no activation email; the daily owner reminder covers stalls (unchanged). |

### ⑤ Journey panel

| Owns | Reads / receives | Produces |
|---|---|---|
| Which buttons and notes show | `current` step hash, viewer's policy | HTML inside the journey Turbo frame |

Render rules for the current step:

| Current step has | Renders |
|---|---|
| `kind == "acknowledge"` | today's Mark reviewed button (unchanged) |
| `reviewable` and `update?` | `_journey_review_form` (toggle + reason + Save) |
| `review_note` | one muted line with the note |
| `approval_step` | `maker_checker/_journey_approve_actions` instead of the generic button |
| otherwise `action_path` | today's generic action link |

- The generic link renders beside the review form (Generate Remittances), as today via `journey-action`.
- Build notes: the form posts with `data-turbo-frame` = the frame id, the same as the current Mark reviewed button.

**Worked examples:** H1, H4–H6, E12 ([§ 1](business-rules.md#1-review-on-create-remittances--phase-1), [§ 2](business-rules.md#2-step-1-buttons-and-help--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Does this change KYC or KPI journeys? | No. Their results never set `reviewable`, `review_note` or `approval_step`. |

### ⑥ Approval rules

New to maker–checker? Read [Second approver required](#second-approver-required-maker-checker--reused) first.

| Owns | Reads / receives | Produces |
|---|---|---|
| `approve_needs_role?`, the panel partial | record, user, firm setting, preparers | Approve link / greyed button / Request approval |

```mermaid
flowchart TD
    A{"approve?"} -- "yes" --> L["Approve (clicks menu's<br/>#…_approve_btn)"]
    A -- "no" --> B{"awaiting_second_approver?"}
    B -- "yes" --> G1["greyed Approve +<br/>disabled reason"]
    B -- "no" --> D{"approve_needs_role?"}
    D -- "yes" --> G2["greyed Approve:<br/>Needs the Approver role"]
    D -- "no" --> N["no approve button"]
    G1 --> Q{"request_approval?"}
    N --> Q
    Q -- "yes" --> RQ["Request approval<br/>(POST, existing route)"]
```

- `approve_needs_role?` = `!record.approved && update? && !user.has_cached_role?(:approver) && !request_approval?`.
- Request approval posts to `polymorphic_path(record, action: :request_approval)`, the existing call and distribution actions. It redirects back to the record, with flash.
- Policy predicates read memoised preparer entries, so asking them twice per page (menu + panel) adds no queries.
- Role → access:

| Role | Approve | Request approval | Greyed |
|---|---|---|---|
| Approver, not preparer | ✓ | — | — |
| Approver + preparer, setting on | — | ✓ | ✓ reason |
| Editor, setting on | — | ✓ | — |
| Editor, setting off | — | — | ✓ role |
| Viewer (no update) | — | — | — |

**Worked examples:** H9–H11, E19–E22, X9–X11 ([§ 4](business-rules.md#4-approve-step-per-viewer--phase-2)).

**FAQ**

| Question | Answer |
|---|---|
| Why not show the greyed role button in the Actions menu too? | Decided: the menu stays as today (proposal decision 8). |

### ⑦ Generate Remittances

| Owns | Reads / receives | Produces |
|---|---|---|
| route, action, policy, menu item, confirmation count | call, current user | `CapitalCallJob` enqueued; flash; remittances created by the job |

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| `PATCH /capital_calls/:id/generate_remittances` | `generate_remittances` | `authorize`; enqueue `CapitalCallJob(id, "Generate", user.id)` | redirect to call, notice "Generating remittances…" |

| Concern | Choice |
|---|---|
| Queue | `serial` (existing; avoids remittance deadlocks) |
| Retry | the job's existing settings |
| Idempotency | the job skips commitments that already have a remittance |
| Transaction | per remittance (`CapitalRemittanceCreate`), as today |
| Maker–checker | creates on an unapproved call record the clicker as a preparer (existing callback); on an approved call they are catch-up (no withdrawal) |

- Confirmation text (computed on render, only when the item shows): `"This will create #{n} missing #{'remittance'.pluralize(n)}"`, or `"No remittances are missing"`.
- Upload calls: the item is hidden, and `generate_remittances?` refuses a direct request.

**Worked examples:** H7, H8, E16–E18, X6–X8 ([§ 3](business-rules.md#3-generate-remittances--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Will it recreate a deliberately deleted remittance? | Yes, that's what it's for; the user chose to click it. This is a parked gap until subset remittances. |
| Why does the count differ from the job's scope sometimes? | The job's scope without exclusions is `applicable_to`, which includes zero-amount commitments that can't get a remittance; the count uses `participating_commitments`, like the check. |

### ⑧ Remittance list column

| Owns | Reads / receives | Produces |
|---|---|---|
| the column entry and its decorator | `notification_sent` | "Yes"/"No" cell, sortable header |

- `GridColumnOptions#build_groups` already merges `ADDITIONAL_COLUMNS`; `allowed_key?` then accepts the key.
- The report builder also reads `ADDITIONAL_COLUMNS`; Notification Sent appears there too (harmless: a real column).

**Worked examples:** H12, E23 ([§ 5](business-rules.md#5-notification-sent-column--phase-2)).

**FAQ**

| Question | Answer |
|---|---|
| Why a decorator method? | Without it the cell renders raw `true`/`false`. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Checks {
        class Base {
            <<Service>>
            +reviewable_failures bool
            +refresh_action(record) Hash
            +reviewable_for?(record) bool
        }
        class Result {
            <<Value>>
            +fail(message, reviewable, changed_at, ...)
            +reviewable bool
            +changed_at Time
            +approval_step bool
        }
        class CreateRemittances {
            <<Service>>
            +call(call) Result
            +refresh_action(call) Hash
        }
        class ApproveCall {
            <<Service>>
        }
        class ApproveDistribution {
            <<Service>>
        }
    }
    namespace Engine {
        class WorkflowEvaluator {
            <<Operation>>
            -judge_system(step, record, history)
            -reviewed_failure(response, result)
        }
        class WorkflowAcknowledge {
            <<Operation>>
            +call(instance, step_position, user, note)
        }
        class WorkflowInstancesController {
            <<Controller>>
            +acknowledge()
        }
    }
    namespace CapitalCalls {
        class CapitalCallsController {
            <<Controller>>
            +generate_remittances()
        }
        class CapitalCallPolicy {
            <<Policy>>
            +generate_remittances?()
        }
        class CapitalCall {
            <<Model>>
            +missing_remittance_commitments()
        }
    }
    namespace MakerChecker {
        class MakerCheckerPolicyMethods {
            <<Policy>>
            +approve_needs_role?()
        }
    }
    Base <|-- CreateRemittances
    Base <|-- ApproveCall
    Base <|-- ApproveDistribution
    CreateRemittances ..> Result
    CreateRemittances ..> CapitalCall
    WorkflowEvaluator ..> Base
    WorkflowAcknowledge ..> WorkflowEvaluator
    WorkflowInstancesController ..> WorkflowAcknowledge
    CapitalCallsController ..> CapitalCallPolicy
    CapitalCallPolicy ..> MakerCheckerPolicyMethods
```

### Data model and schema changes

N/A — no tables or columns change. Reviews use `workflow_actor_responses` (`note`, `state`, `archived`) and `step_results` JSON gains optional keys (`reviewable`, `review_note`, `approval_step`).

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `participating_commitments`, `missing_remittance_commitments.count`, `capital_remittances.maximum(:created_at)` | read-only |
| ② → ④ | `WorkflowChecks::Result` (+ `reviewable`, `changed_at`, `approval_step`); `refresh_action(record)` | check never writes |
| ③ → ④ | `WorkflowActorResponse(step_position, state "Passed", note, responded_at)` then `WorkflowEvaluator.call` | ③ writes, ④ reads |
| ④ → ⑤ | `step_results[pos]` hash: `status`, `message`, action fields, `reviewable`, `review_note`, `approval_step` | ⑤ renders only |
| ⑥ → ⑤ | `approve?`, `awaiting_second_approver?`, `request_approval?`, `approve_needs_role?`, `maker_checker_approve_disabled_reason` | ⑤ asks, never decides |
| ⑤ → ③ | `POST /workflow_instances/:id/acknowledge` (`step_position`, `note`) | Turbo stream back |
| ⑤ → ⑦ | `journey-action` clicks `#capital_call_generate_remittances_btn` (fallback: call page) | menu item owns confirmation |
| ⑦ → ① | `CapitalCallJob.perform_later(id, "Generate", user_id)` → `CapitalRemittanceCreate` | job on `serial` |
| ① → ⑧ | `notification_sent` via decorator | read-only |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Review recorded | Mark reviewed on step 1 | none | — | — | — | — |
| Review lapsed | new remittance / figures edit | none (step becomes current; existing daily owner reminder covers stalls) | — | — | — | — |
| "Remittances generated" in-app notice | Generate Remittances job finishes | the clicking user (existing `CapitalCallJob` progress/finish notice) | in-app | no | on | once per job run |
| Approval request | Request approval in the panel | checkers (existing `MakerCheckerNotices.request`) | email + bell | no | on | throttled 1/hour per record (existing) |
| Investor emails | — | none: nothing here emails investors | — | — | — | — |

- Investors: nothing new is sent; Generate Remittances never notifies them.
- Internal users: only the existing job notice and the existing approval request, now also reachable from the panel.

### Cross-cutting concerns

#### Transactions and queries

- `WorkflowAcknowledge`: archive + create in one transaction; evaluation after commit (evaluator rule).
- `WorkflowEvaluator`: unchanged locking (`instance.lock!`).
- `generate_remittances`: no transaction in the request; the job owns its writes.

#### Exception handling and monitoring

| Failure | Who is alerted | Detail |
|---|---|---|
| Check raises | support via `ErrorReport.notify` (existing) | step shows "Could not check this step" |
| Generate job fails partway | the clicking user (existing finish notice) + `ErrorReport` | rows created so far stay; re-click is safe |
| Review validation fails | the user (flash / frame message) | nothing recorded |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | Changes stay in `core/workflow_templates`, `funds/capital_calls`, `funds/capital_distributions`, `funds/maker_checker`, `funds/capital_remittances` | existing packs | all boxes |
| 2 | Thin controllers | Controllers authorize and delegate | `#acknowledge`, `#recompute_fees` | ③ ⑦ |
| 3 | Single responsibility | Check decides reviewability; engine decides status; panel renders | journey split | ② ④ ⑤ |
| 4 | Reuse before you add | `WorkflowAcknowledge`, `CapitalCallJob`, maker-checker policy/helper, `GridColumnOptions` | all reused | ③ ⑥ ⑦ ⑧ |
| 5 | Configuration as data | not needed — fixed per check, by decision | — | — |
| 6 | Explicit state machines | step 1 lifecycle drawn; derived, history recorded | [Lifecycles](#lifecycles) | ④ |
| 7 | Append-only audit records | reviews are rows, archived not deleted; history rows | `workflow_actor_responses` | ③ |
| 8 | Background work | generation in `CapitalCallJob` (serial, idempotent) | existing | ⑦ |
| 9 | Notifications | no new ones; existing request/job notices | `MakerCheckerNotices` | ⑥ ⑦ |
| 10 | UI | Turbo frame, `journey-action`, Bootstrap collapse, decorator | `_journey_panel` | ⑤ ⑧ |
| 11 | Queries and data | counts/maximum only; memoised policy reads | Support module rules | ② ⑥ |
| 12 | AI | not needed — no AI | — | — |
| 13 | Rollout | ships to everyone; no flag | — | — |
| 14 | YAGNI / DRY | one shared missing scope; one approve partial for two record types | — | ② ⑥ ⑦ |

#### Performance

- Volumes: calls up to ~5,000 remittances; checks stay count/exists/maximum queries.
- The Actions confirmation count runs only when `generate_remittances?` holds.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Call page with journey (step 1 failing, reviewable) | 12–5,000 remittances | today's budget + 2 (missing count for menu, `maximum(:created_at)`) | counts only | no per-remittance reads |
| Journey frame reload | same | today's + 1 | same | same |
| Approve step panel | 1 record | today's + 0 (preparer memo shared with menu) | memoised `preparer_entries` | no per-viewer re-query |
| Mark reviewed request | 1 step | ≤ today's acknowledge + 2 (archive, create) | — | — |
| Generate Remittances request | 1 call | ≤ 6 (load, authorize, enqueue) | — | job does the work |
| `CapitalCallJob "Generate"` | N commitments | unchanged | existing set of existing ids | unchanged |
| Remittance grid with column | 25–100 rows | unchanged | column read from row | decorator does no query |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | `#acknowledge` keeps `authorize instance, :show?` + `authorize record, :update?`; `#generate_remittances` calls `authorize @capital_call` (`generate_remittances?`) | ③ ⑦ | X12, X13, X15 |
| 2 | Tenant isolation | records loaded through existing `before_action` + policy scope; other firm refused | ③ ⑦ | X14, X16 |
| 3 | Mass assignment | only `note` and `step_position` read; no strong-params model update | ③ | X4 |
| 4 | No code from data | check keys from the snapshot via the registry; no `constantize` | ② ④ | E (existing) |
| 5 | Injection | no SQL from params; reason stored as text | ③ | X4 |
| 6 | Background jobs | job takes the call id; `ApplicationJob` restores the acting user | ⑦ | H7 |
| 7 | Files and documents | N/A — no uploads | — | — |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | N/A — none added | — | — |
| 10 | Rate limiting and cost | Generate is idempotent on the serial queue; repeated clicks create nothing extra | ⑦ | E17 |
| 11 | Audit and logging | review = response row (who, when, reason) + "passed" history row; archived rows kept | ③ ④ | H1 |
| 12 | Verification | Brakeman clean; `features/security/capital_call_journey_fixes_security.feature` | ③ ⑦ | X12–X16 |
| 13 | Stored paths and merge fields | Column key added to a constant allowlist; `allowed_key?` unchanged | ⑧ | E23 |
| 14 | File names from data | N/A — no files | — | — |
| 15 | Hosts and URLs | redirects to the record's own path only | ⑦ | — |
| 16 | Enforce at the endpoint | hidden menu item and panel buttons back onto the same policy methods | ⑥ ⑦ | X13, X15 |
| 17 | Impersonation | support acting as a user is recorded via `Current.user` (preparer, audits) | ⑦ | — |
| 18 | Second person on money | approval rules unchanged; panel only reflects them | ⑥ | X9–X11 |
| 19 | Verification flags | no `approved`/`verified` written from params | ③ ⑦ | — |
| 20 | Security events | N/A — no role, credential or export changes | — | — |
| 21 | PII and secrets | reason is business text; no new PII column | ③ | — |
| 22 | Emails that carry access | no new emails | — | — |
| 23 | Front end | reason rendered escaped in tooltips (no `html_safe`, no `innerHTML`) | ⑤ | X5 |
| 24 | Inbound and switch-on | N/A — no inbound or flags | — | — |

### Worked examples

Every H/E/X row (shared setup, happy path, edge and error cases, with their spec scenario and feature) lives in
[business-rules.md](business-rules.md) (H1–H12, E1–E23, X1–X16). The cards above cite the IDs; the QA checklist
and tasks reuse them.

### Testing

- Cucumber only. Reuse `capital_call_journey_steps.rb`, `capital_distribution_journey_steps.rb` and the maker-checker steps; new steps go in a new `capital_call_journey_fixes_steps.rb`.
- Every scenario carries `# <ID> — <path>`; code comments name the IDs they implement.
- Query budgets use the existing "runs at most N database queries" step.

### Risks and open questions

- A review hides a real missing investor → mitigated by the required reason, lapse on any new remittance, and the hover text.
- Timestamp ties (a remittance created in the same second as a review) → strict `>` comparisons treat a tie as "changed", so the safer side wins (E9).
- Generate Remittances recreates a deliberately deleted remittance → the confirmation gives the count; recording "out of this call" is parked (proposal Known gaps).
- The panel and menu disagree if one is edited later → both use the same policy predicates and helper.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| — | none | — | — |

### Post-deploy steps

None — no migrations, flags or data fixes; the change applies to existing journeys as soon as the code is deployed.

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Card ④ (engine branches), then ② and ③. |
| Do stuck production calls need a data fix? | No: the next page view or tick shows Mark reviewed. |
