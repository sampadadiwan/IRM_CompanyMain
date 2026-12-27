# Compliance: trust, daily use and on-screen help — Design

> **Audience:** Engineering team.
> **Companions:** [Proposal](proposal.md) · [Business rules](business-rules.md) · [Screen mocks](mocks/index.html) · Specs (written after this design is approved)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

---

## Contents

- [1. The idea](#1-the-idea)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
- [3. One card per box](#3-one-card-per-box)
- [4. Reference](#4-reference)

---

## 1. The idea

### What this adds

- The nightly run already works out figures, failing names and headroom. This change **uses** them: to reopen accepted breaches correctly, warn before a limit, and tell each person what to do.
- It follows the existing compliance pack: stored results, a register, maker–checker, Turbo screens. No second engine.

### The idea in one picture

```mermaid
flowchart LR
    A["① Nightly run<br/>figures and failures"]
    B["② Who fails<br/>names and shortfalls"]
    C["③ Room left<br/>how close to the limit"]
    D["④ Register<br/>open or accepted"]
    E["⑤ Approvals<br/>two-person decisions"]
    F["⑥ Needs you<br/>today's list"]
    G["⑦ Notices<br/>email and in-app"]
    H["⑧ Help layer<br/>explains every screen"]
    I["⑨ Lookups<br/>assistants can ask"]
    A -- "stored result" --> B
    A -- "stored result" --> C
    B -- "new or worse?" --> D
    E -- "accept until<br/>a date" --> D
    D -- "open items" --> F
    E -- "waiting" --> F
    C -- "close" --> F
    F -- "same facts" --> G
    H -- "words" --> F
    D -- "read only" --> I
    C -- "read only" --> I
```

### Key concepts

```mermaid
flowchart TB
    subgraph RULES["The rules"]
        P["Check<br/>one rule"]
    end
    subgraph NIGHT["Every night"]
        R["Result"] --> N["Failing names"]
        R --> M["Room left"]
    end
    subgraph EPISODE["One breach, start to end"]
        O["Open"] -- "accepted" --> X["Explained"]
        X -- "reopened" --> O
        O -- "a run passes" --> Z["Closed"]
    end
    P --> R
    N --> O
```

- The rules don't change here.
- Each night's result is stored once and never edited.
- One breach stays one register item, however many times it reopens.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Result | What one check found in one run | 26.67% > 25.00% | `compliance_results` |
| Failing name | One investor, company or record that fails | Arun Mehta, short ₹0.40 cr | `working["failures"]` (new key) |
| Register item | One breach from first failing run to first passing run | Minimum investment, since 10/11/2026 | `compliance_register_items` |
| Open | Needs work: not closed and not explained | Concentration, Fund I | `open_key` and `status` |
| Explained | Accepted by an approver, for the names in one result | Kavya Rao, 12/11/2026 | `status`, `approved_result_id` (new) |
| Review date | When an accepted breach returns | 10/02/2027 | `review_on` (new) |
| Reopen reason | Why it came back | `new_name` | `reopened_reason` (new) |
| Request | One maker–checker ask, of six kinds | 25% → 20% | `compliance_requests` |
| Room left | Limit minus figure, in the limit's terms | ₹2.50 cr | Not stored; read from the result |
| Close to limit | Passing with 90% or more of a maximum used | 24.07% of 25% | Not stored |
| Stopped check | Could not check now, but not at the last digest | No USD rate | Not stored |
| Record-time check | Tests each record once, when it is made | Limit tested at investment | `tested: on_record` |
| Page guide | The popup that explains one screen | "How this page works" | `config/locales/compliance.en.yml` |
| Lookup | A read-only MCP tool | `list_compliance_items` | Ontology YAML + tool class |

#### Accepting a breach

- **What:** an approver accepts a breach for the names failing that day, until a review date.
- **Why:** some breaches are known and temporary. Working on them again every day hides the real ones.

| What happens next | Effect | Example |
|---|---|---|
| Same names, no worse | Stays Explained | Kavya still ₹0.50 cr |
| A new name | Reopens | Arun ₹0.60 cr |
| An accepted name gets worse | Reopens | Kavya falls to ₹0.45 cr |
| Review date arrives | Reopens | 10/02/2027 |
| A run passes | Closes | Both at ₹1.00 cr |

**What it does NOT cover:** it doesn't change the limit, stop the check, or accept names that fail later.

```mermaid
sequenceDiagram
    actor M as Meera
    participant App as CapHive
    actor Ra as Rahul
    M->>App: explain Kavya's breach, review 10/02/2027
    App-->>Ra: request to decide
    Ra->>App: approve
    App->>App: remember this result (Kavya only)
    Note over App: 26/12/2026 — Arun also fails
    App-->>M: reopened: Arun Mehta is new
```

**Rules**
- Names are matched by record id, so renaming an investor doesn't count as new.
- Reopening sets a new fix-by date and clears the old escalation. The first-seen date stays.
- Rejecting returns the item to In progress, as today.

#### Maker–checker

Unchanged in principle: one person asks, a different approver decides. All six kinds can now be decided on screen.

| Kind | Now → after shown to the approver |
|---|---|
| Explanation | Names being accepted, and until when |
| Limit change | 25.00% → 20.00%, and today's figure against the new limit |
| Disable a check | The check stops; its open item closes |
| Detach a pack | How many checks stop and items close |
| Classification | Checks that start and checks that stop |
| Early version | v1 → v1.1 from the next run |

**What it does NOT cover:** attaching a pack, assigning, confirming facts and marking a duty done still need one person.

### Walkthrough: one example, start to finish

- Fund: Horizon Growth Fund I. Check: at least ₹1.00 cr per investor.
- Marks: ✓ done · **● we are here, not done yet** · ○ still to come · ↺ came back.

| # | When | What happens | Behind the scenes | Result&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; |
|---|---|---|---|---|
| 1 | 10/11/2026 | Kavya's ₹0.50 cr fails | The run (①) stores the result; who fails (②) names Kavya; the register (④) opens an item | **●&nbsp;Fix&nbsp;or&nbsp;explain**<br>○&nbsp;Approve<br>○&nbsp;Review |
| 2 | 11/11/2026 | Meera explains, review on 10/02/2027 | Approvals (⑤) checks the date and tells Rahul (⑦) | ✓&nbsp;Fix&nbsp;or&nbsp;explain<br>**●&nbsp;Approve**<br>○&nbsp;Review |
| 3 | 12/11/2026 | Rahul approves | The register (④) keeps which result was accepted | ✓&nbsp;Fix&nbsp;or&nbsp;explain<br>✓&nbsp;Approve<br>**●&nbsp;Review** |
| 4 | 13/11 – 25/12 | Same breach every night | Who fails (②) finds nothing new | Same as row 3 |
| 5 | 26/12/2026 | Arun commits ₹0.60 cr | Who fails (②) finds a new name; the register (④) reopens; notices (⑦) tell Meera | ↺&nbsp;**●&nbsp;Fix&nbsp;or&nbsp;explain**<br>○&nbsp;Approve<br>○&nbsp;Review |
| 6 | 27/12/2026 | The run can't finish | ① marks the run failed; the item is untouched; owners and support are told | Same as row 5 |
| 7 | 28/12/2026 | Arun's amount was a typing error, now ₹1.60 cr | Who fails (②) finds only Kavya, but the earlier acceptance ended when the item reopened | Same as row 5 |
| 8 | 29/12/2026 | Meera explains again; Rahul approves | As rows 2 and 3 | ✓&nbsp;Fix&nbsp;or&nbsp;explain<br>✓&nbsp;Approve<br>**●&nbsp;Review** |

**What to notice**
- One item throughout: the history isn't split.
- Quiet nights stay quiet.
- A failed run never changes an item.
- An acceptance ends when the item reopens. It never comes back by itself.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Accept names, not checks | A new name always reopens | [②](#②-who-fails), [④](#④-register) |
| 2 | Explained isn't open | One rule used by every count | [④](#④-register) |
| 3 | Room is read, not recalculated | It comes from the stored result | [③](#③-room-left) |
| 4 | Show the effect first | Approvers see what will change | [⑤](#⑤-approvals) |
| 5 | One list for today | The same facts feed Home and email | [⑥](#⑥-needs-you) |
| 6 | One help pattern | Every screen, same five kinds | [⑧](#⑧-help-layer) |
| 7 | Assistants read, never act | Same access as the screens | [⑨](#⑨-lookups-and-ontology) |

**FAQ**

| Question | Answer |
|---|---|
| Does anything block a user's work? | No. Nothing here stops a save |
| Does the nightly run get slower? | One comparison per accepted item, on data already loaded |
| Can a pass become a breach because of this? | No. Outcomes don't change |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    A["① ComplianceRunOperation<br/>ComplianceCheckEvaluator<br/><i>stores figures and failures</i>"]:::mod
    B["② ComplianceFailures<br/><i>names, and what is new</i>"]:::new
    C["③ ComplianceRoom<br/><i>reads room from a result</i>"]:::new
    D["④ ComplianceRegisterItem<br/>ComplianceRegisterUpdater<br/><i>open or accepted</i>"]:::mod
    E["⑤ ComplianceRequest<br/>ComplianceRequestEffect<br/><i>six kinds, one list</i>"]:::mod
    F["⑥ ComplianceNeedsYou<br/><i>today's list</i>"]:::new
    G["⑦ ComplianceDigest<br/>ComplianceNotices<br/><i>lines with links</i>"]:::mod
    H["⑧ ComplianceHelp<br/>compliance.en.yml<br/><i>guides and tooltips</i>"]:::mod
    I["⑨ 5 MCP tools<br/>4 ontology files<br/><i>read only</i>"]:::new
    A -- "working<br/>failures" --> B
    A -- "figure,<br/>limit_value" --> C
    B -- "changes_since" --> D
    E -- "approved_result_id<br/>review_on" --> D
    D -- "needs_action" --> F
    E -- "pending" --> F
    C -- "close?" --> F
    F -- "Row" --> G
    H -- "help keys" --> F
    D -- "policy scope" --> I
    C -- "text" --> I
    click A "#①-nightly-run"
    click B "#②-who-fails"
    click C "#③-room-left"
    click D "#④-register"
    click E "#⑤-approvals"
    click F "#⑥-needs-you"
    click G "#⑦-notices"
    click H "#⑧-help-layer"
    click I "#⑨-lookups-and-ontology"
```

Colour: **green** new, **amber** modified. New classes live in `app/packs/funds/compliance`, except ⑨ in `app/packs/ai/mcp_server`.

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides |
|---|---|---|---|---|---|
| ① | Nightly run | `ComplianceRunOperation`, `ComplianceCheckEvaluator` | Stores results, now with `failures` | 02:00, Run now | Outcome (unchanged) |
| ② | Who fails | `ComplianceFailures` | Lists names; compares two results | In the run; item page | New, worse or same |
| ③ | Room left | `ComplianceRoom` | Reads room from a result | On view; digest | Close or not |
| ④ | Register | `ComplianceRegisterItem`, `ComplianceRegisterUpdater`, `ComplianceMaintenance` | Opens, reopens, closes | In the run; 08:00 | Stay accepted or reopen |
| ⑤ | Approvals | `ComplianceRequestsController`, `ComplianceRequestEffect`, `ComplianceRequestDecide` | Lists and decides requests | On request | Still needed? May I decide? |
| ⑥ | Needs you | `ComplianceNeedsYou` | Builds today's list for one user | Home | What is mine, and the order |
| ⑦ | Notices | `ComplianceDigest`, `ComplianceNotices`, `ComplianceNotifier` | Sends lines with links | 08:00; on events | Who is told |
| ⑧ | Help layer | `ComplianceHelp`, `_page_guide`, `_meanings` | Explains each screen | On click | Which guide fits |
| ⑨ | Lookups | Tools and ontology | Answers assistants | On a call | Nothing; it reads |

### One run, end to end

```mermaid
sequenceDiagram
    participant Job as ComplianceFundRunJob
    participant Run as ComplianceRunOperation
    participant Fail as ComplianceFailures
    participant Reg as ComplianceRegisterUpdater
    participant Dig as ComplianceDigest
    actor Me as Meera
    Job->>Run: fund, date
    Run->>Run: evaluate, store result + failures
    Run->>Reg: result, open item
    alt item is explained
        Reg->>Fail: changes_since(approved_result)
        Fail-->>Reg: new: Arun Mehta
        Reg->>Reg: reopen, new fix_by
    end
    Dig->>Reg: reopened since the last digest
    Dig-->>Me: "Reopened: Arun Mehta is new" + link
```

### Lifecycles

**Register item** (`status`, stored)

```mermaid
stateDiagram-v2
    [*] --> open: first failing run
    open --> in_progress: assigned
    open --> pending_approval: explained
    in_progress --> pending_approval: explained
    pending_approval --> explained: approved
    pending_approval --> in_progress: rejected
    explained --> open: new name, worse<br/>or review date
    open --> closed: a run passes
    in_progress --> closed: a run passes
    pending_approval --> closed: a run passes
    explained --> closed: a run passes
```

**Request** (`status`, stored)

```mermaid
stateDiagram-v2
    [*] --> pending: asked
    pending --> approved: approver
    pending --> rejected: approver, reason
    pending --> dropped: no longer needed
    approved --> archived: check removed
    approved --> dropped: stricter version
```

### What users see

| Where | Today | After | Who sees it | Mock |
|---|---|---|---|---|
| Home | Setup, counts, grid | Needs you first; close-to-limit counts | Compliance users | [home](mocks/home.html) |
| Approvals | — | List of six kinds, review popup | Approvers; requesters see their own | [approvals](mocks/approvals.html) |
| Fund tab | Results in stored order | Urgent first; Room left column | Compliance users | [fund](mocks/fund.html) |
| Register | Open, Closed, All | Adds Explained | Compliance users | [register](mocks/register.html) |
| Item | "2 of 48 below" | Named rows with fix links | Compliance users | [item](mocks/item.html) |
| Every other screen | Title tooltip | Full help standard | Compliance users | [help](mocks/help.html), [setup](mocks/setup.html) |
| Emails | Plain lines | Linked, grouped by fund | Internal only | [emails](mocks/emails.html) |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Home › Needs you | Card in Home | `dashboard_widgets/_coming_up` row layout | Compliance | Hub pills | Row leaves by stream | — | — | One button per row | Guide, tooltips, empty state | mw-100 |
| Approvals | Index | `capital_calls/_index` | Compliance › Approvals | Waiting / Decided | Frame; decide = stream | Waiting, Asked by me, Decided in 30 days | Kind, fund, asked by | Review | Guide, kind meanings | mw-100 |
| Review request | Popup | `_request_updates_modal` | — | — | `remote_modal` | — | — | Approve · Reject · Cancel | Effect cards | — |
| Fund tab | Show | Itself, unchanged layout | As today | Pack pills | As today | Adds Close to limit, Explained | — | As today | Guide, result meanings | mw-100 |
| Register | Index | Itself | As today | Adds Explained | As today | Explained moves to its tab | Adds reopen reason, review date | As today | Guide, status meanings | mw-100 |
| Item | Show | `capital_calls/show` | As today | — | As today | As today | — | As today | Guide, column tooltips | mw-100 |
| All others | — | Themselves | As today | As today | As today | As today | As today | Popup before each change | Full standard | mw-100 |

### Design decisions

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Remember the accepted **result**, not a copy of names | Results never change, so one id is enough |
| D2 | One `needs_action` scope for "open" | Eight places count it today |
| D3 | Reopen restarts the fix-by date | An expired date would be overdue at once |
| D4 | Read room from the stored result | The page and the run can never disagree |
| D5 | Close to limit is fixed at 90%, maximums only | Minimums are normally met exactly |
| D6 | An Approvals list, not buttons in six places | One place to look and to test |
| D7 | Work out effects from stored data | Fast, and nothing is saved |
| D8 | Needs you is worked out per view | Can't go stale |
| D9 | Build the digest per recipient | Today it can name funds the reader can't open |
| D10 | One help pattern, words in one file | Same meaning everywhere |
| D11 | Record-time breaches stand until accepted or deleted | A later record can't fix an earlier one |
| D12 | Five read-only lookups | Assistants inform; people decide |

#### D1. Remember the accepted result

- **Problem:** after accepting Kavya, how do we know Arun is new?
- **Decision:** store `approved_result_id`; compare its names with tonight's.
- **Why:** results are never edited; it keeps figure, names and arithmetic together; one column.
- **Not chosen:** copying names to the item, which can drift.
- **Where:** `ComplianceRegisterItem`, `ComplianceFailures`.

#### D2. One scope for "open"

- **Problem:** `open_items` includes explained items, so they show as open and overdue.
- **Decision:** add `needs_action` (open and not explained). Counts, overdue, escalation and calendar use it. The run and reassignment keep `open_items`.
- **Why:** the unique `open_key` still guards one item per check.
- **Not chosen:** clearing `open_key` on accept, because the next run would open a second item.
- **Where:** home grid, section counts, register cards, `overdue` filter, escalation, `FundDeadlines`.

#### D3. Reopening restarts the clock

- **Problem:** an item with fix-by 05/12, reopened on 26/12, would be overdue at once and never escalate again.
- **Decision:** `fix_by` = reopen date + time to fix; clear `escalated_on`; keep `opened_on`.
- **Why:** people get fair time, and the history stays honest.
- **Not chosen:** a new item, which would split the history.
- **Where:** `ComplianceRegisterItem#reopen!`.

#### D4. Read room, don't recalculate

- **Problem:** a second calculation could differ from the run's.
- **Decision:** `ComplianceRoom` uses `figure`, `limit_value`, `compare` and the stored `remedy` text.
- **Why:** no queries per row; works for past results.
- **Not chosen:** new columns for room.
- **Where:** `ComplianceRoom`.

#### D5. 90%, maximums only

- **Problem:** sponsors usually commit exactly the minimum, so a flag there would always be on.
- **Decision:** flag when a maximum check passes and figure ≥ 90% of a limit above zero.
- **Why:** few flags, so each one means something.
- **Not chosen:** a setting per firm or check. Add it when someone asks.
- **Where:** `ComplianceRoom::CLOSE_AT`.

#### D6. One Approvals list

- **Problem:** five of the six kinds have no button to decide them.
- **Decision:** `index` and `show` on `compliance_requests`, a hub pill, and notices that open the request.
- **Why:** nothing gets lost; one policy; one screen to test.
- **Not chosen:** the app's Approvals module, which is for investor and firm-wide approvals with a different flow.
- **Where:** `ComplianceRequestsController`, `ComplianceHub`.

#### D7. Effects from stored data

- **Problem:** "25% → 20%" doesn't say the fund would then breach.
- **Decision:** `ComplianceRequestEffect` compares the latest stored figure with the new limit, or lists checks that start and stop.
- **Why:** instant; reuses `ComplianceCheckEvaluator.passes?`.
- **Not chosen:** a full preview run on each open.
- **Where:** `ComplianceRequestEffect`.

#### D8. Needs you is not stored

- **Problem:** a stored to-do list drifts from the facts.
- **Decision:** work it out on each view with fixed, grouped queries.
- **Why:** same approach as Getting started and What's next.
- **Not chosen:** creating Task records.
- **Where:** `ComplianceNeedsYou`.

#### D9. The digest is built per recipient

- **Problem:** one digest is built for the firm and sent to every recipient, including lines about funds some can't open.
- **Decision:** gather the facts once, then keep each reader's funds.
- **Why:** fund access rules then hold in email too.
- **Not chosen:** a query per user and fund.
- **Where:** `ComplianceDigest`, `ComplianceDigestJob`.

#### D10. One help pattern

- **Problem:** help is uneven, and six actions run with no explanation.
- **Decision:** five kinds of help, one partial each, all words in `compliance.en.yml`.
- **Why:** consistent, translatable, and a test can find gaps.
- **Not chosen:** a product tour or popups that open by themselves.
- **Where:** [card ⑧](#⑧-help-layer).

#### D11. Record-time breaches stand

- **Problem:** investment 2 passing closes investment 1's breach.
- **Decision:** for `tested: on_record`, a pass never closes the item. It closes only when no failed record remains. Dashboards show the standing breach.
- **Why:** the test was about that record on that day.
- **Not chosen:** one item per record, which breaks "one item per check".
- **Where:** `ComplianceRegisterUpdater`, `ComplianceResult.current_for`.

#### D12. Read-only lookups

- **Problem:** assistants can say what is due, but not what is failing or why.
- **Decision:** five lookups over the same scopes, `ComplianceFailures` and `ComplianceRoom`; four ontology files; one `compliance` area.
- **Why:** answers match the screens because they use the same code.
- **Not chosen:** tools that approve or explain. Maker–checker needs a person.
- **Where:** [card ⑨](#⑨-lookups-and-ontology).

**FAQ**

| Question | Answer |
|---|---|
| Why keep `reopened_worse`? | Still written, so older code keeps working; removed later |
| Why not merge Needs you with What's next? | Needs you spans the firm; What's next is about one record |
| Why fold the digest fix in? | The links would otherwise point at funds the reader can't open |

---

## 3. One card per box

### ① Nightly run

Stores one more key in each result; outcomes are unchanged.

| Owns | Reads / receives | Produces |
|---|---|---|
| `working["failures"]` | Fund records | `ComplianceResult` |

- Every failing name has: `type`, `id`, `label`, `value`, `text`, `short`.
- Single-figure checks list **every** group over the limit, not only the worst (E5).
- At most 500 names are stored, as today; `failing_count` keeps the full count.
- `failing_groups` and `failing_records` are still written for existing readers.

**Worked examples:** H1, E5, E11, E13–E15 ([rules §1](business-rules.md#1-accepted-breaches--phase-1))

| Question | Answer |
|---|---|
| Why a new key? | Closing logic reads `failing_groups` as investors; companies there would wrongly show "Record deleted" |

### ② Who fails

One place that lists failing names and compares two results.

| Owns | Reads / receives | Produces |
|---|---|---|
| Matching rule, fix links | Two results | Rows; `changes_since` → new, worse |

```mermaid
flowchart TD
    A["Name failing tonight"] --> B{"In the accepted<br/>result?"}
    B -- "no" --> N["New: reopen"]
    B -- "yes" --> C{"Worse than<br/>accepted?"}
    C -- "yes" --> W["Worse: reopen"]
    C -- "no" --> S["Same: stay"]
```

- An older result without `failures` falls back to today's rule, comparing the worst figure.

| Failing type | Link | Button |
|---|---|---|
| Investor | Fund's commitments, filtered to the investor | Open commitment |
| Portfolio company | Fund's investments, filtered to the company | Open investments |
| Investment missing a document | The investment's documents | Upload document |
| Fact not confirmed | The document's facts | Confirm facts |
| Loan or draw | The loan, if the reader has loan access | Open loan |

**Worked examples:** H15, H16, E1–E5, E37–E40, X12, X13 ([rules §5](business-rules.md#5-failing-names-and-fix-links--phase-2))

| Question | Answer |
|---|---|
| Does the link give access? | No. The target page still checks its own policy |

### ③ Room left

Turns one stored result into words. It never queries.

| Owns | Reads / receives | Produces |
|---|---|---|
| The 90% rule | `figure`, `limit_value`, `compare`, `remedy` | `text`, `close?` |

| Case | Shown | Close? |
|---|---|---|
| Maximum, 24.07% of 25% | ₹2.50 cr left | Yes |
| Maximum, 26.67% of 25% | ₹4.50 cr over | No, it is a breach |
| Minimum, ₹5.00 cr of ₹5.00 cr | ₹0.00 cr above the minimum | No |
| Per-investor or document check | — with a tooltip | No |

**Worked examples:** H13, H14, E28–E36, X11 ([rules §4](business-rules.md#4-room-left--phase-2))

| Question | Answer |
|---|---|
| Does close open a register item? | No |

### ④ Register

| Owns | Reads / receives | Produces |
|---|---|---|
| Item status, `needs_action`, `reopen!` | Results, decisions, review dates | Open, explained, closed items |

- Reopen by name or figure happens in the run. Reopen by date happens at 08:00, before the digest.
- Both use one method, inside a transaction with a row lock, so a second run changes nothing (E9).
- Closing an item, or detaching a pack, marks its waiting requests `dropped` with the reason.

**Worked examples:** H1–H4, E1–E16, X1, X2 ([rules §1](business-rules.md#1-accepted-breaches--phase-1))

| Question | Answer |
|---|---|
| What about breaches accepted earlier? | A one-off task fills `approved_result_id` from the approval time; no review date is invented |

### ⑤ Approvals

| Owns | Reads / receives | Produces |
|---|---|---|
| List, effect, decision | `compliance_requests` | Approved, rejected or dropped |

| Verb and path | Action | Responds with |
|---|---|---|
| GET `/compliance/requests` | List | Grid in a frame |
| GET `/compliance/requests/:id` | Review popup | `remote_modal`, or a page from an email link |
| PATCH `…/approve`, `…/reject` | Decide (exists) | Stream: row, counts, flash |

```mermaid
flowchart TD
    A["Approve clicked"] --> B{"Still pending?"}
    B -- "no" --> X1["Already decided"]
    B -- "yes" --> C{"Target still<br/>open or active?"}
    C -- "no" --> X2["No longer needed<br/>→ dropped"]
    C -- "yes" --> D{"Approver, and<br/>not the maker?"}
    D -- "no" --> X3["Refused"]
    D -- "yes" --> E["Apply, record names<br/>and result"]
```

| Role | List | Decide |
|---|---|---|
| Approver | Requests for funds they can see | Yes, except their own |
| Editor | Their own requests | No |
| Viewer, investor, advisor | — | No |

- The policy scope today returns every request in the firm. It is narrowed to visible funds (X7).
- Classification is a list, checked on submit (X5). Limit requests show the current limit.

**Worked examples:** H5–H9, E17–E23, E54, X3–X9 ([rules §2](business-rules.md#2-approvals--phase-1))

| Question | Answer |
|---|---|
| What happens to requests stuck today? | They appear in the list and can be decided |

### ⑥ Needs you

| Owns | Reads / receives | Produces |
|---|---|---|
| Order, limit of 8, ownership rule | ③, ④, ⑤, duties, facts | Rows: reason, text, fund, since, one button |

| Order | Row | Shown to |
|---|---|---|
| 1 | Overdue item | Assignee; owner and approvers |
| 2 | Reopened or unassigned open item | Assignee, or editors if unassigned |
| 3 | Requests waiting (one row) | Approvers |
| 4 | Stopped checks | Editors |
| 5 | Duties overdue or due in 7 days | Duty owner |
| 6 | Facts to confirm (one row) | Editors |

**Worked examples:** H17, H18, E41–E45, X14 ([rules §6](business-rules.md#6-needs-you--phase-2))

| Question | Answer |
|---|---|
| Why isn't Close to limit a row? | Nothing must be done; it is a card and a grid badge |

### ⑦ Notices

| Owns | Reads / receives | Produces |
|---|---|---|
| Recipients, digest lines | ③, ④, ⑤ | Emails and in-app alerts |

- A line becomes text + fund + path. Plain-text lines already queued still send (E26).
- Paths are built on the server from record ids; nothing comes from user input.
- **Needs your approval:** two views change, `compliance_mailer/digest` and `compliance_mailer/notice`. No mailer class or shared mailer changes.

**Worked examples:** H10–H12, E24–E27, X10 ([rules §3](business-rules.md#3-notices-and-digest--phase-1))

| Question | Answer |
|---|---|
| Will a stopped check nag daily? | No. It is emailed once, then stays in Needs you |

### ⑧ Help layer

One pattern for every compliance screen, old and new.

| Owns | Reads / receives | Produces |
|---|---|---|
| Page guides, meanings, popup words | Locale file, user's role | Popups, tooltips, messages |

| Kind | Built with | Rule |
|---|---|---|
| Page guide | GET `/compliance/help/:page` in `remote_modal` | Four cards: what this is, what to do, example, words; link to the user guide |
| Tooltip | `cmp_tip` / `cmp_term`, grid `COLUMN_HELP` | Every header, card and label |
| Meanings | Same popup, `results` and `statuses` | Meaning + what to do, one row each |
| Info message | `cmp_explainer`, `empty_state` | Only when empty, stale, waiting or blocked |
| Before you click | `confirm#popup` with action-summary cards | What changes, what is kept, can it be undone; 2–4 cards |

- A popup inside a hidden tab can't show, so guides load into the hub's single `remote_modal`. The fund page gets that frame too.

**What each screen gains** (the words are in the [help mock](mocks/help.html))

| Screen | Help today | Added |
|---|---|---|
| Home | Title tip, card tips | Guide; result meanings; Attach explained |
| Register | Title tip, column tips | Guide; status meanings |
| Register item | Tips, What's next | Guide; popups for Approve and Reject |
| Approvals (new) | — | Everything |
| Duties | Title tip, column tips | Guide; state meanings; evidence explained |
| Facts list and document | Title tip, most columns | Guide; Fact column tip; Confirm facts popup |
| Packs list | Title tip | Guide; locked and own packs explained |
| Pack | Some column tips | Guide; missing column tips |
| Version (checks, duties, definition, test) | Some tips | Guide per tab; Publish popup |
| New pack, attach pack | Field tips | Guide; what happens after attaching |
| Describe in words, draft | Few tips on 14 fields | Guide; every field tip; Save check popup |
| Setup | Card tips | Guide; missing column tips; popups for monitoring and AI switches |
| Fund tab and fund pack | Card tips | Guide; meanings; Run now popup |
| Result | Card tips, About this check | Guide |
| Mark as signed, export | Field tips | What it is used for |
| Customer setup (CapHive staff) | Tips | Guide |

**Buttons that gain a popup first:** Approve · Reject · Run now · Turn monitoring on/off · Turn AI drafting on/off · Turn reading on/off · Confirm facts · Save check · Publish.

**Worked examples:** H19–H22, E46–E50, X15, X16 ([rules §7](business-rules.md#7-on-screen-help--phase-3))

| Question | Answer |
|---|---|
| Won't this clutter the screens? | One button beside the title replaces today's small guide icon; the rest is on hover or click |
| How do we keep it complete? | A test opens every page and fails on a missing guide or tooltip |

### ⑨ Lookups and ontology

Final phase. Read-only questions for the Support Assistant, Jarvis and outside AI apps over `/mcp`.

| Owns | Reads / receives | Produces |
|---|---|---|
| Tool names, words, filters | ②, ③, ④, ⑤, duties | Rows with a `view_link` |

| Tool | Answers | Ontology file |
|---|---|---|
| `list_compliance_items` | What is open, overdue, explained, reopened | `compliance_item.yml` |
| `get_compliance_item` | Who fails, by how much, how it was checked | `compliance_item.yml` |
| `list_compliance_limits` | Latest result per check, room left, close to limit | `compliance_limit.yml` |
| `list_compliance_duties` | What must be done and proved | `compliance_duty.yml` |
| `list_compliance_requests` | What waits for a decision, and from whom | `compliance_request.yml` |

**What the ontology must teach**

| Word people use | Means here |
|---|---|
| "breach", "violation", "non-compliance" | An open or explained item; say which |
| "accepted", "waived", "approved breach" | `explained`: not fixed, and still over the limit |
| "headroom", "buffer", "how close" | Room left |
| "compliant?" | Never answer yes: say what was checked, when, and what isn't monitored |
| "filing", "report due" | A duty |

- `fund_deadline.yml` is updated: explained items are no longer deadlines. It points to the new lookups.
- Access: a `compliance` area in `mcp_areas.yml`, plus `ComplianceAccess.viewer?` in each tool. The area flag alone would let investors through.
- Registered in `McpToolRegistry`, `McpRecordLookup` and `jarvis_tools.yml`.
- Gold questions are added with the ontology, using demo data only:
  1. Which funds are close to a limit, and by how much?
  2. Who is below the minimum investment in Growth Fund I?
  3. Which breaches have we accepted, and when do we look again?
  4. What compliance requests are waiting for me?
  5. Is Growth Fund II compliant?

**Worked examples:** H23–H26, E51–E53, X17–X20 ([rules §8](business-rules.md#8-assistant-lookups-and-ontology--phase-4))

| Question | Answer |
|---|---|
| Can an assistant approve? | No such tool exists |
| Why last? | It reads the names, room and states built in phases 1 and 2 |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Compliance {
        class ComplianceFailures {
            <<Service>>
            +rows()
            +changes_since(result)
        }
        class ComplianceRoom {
            <<Service>>
            +text()
            +close()
        }
        class ComplianceRegisterItem {
            <<Model>>
            +needs_action()
            +reopen(reason)
        }
        class ComplianceRequest {
            <<Model>>
            +drop(reason)
        }
        class ComplianceRequestEffect {
            <<Service>>
            +cards()
            +still_needed()
        }
        class ComplianceNeedsYou {
            <<Service>>
            +rows()
        }
        class ComplianceHelp {
            <<Service>>
            +page(key)
        }
        class ComplianceDigest {
            <<Service>>
            +for_user(user)
        }
    }
    namespace McpServer {
        class ListComplianceItemsTool {
            <<Tool>>
        }
        class ListComplianceLimitsTool {
            <<Tool>>
        }
    }
    ComplianceRegisterItem --> ComplianceFailures
    ComplianceRequestEffect --> ComplianceRequest
    ComplianceNeedsYou --> ComplianceRegisterItem
    ComplianceNeedsYou --> ComplianceRequest
    ComplianceDigest --> ComplianceRoom
    ListComplianceItemsTool --> ComplianceRegisterItem
    ListComplianceLimitsTool --> ComplianceRoom
```

### Data model and schema changes

```mermaid
erDiagram
    compliance_results ||--o{ compliance_register_items : "accepted as"
    compliance_register_items {
        bigint id PK
        bigint last_result_id FK
        bigint approved_result_id FK "NEW"
        date review_on "NEW"
        string reopened_reason "NEW"
    }
```

**`compliance_register_items`** (changed): an acceptance must record what was accepted and until when. No other table changes.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `approved_result_id` | Added: bigint, optional | Tells new names from accepted ones |
| `review_on` | Added: date, optional | Brings the item back; blank for older acceptances |
| `reopened_reason` | Added: string(12): `new_name`, `worse`, `review_due` | The screen and email say why |
| `idx_creg_review` on (`status`, `review_on`) | Added | The 08:00 job finds due reviews without a scan |

**Changes to existing models — for your approval**
- Compliance models only: `ComplianceRegisterItem`, `ComplianceRequest`, `ComplianceResult`.
- One reader outside the pack: `FundDeadlines` uses `needs_action`.
- No change to Fund, Investor, CapitalCommitment, Document or AccountEntry.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `working["failures"]` | ② never changes a result |
| ① → ③ | `figure`, `limit_value`, `remedy` | ③ never queries |
| ② → ④ | `changes_since` | ④ decides; ② only compares |
| ⑤ → ④ | `approved_result_id`, `review_on` | Only `ComplianceRequestDecide` sets them |
| ③, ④, ⑤ → ⑥ | Scopes and `Row` | ⑥ only reads |
| ⑥ → ⑦ | Same row text and path | ⑦ filters by reader |
| ⑧ → screens | Locale keys | No help text in views |
| ③, ④ → ⑨ | Policy scopes and services | ⑨ never writes |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Approval requested (changed: links to it) | Request sent | Approvers, not the maker | Email + in-app | No | On | Yes |
| Request decided (changed: adds the reason) | Decision | The maker | As today | No | On | Yes |
| Request no longer needed (new) | Breach clears or pack detaches | The maker | In-app | No | On | On the change of status |
| Digest (changed: reopened, stopped, close, links) | 08:00 if something changed | Compliance owner and `Compliance` tag | Email + in-app | No | On | `last_digest_on` |
| Overdue (changed: not for explained items) | Day after fix-by | Owner, approvers | As today | No | On | `escalated_on` |
| Investors | — | None: internal to the fund manager | — | — | — | — |

### Cross-cutting concerns

#### Transactions and queries

- Reopen, accept, drop and close each happen in one transaction with a row lock.
- Accepting stores the result the approver **saw**. If a newer result has other names, they are asked to look again (E54).

#### Exception handling and monitoring

| Failure | Who is told | How |
|---|---|---|
| Run fails | Owners, support | As today |
| One item can't be compared | Nobody is blocked; logged | Item stays as it was; the run goes on |
| A guide has no words | Developers | The test fails; the page still works |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | Compliance code in its pack; tools in `mcp_server` | Loan lookups | All |
| 2 | Thin controllers | Load, authorize, render | `ComplianceRequestsController` | ⑤ |
| 3 | Single responsibility | One service per question | `ComplianceNextSteps` | ②③⑥ |
| 4 | Reuse | Register, evaluator, popup, tooltips | `confirm#popup`, `cmp_tip` | All |
| 5 | Configuration as data | Not needed: 90% is one constant | — | ③ |
| 6 | State machines | Two diagrams above; changes audited | `Trackable` | ④⑤ |
| 7 | Append-only | Results are never edited | `compliance_results` | ① |
| 8 | Background work | Existing 02:00 and 08:00 jobs; safe to repeat | `ComplianceScheduleJob` | ①④⑦ |
| 9 | Notifications | One recipient rule | `ComplianceNotices` | ⑦ |
| 10 | UI | Turbo, existing components; one new CSS rule, so the seventh section pill stays on one row | `capital_calls/_index` | ⑤⑥⑧ |
| 11 | Queries | Grouped SQL, allowlisted filters | `ComplianceFundsGrid` | ⑥ |
| 12 | AI | Lookups only read; no AI in a run | Side-letter lookups | ⑨ |
| 13 | Rollout | Four phases, each useful alone | — | All |
| 14 | YAGNI / DRY | No new table; no settings screen | — | All |

#### Performance

- Results are the large table: every read is by fund pack and check, on the existing index.
- The run loads accepted results for all items in one query.

**Query budget**

| Page / frame / job | Rows | Queries | Preloads / grouped | Per-row lookups avoided |
|---|---|---|---|---|
| Home (cards, grid, Needs you) | 50 funds | ≤ 40 | Latest results grouped; one query per row kind | Room, policy |
| Approvals list | 50 requests | ≤ 15 | Fund packs, funds, users | Target per row |
| Review popup | 1 | ≤ 20 | Version, latest results | — |
| Fund tab results | 30 checks | ≤ 15 | Results, items | Room, item per check |
| Item page | 500 names | ≤ 25 | Names from the stored result | Link per name |
| Register list | 50 items | ≤ 20 | As today | — |
| Page guide popup | 1 | ≤ 8 | Words only | — |
| Nightly run, per fund | 30 checks | Today's count + 1 | Accepted results | Compare per item |
| Digest, per firm | 50 funds, 10 readers | ≤ 30 | Facts once; funds per reader in one query each | Lines per reader |
| Each lookup | 100 rows | ≤ 12 | Fund, pack, version | Room, names |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization | Every action authorizes; records load through policy scope | ⑤⑧ | X7–X9 |
| 2 | Tenant isolation | Requests scope narrowed to visible funds | `ComplianceRequestPolicy::Scope` | X7, X8, X14, X20 |
| 3 | Mass assignment | Only review date and reason are new; status and result id never come from a form | ⑤ | X4 |
| 4 | No code from data | Link types and help pages come from fixed lists | ②⑧ | X15 |
| 5 | Injection | Allowlisted filters; names escaped | ⑤⑨ | X17 |
| 6 | Background jobs | Existing jobs, ids only, firm switch re-checked | ④⑦ | E9 |
| 7 | Files | N/A — no uploads added | — | — |
| 8 | AI / LLM | Read-only tools; user text returned as data | ⑨ | X18–X20 |
| 9 | Webhooks, tokens, links | Links are relative and server-built | ⑦ | H11 |
| 10 | Rate limiting | Lookups use the existing `/mcp` limits | ⑨ | — |
| 11 | Audit | Decisions and reopenings audited; no names in logs | ④⑤ | H7 |
| 12 | Verification | Brakeman; security scenarios | All | `compliance_tenant_isolation` |
| 13 | Stored paths | N/A — none stored | — | — |
| 14 | File names from data | N/A — none | — | — |
| 15 | Hosts and URLs | Emails use the app's own host helper | ⑦ | H11 |
| 16 | Enforce at the endpoint | Stale, own and unauthorised approvals refused by the server | ⑤ | X4, X6, X9 |
| 17 | Impersonation | Support person recorded as today | ⑤ | — |
| 18 | Second person | Approver ≠ maker, except a sole approver, who is labelled | ⑤ | E17, X6 |
| 19 | Verification flags | N/A — no such field | — | — |
| 20 | Security events | N/A — no role, credential or export change | — | — |
| 21 | PII and secrets | Emails and lookups give names and amounts already on screen; nothing else | ⑦⑨ | X10 |
| 22 | Emails that carry access | Links need sign-in and carry no token | ⑦ | X10 |
| 23 | Front end | Popup text cleaned by `confirm#popup` | ⑧ | H22 |
| 24 | Inbound and switch-on | N/A — nothing inbound; no log-only switch | — | — |

### Working with the Rust app

Staging draws some lists with irm-rs; production doesn't. Rails changes first, then irm-rs is matched.

| irm-rs part | Must match |
|---|---|
| Register list | Explained tab, cards, overdue rule, new filters |
| Section counts | `needs_action`; the Approvals pill and count |
| Fund deadlines | Explained items left out |
| Grid schema | Three new columns |
| Headers on register, duties, packs, facts lists | "How this page works" button and tooltips |

- Approvals is a new list. It stays on Rails.

### Worked examples

Every H/E/X row lives in [business-rules.md](business-rules.md): **H1–H26, E1–E54, X1–X20**.

### Testing

- Cucumber only, driving the real screens. Approvals tests click the buttons; today's call the code directly, which is why the missing buttons went unnoticed.
- Reuses `compliance_world.rb` and its steps. New features: `accepted_breaches`, `approvals`, `room_left`, `failing_names`, `needs_you`, `on_screen_help`, `mcp_compliance_tools`.
- List pages run with and without Rust. Each scenario carries its ID and path.

### Phases

| Phase | Delivers | Useful alone because |
|---|---|---|
| 1. Trust | Approvals, accepted breaches, digest, record-time fix | Nothing is stuck or hidden |
| 2. Daily use | Room left, failing names, Needs you | People know what to do |
| 3. Help everywhere | The help standard on every existing screen | No training needed |
| 4. Assistants | Lookups, ontology, gold questions | Questions get answers |

- Screens touched in phases 1 and 2 ship with their help. Phase 3 completes the rest.

### Risks and open questions

- Many old breaches could reopen on the first night → the one-off task records what was accepted first, and its dry run lists what would reopen.
- Approvers may find old requests → each shows its age, and stale ones are marked no longer needed.
- Rails and Rust lists could differ → both are tested before staging.
- The limits themselves are unconfirmed → not part of this change; counsel's review is still open.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Is 90% right for every limit? | Yes, to start | Decide after use |

### Post-deploy steps

| Step id | Environment | What to do | Why | Done when |
|---|---|---|---|---|
| `accepted-results` | production, staging_in | `bundle exec rake compliance:fill_accepted_results`, read the list, then again with `EXECUTE=1`, before the next 02:00 run | Records what was accepted before this change | Dry run lists 0 left |
| `old-requests` | production | Tell each firm with waiting requests that they can now decide them | Requests may have waited for weeks | Firms told |
| `rust-match` | staging_in | Deploy with the matching irm-rs | Staging draws the lists with Rust | Lists look the same |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | The [mocks](mocks/index.html), then D1, D2 and D9 |
| What needs explicit approval? | Three new columns, the two email views, and the `FundDeadlines` change |
