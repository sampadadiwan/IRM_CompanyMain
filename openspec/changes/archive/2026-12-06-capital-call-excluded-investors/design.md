# Excluded Investors in a Capital Call — Design

> **Audience:** engineers. **Companion documents:** [Proposal](proposal.md) (behaviour, messages,
> mockups) · [Spec](specs/funds/capital-call-excluded-investors/spec.md) ·
> [Business rules](business-rules.md) (worked examples H/E/X) · [LLD](lld.md).

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds)
  - [The idea in one picture](#the-idea-in-one-picture)
  - [Key concepts](#key-concepts)
  - [Walkthrough: one example, start to finish](#walkthrough-one-example-start-to-finish)
  - [Key ideas](#key-ideas)
  - [FAQ](#faq)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture)
  - [What each box does](#what-each-box-does)
  - [One run, end to end](#one-run-end-to-end)
  - [Lifecycles](#lifecycles)
  - [What users see](#what-users-see)
  - [Design decisions](#design-decisions)
  - [FAQ](#faq-1)
- [3. One card per box](#3-one-card-per-box)
  - [① Call form](#-call-form)
  - [② Call with exclusions](#-call-with-exclusions)
  - [③ Gather bases and room](#-gather-bases-and-room)
  - [④ Spread and cap](#-spread-and-cap)
  - [⑤ Remittance amounts](#-remittance-amounts)
  - [⑥ Stored breakdown](#-stored-breakdown)
  - [⑦ Breakdown screens](#-breakdown-screens)
  - [⑧ Journey check](#-journey-check)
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
  - [FAQ](#faq-2)

---

## 1. The idea

### What this adds

A capital call can leave chosen investors out, cap everyone at their undrawn commitment, and
optionally spread the resulting gap over the others. All of it is worked out **once per call**
by one calculation that every path reads (generate, recompute, preview, a commitment added
later), following the pattern of `PortfolioInvestment#excused_folio_ids` for the stored list
and of the existing per-remittance call-basis formulas for each investor's base share.

### The idea in one picture

```mermaid
flowchart LR
    B1["① Call form<br/>pick excluded investors,<br/>see a live preview"] -->|"call figures"| B2["② Call with exclusions<br/>saved and validated"]
    B2 -->|"call"| B3["③ Gather bases and room<br/>each investor's normal share<br/>and undrawn commitment"]
    B3 -->|"rows"| B4["④ Spread and cap<br/>share out excluded amounts,<br/>cap, repeat, round"]
    B4 -->|"plan"| B5["⑤ Remittance amounts<br/>each remittance takes<br/>its row of the plan"]
    B5 -->|"amounts + lines"| B6["⑥ Stored breakdown<br/>lines per remittance,<br/>totals per call"]
    B6 -->|"stored figures"| B7["⑦ Breakdown screens<br/>Allocation tab and<br/>remittance card"]
    B2 -->|"excluded list"| B8["⑧ Journey check<br/>does not wait for<br/>excluded investors"]
    B4 -->|"plan"| B1
```

### Key concepts

```mermaid
flowchart TD
    T["Target"] --- Base["Base share"]
    Base --> Ex["Excluded share"]
    Base --> Room["Room<br/>(undrawn commitment)"]
    Ex --> Gap["Gap"]
    Room --> Cut["Cap cut"]
    Cut --> Gap
    Gap --> Cover{"Cover shortfall?"}
    Cover -- "on" --> Spread["Spread, in passes"]
    Cover -- "off" --> SF["Shortfall"]
    Spread --> NR["No-room shortfall"]
    Spread --> Final["Final capital"]
    Final --> Rnd["Rounding"]
    Final --> Line["Breakdown lines"]
```

| Concept | What it is, in one line | Example from the walkthrough | Stored in |
|---|---|---|---|
| Participant | A commitment in the call's closes with a positive commitment, not excluded | A, B, D | derived (`CapitalCall#participating_commitments`) |
| Excluded investor | A commitment picked to be left out of this call | C | `capital_calls.excluded_commitment_ids` |
| Base share | The amount today's call-basis formula gives an investor | B: 10% × ₹30 cr = ₹3.00 cr | `allocation_breakdown.base_cents` |
| Target | Sum of base shares of everyone in the call, excluded included | ₹10.00 cr | `allocation_summary.target_cents` |
| Excluded share | An excluded investor's base share | C: ₹2.00 cr | `allocation_summary.excluded` |
| Room | Undrawn commitment: commitment − capital called in other calls | D: ₹0.55 cr | `allocation_breakdown.undrawn_cents` |
| Cap cut | Amount above room, removed | D: ₹0.70 cr | `allocation_breakdown.cap_cut_cents` |
| Cover shortfall | The call's one switch: spread gaps or not | on | `capital_calls.cover_shortfall` |
| Pass | One round of cap → spread | pass 1 only in H5 | `allocation_summary.passes` |
| Shortfall | What the call does not call, by source | ₹2.45 cr (excluded 2.00, capped 0.45) when off | `allocation_summary.shortfall` |
| Rounding | Paise added so the total equals the target | +₹0.01 | `allocation_breakdown.rounding_cents` |
| Adjusted row | A remittance with any of excluded share, cap cut, capped share or rounding | B, D | `allocation_breakdown` not null |
| Capped call | A call created after release; the cap applies | every new call | `capital_calls.cap_at_undrawn` |

#### Cover shortfall — one switch for two gaps

- **What:** a boolean on the call. On: excluded shares and cap cuts are spread over
  participants with room. Off: both become shortfall.
- **Why one:** covering one source but not the other leaves the call short anyway, so it
  has no business meaning (proposal, Resolved decision 1).
- **Defaults:** set on create when not given: on for account-entry bases, off for
  Percentage of Commitment. The form sets it the same way until the user touches it.
- **Does NOT cover:** fees. Fees are worked out per remittance as today and never spread.

| When | Excluded share | Cap cut | Result |
|---|---|---|---|
| on | spread pro rata to base | spread to those with room | total = target unless no room |
| off | shortfall (excluded) | shortfall (capped) | total = target − shortfall |

```mermaid
sequenceDiagram
    participant Calc as Spread and cap
    participant Rows as Participant rows
    Calc->>Rows: start at base share
    Calc->>Rows: add excluded share pro rata (if on)
    loop until nobody over room
        Calc->>Rows: cut anyone over room
        Calc->>Rows: spread cuts to rows with room (if on)
    end
    Calc->>Rows: round to paise, residual to largest with room
```

- **Rules:** a capped row never receives again; each pass caps at least one new row, so
  passes ≤ participants. With nobody left with room the remainder is "no room" shortfall.
- **Undo:** none needed. Exclusions are fixed at create; Recompute Call rebuilds the plan.

#### Capped call — which calls the cap applies to

- **What:** `cap_at_undrawn` is set true when a call is created; the migration adds it
  false, so every call that exists on release day is never capped.
- **Why:** recomputing an old call must never change its amounts (proposal, decision 6).
- **Does NOT cover:** Upload calls — they never use the plan.

### Walkthrough: one example, start to finish

Setup (the shared setup in [business-rules.md](business-rules.md#shared-setup)): fund "Acme
Growth Fund" (INR), commitments A ₹40 cr, B ₹30 cr, C ₹20 cr, D ₹10 cr; D already called
₹9.45 cr in earlier calls (room ₹0.55 cr). Meera creates "Q4 2026 — Acme deal": Percentage
of Commitment, closes All, 10%, C excluded, cover on.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Form | Meera picks C | ① asks ③④ for a preview | Preview: A 5.40, B 4.05, C Excluded, D 0.55 |
| 2 | Form | She picks A, B, C, D all, by mistake | ② validation in the preview | **"At least one investor must remain in the call"** |
| 3 | Form | She removes A, B, D again and saves | ② saves `excluded_commitment_ids [C]`, `cover_shortfall true`, `cap_at_undrawn true` | Call page |
| 4 | Job | Remittances are generated | ⑤ generator asks ③④ once, creates A, B, D | Remittances A, B, D; none for C |
| 5 | Job | Each remittance takes its row | ⑤ overrides adjusted rows, ⑥ stores lines | A 5.40, B 4.05, D 0.55; summary target 10.00 |
| 6 | Journey | Create remittances check | ⑧ expects A, B, D only | **Create remittances ✓ "3 remittances created"** |
| 7 | Later | D's earlier call is cancelled (room becomes ₹1.00 cr + ₹9.45 cr) and Meera clicks Recompute Call | ③④ rebuilt; ⑤ updates all three | D 1.25 (no cap), A 5.00, B 3.75 |
| 8 | Stall | The fund has no INR→USD rate for a USD folio | ③ conversion raises; the row fails as today | Recompute email lists the failed folio; others done |

ASCII snapshot after step 5 — the Allocation tab:

```
Investor  Commitment  Undrawn  ①Base  ②Excluded  ④Cap cut  ⑤Capped  ⑥Final   Own %
A         40.00       20.00    4.00   +1.00      —         +0.40     5.40     13.5%
B         30.00       15.00    3.00   +0.75      —         +0.30     4.05     13.5%
C         20.00       —        2.00   −2.00      —         —         Excluded —
D         10.00       0.55     1.00   +0.25      −0.70     —         0.55     5.5%
Total                          10.00  0.00       −0.70     +0.70     10.00
```

What to notice:
- One calculation produced every number on the form, the remittances and the tab.
- C never had a remittance, so nothing downstream (notices, reminders, documents, payments)
  needed a new rule.
- Rows with no adjustment (none here) would keep exactly today's numbers and no breakdown.

### Key ideas

| Idea | In one line | Card |
|---|---|---|
| One plan per call | Every path reads the same call-level calculation | [④](#-spread-and-cap) |
| Old formulas stay | Unadjusted rows use today's code unchanged | [⑤](#-remittance-amounts) |
| Exclusion = no remittance | Nothing downstream needs to know about exclusions | [②](#-call-with-exclusions) |
| One switch | `cover_shortfall` covers excluded and capped gaps | [④](#-spread-and-cap) |
| Store the working | Screens read stored lines, never recalculate | [⑥](#-stored-breakdown) |
| Cap new calls only | `cap_at_undrawn` false on every existing call | [②](#-call-with-exclusions) |

### FAQ

| Question | Answer |
|---|---|
| Why not compute inside each remittance as today? | Spreading and capping need every investor's figures at once; per-row code cannot know the denominator or who has room. |
| Why does the plan not replace the existing formulas? | They decide the base share and are trusted by every existing call; the plan only adjusts rows that need it. |
| Why no remittance for excluded investors? | A zero remittance would need new exclusions in notices, reminders, documents, payments and counters. No row needs none. |
| What if the preview and the saved call differ? | Both call the same service with the same inputs; the generator recomputes at run time so later commitment changes are picked up. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    B1["① capital_calls/_form<br/>+ _allocation_preview<br/>+ call_allocation_preview_controller.js<br/><i>pick excluded, preview</i>"] -->|"GET allocation_preview<br/>(unsaved params)"| B2["② CapitalCall<br/>excluded_commitment_ids,<br/>cover_shortfall, cap_at_undrawn<br/><i>validates, participating set</i>"]
    B2 -->|"CapitalCall"| B3["③ CapitalCallAllocationInputs<br/><i>3 grouped queries:<br/>commitments, ICP, other calls</i>"]
    B3 -->|"Array of Row"| B4["④ CapitalCallAllocationCalculator<br/><i>pure Ruby: spread,<br/>cap passes, rounding</i>"]
    B4 -->|"Plan"| B5["⑤ CapitalCallJob · RecomputeFeesJob ·<br/>CapitalCommitmentRemittanceJob ·<br/>CapitalRemittanceCallBasis<br/><i>apply the row</i>"]
    B5 -->|"columns + json"| B6["⑥ capital_remittances.allocation_breakdown<br/>capital_calls.allocation_summary<br/><i>stored working</i>"]
    B6 -->|"pluck"| B7["⑦ capital_calls/_allocation_tab<br/>capital_remittances/_allocation_card<br/><i>show stored lines</i>"]
    B2 -->|"participating_commitments"| B8["⑧ WorkflowChecks::CapitalCall::<br/>CreateRemittances<br/><i>expects participants only</i>"]
    B4 -->|"Plan"| B1
    click B1 "#-call-form"
    click B2 "#-call-with-exclusions"
    click B3 "#-gather-bases-and-room"
    click B4 "#-spread-and-cap"
    click B5 "#-remittance-amounts"
    click B6 "#-stored-breakdown"
    click B7 "#-breakdown-screens"
    click B8 "#-journey-check"
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    class B3,B4,B6,B7 new
    class B1,B2,B5,B8 mod
```

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Call form | `_form.html.erb` step 3, `_allocation_preview.html.erb`, `call_allocation_preview_controller.js`, `CapitalCallsController#allocation_preview` | Excluded picker, checkbox, live preview | On every field change (debounced) | Checkbox default until touched | [①](#-call-form) |
| ② | Call with exclusions | `CapitalCall` | Stores and validates exclusions and switches | Save | Who participates; whether the cap applies | [②](#-call-with-exclusions) |
| ③ | Gather bases and room | `CapitalCallAllocationInputs` | Loads base share and room per participant | Once per plan | Base share (same formula as today), room | [③](#-gather-bases-and-room) |
| ④ | Spread and cap | `CapitalCallAllocationCalculator`, `CapitalCallAllocationPlan` | Spread, cap passes, rounding, summary | Once per plan | Every final capital amount | [④](#-spread-and-cap) |
| ⑤ | Remittance amounts | `CapitalCallJob`, `CapitalRemittancesRecomputeFeesJob`, `CapitalCommitmentRemittanceJob`, `CapitalRemittanceCallBasis` | Builds one plan per run; each remittance applies its row | Generate, Recompute, new commitment | Override only adjusted rows | [⑤](#-remittance-amounts) |
| ⑥ | Stored breakdown | `capital_remittances.allocation_breakdown`, `capital_calls.allocation_summary` | Keeps the working | With ⑤ | — | [⑥](#-stored-breakdown) |
| ⑦ | Breakdown screens | `_allocation_tab.html.erb`, `_allocation_card.html.erb`, `CapitalCallsController#show` tab | Shows stored lines | Page view | Tab/card visibility | [⑦](#-breakdown-screens) |
| ⑧ | Journey check | `WorkflowChecks::CapitalCall::CreateRemittances` | Counts expected remittances | Journey evaluation | Excluded not expected | [⑧](#-journey-check) |

### One run, end to end

```mermaid
sequenceDiagram
    actor Meera
    participant Form as ① form + preview
    participant Call as ② CapitalCall
    participant Inp as ③ Inputs
    participant Calc as ④ Calculator
    participant Job as ⑤ CapitalCallJob
    participant Rem as ⑤ CapitalRemittance
    participant Store as ⑥ stored json
    Meera->>Form: pick C as excluded
    Form->>Call: CapitalCall.new(params), valid?
    Form->>Inp: Inputs.call(call)
    Inp->>Calc: rows
    Calc-->>Form: plan (render top 50 rows)
    Meera->>Call: Save
    Call->>Job: perform_later(id, "Generate")
    Job->>Inp: Inputs.call(call) once
    Inp->>Calc: rows
    Calc-->>Job: plan
    loop each participating commitment
        Job->>Rem: CapitalRemittanceCreate(allocation_plan: plan)
        Rem->>Rem: today's basis formula (base)
        Rem->>Rem: apply plan row if adjusted
        Rem->>Store: allocation_breakdown
    end
    Job->>Store: call.allocation_summary
```

### Lifecycles

Stored flags on the call (no status column is added):

```mermaid
stateDiagram-v2
    [*] --> Legacy: exists on<br/>release day
    [*] --> Capped: created after<br/>release
    Legacy --> Legacy: Recompute<br/>(today's code)
    Capped --> Capped: Generate /<br/>Recompute (plan)
```

- `cap_at_undrawn` is stored, set once on create, never edited (not in permitted params).
- "Adjusted row" is derived each run: `allocation_breakdown` is written or cleared every
  time a remittance's amount is computed.

### What users see

| Surface | Change |
|---|---|
| New call form, step 3 | Excluded investors picker, checkbox with total line, preview table |
| Edit call form, step 3 | Excluded investors in the read-only summary |
| Call page | Allocation tab (only with exclusions or a cap applied) |
| Remittance page | "How this amount was worked out" card (adjusted rows only) |

Main journey — creating a call with an exclusion:

```
┌─ 3. Call Basis & Amounts ─────────────────────────────────────────┐
│ Call Basis [Percentage of Commitment ▾] ①                         │
│ Applicable To [All ×]   All: [10] %                               │
│ Excluded investors [Investor C – F-003 ×] ②                       │
│ ☑ Other investors make up any shortfall ③  Total stays ₹10.00 cr  │
│ Allocation preview ④                                              │
│  A 5.40 · B 4.05 · C Excluded · D 0.55 · Total 10.00              │
└───────────────────────────────────────────────────────────────────┘
```

| Step | The user… | They see |
|---|---|---|
| ① | chooses a basis | checkbox default follows the basis until touched |
| ② | picks an investor | the preview reloads within ~0.5 s |
| ③ | ticks / unticks | the total line flips between "stays" and "drops to … Shortfall …" |
| ④ | reads the preview | top 50 rows, totals for all |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Call form step 3 (preview block) | form section | `capital_calls/_form` step 3 (FormCard wizard) | unchanged | — | `turbo_frame_tag "allocation_preview"` reloaded by `src` | none | none | none | ⓘ tooltips on the picker and checkbox; empty state "No shortfall — every investor pays their base share" | inside the wizard card |
| Call page › Allocation tab | show tab | `funds/_owner_fund_details` lazy pill pattern, inside `capital_calls/_details` pills | unchanged | new lazy pill "Allocation" | `turbo_frame_tag "allocation_tab", src:, loading: :lazy`; stats cards (To Be Called, Called, Excluded Investors, Capped At Undrawn, Not Called) above a jqDataTable with the Remittances list's table classes and a separate Folio column | none (totals row instead; equals the summary) | none | none | ⓘ on the tab title: "How each investor's amount was worked out" | `container-fluid mw-100` as `capital_calls/show` |
| Remittance page card | show card | `capital_remittances/_show` "Remittance Details" card | unchanged | — | none | none | none | none | ⓘ "Lines add up to Capital called; fees follow" | column as Remittance Details |

### Design decisions

| # | Decision | Why, in one line |
|---|---|---|
| D1 | One call-level plan, `CapitalCallAllocation` | Spreading and capping need all rows at once |
| D2 | Plan adjusts only; today's formulas give the base | Unadjusted rows stay byte-identical |
| D3 | Exclusions as a json id list on the call, fixed at create | Mirrors `excused_folio_ids`; locks like call basis |
| D4 | `cap_at_undrawn` flag, true only for new calls | Old calls never change on recompute |
| D5 | One `cover_shortfall` boolean | Two switches have no meaningful mixed state |
| D6 | No remittance for excluded investors | Nothing downstream needs a rule |
| D7 | Plan runs in fund currency, room in folio currency converted once per currency | Spreading needs one unit; caps need the commitment's unit |
| D8 | Target = Σ base of everyone in the call | Keeps close-limited ICP calls as today (Option B) |
| D9 | Room = folio commitment − folio capital called in other calls | No recallable figure exists to add back |
| D10 | New json columns, not `json_fields` | `json_fields` holds custom-field values shown on grids |
| D11 | Cap and spread the capital part only | Fees are per-remittance formulas run after |
| D12 | Preview = read-only GET rendering the same plan | One code path; no writes on GET |
| D13 | Rounding: adjusted rows to whole paise, residual to largest base with room | Total equals target exactly |

#### D1. One call-level plan

- **Problem:** excluding C means A, B and D each need C's share pro rata; a per-remittance
  method cannot know Σ base or who is capped.
- **Decision:** `CapitalCallAllocation.call(capital_call)` returns a `Plan` (rows by
  commitment id + summary); the generator, recompute job, commitment job and preview call it
  once and hand it to every remittance.
- **Why:** one source of truth; bounded queries; easy to check with `rails runner`.
- **Not chosen:** a running total accumulated across remittance saves — order-dependent
  and wrong on retries.
- **Where:** `app/packs/funds/capital_calls/services/capital_call_allocation*.rb` (flat files).

#### D2. Plan adjusts only

- **Problem:** every existing call relies on `call_basis_percentage_commitment` /
  `call_basis_account_entry`; a rewrite risks paise differences on ordinary calls.
- **Decision:** the basis methods still run; afterwards `apply_allocation_row` overrides the
  capital amounts only when the row is adjusted, and clears `allocation_breakdown` otherwise.
- **Why:** H/E4 "ordinary new call unchanged" holds by construction.
- **Not chosen:** computing every remittance from the plan — would round differently.
- **Where:** `CapitalRemittanceCallBasis`.

#### D3. Exclusions as a json id list, fixed at create

- **Problem:** the call must remember who is out, and changing that after remittances exist
  would mean deleting remittances (possibly paid).
- **Decision:** `capital_calls.excluded_commitment_ids` json, normalised to unique integers
  like `PortfolioInvestment#normalize_excused_folio_ids`; `attr_readonly`-style: only
  assigned on create (`create` permits it, `update` does not).
- **Why:** no delete path; same lock as call basis and closes on the edit form.
- **Not chosen:** a join table — no query needs it; the list is small.
- **Where:** `CapitalCall`, `CapitalCallsController#capital_call_params`.

#### D4. `cap_at_undrawn` only on new calls

- **Problem:** existing calls may already call some investors above their room; recompute
  must not change them (proposal decision 6).
- **Decision:** boolean column default false; `before_create` sets true; never permitted.
- **Why:** zero backfill; old calls follow today's code path entirely (no plan).
- **Not chosen:** cap every call — silently changes historical figures.
- **Where:** `CapitalCall#uses_allocation?` = `cap_at_undrawn && call_basis != "Upload"`.

#### D5. One `cover_shortfall` boolean

- **Problem:** two gaps (excluded, capped) could have two switches.
- **Decision:** one nullable boolean; `before_validation on: :create` fills nil with true
  for account-entry bases, false for Percentage of Commitment.
- **Why:** proposal decision 1; mixed states leave the call short anyway.
- **Not chosen:** two booleans.
- **Where:** `CapitalCall`.

#### D6. No remittance for excluded investors

- **Problem:** a zero "Excluded" remittance would leak into notices, reminders, documents,
  payments, counters and grids.
- **Decision:** `participating_commitments` drops excluded ids; generator, commitment job
  and journey check use it. Excluded rows on the tab come from `allocation_summary.excluded`.
- **Why:** nothing else in the app needs to change.
- **Not chosen:** zero remittance with a flag.
- **Where:** `CapitalCall#participating_commitments`, `CapitalCallJob#generate`,
  `CapitalCommitmentRemittanceJob`, `CreateRemittances#generated`.

#### D7. Currency

- **Problem:** folios may be in different currencies; spreading needs one unit, caps need
  the commitment's unit.
- **Decision:** rows carry fund-currency base and room; room is converted from folio
  currency with one FX lookup per distinct folio currency at the call date
  (`FxRateResolver.lookup` with the fund's `SourcePolicy`). Final folio amounts are
  converted back with the same rate; a capped row's folio amount is its folio room exactly.
- **Why:** bounded lookups; caps exact in the commitment's own currency.
- **Not chosen:** per-row `convert_currency` — one query per row.
- **Where:** `CapitalCallAllocationInputs`.

#### D8. Target

- **Problem:** close-limited ICP calls' shares don't add up to 100% today.
- **Decision:** target = Σ base over everyone in the call (participants + excluded), not
  `amount_to_be_called`.
- **Why:** with nothing excluded or capped the plan is a no-op, as today (Option B).
- **Not chosen:** rescale to `amount_to_be_called` — changes ordinary close-limited calls.
- **Where:** `Calculator`.

#### D9. Room

- **Problem:** "undrawn" must exclude this call's own remittance or recompute caps twice.
- **Decision:** room (folio) = `folio_committed_amount_cents` − Σ `folio_call_amount_cents`
  of the commitment's remittances in **other** calls (one grouped query). That sum is what
  the commitment's own `call_amount` rolls up, fees included, so it matches
  `CapitalCommitment#uncalled_amount` without this call. Recallable distributions are not
  added (no stored figure exists; `FundTemplateDecorator`'s recallable is a report
  heuristic). Room below zero is treated as zero.
- **Why:** matches `CapitalCommitment#uncalled_amount` minus this call.
- **Not chosen:** `committed − call_amount` on the commitment — includes this call.
- **Where:** `Inputs`.

#### D10. New json columns

- **Problem:** where to keep the breakdown.
- **Decision:** `capital_remittances.allocation_breakdown` json null and
  `capital_calls.allocation_summary` json null.
- **Why:** `json_fields` feeds custom fields and grid columns; mixing would show internal
  keys to users and to imports.
- **Not chosen:** `json_fields`; recomputing on view (heavy, and drifts from what was called).
- **Where:** migration, `CapitalRemittance`, `CapitalCall`.

#### D11. Capital only

- **Problem:** fees come from per-remittance formulas run in `setup_call_fees`.
- **Decision:** the plan caps and spreads `computed_amount_cents` only; fees are added as
  today. Excluded investors have no remittance, so no fees.
- **Why:** proposal decision 4; fee formulas stay untouched.
- **Not chosen:** capping call amount incl. fees — needs fees before the plan, circular.
- **Where:** `apply_allocation_row`.

#### D12. Preview

- **Problem:** users need the numbers before saving.
- **Decision:** `GET /capital_calls/allocation_preview?fund_id=…&capital_call[...]` builds an
  unsaved `CapitalCall`, runs `valid?` for the exclusion rules only, runs the plan and
  renders `_allocation_preview` in a turbo frame. No writes.
- **Why:** same service; GET-safe under DatabaseSelector.
- **Not chosen:** JavaScript re-implementation — two calculations to keep in step.
- **Where:** `CapitalCallsController#allocation_preview`, `CapitalCallPolicy#new?`.

#### D13. Rounding

- **Problem:** spread amounts produce fractions of a paisa.
- **Decision:** adjusted rows are rounded half-up to whole paise; when cover is on, the
  residual (target − Σ final − no-room shortfall) goes to the participant with the largest
  base that has room, ties by lowest commitment id, recorded as `rounding_cents`.
- **Why:** the total equals the target exactly (E2).
- **Not chosen:** largest-remainder across all rows — more lines with ₹0.01.
- **Where:** `Calculator#round!`.

### FAQ

| Question | Answer |
|---|---|
| Why is the plan computed again in the job instead of saved from the preview? | Commitments, ICP entries and other calls can change between preview and run; the job uses current data. |
| What if two jobs run at once? | `CapitalCallJob` is on the serial queue; recompute writes per row idempotently from one plan. |
| Does Recompute on an old call use the plan? | No — `uses_allocation?` is false, so it is today's code path exactly. |

---

## 3. One card per box

### ① Call form

What it is: step 3 of the new-call wizard gains an excluded picker, the checkbox and a
preview frame.

| Owns | Reads / receives | Produces |
|---|---|---|
| Picker, checkbox, preview frame, `call-allocation-preview` Stimulus controller | Form fields: basis, closes, close %, amount, call date, excluded ids, cover | GET to `allocation_preview`; rendered plan |

- Picker: `form.select :excluded_commitment_ids`, options from
  `fund.capital_commitments.order(:investor_name)` as "Investor – Folio", `select2`, the same
  markup as the portfolio investment Excused Folios picker. Hidden for Upload.
- Stimulus controller listens to `change`/`input` on the step's fields, debounces 500 ms,
  serialises the step's fields and sets the frame's `src`. It marks the checkbox
  `data-touched` on user change; on basis change it sets the default only if untouched.
- Preview partial renders the plan's 50 largest participants by final amount, excluded
  rows, totals and shortfall; "Showing 50 of N investors — totals cover all" when N > 50.
- The checkbox row is hidden when `plan.shortfall_possible?` is false (no excluded and no
  cap cut).
- Edit form: excluded investors listed in the read-only `<dl>` ("Excluded investors: C –
  F-003" or "None").

```mermaid
sequenceDiagram
    actor U as Meera
    participant S as Stimulus
    participant C as CapitalCallsController
    U->>S: change field
    S->>S: debounce 500 ms
    S->>C: GET allocation_preview
    C->>C: authorize CapitalCall.new(fund), :new?
    C-->>S: turbo-frame html
```

**Worked examples:** H10, E15–E20, E22, E23, X5 — [business-rules §4](business-rules.md#4-screens--phase-2).

| Question | Answer |
|---|---|
| Why a server preview? | One calculation (D12). |
| Why only 50 rows? | A 5,000-folio call would render a huge table on every keystroke; totals still cover all. |

### ② Call with exclusions

What it is: `CapitalCall` stores the list and switches and answers "who participates".

| Owns | Reads / receives | Produces |
|---|---|---|
| `excluded_commitment_ids`, `cover_shortfall`, `cap_at_undrawn`, validations | Permitted create params | `participating_commitments`, `uses_allocation?`, `allocation_plan` |

Validations (messages in the proposal, Validation Rules):

```mermaid
flowchart TD
    A{"call_basis Upload<br/>and ids present?"} -- "yes" --> X4["error: Upload"]
    A -- "no" --> B{"all ids in<br/>fund's commitments?"}
    B -- "no" --> X2["error: this fund"]
    B -- "yes" --> C{"all ids in<br/>applicable_to?"}
    C -- "no" --> X3["error: closes"]
    C -- "yes" --> D{"participants<br/>left > 0?"}
    D -- "no" --> X1["error: one must remain"]
    D -- "yes" --> OK["valid"]
```

- Validations run `if: :will_save_change_to_excluded_commitment_ids?` on create and in the
  preview; each is one `pluck(:id)`/`exists?` query.
- `participating_commitments` = `applicable_to.where("committed_amount_cents > 0").where.not(id: excluded_commitment_ids)`.
- `APPROVAL_FIGURES` gains `excluded_commitment_ids cover_shortfall` (watched, even though
  only set on create, so a console/API change still withdraws an approval).
- `generate_capital_remittances` trigger list is unchanged: exclusions only change on create,
  when `percentage_called` / `amount_to_be_called_cents` / `fund_closes` already change.

**Worked examples:** H1, X1–X4, E18, X9, X10 — [business-rules §1, §4, §6](business-rules.md#1-exclusions-and-spreading--phase-1).

| Question | Answer |
|---|---|
| Why validate against `applicable_to` and not only the fund? | Excluding someone not in the call is meaningless and hides a wrong close selection. |
| Why json ids and not folio ids? | Commitment ids are unique and tenant-checked; folio ids repeat across funds. |

### ③ Gather bases and room

What it is: loads, in a fixed number of queries, each participant's and excluded investor's
base share (exactly today's formula) and room.

| Owns | Reads / receives | Produces |
|---|---|---|
| Queries and FX | `CapitalCall` | `Array<Row>` (commitment_id, investor_name, folio_id, excluded?, base_cents, base_folio_cents, room_cents, room_folio_cents, rate) |

| Data | Query | Columns |
|---|---|---|
| Commitments in the call | `applicable_to.where("committed_amount_cents > 0")` | id, investor_name, folio_id, fund_close, folio_currency, folio_committed_amount_cents |
| ICP (account-entry bases) | latest entry ≤ due date per commitment: `account_entries` where fund, name = basis, `(capital_commitment_id, reporting_date) IN (SELECT …, MAX(reporting_date) … GROUP BY capital_commitment_id)` | capital_commitment_id, amount_cents |
| Called in other calls (capped calls only) | `CapitalRemittance.where(capital_commitment_id: ids).where.not(capital_call_id: call.id).group(:capital_commitment_id).sum(:folio_call_amount_cents)` | grouped sum |
| FX | `FxRateResolver.lookup` per distinct folio currency ≠ fund currency, at `call_date` | rate |

- Base (Percentage of Commitment): `close_percentages[fund_close] × folio_committed / 100`,
  converted to fund currency — the same arithmetic as `call_basis_percentage_commitment`.
- Base (account-entry basis): `amount_to_be_called × entry / 100` in fund currency, as
  `call_basis_account_entry`. Ties on reporting date: highest entry id wins (today's
  `order(reporting_date: :desc).first` is unspecified; documented as E-row in LLD).
- Missing FX rate: raises `FxRateResolver::MissingRate` like `convert_currency`; the job
  records the failure as it does today.

**Worked examples:** E5, E6, E7, E12, E14 — [business-rules §1–3](business-rules.md#1-exclusions-and-spreading--phase-1).

| Question | Answer |
|---|---|
| Why not reuse `excused_folio_percentage`? | It sums every entry in a range (double-counts); this needs one entry per folio. |
| Is the ICP subquery safe on `account_entries`? | It is index-backed (fund_id, name, reporting_date) and plucks two columns; see LLD Queries. |

### ④ Spread and cap

What it is: pure Ruby over the rows — no queries.

| Owns | Reads / receives | Produces |
|---|---|---|
| Spread, passes, rounding, summary | Rows, `cover_shortfall`, `cap_at_undrawn` | `Plan` (rows with final + lines; summary) |

```mermaid
flowchart TD
    S["final = base"] --> E{"excluded rows<br/>and cover on?"}
    E -- "yes" --> SP["spread excluded base<br/>pro rata to base"]
    E -- "no" --> CAP
    SP --> CAP{"any final > room<br/>(cap on)?"}
    CAP -- "no" --> R["round + residual"]
    CAP -- "yes" --> CUT["cut to room,<br/>mark capped"]
    CUT --> CV{"cover on and<br/>rows with room?"}
    CV -- "yes" --> SP2["spread cuts<br/>pro rata to base"]
    SP2 --> CAP
    CV -- "no" --> SF["add to shortfall"]
    SF --> R
```

- Pro rata weights are **base** shares of eligible rows (not excluded, not capped, base > 0).
- Passes are recorded as arrays (`capped_share_cents[pass]`), so the tab shows one column
  pair per pass.
- Summary: `target_cents`, `called_cents`, `passes`, `excluded: [{commitment_id, name, folio_id, base_cents}]`,
  `shortfall: {excluded_cents, capped_cents, no_room_cents}`.
- Row is "adjusted" when any of excluded share, cut, capped share or rounding ≠ 0.

**Worked examples:** H1–H8, E1–E4, E8–E10 — [business-rules §1–2](business-rules.md#1-exclusions-and-spreading--phase-1).

| Question | Answer |
|---|---|
| Can the loop run forever? | No: each pass caps ≥ 1 new row and capped rows never receive again. |
| Why weights by base, not by current amount? | Matches the brainstorm's worked example and is stable across passes. |

### ⑤ Remittance amounts

What it is: where remittances take their row.

| Owns | Reads / receives | Produces |
|---|---|---|
| Plan per run; `apply_allocation_row` | Plan | Remittance amounts, `allocation_breakdown`, call summary |

| Path | Builds the plan | Applies to |
|---|---|---|
| `CapitalCallJob#generate` | once, before `create_remittances` | each new remittance; writes `allocation_summary` |
| `CapitalRemittancesRecomputeFeesJob` | once | every remittance; writes `allocation_summary` |
| `CapitalCommitmentRemittanceJob` | once per call it loops over | the new remittance |
| Single remittance edit / `CapitalRemittanceUpdate` elsewhere | lazily via `capital_call.allocation_plan` (memoised on the instance) | that remittance |

- The plan is passed as `capital_remittance.allocation_plan = plan` (attr_accessor); nil
  falls back to `capital_call.allocation_plan`.
- `apply_allocation_row` runs at the end of `calc_call_amount_cents` when
  `capital_call.uses_allocation?` and the basis computed this time: sets
  `computed_amount_cents`, `folio_call_amount_cents`, `call_amount_cents`, `percentage`
  following each basis's own fee composition, and `allocation_breakdown`; clears it on an
  unadjusted row.
- Percentage: own % of folio commitment (Percentage of Commitment); final ÷
  `amount_to_be_called` × 100 (account-entry bases).

**Worked examples:** H9, E11, E12, H14, E24 — [business-rules §2–3, §5](business-rules.md#3-breakdown-and-stored-figures--phase-1).

| Question | Answer |
|---|---|
| Why does a commitment added later not move others? | Same as today: others change on Recompute Call, which the journey already asks for after figure changes. |
| What about payments already received? | Recompute behaves as today for paid rows; amounts change, collected stays. |

### ⑥ Stored breakdown

What it is: the stored working.

| Owns | Reads / receives | Produces |
|---|---|---|
| Two json columns | Plan rows / summary | Data for ⑦ |

`allocation_breakdown` keys: `v`, `basis`, `base_cents`, `base_pct`, `base_of_cents`,
`excluded_share_cents`, `excluded_names`, `cap_cut_cents`, `room_cents`,
`capped_share_cents` (array per pass), `capped_names` (array per pass), `rounding_cents`,
`capital_cents`. Name lists keep at most 5 names plus a count.

**Worked examples:** H9, E13, E14 — [business-rules §3](business-rules.md#3-breakdown-and-stored-figures--phase-1).

| Question | Answer |
|---|---|
| Why store names? | The card reads "(C)" without a query per line. |

### ⑦ Breakdown screens

What it is: the Allocation tab and the remittance card.

| Owns | Reads / receives | Produces |
|---|---|---|
| `_allocation_tab`, `_allocation_card`, `allocation` action | Stored json | HTML |

- Route: `GET /capital_calls/:id/allocation` (member), turbo-frame response, `authorize
  @capital_call, :show?`, every row in one pluck (DataTables searches, sorts and pages in the browser,
  so the excluded investors and every folio are always reachable), plucking `investor_name, folio_id,
  folio_committed_amount_cents, call_amount_cents, computed_amount_cents, percentage,
  allocation_breakdown`.
- Tab shown when `excluded_commitment_ids.any? || allocation_summary&.dig("shortfall") ||
  capital_remittances.where.not(allocation_breakdown: nil).exists?` — the last only for
  capped calls, one `exists?`.
- Card shown when `allocation_breakdown.present?`; investor-facing remittance pages show the
  same card (it holds only the investor's own figures plus names already on the call).

**Worked examples:** H11, H12, E21, E26, X8 — [business-rules §4–6](business-rules.md#4-screens--phase-2).

| Question | Answer |
|---|---|
| Do LPs see other investors' names? | The card can name excluded/capped investors (e.g. "(C)"). For investor users, names are replaced by "other investors". |

### ⑧ Journey check

What it is: `CreateRemittances#generated` uses `participating_commitments` instead of
`applicable_to.where("committed_amount_cents > 0")`.

| Owns | Reads / receives | Produces |
|---|---|---|
| Expected set | `participating_commitments` | pass/fail message |

**Worked examples:** H13 — [business-rules §5](business-rules.md#5-journey-notices-and-later-changes--phase-3).

| Question | Answer |
|---|---|
| Does the step's text change? | No; the count simply excludes excluded investors. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace CapitalCalls {
        class CapitalCall {
            <<model, modified>>
            +excluded_commitment_ids
            +cover_shortfall
            +cap_at_undrawn
            +allocation_summary
            +participating_commitments()
            +uses_allocation?()
            +allocation_plan()
        }
        class CapitalCallAllocation {
            <<service, new>>
            +call(capital_call) CapitalCallAllocationPlan
        }
        class CapitalCallAllocationInputs {
            <<query object, new>>
            +call(capital_call) Row[]
        }
        class CapitalCallAllocationCalculator {
            <<pure, new>>
            +call(rows, cover, cap) CapitalCallAllocationPlan
        }
        class CapitalCallAllocationPlan {
            <<value, new>>
            +row(commitment_id)
            +summary
            +rows
        }
        class CapitalCallsController {
            <<controller, modified>>
            +allocation_preview()
            +allocation()
        }
    }
    namespace CapitalRemittances {
        class CapitalRemittanceCallBasis {
            <<concern, modified>>
            +apply_allocation_row()
        }
    }
    CapitalCallAllocation --> CapitalCallAllocationInputs
    CapitalCallAllocation --> CapitalCallAllocationCalculator
    CapitalCallAllocationCalculator --> CapitalCallAllocationPlan
    CapitalCall --> CapitalCallAllocation
    CapitalRemittanceCallBasis --> CapitalCallAllocationPlan
    CapitalCallsController --> CapitalCallAllocation
```

### Data model and schema changes

```mermaid
erDiagram
    capital_calls ||--o{ capital_remittances : has
    capital_calls {
        json excluded_commitment_ids
        boolean cover_shortfall
        boolean cap_at_undrawn
        json allocation_summary
    }
    capital_remittances {
        json allocation_breakdown
    }
```

Indexes: none added (lookups use existing `capital_remittances(capital_commitment_id)` and
`account_entries` fund/name/date indexes; verified in LLD).

**Schema changes**

`capital_calls` — stores who is excluded, the switch and the call's totals.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `excluded_commitment_ids` json null | new | D3 |
| `cover_shortfall` boolean null | new | D5 |
| `cap_at_undrawn` boolean not null default false | new | D4 — false for every existing call |
| `allocation_summary` json null | new | D10 — tab totals and shortfall |

`capital_remittances` — stores the working per remittance.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `allocation_breakdown` json null | new | D10 |

Changes to existing models (flagged for approval):
- `CapitalCall`: new columns, validations, `participating_commitments`, `uses_allocation?`,
  `allocation_plan`, defaults, `APPROVAL_FIGURES`.
- `CapitalRemittanceCallBasis`: `apply_allocation_row`.
- `CapitalCallJob`, `CapitalRemittancesRecomputeFeesJob`, `CapitalCommitmentRemittanceJob`:
  build and pass the plan; use `participating_commitments`.
- `WorkflowChecks::CapitalCall::CreateRemittances`: expected set.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `CapitalCall.new(permitted params)`, `valid?` | form never writes in preview |
| ② → ③ | `Inputs.call(call)` | read-only queries |
| ③ → ④ | `Array<Row>` | ④ never queries |
| ④ → ⑤ | `Plan#row(commitment_id)` → Row or nil | nil = not adjusted |
| ④ → ① | `Plan` rendered | read-only |
| ⑤ → ⑥ | `allocation_breakdown` written with the remittance save; `allocation_summary` via `update_column` after the loop | one writer per run |
| ⑥ → ⑦ | pluck of stored json | screens never recalculate |
| ② → ⑧ | `participating_commitments` relation | — |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Call notice (`notify_capital_remittance`) — **suppressed for excluded investors** | Send Notification | Investor's `CapitalCall` tag contacts | email | yes (CustomNotification) | on (call's `send_call_notice_flag`) | `notification_sent` as today |
| Call reminder — **suppressed for excluded investors** | Capital Call Reminder | as above | email | yes | on | as today |
| Approval withdrawn (internal) | maker–checker figure change, now also on `excluded_commitment_ids` / `cover_shortfall` | approvers who can edit the fund, other preparers | in-app + email | no | firm's maker–checker setting | once per change, as today |
| Generation progress / Recompute done (internal) | jobs | the user who started it | in-app | no | on | as today |

No new notification is added. Excluded investors receive nothing because they have no
remittance. Investor advisors are unaffected (they follow the remittance).

### Cross-cutting concerns

#### Transactions and queries

- A remittance's amount and `allocation_breakdown` are written in its existing save.
- `allocation_summary` is written once after the loop with `update_column` (no callbacks,
  no approval-figure watch: it is derived, not a figure).

#### Exception handling and monitoring

- Missing FX in ③ raises as `convert_currency` does today; the jobs already rescue per row
  (recompute) or log per row (generate). In ③ a missing rate fails the whole plan, so the
  job logs once and stops; the progress notice reports the failure (E7-X in LLD).

#### Architecture and design patterns

| Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|
| Pack boundaries | All new code in `funds/capital_calls`; remittances call the plan through `CapitalCall#allocation_plan` | `funds/capital_calls` ↔ `capital_remittances` today | ③④, ⑤ |
| Thin controllers | Preview/tab actions authorise, build, render | `CapitalCallsController#stats` | ①⑦ |
| Single responsibility | Inputs (queries) vs Calculator (maths) vs Plan (value) | `FxRateResolver` lookup/row | ③④ |
| Reuse before you add | Basis formulas, `FxRateResolver`, select2 picker, lazy pill tab, `pagy` | `excused_folio_ids` picker; `_details` pills | ①②⑦ |
| Configuration as data | not needed — one per-call switch | — | — |
| Explicit state machines | not needed — no status added | — | — |
| Append-only audit | not needed — remittances already `audited`; call is `Trackable` | — | ② |
| Background work | Plan built inside existing serial jobs | `CapitalCallJob` | ⑤ |
| Notifications | none added; suppression falls out of D6 | — | — |
| UI | Turbo frame preview; Stimulus debounce; existing card styles | `capital_calls/_stats_frame` | ①⑦ |
| Queries and data | grouped SQL, `pluck`, no per-row queries | CLAUDE.md large-table rules | ③ |
| AI | not needed — no AI | — | — |
| Rollout | Every firm; old calls untouched by D4 | — | ② |
| YAGNI / DRY | No join table, no fee spreading, no per-close pools | — | — |

#### Performance

| Page / frame / job | Rows | Queries budget, independent of rows | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Preview frame | ≤ 50 shown, all computed | ≤ 12 (sign-in 3, fund 1, validations 3, commitments 1, ICP 1, other calls 1, FX ≤ 1 per currency); measured 10 | grouped ICP and other-calls sums | no per-row FX, no per-row entry lookup |
| Allocation tab frame | 50 per page | ≤ 8 (sign-in 3, call 1, fund 1, count 1, page pluck 1); measured 7 | pluck | no per-row association loads |
| Remittance page card | 1 | +0 (json on the loaded record) | — | — |
| Call page (tab visibility) | — | +1 `exists?` | — | — |
| `CapitalCallJob#generate` | N commitments | plan ≤ 4 + FX; rest as today | plan built once | no per-remittance plan |
| `CapitalRemittancesRecomputeFeesJob` | N | plan ≤ 4 + FX; rest as today | as today | — |
| `CapitalCommitmentRemittanceJob` | calls in fund | plan ≤ 4 + FX per call | — | — |

Budget tests: H10 (preview ≤ 12 queries with 60 commitments), H11 (tab ≤ 8 queries with 60
remittances).

#### Security

| Item | How this design meets it | Where | Test |
|---|---|---|---|
| 1 Authorization | `allocation_preview`: fund via `policy_scope(Fund).find`, `authorize CapitalCall.new(fund:, entity: fund.entity), :new?`; `allocation`: `set_capital_call` + `authorize :show?` | `CapitalCallsController`, `CapitalCallPolicy` | X6, X7, X8 |
| 2 Tenant isolation | Excluded ids validated ⊂ this fund's commitments; plan queries scoped by call/fund | `CapitalCall` | X2, X10 |
| 3 Mass assignment | `excluded_commitment_ids: []`, `cover_shortfall` permitted on create only; `cap_at_undrawn`, `allocation_summary` never | `capital_call_params` | X9 |
| 4 No code from data | basis name used only as an account-entry `name` value (bound) | `Inputs` | N/A — no dynamic dispatch |
| 5 Injection | bound params / Arel only; no interpolation | `Inputs` | review |
| 6 Background jobs | jobs reload the call by id; no user-supplied ids | jobs | E24 |
| 7 Files and documents | N/A — no uploads | — | — |
| 8 AI / LLM | N/A — no AI | — | — |
| 9 Webhooks, tokens, links | N/A — none | — | — |
| 10 Rate limiting and cost | preview debounced; bounded queries; behind login | ① | H10 budget |
| 11 Audit and logging | call changes via `Trackable`/audited; remittances audited; no PII in logs | — | review |
| 12 Verification | Brakeman + bundler-audit; `features/security/capital_call_exclusions_security.feature` | — | X6–X10 |
| 13 Stored paths and merge fields | N/A — no stored paths | — | — |
| 14 File names from data | N/A | — | — |
| 15 Hosts and URLs | N/A | — | — |
| 16 Enforce at the endpoint | edit hides the picker AND `update` doesn't permit it | controller | E18 |
| 17 Impersonation | N/A — no credentials or privileged switches | — | — |
| 18 Second person on money | exclusions and cover are approval figures; maker–checker unchanged | `APPROVAL_FIGURES` | review (locked after create) |
| 19 Verification flags | N/A — none added | — | — |
| 20 Security events | N/A — no role/credential change | — | — |
| 21 PII and secrets | no new PII columns (names in json already on remittance) | — | — |
| 22 Emails that carry access | N/A — no email changes | — | — |
| 23 Front end | preview rendered by ERB (escaped); Stimulus sets `src` only | ① | E22 (HTML name shows as text) |
| 24 Inbound and switch-on | N/A — nothing behind a flag | — | — |

### Worked examples

The tables pass 30 rows across four feature files, so they live in
[business-rules.md](business-rules.md): H1–H14, E1–E26, X1–X10.

### Testing

- Cucumber only. Shared setup in business-rules.md; new steps in
  `features/step_definitions/capital_call_exclusions_steps.rb`, reusing fund/commitment/call
  steps from `features/step_definitions/capital_call.rb`.
- Every scenario carries `# <ID> — …`; code comments name the IDs of the paths they implement.

#### Changed during the build

| Log # | What changed | Why |
|---|---|---|
| 1 | `CapitalCallAllocationInputs/Calculator/Plan` became flat `CapitalCallAllocationInputs`, `CapitalCallAllocationCalculator`, `CapitalCallAllocationPlan` (with `CapitalCallAllocationPlan::Row`) | Every folder under `app/packs` is its own Zeitwerk root, so a `capital_call_allocation/` sub-folder would define top-level `Inputs` etc. |
| 2 | Migration version `20261122153000` | The dev database already had `20261122100000` recorded from another branch, so the first version was silently skipped |
| 3 | Exclusion errors are reported on `excluded_investors` (reader aliasing `excluded_commitment_ids`) and the no-participant error on `:base` with type `:no_participants` | Full messages read "Excluded investors must be …" as the proposal says; the preview can pick these errors out by key |
| 4 | `excluded_commitment_ids`, `cover_shortfall`, `cap_at_undrawn` are `attr_readonly` | Enforces "fixed at create" (E18, X9) in the model, not only in the controller |
| 5 | A remittance whose amount is recomputed on a call that doesn't use the allocation clears any `allocation_breakdown` | Keeps E11 true if a call's flag is ever turned off |
| 6 | `CapitalCallJob#generate` keeps today's `applicable_to` set when nothing is excluded | Calls without exclusions generate exactly the same set as before (zero commitments still counted as failed) |
| 7 | Participants (plan rows and `participating_commitments`) also need `folio_committed_amount_cents > 0` | Dev data has commitments with a fund-currency amount but a zero folio amount; no remittance can be saved for them, and an ICP plan was capping them to 0 and spreading their share (E27) |
| 8 | A capped row is cut to its room rounded down to whole cents at capping time | Cutting to the unrounded room left the stored lines up to a cent short of the capital called (E28) |
| 9 | Prosopite only scans controller actions, so job N+1s were checked by wrapping the real jobs in `Prosopite.scan` on dev data | No N+1 runs through the allocation code; the remaining ones are existing per-remittance FX and ICP lookups and custom-field form loads |
| 10 | Query budgets: preview ≤ 12 (measured 10), tab ≤ 8 (measured 7) | The first budgets left out the three queries every signed-in request makes (entity, user, roles) |
| 11 | The preview builds the call with its fund before assigning the form's fields | `amount_to_be_called` is monetized in the fund's currency; assigned first, it was silently 0 |
| 12 | The allocation tables show compact units (crores / lakhs / millions, chosen from the call's size) with a note; the checkbox line and the remittance card keep exact amounts | With exact rupees, eight money columns overflowed the call page and the form card (seen in the phase 2 UI review) |
| 13 | The form preview shows Investor, Undrawn, ① Base, Change, ⑥ Final, Own %; ② ④ ⑤ are one "Change" column there, and the Allocation tab keeps every step | The form card is too narrow for the step columns; the preview says the tab breaks each change down after saving |
| 14 | The Allocation tab shows Undrawn only for capped investors | Room is stored only on rows the cap cut; the tab never recalculates (D10) |
| 15 | The existing step "I create a Capital Call with investable call basis" scopes its Select2 click to **Applicable To** | Step 3 now has a second multi-select (Excluded investors), which made the old locator ambiguous |
| 16 | Post-deploy: import the new user-guide FAQs into FAQ Manager (was "None") | The guide gained FAQs and production's FAQ Manager is what the chatbot reads |
| 17 | Exclusions shown read-only on the edit form's step 1 (one line) and step 3 (with the shortfall switch), and on the call page: a line above the tabs (`_allocation_note`) plus two fields in the collapsed call card (E29, E30) | User feedback: on edit there was no hint of exclusions unless you reached step 3, and the call page showed none |
| 18 | The note's "See the Allocation tab" link scrolls to the tab strip (`#capital_call_tabs`) | The tab's frame is lazy and loads only when visible; a plain `?tab=` reload left it below the fold, unloaded |

### Risks and open questions

- **Fees can still take a capped investor above commitment** (D11) → documented; the cap
  line says "capital".
- **Notice templates printing the call-level %** → they show the call's %, not the
  investor's; proposal FAQ says so; templates using the remittance % are correct.
- **`ALTER TABLE capital_remittances ADD COLUMN json`** on a large table → MySQL 8 INSTANT
  add of a nullable column; LLD confirms `algorithm: :instant`.
- **A commitment added after generation** moves the others only on Recompute → same as
  today; journey already flags figures changes.
- Open questions: none — the brainstorm's open decisions are resolved in the proposal.

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| faq-import | all | `bin/rails guide_faqs:import_markdown` then `bin/rails guide_search:reindex` | The Capital Calls guide gained 14 FAQs; FAQ Manager is the master copy the chatbot reads | FAQ Manager lists "How do I leave an investor out of one capital call (excused investor)?" |
| qa-checklist | staging_in | Run qa-checklist.md on the staging build | Manual sign-off | Sign-off recorded |

The migration runs with the deploy; existing calls are untouched by design (D4) and nothing is behind a flag.
Written to `post_deploy_steps/capital-call-excluded-investors.md`.

### FAQ

| Question | Answer |
|---|---|
| Why no rake task to report historic over-calls? | Existing calls are deliberately never capped; a report is optional and can be a one-off query later. |
| What happens with `excused_folio_percentage`'s double counting? | Out of scope; noted in the brainstorm doc for a separate fix. |
