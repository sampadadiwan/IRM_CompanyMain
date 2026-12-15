# Support Assistant: capital calls from start to end — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/ai/support-assistant-capital-calls/spec.md) ·
> [Business rules (H/E/X)](business-rules.md) · [LLD](lld.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Zoom one picture.** Part 1 draws the idea in plain words, Part 2 redraws the same picture with real names,
> Part 3 has one card per box, Part 4 is reference. ①②③ mean the same box everywhere.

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
  - [① Question](#-question)
  - [② Topic and guide](#-topic-and-guide)
  - [③ Capital-call lookups](#-capital-call-lookups)
  - [④ Journey checks and firm rules](#-journey-checks-and-firm-rules)
  - [⑤ Stored working](#-stored-working)
  - [⑥ Call calculation](#-call-calculation)
  - [⑦ Answer](#-answer)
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

- Five read-only MCP lookups and one guide that let the Support Assistant answer any question about a capital call, from
  "what if we call 10%?" to "why no units for Ravi?".
- It follows the allocation-run troubleshooting pattern exactly: the lookups do the reasoning and the arithmetic, a
  guide routes the question, and the model relays.
- The new code is a thin layer over rules that already exist: the journey's checks, the firm's approval rules, the
  stored allocation working, the New Call preview's calculation and the unit engine's skip reasons.

### The idea in one picture

```mermaid
flowchart LR
    Q["① Question<br/>asked from a call,<br/>remittance or fund page"]
    G["② Topic and guide<br/>picks the lookup<br/>and the order"]
    L["③ Capital-call lookups<br/>five questions<br/>CapHive answers"]
    J["④ Journey checks and firm rules<br/>the step bar's own rules"]
    S["⑤ Stored working<br/>what the call saved<br/>per investor"]
    C["⑥ Call calculation<br/>the New Call form's maths,<br/>never saved"]
    A["⑦ Answer<br/>summary, checks,<br/>button to press"]
    Q -- "words + page" --> G
    G -- "which lookup" --> L
    J -- "step results" --> L
    S -- "stored figures" --> L
    C -- "preview plan" --> L
    L -- "facts + verdict" --> A
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph SETUP["Fund (exists today)"]
        CL["Close"] --> CM["Commitment (folio)"]
    end
    subgraph CALL["One capital call"]
        CC["Capital call<br/>basis, closes, %"] --> RM["Remittance<br/>per investor"]
        CC --> EX["Excluded investors"]
        CC --> AS["Allocation summary<br/>shortfall, totals"]
        RM --> BR["Allocation breakdown<br/>stored working"]
        RM --> NT["Call notice"]
        RM --> PY["Payments → Verified"]
        PY --> UN["Fund units"]
    end
    subgraph TRACK["Tracking"]
        JR["Journey: 12 steps,<br/>each a check"]
        VR["Approval rules<br/>(firm's own)"]
    end
    CM --> RM
    JR -. "reads" .-> CALL
    VR -. "reads" .-> CC
```

- The top box is the fund's standing data. A call is made against the commitments in some of its closes.
- The middle box is everything one call produces. Most of it is per investor (remittance).
- The bottom box is what already judges a call: the journey's checks and the firm's approval rules. This change reads
  all three boxes and writes nothing.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Capital call | A demand for money from a fund's investors | Drawdown 3, 10% of First Close | `capital_calls` |
| Call basis | How amounts are worked out | Percentage of Commitment | `capital_calls.call_basis` |
| Close | A group of commitments admitted together | First Close | `capital_commitments.fund_close`, `capital_calls.fund_closes` |
| Close percentage | The % called from each close | First Close → 10 | `capital_calls.close_percentages` |
| Remittance | One commitment's share of one call | Ravi, ₹4,20,000 | `capital_remittances` |
| Participating commitment | A commitment the call expects a remittance for | 40 of 44 in Fund I | Derived: `CapitalCall#participating_commitments` |
| Excluded investor | A commitment deliberately left out | Sara Iqbal | `capital_calls.excluded_commitment_ids` |
| Cover shortfall | Others make up what excluded or capped investors don't pay | On | `capital_calls.cover_shortfall` |
| Cap at undrawn | No investor is called more than is left uncalled | Ravi cut by ₹80,000 | `capital_calls.cap_at_undrawn` |
| Allocation breakdown | One remittance's stored working | base, cap cut, rounding | `capital_remittances.allocation_breakdown` |
| Allocation summary | The call's stored totals and shortfall | shortfall capped ₹0 | `capital_calls.allocation_summary` |
| Notifiable | A remittance whose commitment is not Skip Doc Gen | 40 of 42 | Derived: `WorkflowChecks::CapitalCall::Support` |
| Verified | The payment was confirmed; only verified counts as collected | Ravi verified 20 Dec | `capital_remittances.verified` |
| Fund units | Units issued for a verified remittance at the call's price | 4,200 Class A at ₹100 | `fund_units` |
| Journey | The call's step tracker (Full: 12 steps; Light: 4 for imported calls) | Step 9: Send notices | `workflow_instances` (optional) |
| Check | One step's rule: pass or fail, with a message and a button | "2 notices not yet sent" | Not stored (worked out) |
| Skip check | A rule that makes a step not applicable | Notices not applicable | Not stored |
| Acknowledge step | A step a person marks reviewed | Check preview | `workflow_instances.step_results` |
| Approval rule | A firm's rule run when a call is approved: blocker or warning | "Remittances without notices" | `validation_rules`, `validation_rule_overrides` |
| Maker–checker | The approver must not be the person who prepared the call | Arjun approves Meera's call | `CapitalCall#maker_checker_on?` |
| Lookup | A read-only MCP tool the assistant calls | `diagnose_capital_call` | Not stored (logged in `support_assistant_reads`) |
| Topic | A group of lookups sent to the model together | `calls` | `lookup_topics.yml` |
| Guide | Markdown the model loads, telling it which lookup and how to answer | `capital_calls.md` | `customer_support_agent/skills/` |
| Finding | One thing a lookup reports: problem, check or note | "✗ Send notices" | Not stored |

#### Journey — where a call is

- **What:** an ordered list of steps; each step has a check that reads the call's data and passes or fails.
- **Why it matters here:** the diagnosis runs the **same** checks, so its answer cannot disagree with the step bar.

| Step kind | How its state is known | Example |
|---|---|---|
| System | Its check passes or fails, from data | Generate notices: 38 of 40 |
| Skip | A skip check makes the step n/a | Notices off → notice steps n/a |
| Acknowledge | A person pressed Mark reviewed (stored on the journey) | Check preview |
| Human (sign-off) | Approvers' decisions (stored on the journey) | CFO sign-off |

**What it does NOT cover:** a firm without a journey has no acknowledge or sign-off history. The diagnosis reports
those steps as "not tracked" and judges the call by its system steps only.

```mermaid
sequenceDiagram
    actor Meera
    participant Diag as Diagnosis
    participant Checks as Journey checks
    participant Inst as Journey (if any)
    Meera->>Diag: what's left on Drawdown 3?
    Diag->>Inst: steps and reviews (or the seeded list)
    loop each step in order
        Diag->>Checks: skip? then pass or fail
    end
    Diag-->>Meera: first step not done, its blocker, the button
```

**Rules**
- The step list is the call's journey snapshot when one exists (a firm may have removed or added steps), else the
  seeded Full list, or the Light list for an imported call.
- The first step not done is the current step. Steps after it are listed as "to do". Their failures are not
  reported as problems: payments can't be collected before notices go out.
- A failed step that a person accepted (Mark reviewed on a shortfall) counts as done, as on the step bar.

#### Allocation breakdown — the stored working

- **What:** saved on each remittance when its amount was worked out, for calls with cap at undrawn (all calls created
  since excluded investors shipped).
- **Why:** an investor's amount can't be rebuilt later. Commitments, other calls and exchange rates move.

| Line | Meaning | Example (Ravi) |
|---|---|---|
| base | % of committed in the folio's close | 10% × ₹50,00,000 = ₹5,00,000 |
| excluded share | Part of excluded investors' amount spread to this one | ₹0 |
| cap cut | Taken off to stay within what is left | −₹80,000 (left: ₹4,20,000) |
| capped share | Part of others' cap cuts spread to this one | ₹0 |
| rounding | Cents moved to make the total exact | ₹0 |
| capital | What the investor pays as capital | ₹4,20,000 |

**What it does NOT cover:** a remittance with nothing adjusted has no breakdown (base = capital). Calls from before the
cap shipped have no breakdown either. The two cases are told apart by `cap_at_undrawn` on the call.

#### Preview — a call that is never saved

- **What:** the New Capital Call form already shows "who pays what" from an unsaved call. The preview lookup does the
  same from the assistant.
- **Rules:** it needs the same access as creating a call. A missing exchange rate is an answer, not an error. Upload
  calls can't be previewed: their amounts come from the file.

### Walkthrough: one example, start to finish

Golden Angels Fund I (INR). Meera runs Drawdown 3, 10% of First Close. Arjun approves. Ravi Shah (₹50,00,000,
₹45,80,000 already called) is capped. The firm has the Full journey and the approval rule "Remittances without notices"
as a blocker.

Legend: ✓ done · ● **current**: waiting on this, not done yet · ○ to do · n/a not applicable.

```mermaid
timeline
    title Drawdown 3
    1 Dec : Preview (capped Ravi, 2 KYC warnings)
    3 Dec : Call created, 42 remittances
    5 Dec : Notices generated 40 of 42 · approval blocked
    8 Dec : KYC fixed, notices approved, call approved
    9 Dec : 2 notices not sent (nobody subscribed)
    20 Dec : Payments verified · Ravi no units
```

**Phase A — before the call**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 1 Dec | Meera asks "If we call 10% of First Close, who gets capped?" | The guide (②) sends it to the lookups (③), which ask the call calculation (⑥) | 42 investors, ₹2,10,00,000; Ravi capped −₹80,000, covered by 41 others; ⚠ 2 unverified KYC |
| 2 | 1 Dec | Meera verifies one KYC, forgets the other, creates the call | Existing screens | 42 remittances |

**Phase B — towards approval**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 3 | 5 Dec | "What's left on Drawdown 3?" | Lookups (③) run the journey checks (④) | ✓&nbsp;Create&nbsp;remittances<br>✓&nbsp;Add&nbsp;call&nbsp;notice&nbsp;template<br>**●&nbsp;Generate&nbsp;notices: 1 investor has unverified KYC**<br>○&nbsp;Approve&nbsp;notices<br>○&nbsp;…&nbsp;8 more |
| 4 | 5 Dec | Mistake: Arjun presses Approve anyway | Existing: the firm's rule blocks it | Call not approved |
| 5 | 5 Dec | "Why can't it be approved?" | Lookups (③) run the firm rules (④) | Same steps as row 3, plus blocker "Remittances without notices: Ankit Das" |
| 6 | 8 Dec | KYC verified, Generate Documents, notices approved, reviews marked, Arjun approves | Existing | ✓&nbsp;…&nbsp;Approve&nbsp;call<br>**●&nbsp;Send&nbsp;notices** |

**Phase C — notices to units**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 7 | 9 Dec | Send Notification pressed; "what's left?" | Checks (④) + warnings | **●&nbsp;Send&nbsp;notices: 2 not yet sent**, ⚠ Ravi has nobody subscribed |
| 8 | 9 Dec | "Why is Ravi ₹4,20,000?" | Lookups (③) read the stored working (⑤) | Lines as in the proposal |
| 9 | 20 Dec | Payments verified, Allocate Units; "why no units for Ravi?" | Lookups (③) read unit skip reasons (⑤) | "No unit price for Class B on this call" |

**The key moment (row 7)**

```
Summary   Drawdown 3 is approved; 2 of 40 notices are not sent.
Checks    ✓ 42 remittances created  ✓ 40 notices approved  ✓ Call approved
          ✗ Send notices: 2 not yet sent (Ravi Shah, Kiran Rao)
          ⚠ 1 investor has nobody subscribed: Ravi Shah
What to do  1 Subscribe a contact of Ravi Shah  2 Send Notification on [Drawdown 3]
```

**What to notice**
- The assistant's step and counts are the journey's own, so Meera sees the same thing on the panel.
- Approval rules only appear while the call is unapproved. That is when they can act.
- No amount in any answer was computed by the model.
- The mistake in row 4 is explained by the firm's rule message, not a paraphrase.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Reuse the judges | The journey checks, firm rules and unit skip reasons decide; lookups only shape | [④](#-journey-checks-and-firm-rules) |
| 2 | Read the stored working | Amounts are explained from what was saved, never recomputed | [⑤](#-stored-working) |
| 3 | Preview with the form's maths | The same calculation the New Call form uses, on an unsaved call | [⑥](#-call-calculation) |
| 4 | One topic, one guide | `calls` topic + `capital_calls.md` route the question | [②](#-topic-and-guide) |
| 5 | Few names, true counts | Counts in SQL, at most 5 names per finding | [③](#-capital-call-lookups) |

**FAQ**

| Question | Answer |
|---|---|
| Does anything change for users who don't use the assistant? | No. No screen, job, email or calculation changes |
| Why not let the model read the journey panel's HTML? | It holds no names per step and would be parsed text; the checks give structured results |
| Why five lookups and not one "explain call"? | Each answers a different question with different inputs; one big lookup would send every part every time |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    Q["① SupportAgentChatsController<br/>SupportAssistantPageRef<br/><i>takes the question and the page</i>"]:::reuse
    G["② SupportAssistantLookups<br/>lookup_topics.yml · skills/capital_calls.md<br/>FmCsChatProvider<br/><i>opens the calls topic, loads the guide</i>"]:::mod
    L["③ CallReview::Diagnosis · AmountExplanation<br/>MissingRemittance · MissingUnits · Preview<br/>+ 5 MCP tools, capital_call_review.yml<br/><i>answers one question each</i>"]:::new
    J["④ WorkflowChecks::Registry · CapitalCall::*<br/>CapitalCallWarnings · ValidationRuleEvaluator<br/>CapitalCallJourneySetup · WorkflowInstance<br/><i>judge the call</i>"]:::reuse
    S["⑤ allocation_breakdown · allocation_summary<br/>FundUnit · ImportUpload.row_errors<br/>DefaultUnitAllocationEngine#allocate_skip_reasons<br/><i>what was saved</i>"]:::reuse
    C["⑥ CapitalCallAllocation<br/>on CapitalCall.new<br/><i>who would pay what</i>"]:::reuse
    A["⑦ FmCsChatProvider prompt<br/>SupportAssistantAnswerFilter · ai_chat/_answer<br/><i>shows the answer</i>"]:::reuse
    Q -- "question, page_ref" --> G
    G -- "tool call (JSON args)" --> L
    J -- "WorkflowChecks::Result,<br/>Result(severity)" --> L
    S -- "columns, JSON" --> L
    C -- "CapitalCallAllocationPlan" --> L
    L -- "JSON hash" --> A
    click Q "#-question" "Open card ①"
    click G "#-topic-and-guide" "Open card ②"
    click L "#-capital-call-lookups" "Open card ③"
    click J "#-journey-checks-and-firm-rules" "Open card ④"
    click S "#-stored-working" "Open card ⑤"
    click C "#-call-calculation" "Open card ⑥"
    click A "#-answer" "Open card ⑦"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in
[lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Question | `SupportAgentChatsController#create`, `SupportAssistantPageRef` | Saves the question, records the page | Request | Nothing new | [card ①](#-question) |
| ② | Topic and guide | `lookup_topics.yml` (`calls`), `capital_calls.md`, `FmCsChatProvider` | Sends only the calls lookups; tells the order | `SupportAssistantTurnJob` | Which lookup first | [card ②](#-topic-and-guide) |
| ③ | Lookups | `CallReview::*`, 5 tools, `capital_call_review.yml` | Finds the record, asks ④⑤⑥, shapes the answer | Inside the turn job | Order of findings, names shown | [card ③](#-capital-call-lookups) |
| ④ | Judges | `WorkflowChecks::*`, `CapitalCallWarnings`, `ValidationRuleEvaluator` | Pass/fail per step; rules that fire | Called by ③ | Step state | [card ④](#-journey-checks-and-firm-rules) |
| ⑤ | Stored working | Remittance/call JSON, `FundUnit`, `ImportUpload` | Read only | Called by ③ | Nothing | [card ⑤](#-stored-working) |
| ⑥ | Calculation | `CapitalCallAllocation` | Plan for an unsaved call | Called by ③ | Amounts, caps, shortfall | [card ⑥](#-call-calculation) |
| ⑦ | Answer | prompt, filter, layout | Renders, removes code/secrets | Turn job end | Nothing new | [card ⑦](#-answer) |

### One run, end to end

```mermaid
sequenceDiagram
    actor Meera
    participant Ctl as SupportAgentChatsController
    participant Job as SupportAssistantTurnJob
    participant LLM as Model (firm's keys)
    participant Tool as DiagnoseCapitalCallTool
    participant Diag as CallReview::Diagnosis
    participant Chk as WorkflowChecks::CapitalCall
    Meera->>Ctl: "What's left?" on /capital_calls/77
    Ctl->>Job: question + page_ref(CapitalCall 77)
    Job->>Job: open calls topic (page_ref)
    Job->>LLM: question + calls lookups
    LLM->>Job: load_skill capital_calls
    LLM->>Tool: diagnose_capital_call(capital_call_id: 77)
    Tool->>Tool: McpRecordLookup.find(user, CapitalCall, 77)
    Tool->>Diag: call(call, user)
    Diag->>Chk: each step: skip? check.call(call)
    Chk-->>Diag: Result(passed, message, action)
    Diag-->>Tool: {call, current_step, steps, findings, warnings, figures}
    Tool-->>LLM: JSON
    LLM-->>Job: answer (Summary, Checks, What to do)
    Job-->>Meera: filtered answer (Turbo stream)
```

### Lifecycles

- **Remittance status** (Pending / Paid / Overpaid / Overdue): existing and derived (`CapitalRemittance#set_status`).
  Only read here.
- **A step's state in a diagnosis** (derived per lookup, never stored):

```mermaid
stateDiagram-v2
    [*] --> not_applicable: skip check<br/>passes
    [*] --> done: check passes<br/>or reviewed
    [*] --> current: first not done
    [*] --> to_do: after current
    [*] --> not_tracked: ack/human step,<br/>no journey
    current --> [*]
```

### What users see

N/A — no screen, email or alert changes. Answers use the existing chat window and answer layout (proposal,
[UI Behavior](proposal.md#ui-behavior)).

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Run the journey's checks through `WorkflowChecks::Registry` | The answer always matches the step bar |
| D2 | Step list from the journey snapshot, else the seeded list | Firms edit their journeys; firms without one still get answers |
| D3 | Report the first step not done; later steps are "to do" | Later failures are expected, not problems |
| D4 | Approval rules via `ValidationRuleEvaluator`, only while unapproved | The same call the Approve button makes |
| D5 | Names via the checks' own scopes (`Support` module) | Names and counts come from one definition |
| D6 | Amount from the stored breakdown; never recompute | Inputs move after the call |
| D7 | Preview = `CapitalCallAllocation` on `CapitalCall.new`, authorised as `create?` | The form's maths; no controller change |
| D8 | Units: `DefaultUnitAllocationEngine#allocate_skip_reasons` | The engine's own reasons |
| D9 | Services in `app/packs/funds/capital_calls/services/call_review/`; tools in the MCP pack | Same split as `allocation_review` |
| D10 | One ontology file with five tools | The allocation diagnosis did the same |
| D11 | Investor named by remittance id, or call + name/folio; several → candidates | The model rarely has an id |
| D12 | The guide is loaded first for call questions | It must follow the order |

#### D1. Reuse the journey checks

- **Problem:** "What's left on Drawdown 3?" needs exactly what the step bar shows. A second set of rules would drift
  (e.g. the notifiable rule that excludes Skip Doc Gen).
- **Decision:** `CallReview::Diagnosis` fetches each step's check with `WorkflowChecks::Registry.fetch(check_key)` and
  calls it on the call inside `JourneyReadCache.around`.
- **Why:** one source of truth; the checks are read-only (their header says so); they are already budgeted for
  5,000-remittance calls.
- **Not chosen:** reading `workflow_instances.step_results`: stale between ticks and absent for firms without journeys.
- **Where:** `CallReview::Diagnosis`, `WorkflowChecks::Registry`.

#### D2. Which step list

- **Problem:** firm A removed "CFO sign-off"; firm B has no journey at all.
- **Decision:** `WorkflowInstance#snapshot_steps` of the call's latest unarchived evaluated instance; else
  `CapitalCallJourneySetup::FULL_STEPS` (or the `LIGHT_STEP_NAMES` subset when `manual_generation`).
- **Why:** it matches what the firm sees; the fallback is what new firms are seeded with.
- **Not chosen:** always the seeded list: wrong for firms that edited their journey.
- **Where:** `CallReview::Diagnosis#steps`.

#### D3. First step not done

- **Problem:** before notices are sent, Collect payments, Verify and Allocate units all fail.
- **Decision:** walk in order; the first system step that fails (or acknowledge step not reviewed, with a journey) is
  current; later steps are listed by name as "to do" without their messages.
- **Why:** the model would otherwise list 4 "problems" for one cause.
- **Not chosen:** report every failing step: noisy, and the guide would have to undo it.
- **Where:** `CallReview::Diagnosis`.

#### D4. Approval rules

- **Problem:** a firm's blocker rule stops Approve; the journey has no step for it.
- **Decision:** while `approved` is false and the call is not imported, run `ValidationRuleEvaluator.call(record:
  call, entity: call.entity)` and report blockers as problems and warnings as checks, with their own messages.
- **Why:** the same call `CapitalCallApproval` makes; read-only (it logs, writes nothing).
- **Not chosen:** re-deriving the rules: they are firm data.
- **Where:** `CallReview::Diagnosis#approval_findings`.

#### D5. Names per finding

- **Problem:** a check returns "2 notices not yet sent" but not who.
- **Decision:** `CallReview::StepInvestors` includes `WorkflowChecks::CapitalCall::Support` and maps each check key to
  the scope that check counts (e.g. `send_notices` → `notifiable_remittances(call).where(notification_sent: false)`),
  then plucks 5 names and counts the rest.
- **Why:** the helper methods are shared with the checks, so the scope can't diverge in its main rule.
- **Not chosen:** adding a `who` method to every check: modifies 12 classes.
- **Where:** `CallReview::StepInvestors`.

#### D6. Amount from the stored working

- **Problem:** Ravi's commitment was raised after the call; recomputing would give ₹6,00,000, not what he was billed.
- **Decision:** `CallReview::AmountExplanation` reads `allocation_breakdown`, the remittance's amount and fee columns
  and `capital_calls.allocation_summary`. It compares `folio_committed_amount_cents` on the remittance with the
  commitment's today, and says Recompute Call when they differ.
- **Why:** explains what was billed; the Allocation tab shows the same lines.
- **Not chosen:** re-running the plan: explains a different number.
- **Where:** `CallReview::AmountExplanation`.

#### D7. Preview

- **Problem:** the New Call form previews in `CapitalCallsController#allocation_preview`.
- **Decision:** the tool builds `CapitalCall.new(fund:, entity_id:)` with the same attributes, authorises
  `CapitalCallPolicy#create?`, and calls `CapitalCallAllocation.call`. Warnings come from separate reads (KYC, subscribers,
  template).
- **Why:** the shared part is already `CapitalCallAllocation`; the controller stays untouched.
- **Not chosen:** extracting a preview service from the controller: changes a working screen for 4 lines.
- **Where:** `CallReview::Preview`.

#### D8. Unit reasons

- **Problem:** "why no units?" has six causes, already listed by the engine.
- **Decision:** `DefaultUnitAllocationEngine.new.allocate_skip_reasons(remittance)` (public), minus its first
  "Skipping…" line, plus "the fund has no unit types" (`allocate_call`'s guard).
- **Why:** the reasons the Allocate Units result already reports.
- **Not chosen:** a copy of the conditions.
- **Where:** `CallReview::MissingUnits`.

#### D9. Where the code lives

- **Problem:** the rules belong to capital calls; the tools to MCP.
- **Decision:** `app/packs/funds/capital_calls/services/call_review/` (namespace `CallReview`), tools in
  `app/packs/ai/mcp_server/tools/support_tools/`.
- **Why:** same split as `AllocationReview` (funds pack) and its tools.
- **Not chosen:** services inside the AI pack: they would reach into the funds pack's privates.
- **Where:** see [lld.md](lld.md#file-map).

#### D10. One ontology file

- **Problem:** five tools need descriptions and schemas (CLAUDE.md: generated from the ontology).
- **Decision:** `app/packs/ai/mcp_server/ontology/capital_call_review.yml`, `kind: detail` tools, no Ransack.
- **Why:** like `allocation_run_diagnosis.yml`; the drift guard feature covers it.
- **Not chosen:** five files: no fields of their own.
- **Where:** `capital_call_review.yml`.

#### D11. How the investor is named

- **Problem:** the model knows "Ravi", not remittance 9131.
- **Decision:** each per-investor tool takes `capital_remittance_id`, or `capital_call_id` + `investor_name` and/or
  `folio_id`. Several matches → `{candidates: [...]}` with folio and link; no match → the closest names.
- **Why:** matches `compare_allocation_runs`' "offers names" behaviour.
- **Not chosen:** require an id: forces an extra list call every time.
- **Where:** `CallReview::RemittanceFinder`.

#### D12. Guide first

- **Problem:** without the guide the model calls list tools and counts.
- **Decision:** `FmCsChatProvider`'s prompt says to load `capital_calls` first for any capital-call question (same
  sentence the allocation guide got in ebb528d637). The guide is listed under the `calls` topic's `guides`.
- **Why:** it worked for allocations.
- **Not chosen:** no prompt change: the model often skipped the allocation guide before.
- **Where:** `FmCsChatProvider`, `lookup_topics.yml`.

**FAQ**

| Question | Answer |
|---|---|
| Is calling a check outside the panel safe? | Yes: checks only read (Support module header), and `JourneyReadCache.around` keeps the shared reads to one each |
| What if a firm's journey has a check key that was removed? | `Registry.registered?` is checked first; an unknown key is reported "not tracked" |
| Does D4 run rules on an approved call? | No; once approved they cannot act |

---

## 3. One card per box

### ① Question

Unchanged. The page reference (`SupportAssistantPageRef`) already knows a CapitalCall, CapitalRemittance or
CapitalCommitment page.

| Owns | Reads / receives | Produces |
|---|---|---|
| Nothing new | The question, the page | A turn job |

**Worked examples:** H12, E45 ([business-rules § 6](business-rules.md#6-routing-and-the-guide--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Does a fund page open the calls topic? | No; a question about a call opens it via the guide or the model naming the topic (E45) |

### ② Topic and guide

| Owns | Reads / receives | Produces |
|---|---|---|
| `capital_calls.md`; `calls` topic entries | Page, guide loads | The lookup definitions sent to the model |

- `lookup_topics.yml` `calls`: add the five lookups, `guides: [payments_and_collected, capital_calls]`, update `about`
  ("… where a call is and what is next, why an investor's amount, missing remittance or units, previewing a call").
- `capital_calls.md`, shaped like `allocation_runs.md`:
  - When to use; the journey stages in one table.
  - Step 1: "Where is it / what's next / why can't it be approved" → `diagnose_capital_call`, read in the order
    current_step → findings → warnings → figures.
  - Step 2: a table of "The user says → Lookup": amount → `explain_remittance_amount`; missing → `why_no_remittance`;
    units → `why_no_units`; "what if" → `preview_capital_call`; notice → `explain_notice_status` (existing guide);
    paid/verified → `payments_and_collected`; fees → `explain_remittance_fees`.
  - How to answer: copy amounts; button names in bold with the link; never act; role questions → fixed reply.
- The guide names every lookup in backticks, so `open_for_guide` opens them.

**Worked examples:** H12, H13, E45, E46 ([§ 6](business-rules.md#6-routing-and-the-guide--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Why not a new topic? | The `calls` topic already opens from every call page and holds the lookups these answers lead to |
| What if the model calls a lookup that wasn't sent? | `open_for_call` opens its home topic (existing) |

### ③ Capital-call lookups

Five MCP tools, each a thin class calling one `CallReview` service. All are `accessible_by?` non-investor users, area
`funds`.

| Owns | Reads / receives | Produces |
|---|---|---|
| `CallReview::*`, 5 tools, ontology | Tool args, the user | A JSON hash with `view_link`s |

| Tool | Args | Returns (top level) |
|---|---|---|
| `diagnose_capital_call` | `capital_call_id` | `call`, `overall`, `current_step`, `steps[]`, `findings[]`, `warnings[]`, `figures`, `journey` |
| `explain_remittance_amount` | remittance id, or call + investor | `investor`, `basis`, `lines[]`, `called`, `currency`, `changed_since`, `note` |
| `why_no_remittance` | `capital_call_id` + investor/folio | `reason`, `detail`, `what_to_do`, `view_link` |
| `why_no_units` | remittance id, or call + investor | `units[]` or `reasons[]`, `what_to_do` |
| `preview_capital_call` | `fund_id`, `percentage` or `amount`, `fund_closes`, `call_date`, `excluded_folio_ids`, `cover_shortfall` | `totals`, `investors_count`, `capped[]`, `excluded[]`, `shortfall`, `warnings[]` |

**Diagnosis decision flow**

```mermaid
flowchart TD
    S["steps (D2)"] --> K{"skip check<br/>passes?"}
    K -- "yes" --> NA["not_applicable"]
    K -- "no" --> T{"kind"}
    T -- "system" --> R{"check passes?"}
    R -- "yes" --> D["done"]
    R -- "no, reviewed<br/>on journey" --> D
    R -- "no" --> C["current (first)<br/>or to_do"]
    T -- "acknowledge/<br/>human" --> I{"journey<br/>exists?"}
    I -- "no" --> NT["not_tracked"]
    I -- "yes" --> J{"stored state<br/>done?"}
    J -- "yes" --> D
    J -- "no" --> C
```

- Findings: the current step's failure (problem, with `StepInvestors` names, action label and path); approval rules
  (D4); `CapitalCallWarnings#to_a` as checks; figure notes.
- `overall`: `complete` (no current step), `in_progress`, or `blocked` (an approval blocker fires).
- Figures (one grouped SQL each): sum of remittance call amounts vs `call_amount`; remittances not verified with
  collected > 0 (count, sum); `allocation_summary.shortfall` when non-zero.
- Money is returned formatted in the fund's or folio's currency (existing tool convention).

**Worked examples:** H1–H3, E1–E17, X1–X4 ([§ 1](business-rules.md#1-diagnose-a-call--phase-1)); H4–H5, E18–E26, X5
([§ 2](business-rules.md#2-explain-an-amount--phase-2)); H6–H7, E27–E32, X6
([§ 3](business-rules.md#3-missing-remittance--phase-2)); H8–H9, E33–E37
([§ 4](business-rules.md#4-missing-units--phase-2)); H10–H11, E38–E44, X7–X8
([§ 5](business-rules.md#5-preview-a-call--phase-3)).

**FAQ**

| Question | Answer |
|---|---|
| Why 5 names? | Enough to act on; the count says the rest; the call's Remittances tab lists all |
| Why does the diagnosis not say whether the user may approve? | Access questions get the fixed reply (decision 6); the lookup never inspects the asking user's role |
| What about a call that is being generated right now? | Create remittances fails with "0 of N created"; the lookup adds "may still be running" when the call is under an hour old |

### ④ Journey checks and firm rules

Reused unchanged.

| Owns | Reads / receives | Produces |
|---|---|---|
| — | A call | `WorkflowChecks::Result`, `ValidationRuleEvaluator::Result`, warning strings |

- Calls happen inside `JourneyReadCache.around`, so `skip_doc_gen_ids` and `notices_all_sent?` are read once.
- The CFO sign-off step with no approvers is n/a on the panel (`WorkflowEvaluator::NO_APPROVER`); the diagnosis says
  the same.

**Worked examples:** E1–E4, E13, E17 ([§ 1](business-rules.md#1-diagnose-a-call--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Does running the checks move the journey? | No. Only `WorkflowEvaluator` moves it, and it is not called |

### ⑤ Stored working

Reused unchanged.

| Owns | Reads / receives | Produces |
|---|---|---|
| — | Remittance, call, commitment, units, uploads | Columns and JSON |

- Breakdown keys used: `basis`, `base_pct`, `base_cents`, `base_of_cents`, `excluded_share_cents`, `excluded_names`,
  `cap_cut_cents`, `room_cents`, `capped_share_cents`, `capped_names`, `rounding_cents`, `capital_cents` (version `v: 1`;
  an unknown version → stored figures only).
- `ImportUpload.row_errors`: `[{row, message}]`, at most 5 shown.

**Worked examples:** H4–H5, E18–E26 ([§ 2](business-rules.md#2-explain-an-amount--phase-2)), E30, H8–H9, E33–E37.

**FAQ**

| Question | Answer |
|---|---|
| Why trust the breakdown over the remittance columns? | Both are written together by `apply_allocation_row`; the columns are shown as the result line |

### ⑥ Call calculation

Reused unchanged.

| Owns | Reads / receives | Produces |
|---|---|---|
| — | Unsaved `CapitalCall` | `CapitalCallAllocationPlan` |

```mermaid
sequenceDiagram
    participant P as CallReview::Preview
    participant Pol as CapitalCallPolicy
    participant A as CapitalCallAllocation
    P->>P: CapitalCall.new(fund, closes, %, date, excluded)
    P->>Pol: create?
    alt refused
        P-->>P: error "not found or no access"
    else allowed
        P->>A: call(unsaved call)
        alt FxRateResolver::MissingRate
            A-->>P: raise
            P-->>P: {missing_rate: message}
        else
            A-->>P: plan (rows, shortfall)
        end
    end
```

- `cap_at_undrawn` is set by `before_create` only; `CapitalCallAllocation.cap?` treats a new record as capped. Same as
  the form.

**Worked examples:** H10–H11, E38–E44, X7–X8 ([§ 5](business-rules.md#5-preview-a-call--phase-3)).

**FAQ**

| Question | Answer |
|---|---|
| Could the preview save by accident? | It never calls `save`; E44 asserts counts are unchanged |

### ⑦ Answer

Reused. The answer filter already keeps backticked amounts and names (ebb528d637).

| Owns | Reads / receives | Produces |
|---|---|---|
| — | Model answer | Filtered answer |

**Worked examples:** H1 (answer text asserted).

**FAQ**

| Question | Answer |
|---|---|
| Are links safe? | `view_link`s are relative paths built from ids, as in every lookup |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace CallReview {
        class Diagnosis {
            <<Service>>
            +initialize(call)
            +call() Hash
        }
        class StepInvestors {
            <<Service>>
            +initialize(call)
            +for(check_key) Hash
        }
        class AmountExplanation {
            <<Service>>
            +initialize(remittance)
            +call() Hash
        }
        class MissingRemittance {
            <<Service>>
            +initialize(call, commitment)
            +call() Hash
        }
        class MissingUnits {
            <<Service>>
            +initialize(remittance)
            +call() Hash
        }
        class Preview {
            <<Service>>
            +initialize(user, fund, attrs)
            +call() Hash
        }
        class RemittanceFinder {
            <<Service>>
            +find(user, args) Array
        }
    }
    namespace McpTools {
        class DiagnoseCapitalCallTool {
            <<Tool>>
            +call(server_context, capital_call_id)
        }
        class ExplainRemittanceAmountTool {
            <<Tool>>
        }
        class WhyNoRemittanceTool {
            <<Tool>>
        }
        class WhyNoUnitsTool {
            <<Tool>>
        }
        class PreviewCapitalCallTool {
            <<Tool>>
        }
    }
    DiagnoseCapitalCallTool --> Diagnosis
    Diagnosis --> StepInvestors
    ExplainRemittanceAmountTool --> RemittanceFinder
    ExplainRemittanceAmountTool --> AmountExplanation
    WhyNoRemittanceTool --> MissingRemittance
    WhyNoUnitsTool --> RemittanceFinder
    WhyNoUnitsTool --> MissingUnits
    PreviewCapitalCallTool --> Preview
```

### Data model and schema changes

N/A — no table or column changes. Reads `capital_calls`, `capital_remittances`, `capital_commitments`, `fund_units`,
`import_uploads`, `workflow_instances`, `validation_rules`, `investor_kycs`, `documents`.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | question text, `SupportAssistantPageRef` | Existing |
| ② → ③ | MCP tool call with JSON args validated against `capital_call_review.yml` | Model → tool only |
| ④ → ③ | `WorkflowChecks::Result` (passed, message, action_*), `ValidationRuleEvaluator::Result`, `CapitalCallWarnings#to_a` | ③ calls ④; ④ never calls back |
| ⑤ → ③ | Columns and JSON read with narrow `pluck`s | Read only |
| ⑥ → ③ | `CapitalCallAllocationPlan` (rows, shortfall, target) | ③ calls ⑥ on an unsaved call |
| ③ → ⑦ | JSON hash, money formatted, `view_link`s | Model copies; never computes |

### Notifications

- **Investors:** none. Nothing is sent, generated or marked sent. The preview and every lookup are read-only (X3, E44).
- **Internal users:** no new notification. Every lookup is logged in `support_assistant_reads` like any other; the
  existing bell alert for repeated denied reads (`SupportAssistantReadFlaggedNotifier`) covers X1/X5/X6/X8 unchanged.

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| (none added or changed) | — | — | — | — | — | — |

### Cross-cutting concerns

#### Transactions and queries

N/A for transactions — nothing is written. Queries: see the budget below.

#### Exception handling and monitoring

| Failure | Handling | Who is alerted |
|---|---|---|
| A check raises | Step reported "could not be checked" with no message; logged | Nobody (logged) |
| `FxRateResolver::MissingRate` in preview | Returned as `missing_rate` | Nobody |
| Unknown breakdown version | Stored figures only, `note` says so | Nobody |
| Tool raises | Existing `ApplicationMcpTool` error path | Existing |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | Services in `funds/capital_calls`, tools in `ai/mcp_server` | `AllocationReview` + its tools | ③ |
| 2 | Thin controllers | No controller; tools call one service each | `DiagnoseAllocationRunTool` | ③ |
| 3 | Single responsibility | One service per question | `AllocationReview::*` | ③ |
| 4 | Reuse before you add | Checks, warnings, rules, plan, skip reasons, `McpRecordLookup`; no existing model changed | listed in Part 2 | ④⑤⑥ |
| 5 | Configuration as data | Firm rules stay `ValidationRule` data; topics stay YAML | `lookup_topics.yml` | ②④ |
| 6 | Explicit state machines | Not needed — no stored status | — | — |
| 7 | Append-only audit | Not needed — nothing written (reads logged by existing log) | `SupportAssistantRead` | ③ |
| 8 | Background work | Runs inside the existing turn job | `SupportAssistantTurnJob` | ② |
| 9 | Notifications | Not needed — none sent | — | — |
| 10 | UI | Not needed — existing chat | `ai_chat/_answer` | ⑦ |
| 11 | Queries and data | Grouped SQL counts and sums; 5-row plucks; no remittance rows loaded | Support module | ③ |
| 12 | AI | Lookups are deterministic; the model only relays | allocation guide | ②③ |
| 13 | Rollout | On wherever the Support Assistant is on; three phases | — | tasks |
| 14 | YAGNI / DRY | No new rules layer; no controller extraction (D7) | — | ③ |

#### Performance

- Runs in the existing background turn job; each lookup is bounded independent of call size.
- `JourneyReadCache.around` around the diagnosis; `skip_doc_gen_ids` read once per lookup.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| `diagnose_capital_call` | 1 call, up to 5,000 remittances | ≤ 60 | counts/sums per step; 5-row plucks | no per-remittance check or policy |
| `explain_remittance_amount` | 1 remittance | ≤ 10 | — | — |
| `why_no_remittance` | 1 commitment | ≤ 10 | — | — |
| `why_no_units` | 1 remittance | ≤ 10 | `fund_units` pluck | — |
| `preview_capital_call` | up to 5,000 commitments | ≤ 25 | `CapitalCallAllocationInputs` (grouped) + 3 warning counts | no per-investor KYC / subscriber query |

Each row is asserted by a "runs at most N database queries" step on a call with 30+ remittances (E16, E44).

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Records via `McpRecordLookup.find` (policy scope + show); preview `CapitalCallPolicy#create?` | ③ | X1, X5–X8 |
| 2 | Tenant isolation | Policy scopes; fund via `policy_scope(Fund)` | ③ | X1, X6, X8 |
| 3 | Mass assignment | Preview assigns an allowlisted attribute set to an unsaved object | `CallReview::Preview` | E43 |
| 4 | No code from data | No `constantize`/`send` on args; check keys come from the snapshot and are checked with `Registry.registered?` | ③ | E1 |
| 5 | Injection | Bound params, ActiveRecord only; ontology-validated args | ③ | mcp_ontology.feature |
| 6 | Background jobs | Existing turn job re-checks the gate | ② | existing |
| 7 | Files and documents | N/A — no uploads; upload errors are text, shown as data | ⑤ | — |
| 8 | AI / LLM | No write tools; outputs are data the model relays; firm's own provider | ③ | X3 |
| 9 | Webhooks, tokens, links | `view_link` relative paths from ids only | ③ | — |
| 10 | Rate limiting and cost | Existing 50 lookups/question, 50 questions/day | ② | existing |
| 11 | Audit and logging | Every lookup in `support_assistant_reads` | existing | existing |
| 12 | Verification | Brakeman clean; X-cases for other firm and investor role | — | X1, X2 |
| 13 | Stored paths and merge fields | N/A — no stored paths read | — | — |
| 14 | File names from data | N/A — no files | — | — |
| 15 | Hosts and URLs | N/A — no fetches | — | — |
| 16 | Enforce at the endpoint | `accessible_by?` + policy in the tool, not the prompt | ③ | X2, X7 |
| 17 | Impersonation | Existing gate refuses "Login as" | existing | existing |
| 18 | Second person on money | Read-only; maker–checker only reported | ④ | E8 |
| 19 | Verification flags | Never written | — | X3 |
| 20 | Security events | N/A — no role, credential or export change | — | — |
| 21 | PII and secrets | Investor names and folio ids only, as other lookups; no bank or KYC numbers returned | ③ | — |
| 22 | Emails that carry access | N/A — no emails | — | — |
| 23 | Front end | Existing answer filter and layout | ⑦ | existing |
| 24 | Inbound and switch-on | N/A — nothing behind a flag | — | — |

### Worked examples

Every H/E/X row (shared setup, happy path, edge and error cases, with their spec scenario and feature) lives in
[business-rules.md](business-rules.md): H1–H13, E1–E46, X1–X8. The cards above cite the IDs; the QA checklist and tasks
reuse them.

### Testing

- Cucumber only, through the real chat window with the scripted model (`support_assistant_steps.rb`). Assertions read
  the lookup's JSON returned in the turn (`aas_result` pattern) plus the visible answer.
- New step file `features/step_definitions/ai/capital_call_answer_steps.rb`; reuses the existing call/remittance setup
  steps where they exist.
- Every scenario carries `# H1 — …` comments; code comments name the IDs of the paths they implement.

### Risks and open questions

- Checks change later and the step-to-scope map (D5) misses a new check → `StepInvestors` returns no names for an
  unknown key (counts still come from the check); a scenario per mapped key.
- The model computes anyway → the guide forbids it and every amount line is in the lookup (allocation precedent).
- Wrong-way-round wording (allocation lesson) → phase 4 is a dedicated second review of every message.
- Large calls → budget rows asserted.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Bank-statement matching lookup | Phase after this change | Deferred (proposal) |

### Post-deploy steps

None — no flags, data or settings. The lookups are available wherever the Support Assistant is already switched on.

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Card ③ and D1–D6, then `business-rules.md` § 1 |
| Do external MCP clients get these? | Yes, with the same access rules, like every support lookup |
