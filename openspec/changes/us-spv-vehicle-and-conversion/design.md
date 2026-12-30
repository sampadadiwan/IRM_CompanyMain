# US SPV vehicle, SPV template and IO → SPV — Design

> **Audience:** Engineering. **Companions:** [Proposal](proposal.md) · [Business rules](business-rules.md) · [Specs](specs/)
> **Planning phase — no code changes.** Design, not code.

## Contents
- [1. The idea](#1-the-idea): [What this adds](#what-this-adds) · [The idea in one picture](#the-idea-in-one-picture) · [Key concepts](#key-concepts) · [Walkthrough](#walkthrough-one-example-start-to-finish) · [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names): [Picture](#picture) · [What each box does](#what-each-box-does) · [One run](#one-run-end-to-end) · [Lifecycles](#lifecycles) · [What users see](#what-users-see) · [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box): [①](#-spv-template) · [②](#-spv-factory) · [③](#-allocated-opportunity-and-freeze) · [④](#-plan-preview) · [⑤](#-conversion-run) · [⑥](#-undo) · [⑦](#-spv-screens)
- [4. Reference](#4-reference): [Changes to existing models](#changes-to-existing-models-needs-your-approval) · [Class diagram](#class-diagram) · [Data model](#data-model-and-schema-changes) · [Contracts](#component-contracts) · [Notifications](#notifications) · [Cross-cutting](#cross-cutting-concerns) · [Worked examples](#worked-examples) · [Testing](#testing) · [Risks and open questions](#risks-and-open-questions) · [Post-deploy](#post-deploy-steps)

---

## 1. The idea

### What this adds

- A vehicle type and market on `funds`, plus SPV facts, templates and a conversion record in a new pack `app/packs/funds/spv`.
- Conversion follows "preview, confirm, job" and reuses `CapitalCommitmentCreate`, the operation behind the commitment screen.

### The idea in one picture

```mermaid
flowchart LR
    T["① Template<br/>settings chosen once"]
    O["③ Allocated IO<br/>who gets how much"]
    P["④ Preview<br/>what will happen"]
    R["⑤ Run<br/>create everything"]
    F["② SPV builder<br/>makes the empty SPV"]
    U["⑥ Undo<br/>remove it again"]
    V["⑦ Screens<br/>list and details"]
    T -- "settings" --> P
    O -- "allocations" --> P
    P -- "confirmed" --> R
    T -- "settings" --> F
    R -- "asks for SPV" --> F
    F -- "SPV" --> V
    R -- "record of rows" --> U
    U -- "unfreezes" --> O
```

### Key concepts

```mermaid
flowchart TB
    subgraph RULES["Set up once"]
        A["SPV template"]
    end
    subgraph REC["One deal"]
        B["IO + EOIs + allocations"] --> C["Plan: rows, blockers, warnings"]
        C --> D["Conversion record + lines"]
    end
    subgraph OUT["Result"]
        E["SPV fund + SPV settings"] --> G["Commitments + account numbers"]
    end
    A --> C
    D --> E
```

- The template supplies settings.
- One conversion record ties one IO to one SPV and lists every row it created.
- The SPV is an ordinary fund with one detail row.

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| SPV | A fund with `vehicle_type` "spv" | Northstar SPV I, LLC | `funds` |
| Market | Which country's rules apply: nil or "us" | us | `funds.market` |
| SPV settings | The SPV's facts | 506(b), cap 100 | `spv_settings` |
| Template | Defaults copied into a new SPV | US co-invest | `spv_templates` |
| IO | `InvestmentOpportunity` | Northstar Robotics | existing |
| EOI | `ExpressionOfInterest` | Lena, 260,000 | existing |
| Allocation | `allocation_amount_cents` on an EOI | 200,000 | existing |
| Plan | The computed preview | 3 rows | Not stored |
| Blocker / warning | Stops creation / only informs | cap exceeded / no KYC | Not stored |
| Conversion | One attempt to make an SPV from an IO | completed | `spv_conversions` |
| Line | One EOI → one commitment | Lena → F-0002 | `spv_conversion_lines` |
| Frozen | IO is read-only while its SPV exists | Allocate refused | Derived |
| Investor account number | `folio_id` of the commitment | F-0002 | existing |
| Unit class | An entry of `fund.unit_types` | Member | existing |
| Undo | Remove SPV and commitments | before any payment | `spv_conversions.status` |

#### Conversion

- **What:** the record of one "IO → SPV".
- **Why:** makes a repeat harmless and tells undo exactly what it made.

| Status | Meaning | Example |
|---|---|---|
| pending | Confirmed, job not done | double click lands here once |
| completed | SPV exists | 3 lines |
| failed | Nothing saved | a row rejected |
| undone | Removed by a user | wrong date |

**What it does NOT cover:** late investors (no top-up), re-allocation.

```mermaid
sequenceDiagram
    actor P as Priya
    participant A as CapHive
    P->>A: Confirm preview
    A-->>P: pending
    A->>A: job creates SPV and 3 commitments
    A-->>P: completed
    P->>A: Undo (nothing paid)
    A-->>P: undone, IO editable
```

**Rules**
- At most one pending or completed conversion per IO.
- A completed conversion whose fund was deleted counts as none.
- Failed and undone rows are kept as history.

### Walkthrough: one example, start to finish

- Setup: the [shared setup](business-rules.md#shared-setup). Legend: ✓ done · ● we are here, not done yet · ○ not started · ↺ reversed.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Day 1 | Priya saves a template | the template (①) is stored | ✓ Save template<br>**● Lock allocations**<br>○ Preview<br>○ Create SPV |
| 2 | Day 9 | Locks allocations, opens Create SPV | the opportunity (③) feeds the preview (④) | ✓ Save template<br>✓ Lock allocations<br>**● Preview**<br>○ Create SPV |
| 3 | Day 9 | Confirms with today's date by mistake | the run (⑤) asks the SPV builder (②) | ✓ Save template<br>✓ Lock allocations<br>✓ Preview<br>✓ Create SPV |
| 4 | Day 9 | Undoes it | undo (⑥) removes SPV and commitments | ✓ Save template<br>✓ Lock allocations<br>**● Preview**<br>↺ Create SPV |
| 5 | Day 9 | Confirms again; one row is rejected by a custom rule | the run (⑤) rolls everything back | ✓ Save template<br>✓ Lock allocations<br>✓ Preview<br>**● Create SPV** |
| 6 | Day 10 | Fixes the rule, confirms | the run (⑤) completes | ✓ Save template<br>✓ Lock allocations<br>✓ Preview<br>✓ Create SPV |

```
SPV details — Northstar SPV I, LLC      [Undo creation]
Created from: Northstar Robotics   Exemptions 506(b) · 3(c)(1)   Investors 3 of 100
```

**What to notice**
- Nothing exists until confirm (row 2).
- A mistake costs one click while unpaid (row 4).
- A failure leaves no half-built SPV (row 5).

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | SPV is a fund | Everything built for funds works | [②](#-spv-factory) |
| 2 | One plan | Preview and run use the same code | [④](#-plan-preview) |
| 3 | Conversion record | Idempotency and undo | [⑤](#-conversion-run) |
| 4 | Freeze | SPV and IO cannot drift | [③](#-allocated-opportunity-and-freeze) |

**FAQ**

| Question | Answer |
|---|---|
| Does anything block existing users? | Only an IO that has an SPV, and only for firms with the feature on |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    T["① SpvTemplate<br/><i>holds defaults</i>"]:::new
    O["③ InvestmentOpportunity + EOIs<br/><i>source and freeze</i>"]:::mod
    P["④ SpvConversionPlan<br/><i>rows, blockers</i>"]:::new
    R["⑤ SpvConversionJob<br/><i>creates all or nothing</i>"]:::new
    F["② SpvFactory<br/><i>builds the fund</i>"]:::new
    U["⑥ SpvConversionUndo<br/><i>removes it</i>"]:::new
    V["⑦ SpvsController + Fund page<br/><i>list and card</i>"]:::mod
    T -- "template" --> P
    O -- "approved EOIs" --> P
    P -- "conversion (pending)" --> R
    T -- "defaults" --> F
    R -- "call(template, name)" --> F
    F -- "Fund + SpvSetting" --> V
    R -- "spv_conversion_lines" --> U
    U -- "status undone" --> O
    click T "#-spv-template"
    click F "#-spv-factory"
    click O "#-allocated-opportunity-and-freeze"
    click P "#-plan-preview"
    click R "#-conversion-run"
    click U "#-undo"
    click V "#-spv-screens"
```

Colour: **green** new, **amber** modified. `CapitalCommitmentCreate` (grey, reused) runs inside ⑤. Files: [lld.md](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When | Decides |
|---|---|---|---|---|---|
| ① | Template | `SpvTemplate` | Stores defaults | request | validity |
| ② | SPV builder | `SpvFactory` | Fund, settings, unit class, fee terms, document templates | request or job | — |
| ③ | Source | `InvestmentOpportunity`, `ExpressionOfInterest`, policies | Gives rows; refuses edits when frozen | request | frozen? |
| ④ | Preview | `SpvConversionPlan` | Computes rows, blockers, warnings | request and job | can create? |
| ⑤ | Run | `SpvConversionJob`, `SpvConversionRun` | Writes everything | job | success / failed |
| ⑥ | Undo | `SpvConversionUndo` | Removes SPV and commitments | request | undoable? |
| ⑦ | Screens | `SpvsController`, `spvs/_details` | Lists and shows | request | — |

### One run, end to end

```mermaid
sequenceDiagram
    actor P as Priya
    participant C as SpvConversionsController
    participant PL as SpvConversionPlan
    participant J as SpvConversionJob
    participant F as SpvFactory
    participant CC as CapitalCommitmentCreate
    P->>C: new (preview)
    C->>PL: build(io, template, name, date)
    PL-->>P: rows, blockers, warnings
    P->>C: create
    C->>PL: build again
    C->>C: insert conversion (active_io_id)
    C->>J: enqueue(conversion_id)
    J->>J: lock row, pending only
    J->>PL: build again
    J->>F: call(template, name, currency)
    loop each row
        J->>CC: call(commitment)
    end
    J-->>P: UserAlert
```

### Lifecycles

Stored in `spv_conversions.status`.

```mermaid
stateDiagram-v2
    [*] --> pending: confirm
    pending --> completed: job<br/>succeeds
    pending --> failed: blocker or<br/>save error
    completed --> undone: undo
    failed --> [*]
    undone --> [*]
```

### What users see

| Where | Today | After | Who |
|---|---|---|---|
| Sidebar › Funds | Funds | adds SPVs | admin, employee of an SPV firm |
| IO page › Allocation menu | Allocate, Lock | adds Create SPV / View SPV | admin |
| Fund page Overview | Fund details | adds SPV details card (SPVs only) | firm users |

Main journey (preview):

```
① [18 Investors] [18 Commitments] [$1,999,999.92] [2 Warnings]
② SPV name ____   Template ▼   Commitment date ____
③ Investor | EOI | Commitment | Account | KYC | Note
④ [Create SPV]  [Back]
```

| Step | The user… | They see |
|---|---|---|
| ① | reads totals | stats cards equal to the table totals |
| ② | changes template, name or date | table refreshes in its frame |
| ③ | checks rows | blockers in a danger alert above |
| ④ | clicks Create SPV | action-summary popup, then a status page |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| SPVs | index | funds index header + capital_calls/_index table | SPVs | none | list frame | SPVs, committed | existing filter + search by name | New SPV, Templates | title ⓘ, empty state | mw-100 |
| Templates | index | capital_calls/_index | SPVs › Templates | none | list frame | none | name search | New, Edit | title ⓘ, empty state | mw-100 |
| Template / New SPV form | form | capital_calls/_form (`FormCard`) | yes | none | full page | none | — | Save | field tooltips | form width |
| Preview | index | capital_calls/_index | IOs › name › Create SPV | none | plan frame reloads on change | Investors, Commitments, Total, Warnings | none (all rows) | Create SPV, Back | title ⓘ, column tooltips | mw-100 |
| Conversion status | show | capital_calls/show | yes | none | frame refresh until final | none | — | View SPV | what's next | mw-100 |
| SPV details card | card | funds/_show table | fund's | existing | frame | none | — | Undo creation | EIN, cap tooltips | existing |

- Popups for Create SPV and Undo use the action-summary cards (KYC "Request Updates" is the reference), 3-4 cards, tints blue / green / red.

### Design decisions

**At a glance**

| # | Decision | Why |
|---|---|---|
| D1 | Two columns on `funds`; other facts in `spv_settings` | Keeps the wide table stable |
| D2 | A conversion table with `active_io_id` unique | Idempotency in the database |
| D3 | Preview and run share `SpvConversionPlan` | Cannot disagree |
| D4 | Call `CapitalCommitmentCreate`, not `InvestorOnboard` | The wizard creates a new stakeholder and KYC |
| D5 | Background job, one transaction | Slow and must be all or nothing |
| D6 | Freeze the IO by policy | Record and SPV cannot drift |
| D7 | Investor cap counted at creation | Only point this change creates investors |

#### D1. Where SPV facts live
- **Problem:** structure, state, EIN, exemptions, cap and target company need a home.
- **Decision:** `funds.vehicle_type`, `funds.market`; the rest in `spv_settings` (one per SPV).
- **Why:** follows `evergreen_fund_settings`; only SPVs carry the data; the fund stays the vehicle.
- **Not chosen:** eight columns on `funds` — every fund pays; `json_fields` — user-editable, unvalidated.
- **Where:** `spv_settings`. `first_sale_date` stays with `us-spv-filings`.

#### D2. Idempotency
- **Problem:** double click, job retry.
- **Decision:** `active_io_id` = IO id while pending or completed, null otherwise; unique index.
- **Why:** NULLs are not unique in MySQL or SQLite; the database, not a check, decides.
- **Not chosen:** checking before insert — races.
- **Where:** `spv_conversions`.

#### D3. One plan
- **Problem:** data changes between preview and confirm.
- **Decision:** the job rebuilds the plan and refuses on any blocker.
- **Why:** one rule set; sibling onboarding adds its checks in one place.
- **Not chosen:** storing the preview — goes stale.
- **Where:** `SpvConversionPlan`.

#### D4. Which operations are reused
- **Problem:** us_spv.md says to reuse the `InvestorOnboard` wizard steps.
- **Decision:** reuse `CapitalCommitmentCreate` per row; reuse the `EoiApprove` lookup (name + email) for relationship-manager EOIs.
- **Why:**
  - `InvestorOnboard` refuses an existing stakeholder unless the input is a sheet row, and always creates a KYC.
  - Its result shape is one stakeholder, one form.
- **Not chosen:** adding a third mode to the wizard — changes a working flow.
- **Where:** `SpvConversionRun`.

#### D5. Job and transaction
- **Problem:** 100 commitments create folders, access rights and search updates.
- **Decision:** `SpvConversionJob`; one `requires_new` transaction inside `DeferJobsToCommit.during`.
- **Why:** same all-or-nothing pattern as `InvestorOnboard`.
- **Not chosen:** one job per row — leaves half an SPV.
- **Where:** `SpvConversionRun`.

#### D6. Freeze
- **Problem:** `InvestmentOpportunityJob` resets every allocation and does not check `lock_allocations`.
- **Decision:** policies refuse EOI and allocation changes while `spv_converted?`; the job returns early too.
- **Why:** undo is the one way to change.
- **Not chosen:** warn only — SPV and IO silently differ.
- **Where:** `ExpressionOfInterestPolicy`, `InvestmentOpportunityPolicy`, `InvestmentOpportunityJob`.

#### D7. Cap
- **Problem:** 3(c)(1) limits owners.
- **Decision:** block when distinct investors exceed `max_investors`; the last rows over are named.
- **Why:** counts stakeholders, not look-through owners (stated in the tooltip).
- **Not chosen:** ongoing enforcement on every commitment screen — changes existing models; later (G14).
- **Where:** `SpvConversionPlan`.

**FAQ**

| Question | Answer |
|---|---|
| Why is currency not on the template? | The SPV takes the IO's currency; a direct New SPV takes the firm's |
| Does the job recheck the user? | Yes, `SpvConversionPolicy#create?` |

---

## 3. One card per box

### ① SPV template

| Owns | Reads | Produces |
|---|---|---|
| `spv_templates` | the firm's funds (source) | defaults |

- Routes: `resources :spv_templates` (no destroy; `archived` hides it).
- `source_fund_id` validated with `validate_parent_in_own_firm`.
- **Worked examples:** H1, X1, X2, X4 ([§1](business-rules.md#1-vehicle-and-templates--phase-1)).

| FAQ | Answer |
|---|---|
| CapHive-provided global templates? | Not now; open question 5 |

### ② SPV factory

| Owns | Reads | Produces |
|---|---|---|
| SPV creation | template | `Fund`, `SpvSetting`, `FundUnitSetting`, copied documents |

- Fund: `vehicle_type` spv, `market`, `unit_types` = default unit class, `folio_id_prefix`, `auto_folio_id` flag on.
- Fee terms reuse `fund_unit_settings` (`management_fee`, `setup_fee`, `carry`), named after the unit class.
- Documents: source fund templates with owner tags "Commitment Template", "Call Template", "SOA Template", "Investor Statement Template", "Distribution Template"; file re-attached, never shared.
- Formulas, ledger chart and checklists are not copied.
- **Worked examples:** H2, E2, E3, X3.

| FAQ | Answer |
|---|---|
| Why not "Copy formulas"? | It is support-only and an SPV needs none to close |

### ③ Allocated opportunity and freeze

| Owns | Reads | Produces |
|---|---|---|
| frozen rule | `spv_conversions` | refusals |

- `InvestmentOpportunity#spv_converted?`: a pending or completed conversion whose fund is nil (pending) or not deleted. Memoised per request.

| Action | Policy refusal |
|---|---|
| EOI create, update, approve/unapprove (one toggle action), allocate, destroy | `ExpressionOfInterestPolicy` |
| IO allocate, toggle lock_allocations, destroy | `InvestmentOpportunityPolicy` |
| Re-allocation job already queued | `InvestmentOpportunityJob` returns |

- **Worked examples:** E16, X16, X17 ([§3](business-rules.md#3-create-freeze-and-undo--phase-3)).

| FAQ | Answer |
|---|---|
| Are EOI locks enforced today? | Yes: `accepting_eois?` in `ExpressionOfInterestPolicy`. us_spv.md gap G1 is out of date |

### ④ Plan (preview)

| Owns | Reads | Produces |
|---|---|---|
| nothing stored | IO, approved EOIs, investors, KYCs, fund names | rows, blockers, warnings, totals |

```mermaid
flowchart TD
    A{"EOI has<br/>a KYC?"} -- "yes" --> B["investor =<br/>KYC's investor"]
    A -- "no" --> C{"made by<br/>an RM?"}
    C -- "yes" --> D{"found by<br/>name + email?"}
    D -- "no" --> E["blocker"]
    D -- "yes" --> F["that investor"]
    C -- "no" --> G["EOI's investor"]
```

- Why KYC first: `EoiApprove` repoints an RM's KYC to the client but leaves `eoi.investor_id` as the RM.
- No KYC on the EOI: use the investor's latest verified, else latest; more than one adds a warning; none means a commitment without KYC.
- Amount = `allocation_amount_cents`, entered as `orig_folio_committed_amount` in the fund currency.
- Account numbers shown are provisional: `next_folio_id` + row index on an empty SPV.
- Rows ordered by EOI id, so the preview and the run number alike.
- **Worked examples:** H5, E5–E11, X10–X13 ([§2](business-rules.md#2-preview--phase-2)).

| FAQ | Answer |
|---|---|
| Two EOIs from one investor? | Two commitments, one cap slot, a warning |

### ⑤ Conversion run

| Owns | Reads | Produces |
|---|---|---|
| `spv_conversions`, lines | the plan | SPV, commitments |

| Aspect | Choice |
|---|---|
| Queue | default |
| Retry | none; failure is recorded and shown |
| Idempotency | row lock, `pending` only |
| Transaction | one, jobs deferred to commit |

```mermaid
sequenceDiagram
    participant J as Job
    participant D as Database
    J->>D: lock conversion
    J->>D: begin
    J->>D: SPV, commitments, lines
    D-->>J: row 7 invalid
    J->>D: rollback
    J->>D: status failed, active_io_id null
    J-->>J: UserAlert names the investor
```

- **Worked examples:** H6, H7, H10, E12–E15, X14, X15.

| FAQ | Answer |
|---|---|
| Does creating email investors? | Once: `SpvMemberNoticeJob` tells each what to do next (H16). Access rights keep `notify` false; no KYC is created |

### ⑥ Undo

| Owns | Reads | Produces |
|---|---|---|
| removal | lines, fund records | status undone |

```mermaid
flowchart TD
    A["Undo"] --> B{"any payment or<br/>collected amount?"}
    B -- "yes" --> X["refuse: money"]
    B -- "no" --> C{"units, entries,<br/>distributions or<br/>extra commitments?"}
    C -- "yes" --> Y["refuse: records"]
    C -- "no" --> D["destroy commitments,<br/>destroy fund,<br/>mark undone"]
```

- All checks are `exists?`. Removal is soft delete (existing paranoia), one transaction, fund row locked.
- Investors, KYCs and investor logins are kept.
- **Worked examples:** H8, H9, E17, X18, X19.

| FAQ | Answer |
|---|---|
| Signed documents? | Removed with the commitment; open question 2 |

### ⑦ SPV screens

| Owns | Reads | Produces |
|---|---|---|
| `spvs` pages, details card | `policy_scope(Fund)` where `vehicle_type` spv | HTML |

| Verb and path | Action | Policy |
|---|---|---|
| GET /spvs | list | `SpvPolicy#index?` + fund scope |
| GET, POST /spvs/new, /spvs | new SPV from template | `SpvPolicy#create?` |
| GET /investment_opportunities/:id/spv_conversion/new | preview | `SpvConversionPolicy#create?` |
| POST …/spv_conversion | confirm | same |
| GET /spv_conversions/:id | status | `#show?` |
| DELETE /spv_conversions/:id | undo | `#destroy?` |
| GET /funds/:id/edit, PATCH /funds/:id | the SPV facts, a step of the fund's form, saved with the fund or not at all | `FundPolicy#update?` + `SpvSettingPolicy#update?` |
| GET /spvs/:id/edit | redirects to the fund's form (old links) | `SpvSettingPolicy#edit?` |

| Role | List / card | Templates, create, undo |
|---|---|---|
| Company admin | yes | yes |
| Employee | funds they can see | no |
| Investor | no (sees the fund as usual) | no |
| Other firm | no | no |

- **An SPV is a fund, so its facts are shown and edited with the fund** (2026-12-30, [mocks](mocks-spv-in-fund-form.html)): the card sits in the fund details panel, as an open-ended fund's does; Undo SPV creation is in the Actions menu. The declaration keeps its own screen: changing it can block accepted investors, so it has its own confirm popup.
- **Worked examples:** H3, H4, E1, E4, H14, X5–X9, X29, X30.

| FAQ | Answer |
|---|---|
| Is the SPV card shown to investors? | No |

---

## 4. Reference

### Changes to existing models (needs your approval)

| # | Existing thing | Change | Effect when not an SPV |
|---|---|---|---|
| 1 | `funds` table | add `vehicle_type`, `market` | null |
| 2 | `Fund` | inclusion validations, `spv?`, `has_one :spv_setting` (dependent destroy) | none |
| 3 | `InvestmentOpportunity` | `has_many :spv_conversions`, `spv_converted?` | false |
| 4 | `ExpressionOfInterestPolicy` | refuse changes when converted | none |
| 5 | `InvestmentOpportunityPolicy` | refuse `allocate?`, lock toggle, `destroy?` when converted | none |
| 6 | `InvestmentOpportunityJob` | return when converted | none |
| 7 | `EntityEnabled` | add `enable_spv` flag at the end | off |
| 8 | Views | IO `_show` menu, fund `_show` card, sidebar | hidden |
| 9 | `filter_parameter_logging`, `DevPiiScrubber` | add `ein` | none |

- **Not changed:** `CapitalCommitment`, `Investor`, `InvestorKyc`, `AccountEntry`, `FundPolicy`, mailers, uploads.
- #3 to #6 add one `exists` query per IO/EOI request.

### Class diagram

```mermaid
classDiagram
    namespace Spv {
        class SpvTemplate { <<Model>> }
        class SpvSetting { <<Model>> }
        class SpvConversion { <<Model>> +active() +undone!() }
        class SpvConversionLine { <<Model>> }
        class SpvFactory { <<Service>> +call(template, name, currency, user) }
        class SpvConversionPlan { <<Service>> +rows() +blockers() +warnings() }
        class SpvConversionRun { <<Service>> +call(conversion) }
        class SpvConversionUndo { <<Service>> +call(conversion, user) }
        class SpvConversionJob { <<Job>> +perform(conversion_id) }
        class SpvConversionsController { <<Controller>> }
        class SpvsController { <<Controller>> }
        class SpvTemplatesController { <<Controller>> }
        class SpvConversionPolicy { <<Policy>> }
    }
    namespace Funds {
        class Fund { <<Model>> +spv?() }
        class CapitalCommitmentCreate { <<Service>> }
    }
    SpvConversionJob --> SpvConversionRun
    SpvConversionRun --> SpvConversionPlan
    SpvConversionRun --> SpvFactory
    SpvConversionRun --> CapitalCommitmentCreate
    SpvFactory --> Fund
    SpvFactory --> SpvSetting
    SpvConversion --> SpvConversionLine
```

### Data model and schema changes

```mermaid
erDiagram
    funds ||--o| spv_settings : has
    spv_templates ||--o{ spv_settings : seeded
    investment_opportunities ||--o{ spv_conversions : converted_by
    spv_conversions ||--o{ spv_conversion_lines : has
    funds ||--o{ spv_conversions : results
    funds { string vehicle_type "NEW" string market "NEW" }
    spv_settings { bigint id PK bigint entity_id FK bigint fund_id FK bigint spv_template_id FK string target_company string structure string formation_state string ein string exemption string ic_exemption int max_investors string default_unit_type string fund_close_name }
    spv_templates { bigint id PK bigint entity_id FK string name string market string structure string formation_state string exemption string ic_exemption int max_investors string default_unit_type string fund_close_name string folio_id_prefix decimal management_fee decimal setup_fee decimal carry bigint source_fund_id FK boolean archived }
    spv_conversions { bigint id PK bigint entity_id FK bigint investment_opportunity_id FK bigint active_io_id UK bigint fund_id FK bigint spv_template_id FK bigint user_id FK string fund_name date commitment_date string status string error_message datetime completed_at datetime undone_at bigint undone_by_id }
    spv_conversion_lines { bigint id PK bigint entity_id FK bigint spv_conversion_id FK bigint expression_of_interest_id FK bigint investor_id FK bigint investor_kyc_id FK bigint capital_commitment_id FK decimal amount_cents }
```

**Indexes:** `funds(entity_id, vehicle_type)`; `spv_settings(fund_id)` unique; `spv_templates(entity_id, name)` unique; `spv_conversions(active_io_id)` unique, `(investment_opportunity_id)`, `(fund_id)`; `spv_conversion_lines(spv_conversion_id, expression_of_interest_id)` unique.

**Schema changes** — column-level what and why is in [lld.md Schema Detail](lld.md#schema-detail).

| Table | Why it changes |
|---|---|
| `funds` | Every later rule asks "is this an SPV, in which market?" |
| `spv_settings` (new) | SPV-only facts |
| `spv_templates` (new) | Reusable defaults |
| `spv_conversions` (new) | Idempotency, status, undo, history |
| `spv_conversion_lines` (new) | Exactly what was created |

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ④ | template attributes | read only |
| ③ → ④ | `approved` EOIs with allocation > 0 | read only |
| ④ → ⑤ | pending `SpvConversion` | ids only to the job |
| ① → ② | template values | copied, never referenced for behaviour |
| ⑤ → ② | `SpvFactory.call` | inside caller's transaction |
| ② → ⑦ | `Fund` + `SpvSetting` | read only |
| ⑤ → ⑥ | lines | undo trusts lines, not guesses |
| ⑥ → ③ | status `undone`, `active_io_id` null | — |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| SPV created / failed | job ends | the user who confirmed | in-app alert (`ApplicationJob#send_notification`) | no | on | job acts only on `pending` |

- Investors: told once by `SpvMemberNotifier` (bell and email, H16, E26). Commitment access rights keep `notify` false; no KYC, no KYC email.
- Undo: flash only.
- Investor emails about allocation stay the existing IO buttons. No mailer changes.

### Cross-cutting concerns

#### Transactions and queries
- Run: one transaction (D5). Undo: one transaction. Plan: read only.

#### Exception handling and monitoring

| Failure | Handling |
|---|---|
| Row invalid | rollback, status failed, alert names the investor |
| Unexpected error | rollback, failed, re-raised to error reporting |
| Job lost | status page offers "Retry" after 15 minutes (re-enqueue; pending only) |

#### Architecture and design patterns

| # | Pattern | How applied | Existing example | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | new pack `funds/spv` depends on core, funds | `funds/evergreen` | all |
| 2 | Thin controllers | services with `.call` | `InvestorOnboard` | ② ⑤ ⑥ |
| 3 | Single responsibility | plan, run, undo, factory apart | — | ④ ⑤ ⑥ |
| 4 | Reuse | `CapitalCommitmentCreate`, `FundFolioIds`, `fund_unit_settings`, `DeferJobsToCommit` | — | ② ⑤ |
| 5 | Configuration as data | firm templates; no global default yet | ValidationRule | ① |
| 6 | State machine | conversion statuses, `audited` | — | ⑤ |
| 7 | Append-only | failed and undone rows kept | — | ⑤ |
| 8 | Background work | idempotent job | — | ⑤ |
| 9 | Notifications | in-app alert only | fund jobs | ⑤ |
| 10 | UI | Turbo frames, `FormCard`, action-summary | capital calls | ⑦ |
| 11 | Queries | SQL aggregates, no new Ransack attributes | — | ⑦ |
| 12 | AI | not needed | — | — |
| 13 | Rollout | per firm `enable_spv`, 3 phases | — | — |
| 14 | YAGNI / DRY | no checklist engine, no global templates | — | — |

#### Performance

| Page / job | Rows | Query budget | Preloads | Per-row lookups avoided |
|---|---|---|---|---|
| SPVs list | 10–200 | ≤ 15 | `includes(:spv_setting)`; `group(:fund_id).distinct.count(:investor_id)` | investor count, policy |
| Templates list | < 30 | ≤ 10 | `includes(:source_fund)` | — |
| Template / New SPV form | — | ≤ 10 | — | — |
| Preview | 3–500 EOIs | ≤ 20 | EOIs `includes(:investor, :investor_kyc, user: :roles)`; investors by name+email and KYCs by investor in one query each | KYC, RM, investor |
| Conversion status | 1 | ≤ 8 | — | — |
| SPV details card | 1 | ≤ 4 added | one distinct count | — |
| IO page / EOI list | existing | +1 | `spv_converted?` memoised | per-row policy check |
| Undo | ≤ 500 | 6 checks + writes per commitment | `find_each` | — |
| Run job | ≤ 500 | writes grow per row by design (callbacks of `CapitalCommitmentCreate`); plan reads ≤ 20 | as preview | reads |

- `compute_percentage` runs once per commitment (an UPDATE over the SPV's commitments): acceptable at SPV size; measured in phase 3.

#### Security

| # | Item | How met | Where | Test |
|---|---|---|---|---|
| 1 | Authorization | every action authorizes; loads via `policy_scope` | new policies | X7–X9 |
| 2 | Tenant isolation | `entity_id` readonly; template, source fund, IO checked same firm | models | X4, X7 |
| 3 | Mass assignment | `vehicle_type`, `market`, status never permitted | controllers | X5 |
| 4 | No code from data | N/A — no dynamic dispatch | — | — |
| 5 | Injection | bound parameters; no new Ransack attributes | — | Brakeman |
| 6 | Background jobs | id only; reload; re-check policy | ⑤ | E13 |
| 7 | Files and documents | copies of own firm's templates only | ② | H2, X4 |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | N/A — none | — | — |
| 10 | Rate limiting | one active conversion per IO | ⑤ | E12 |
| 11 | Audit and logging | `audited` on templates, settings, conversions; `user_id`, `undone_by_id` | models | H6, H8 |
| 12 | Verification | Brakeman, bundler-audit, security feature | — | S |
| 13 | Stored paths / merge fields | N/A — none stored | — | — |
| 14 | File names from data | N/A — no file paths from input | — | — |
| 15 | Hosts and URLs | N/A — none | — | — |
| 16 | Endpoint enforcement | freeze and feature flag in policies | ③ | X6, X16, X17 |
| 17 | Impersonation | support acts as the client only as today; `user_id` recorded; `SupportImpersonation` rules unchanged | ⑤ | X9 |
| 18 | Second person on money | N/A — no payouts or bank details; amounts copied from approved allocations | — | — |
| 19 | Verification flags | nothing verified or approved by conversion | ⑤ | H7 |
| 20 | Security events | N/A — no role, credential or export change | — | — |
| 21 | PII and secrets | `ein` encrypted, masked, filtered, scrubbed | `SpvSetting` | H4 |
| 22 | Emails | N/A — none | — | E15 |
| 23 | Front end | ERB escaping; popup text built with `tag` helpers | ⑦ | H5 |
| 24 | Inbound and switch-on | `enable_spv` switched per firm after deploy | post-deploy | X6 |

### Worked examples

All H/E/X rows are in [business-rules.md](business-rules.md): H1–H10, E1–E17, X1–X19.

### Testing

- Cucumber only, Playwright; every When-step drives the screen; forged requests are sent from the signed-in page.
- New steps in `features/step_definitions/spv_steps.rb`; reuse IO, EOI, fund steps.
- Every scenario and branch carries its ID.

### Risks and open questions

- Soft-deleted SPV keeps its name free but its folios deleted → a re-created SPV starts at F-0001 again; acceptable because nothing was paid.
- Investors see the SPV in the portal as soon as commitments exist → stated in the confirm popup.
- Sibling changes may also add `enable_spv` or `funds` columns → first to merge adds them; the other reuses.
- `FundPolicy#destroy?` is support-only; undo has its own policy, so it does not loosen it.

| # | Open decision | Current thinking | Status |
|---|---|---|---|
| 1 | SPV facts in `spv_settings` or on `funds`? | table | needs you |
| 2 | Refuse undo once a document is e-signed? | today's rule: money only; recommend also refusing | needs you |
| 3 | One commitment per EOI, or per investor? | per EOI | needs you |
| 4 | Create blank KYCs like the wizard? | no; onboarding change owns it | needs you |
| 5 | CapHive-provided templates? | not now | deferred |
| 6 | Cap 100 by default for 3(c)(1); blank for 3(c)(7) — counsel to confirm | as stated | needs counsel |
| 7 | Undo by company admin only? | yes | needs you |
| 8 | Differences from the mocks (see proposal) | accept | needs you |

### Post-deploy steps

| Step id | Environment | What to do | Why | Done when |
|---|---|---|---|---|
| enable-spv-pilot | production_us | Support switches on `enable_spv` for the pilot firm in the firm's feature settings | off by default | firm sees SPVs menu |
| enable-spv-staging | staging_in | same, for the QA firm | QA checklist | menu visible |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | The changes table, then D2, D4, D6 |
