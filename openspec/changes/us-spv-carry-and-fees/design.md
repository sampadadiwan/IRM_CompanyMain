# US SPV Fees and Carry on Distributions — Design

> **Audience:** Engineering. **Companions:** [Proposal](proposal.md) · [Spec](specs/funds/spv-carry-and-fees/spec.md) · [LLD](lld.md) · [Mocks](mocks.html)
> **Planning only — no code changes.** Based on reading the code on `spv_phase0`; nothing was run.

**Small changes to existing code need your approval: [table](#changes-to-existing-code-needs-approval).**

## Contents

- [1. The idea](#1-the-idea): [What this adds](#what-this-adds) · [Picture](#the-idea-in-one-picture) · [Key concepts](#key-concepts) · [Walkthrough](#walkthrough-one-example-start-to-finish) · [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names): [Picture](#picture) · [Boxes](#what-each-box-does) · [One run](#one-run-end-to-end) · [Lifecycles](#lifecycles) · [What users see](#what-users-see) · [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box): [①](#-terms) · [②](#-history) · [③](#-waterfall) · [④](#-preview) · [⑤](#-create) · [⑥](#-distribution) · [⑦](#-working)
- [4. Reference](#4-reference): [Class diagram](#class-diagram) · [Schema](#data-model-and-schema-changes) · [Existing code](#changes-to-existing-code-needs-approval) · [Contracts](#component-contracts) · [Notifications](#notifications) · [Cross-cutting](#cross-cutting-concerns) · [Worked examples](#worked-examples) · [Testing](#testing) · [Risks and open questions](#risks-and-open-questions) · [Post-deploy](#post-deploy-steps)

## 1. The idea

### What this adds

- A calculator that splits a US SPV payout into fees, money back and carry, per investor.
- It writes the deductions as account entries plus distribution fee lines, the pattern evergreen funds already use (`Crystalliser`, `DealingSettlement`).
- The existing distribution then does everything else.

### The idea in one picture

```mermaid
flowchart LR
    A["① Terms<br/>fee and carry rates"]
    B["② History<br/>paid in, paid out"]
    C["③ Waterfall<br/>splits each share"]
    D["④ Preview<br/>shows, saves nothing"]
    E["⑤ Create<br/>saves all or nothing"]
    F["⑥ Distribution<br/>pays the net"]
    G["⑦ Working<br/>explains each cent"]
    A -- "rates" --> C
    B -- "totals so far" --> C
    C -- "rows" --> D
    D -- "confirmed" --> E
    E -- "deductions" --> F
    E -- "saved rows" --> G
    G -- "must match" --> F
```

### Key concepts

```mermaid
flowchart TB
    subgraph IN["Known before"]
        R["Unit class rates"]
        P["Paid in"]
    end
    subgraph RUN["One payout"]
        S["Share"] --> F["Fees"] --> M["Money back"] --> PR["Profit"] --> K["Carry"]
    end
    R --> F
    R --> K
    P --> M
    K --> N["Net to investor"]
```

Amounts are H1 (no fees). The two fee rows are H2, where profit is $147,000 and carry $29,400.

| Concept | What it is | Example (Asha) | Stored in |
|---|---|---|---|
| US SPV | `Fund#us_spv?` | Northstar SPV I | `funds.vehicle_type`, `market` |
| Unit class | Group with three rates | Member: 1 / 2 / 20% | `fund_unit_settings` |
| Share | Her part of the payout by commitment % | $250,000 | `spv_waterfall_lines.share_cents` |
| Paid in | All verified money received from her, fees included | $100,000 | `capital_commitments.collected_amount_cents` |
| Setup fee | One-off % of commitment | $1,000 | line |
| Management fee | Yearly % of commitment × days ÷ 365 | $2,000 | line |
| Money back | Paid in, not yet returned | $100,000 | line |
| Profit | Share − fees − money back | $150,000 | line |
| Carry | Class rate × profit so far − carry already taken | $30,000 | line and `account_entries` |
| Working | The saved table of one payout | 3 lines | `spv_waterfalls`, `spv_waterfall_lines` |
| Account entry | A dated amount on an investor's account | "Carried Interest Paid" | `account_entries` |
| Fee line | Tells a distribution which entries to deduct | type Expense | `distribution_fees` |
| Tie-out | Payments equal the working | 220,000 = 220,000 | Not stored |
| Fee payable | What the SPV owes the manager in its books | $600,000 | Derived by the fund ledger |

#### Waterfall

- **What:** the order money is paid. **Why:** investors get their money back before the manager shares profit.
- **Arithmetic per investor** (all figures to date, this payout included):

```
fees now       = setup (if ticked) + commitment × rate × days ÷ 365
after fees     = share − fees now
money back now = smaller of: after fees | paid in − money back so far
profit now     = after fees − money back now
profit to date = max(0, all shares − all fees − paid in)
carry due      = profit to date × carry rate
carry now      = max(0, carry due − carry taken before), at most after fees
net            = after fees − carry now
```

| Kind of payout | Example (Asha) | Carry |
|---|---|---|
| Full exit | share 250,000 | 30,000 |
| First of two | share 75,000 | 0 |
| Second of two | share 175,000 | 30,000 |
| Loss | share 60,000 | 0 |

- **Does not cover:** hurdle, catch-up, tiers, clawback collection, in-kind.

```mermaid
sequenceDiagram
    participant X as Payout
    participant W as Waterfall
    participant M as Manager
    participant A as Asha
    X->>W: share 250,000
    W->>A: money back 100,000
    W->>M: carry 30,000 of profit 150,000
    W->>A: rest of profit 120,000
```

**Rules:** uses today's class rate on profit to date; warns if the rate differs from an earlier payout; carry never goes below 0; excess earlier carry is shown, not collected.

#### Maker–checker

- **What:** with the firm's existing setting on, whoever prepared a distribution can't approve it. **Why:** carry pays the firm itself.
- Creating a payout here makes that person a preparer, through the existing `ApprovalFigureWatch`. No new rule. **Not covered:** with the setting off, one person can do both, as today.

### Walkthrough: one example, start to finish

Northstar SPV I: Asha $100,000 (5%), Ben $500,000 (25%), Chen $1,400,000 (70%). Carry 20%. Fees were taken on the call. ✓ done, ● we are here (not done yet), ○ later.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Mar 11, 2030 | Priya enters $5,000,000 | the history (②) finds Ben $100,000 short; the preview (④) lists it | **● Preview payout**<br>○ Create distribution<br>○ Approve<br>○ Pay |
| 2 | Mar 12 | She records Ben's wire, previews again | the waterfall (③) gives carry $600,000 | Same as row 1, now clean |
| 3 | Mar 12 | She creates it, dated Mar 10 by mistake | create (⑤) saves working, entries, lines | ✓ Preview payout<br>✓ Create distribution<br>**● Approve**<br>○ Pay |
| 4 | Mar 13 | Changing the date is refused, so she deletes it | the working (⑦) and entries go too | **● Preview payout**<br>○ Create distribution<br>○ Approve<br>○ Pay |
| 5 | Mar 13 | She creates it again for Mar 15 | as row 3 | Same as row 3 |
| 6 | Mar 14 | Dev approves | the working (⑦) matches the payments | ✓ Preview payout<br>✓ Create distribution<br>✓ Approve<br>**● Pay** |
| 7 | Mar 15 | Investors paid $4,400,000 | existing bank file and notices | ✓ all four |

```
Fees & Carry   Paid out 5,000,000 | Fees 0 | Money back 2,000,000 | Carry 600,000 | To investors 4,400,000
Owed to manager $600,000   (pay from the SPV's bank; CapHive's payout file pays investors only)
```

**What to notice:** nothing saved until row 3; a mistake is deleted, never edited; the existing pages do rows 6 and 7.

### Key ideas

| Idea | In one line | Card |
|---|---|---|
| Look at everything to date | Two payouts give the same carry as one | [③](#-waterfall) |
| Fees only when asked | No guess about what was charged before | [④](#-preview) |
| Feed the existing distribution | Entries and fee lines, no new payment path | [⑤](#-create) |
| Prove it before approval | Payments must equal the working | [⑦](#-working) |

**FAQ**

| Question | Answer |
|---|---|
| Why not a fund formula? | Formulas run in an allocation run, before and apart from the payout amount. The SPV factory copies none, so each SPV would need one written |
| Why per investor? | Classes differ; one total split afterwards would charge a 0% investor |

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    A["① FundUnitSetting<br/><i>holds the three rates</i>"]:::reuse
    B["② SpvPayoutHistory<br/><i>reads totals so far</i>"]:::new
    C["③ SpvWaterfallCalc<br/><i>pure arithmetic</i>"]:::new
    D["④ SpvWaterfallPlan<br/>+ new page<br/><i>rows and blockers</i>"]:::new
    E["⑤ SpvWaterfallCreate<br/><i>one transaction</i>"]:::new
    F["⑥ CapitalDistribution<br/>+ payments<br/><i>pays the net</i>"]:::mod
    G["⑦ SpvWaterfall + lines<br/><i>saved working</i>"]:::new
    A -- "rates" --> C
    B -- "totals so far" --> C
    C -- "rows" --> D
    D -- "inputs<br/>+ digest" --> E
    E -- "entries +<br/>fee lines" --> F
    E -- "insert once" --> G
    G -- "ties_out?" --> F
    click A "#-terms"
    click B "#-history"
    click C "#-waterfall"
    click D "#-preview"
    click E "#-create"
    click F "#-distribution"
    click G "#-working"
```

Green new, amber modified, grey reused. New code sits in the existing pack `app/packs/funds/spv`.

### What each box does

| # | Box | What it does | When | What it decides | Details |
|---|---|---|---|---|---|
| ① | `FundUnitSetting` | Rates by unit class | Read | fee and carry % | [→](#-terms) |
| ② | `SpvPayoutHistory` | Paid in, earlier payouts, fees and carry | Preview, create | what counts as earlier | [→](#-history) |
| ③ | `SpvWaterfallCalc` | One investor's steps | Preview, create | every amount | [→](#-waterfall) |
| ④ | `SpvWaterfallPlan` | Rows, totals, blockers, digest | Preview, create | may it be created | [→](#-preview) |
| ⑤ | `SpvWaterfallCreate` | Saves everything | Confirm | nothing: recomputes and compares | [→](#-create) |
| ⑥ | `CapitalDistribution` and its job | Payments, approval, notices, bank file | As today | as today | [→](#-distribution) |
| ⑦ | `SpvWaterfall`, `SpvWaterfallLine` | Working, tab, tie-out | After create, at approval | do payments match | [→](#-working) |

### One run, end to end

```mermaid
sequenceDiagram
    actor P as Priya
    participant C as SpvWaterfallsController
    participant L as SpvWaterfallPlan
    participant R as SpvWaterfallCreate
    participant DB as Database
    participant J as CapitalDistributionJob
    actor D as Dev
    P->>C: new with amount, date, fees
    C->>L: build
    L-->>P: rows, blockers, digest
    P->>C: create with same inputs and digest
    C->>R: call
    R->>DB: lock fund, build again, compare digest
    R->>DB: distribution, fee lines, entries, working
    DB-->>J: after commit
    J->>DB: payments, net of the fee lines
    D->>DB: approve, if payments tie out
```

### Lifecycles

- No new status. The working is written once and goes only with its distribution, whose own states are unchanged.

```mermaid
stateDiagram-v2
    [*] --> Unapproved: create
    Unapproved --> Approved: approve,<br/>ties out
    Unapproved --> [*]: delete
    Approved --> Paid: mark paid
```

### What users see

| Place | Before | After |
|---|---|---|
| SPV Distributions tab | New Distribution, Upload | Plus **Distribute with fees and carry** |
| New page | None | Form, preview, confirm popup |
| Distribution page | Payments, Documents… | Plus **Fees & Carry** tab |
| Investor notice | Existing lines | Fee and carry lines fill the existing deduction fields |

```
SPVs › Northstar SPV I › Distribute with fees and carry
① Title [Northstar exit]  Amount [5,000,000]  Date [03/15/2030]
② [ ] Setup fee   Management fee from [        ] to [        ]     [Preview]
③ cards: Paid out | Fees | Money back | Carry | To investors
④ table: one row per investor, totals                 [Create distribution]
```

| Step | The user… | They see |
|---|---|---|
| ① | fills the payout | dates in their format |
| ② | adds fees if owed | hint of fees on calls and of the last period charged |
| ③ ④ | clicks Preview | figures, or "Fix before you can create" |
| Create | confirms | the new distribution page |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Distribute with fees and carry | Form + preview | `spv_conversions/new`, popup `_create_modal` | SPVs › SPV › page | None | Preview frame | 5, equal to table totals | None: one SPV's investors | Create | ⓘ on each column and field | `container-fluid mw-100` |
| Fees & Carry tab | Read-only table | `capital_distributions/_details` tab strip | As the page | Lazy pill | Lazy frame | Same 5 | None | None | ⓘ on "Owed to manager" | As the page |

HTML mocks for approval: [mocks.html](mocks.html) (needs the dev server on 3001 for its styles).

### Design decisions

| # | Decision | Why |
|---|---|---|
| D1 | Work on totals to date, per investor | Same result however many payouts |
| D2 | Deduct through entries and "Expense" fee lines | No change to payment arithmetic or books |
| D3 | The manager chooses the fees | Call fees can't be told apart from expenses |
| D4 | Working saved once; correct by deleting | Approver and investor see what was used |
| D5 | Stop on anything not supported | Money moves on this |

#### D1 Totals to date

- **Problem:** pay $1,500,000, then $3,500,000. Treating each alone charges carry on money that is still capital.
- **Decision:** `SpvWaterfallCalc` takes totals before and this share.
- **Why:** order of payouts can't change the result.
- **Not chosen:** one fund-level split shared out by %. A 0% class would be charged.
- **Where:** ② ③.

#### D2 Existing deduction path

- **Problem:** payments must be net, in the bank file, notice and books.
- **Decision:** entries named `SPV Setup Fee`, `SPV Management Fee`, `Carried Interest Paid`, tied to the distribution by `parent_type`/`parent_id`; one `DistributionFee` per name that filters on that parent.
- **Why:**
  - `CapitalDistributionFees#setup_distribution_fees` already subtracts Expense lines and filters by parent.
  - The fund ledger already posts gross − net − tax to Fee payable.
  - "Paid" in the name keeps the assistant from reading it as accrued carry (`FundFeeCarryNames::PAID`).
- **Not chosen:** a new "Carry" fee type. It touches payment arithmetic, notices and the ledger for every fund.
- **Where:** ⑤ ⑥.

#### D3 Fees chosen by the manager

- **Problem:** the call took $60,000 of "fees and expenses". How much was management fee is not recorded.
- **Decision:** a setup tick box and management fee dates, both empty. The page shows fees taken on calls.
- **Why:** no silent double charge; a second person approves.
- **Not chosen:** automatic accrual from the commitment date. It would guess the agreed period.
- **Where:** ④.

#### D4 Written once

- **Problem:** a changed date or fee line leaves the figures unexplained.
- **Decision:** date and fee lines are locked; delete and create again. Rates are copied to each line.
- **Why:** simple, and nothing half-updated can be paid.
- **Not chosen:** recalculate on edit. It needs versions and a new approval path.
- **Where:** ⑥ ⑦.

#### D5 Stop, don't guess

- **Problem:** a class may hold `json_fields["hurdle_rate"]`, which other funds' formulas use.
- **Decision:** a hurdle, missing rates, unpaid calls or unexplained earlier deductions are blockers.
- **Why:** a wrong payout is hard to get back. The ordinary distribution stays available.
- **Not chosen:** warn and continue.
- **Where:** ④.

**FAQ**

| Question | Answer |
|---|---|
| Can it charge twice on a retry? | No. The job skips folios already paid, and entries are written once |
| Why does "mark paid" matter? | It recomputes fee lines from the entries, so the entries must not be deletable (⑥) |

## 3. One card per box

### ① Terms

The investor's `unit_type` picks a `FundUnitSetting`; it was filled by `SpvFactory` from the template.

| Owns | Reads | Produces |
|---|---|---|
| Nothing new | `management_fee`, `setup_fee`, `carry` | Rates per class, read once |

- Waive by class: a class "Manager" at 0 / 0 / 0. No waiver table.

**Worked examples:** E2, X4. **FAQ**

| Question | Answer |
|---|---|
| Rate changed later? | Saved workings keep their copied rates |

### ② History

`SpvPayoutHistory` reads what each investor paid and received.

| Owns | Reads | Produces |
|---|---|---|
| Nothing | Commitment totals; earlier payments and waterfall lines | Per commitment: paid in, shares, fees, money back, carry so far |

| Earlier distribution | Treated as |
|---|---|
| Created here | Its saved lines |
| Other, no deductions | Shares count as received; carry 0; a warning is shown |
| Other, with Expense, Tax or reinvestment | Blocker |
| Not approved (imports exempt) | Blocker |

- "Earlier" means every other distribution of the SPV, whatever its date.

**Worked examples:** H3, E4, E5, X2, X3, X6. **FAQ**

| Question | Answer |
|---|---|
| Why verified money only? | The commitment's collected total counts verified receipts only, as on every screen |

### ③ Waterfall

`SpvWaterfallCalc` is plain arithmetic: numbers in, a row out. No database. Rule: [Waterfall](#waterfall).

| Owns | Receives | Produces |
|---|---|---|
| The order and rounding | Share, rates, days, totals so far | One row |

- The share comes from the existing `CapitalDistribution#share_for`, so preview and payment use the same arithmetic.
- Decimal arithmetic, half-up to the cent for each fee and for carry. The net takes the remainder.

**Worked examples:** H1, H2, E1, E3, E4, E6, E7. **FAQ**

| Question | Answer |
|---|---|
| Can totals differ from amount × 20%? | By cents. The sum of investors is the figure used |

### ④ Preview

`SpvWaterfallPlan` joins ①–③ into rows, totals, warnings and blockers, and a digest of all inputs and rows.

| Owns | Reads | Produces |
|---|---|---|
| Blockers | ① ② ③ | Page, digest |

```mermaid
flowchart TD
    A["Inputs valid?"] -- "no" --> X["Blocker"]
    A -- "yes" --> B["Money all in,<br/>earlier ones approved?"]
    B -- "no" --> X
    B -- "yes" --> C["Rates usable,<br/>no fee twice?"]
    C -- "no" --> X
    C -- "yes" --> D["Fees within<br/>every share?"]
    D -- "no" --> X
    D -- "yes" --> E["Create offered"]
```

| Role | Access |
|---|---|
| Staff who may create distributions on this SPV | Preview and create |
| Other staff of the firm, investors, other firms | Refused |

**Worked examples:** X1–X6, X10, X11. **FAQ**

| Question | Answer |
|---|---|
| Is a preview stored? | No |

### ⑤ Create

`SpvWaterfallCreate` locks the fund row, builds the plan again, compares the digest and saves in one transaction.

| Owns | Receives | Produces |
|---|---|---|
| The transaction | Inputs, digest, user | Distribution, fee lines, entries, working |

- `cost_of_investment` = total money back; `income` = amount − money back; `distribution_on` = Commitment Percentage. When everyone has paid in proportion to commitments, an investor's income after fees is their profit after carry. Otherwise (E4, E6) the payment's face value and income are shared by commitment %, so they differ from that investor's money back and profit in the working; gross and net still match ([Q7](#risks-and-open-questions)).
- `carry_cents` on the distribution is set to total carry. The column exists, nothing fills it, and the assistant already reads it as "carry paid".
- Entries are bulk inserted, `generated: true`, no formula, as `Crystalliser` does. Zero amounts write no entry.
- Payments are created by the existing job after commit.

**Worked examples:** H4, E8, X7. **FAQ**

| Question | Answer |
|---|---|
| Will an allocation run wipe the entries? | No. A run deletes only entries of its own formulas (E10) |

### ⑥ Distribution

The existing record, with four guards for distributions that have a working.

| Guard | Where |
|---|---|
| Approval needs a tie-out | Validation on `CapitalDistribution` |
| Date and fee lines locked | Validation on `CapitalDistribution`, `DistributionFee` |
| Not deletable while a later working exists | `before_destroy` |
| Its entries can't be deleted by hand | `AccountEntryPolicy#destroy?` for one entry; `AccountEntryDeleteJob` skips them, because it checks rights per fund, not per entry |

**Worked examples:** H4, H5, H7, E9, X8, X9. **FAQ**

| Question | Answer |
|---|---|
| Is the manager in the bank file? | No. It pays investors only. The amount owed is shown and sits in Fee payable |

### ⑦ Working

`SpvWaterfall` has one row per payout, `SpvWaterfallLine` one per investor.

| Owns | Reads | Produces |
|---|---|---|
| Saved rows, `ties_out?` | Payments, in one query | Tab, approval answer |

- Tie-out: the same commitments on both sides, and each payment's net within one cent of the line.

**Worked examples:** H6, X8. **FAQ**

| Question | Answer |
|---|---|
| Do investors see the tab? | No. They see fee and carry lines on their own payment and notice |

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Calculation {
        class SpvPayoutHistory {
            <<service>>
            +call(fund, except)
        }
        class SpvWaterfallCalc {
            <<service>>
            +call(share, rates, before)
        }
        class SpvWaterfallPlan {
            <<service>>
            +build(fund, inputs)
            +blockers
            +digest
        }
    }
    namespace Saving {
        class SpvWaterfallCreate {
            <<service>>
            +call(fund, inputs, digest, user)
        }
        class SpvWaterfall {
            <<model>>
            +totals()
            +ties_out?()
        }
        class SpvWaterfallLine {
            <<model>>
        }
    }
    namespace Existing {
        class CapitalDistribution
        class DistributionFee
        class AccountEntry
    }
    namespace Web {
        class SpvWaterfallsController {
            +new()
            +create()
            +show()
        }
        class SpvWaterfallPolicy {
            +create?()
            +show?()
        }
    }
    SpvWaterfallsController --> SpvWaterfallPolicy
    SpvWaterfallsController --> SpvWaterfallPlan
    SpvWaterfallsController --> SpvWaterfallCreate
    SpvWaterfallPlan --> SpvPayoutHistory
    SpvWaterfallPlan --> SpvWaterfallCalc
    SpvWaterfallCreate --> SpvWaterfallPlan
    SpvWaterfallCreate --> SpvWaterfall
    SpvWaterfall *-- SpvWaterfallLine
    CapitalDistribution "1" --> "0..1" SpvWaterfall
    CapitalDistribution *-- DistributionFee
    DistributionFee ..> AccountEntry : sums
```

### Data model and schema changes

```mermaid
erDiagram
    funds ||--o{ capital_distributions : has
    capital_distributions ||--o| spv_waterfalls : "worked out by"
    spv_waterfalls ||--|{ spv_waterfall_lines : has
    capital_commitments ||--o{ spv_waterfall_lines : "one per payout"
    spv_waterfalls {
        bigint capital_distribution_id
        decimal amount_cents
        boolean setup_fee
        date management_fee_from
        date management_fee_to
    }
    spv_waterfall_lines {
        bigint capital_commitment_id
        decimal share_cents
        decimal carry_cents
        decimal net_cents
    }
```

**`spv_waterfalls`** is new: it holds the choices behind one payout.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `fund_id` | New | Tenant scope; find earlier payouts of the SPV |
| `capital_distribution_id`, unique | New | One working per distribution, even on a double submit |
| `amount_cents` | New | The amount typed in |
| `setup_fee` | New | Stops a second setup fee |
| `management_fee_from`, `management_fee_to` | New | Shows the period; stops overlaps |
| `user_id` | New | Who created it |
| timestamps; index on `fund_id` | New | Order; lookup by SPV |

**`spv_waterfall_lines`** is new: it holds one investor's steps, as used.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` | New | Tenant scope |
| `spv_waterfall_id` + `capital_commitment_id`, unique | New | One line per investor account |
| `capital_commitment_id` index | New | Totals so far per investor |
| `unit_type`, `setup_fee_pct`, `management_fee_pct`, `carry_pct` | New | Rates as used, safe from later edits |
| `paid_in_cents` | New | Shows what had to be returned |
| `carry_before_cents` | New | Explains carry on a later payout |
| `share_cents`, `setup_fee_cents`, `management_fee_cents`, `money_back_cents`, `profit_cents`, `carry_cents`, `net_cents` | New | The steps shown and compared |
| `excess_carry_cents` | New | Earlier carry above what is due |
| timestamps | New | Standard |

#### Changes to existing code (needs approval)

| Where | Change | Effect on other funds |
|---|---|---|
| `CapitalDistribution` | `has_one :spv_waterfall`; guards for approval, date, delete | None without a working |
| `DistributionFee` | Refuses edits when its distribution has a working | None |
| `AccountEntryPolicy#destroy?` | Refuses entries whose parent is a distribution with a working | None: no code found gives entries that parent |
| `AccountEntryDeleteJob` | Bulk delete skips the same entries | None |
| `CapitalDistributionsController#approve` | Shows the tie-out message on the distribution page (today a failed approve draws the New form) | None |
| `capital_distributions/_index`, `_details` | Button and tab, US SPVs only | None |

`AccountEntry`, the payment arithmetic, allocation engine, mailers and ledger are not changed.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ③ | three percentages | read only |
| ② → ③ | totals so far by commitment id | read only |
| ③ → ④ | row | no database in ③ |
| ④ → ⑤ | inputs + digest | ⑤ never trusts posted amounts |
| ⑤ → ⑥ | `CapitalDistributionCreate`, fee lines, entries | ⑥ knows nothing of the arithmetic |
| ⑤ → ⑦ | insert once | no update path |
| ⑦ → ⑥ | `ties_out?` | asked at approval |

### Notifications

No notification is added or changed; mailers are untouched. Both audiences were considered.

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Distribution paid (existing) | Payment completed | The investor's users tagged Distribution | Email, in-app | Yes | On | `notification_sent` |
| Approval requested / withdrawn (existing) | Maker–checker setting on | Approvers / preparers | Email | No | Off per firm | As today |
| Payments created, or errors (existing) | Job ends | User who created it | In-app; email on errors | No | On | Per run |

- Manager's money: no alert. The person creating the payout sees "Owed to manager" at once.

### Cross-cutting concerns

#### Transactions and errors

- One transaction in ⑤ with a lock on the fund row; jobs wait for commit (`DeferJobsToCommit`, as `SpvConversionRun`).
- A refusal rolls back and shows its message. Any other error rolls back, is reported with ids only, and shows a general message.

#### Performance

| Page / job | Rows | Query budget | Preloads / grouped | Per-row avoided |
|---|---|---|---|---|
| Preview | up to 2,000 investors | ≤ 20 | Commitments with investor; classes once; earlier payments and lines grouped by commitment | `fund_unit_setting` per commitment |
| Create | same | ≤ 40 | Bulk inserts, 500 rows each | Saving each row |
| Fees & Carry tab | same | ≤ 10 | Lines with commitment and investor | — |
| Approve tie-out | same | +2 | One joined query | — |
| `CapitalDistributionJob` | same | Unchanged | Existing: works per investor | Out of scope |

Budgets are asserted in the feature with 30 investors.

#### Architecture and design patterns

| # | Pattern | How applied | Existing example | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | Inside `funds/spv` | SPV conversion | all |
| 2 | Thin controllers | Plan and create services | `SpvConversionsController` | ④ ⑤ |
| 3 | Single responsibility | Arithmetic apart from reading and saving | `SpvConversionPlan` / `Run` | ② ③ ⑤ |
| 4 | Reuse first | `share_for`, fee lines, unit classes | `Crystalliser` | ① ③ ⑥ |
| 5 | Configuration as data | Rates on the unit class | `FundUnitSetting` | ① |
| 6 | State machines | Not needed: no new status | — | — |
| 7 | Append-only | Working never updated | Conversion lines | ⑦ |
| 8 | Background work | Existing payments job | `CapitalDistributionJob` | ⑥ |
| 9 | Notifications | Existing only | — | ⑥ |
| 10 | UI | Copies named screens, no new CSS | Screen standards | ④ ⑦ |
| 11 | Queries, money | Grouped SQL, `_cents`, bulk insert | `Crystalliser` | ② ⑤ |
| 12 | AI | Not needed: exact arithmetic | — | — |
| 13 | Rollout | US SPVs of `enable_spv` firms; two phases | SPV changes | all |
| 14 | YAGNI / DRY | No hurdle hooks, no waiver table | — | ① ③ |

#### Security

| # | Item | How met | Where | Test |
|---|---|---|---|---|
| 1 | Authorization | Fund through `policy_scope`, then `SpvWaterfallPolicy`, which asks `CapitalDistributionPolicy#create?` / `#show?` | policy | X11 |
| 2 | Tenant isolation | `entity_id`, `fund_id` copied from the fund, readonly | ⑦ | X11 |
| 3 | Mass assignment | Title, date, amount, fee choices, digest only | controller | X7, X11 |
| 4 | No code from data | No formula, no `send` | ③ | N/A — nothing evaluated |
| 5 | Injection | Bound values only | ② | X10 |
| 6 | Background jobs | N/A — no new job | — | — |
| 7 | Files | N/A — no uploads | — | — |
| 8 | AI | N/A — none; no lookup tool added | — | — |
| 9 | Webhooks, tokens | N/A — the digest is a comparison, not an access token | ⑤ | X7 |
| 10 | Rate and cost | Bounded queries; signed-in staff only | ④ | N/A — no costly call |
| 11 | Audit | `user_id`, copied rates, no updates; distribution audited as today | ⑦ | H4 |
| 12 | Verification | Brakeman, bundler-audit, security feature | — | X11 |
| 13 | Stored paths | N/A — none | — | — |
| 14 | File names | N/A — none | — | — |
| 15 | Hosts and URLs | N/A — none | — | — |
| 16 | Enforce at endpoint | Hidden button, same policy; locks in models | ⑥ | X9, X11 |
| 17 | Impersonation | Existing preparer log records the real person | ⑥ | N/A — unchanged |
| 18 | Second person on money | Creator becomes a preparer; approval separate; the setting is per firm ([Q6](#risks-and-open-questions)) | ⑥ | H5 |
| 19 | Verification flags | `approved` never accepted here | controller | X11 |
| 20 | Security events | N/A — no role, credential or export change | — | — |
| 21 | PII | No new personal data; errors carry ids only | — | N/A — none stored |
| 22 | Emails with access | N/A — no new email | — | — |
| 23 | Front end | Escaped ERB; no HTML built in JS | views | N/A — standard escaping |
| 24 | Inbound / switch-on | N/A — nothing inbound, no log-only flag | — | — |

### Worked examples

Shared setup: Northstar SPV I, commitments and paid in Asha $100,000 (5%), Ben $500,000 (25%), Chen $1,400,000 (70%). Class Member: setup 1%, management 2%, carry 20%. Feature **W** = `features/funds/spv/spv_waterfall.feature`, **S** = `features/security/spv_waterfall_access.feature`.

**Happy path**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Exit, no fees | Setup | Preview $5,000,000 | Net 220,000 / 1,100,000 / 3,080,000; carry 600,000 | Exit without fees | W |
| H2 | Fees at exit | Setup | Setup fee, management Jan 1–Dec 31, 2029 | Asha: fees 1,000 + 2,000, profit 147,000, carry 29,400, net 217,600. Totals: fees 60,000, carry 588,000, net 4,352,000 | Fees at exit | W |
| H3 | Two payouts | $1,500,000 paid here | Then $3,500,000 | Asha carry 0 then 30,000; net 75,000 + 145,000 = 220,000 | Several payouts equal one | W |
| H4 | Create | H1 preview | Confirm | One unapproved distribution; payments equal preview; carry total 600,000; creator recorded | Created | W |
| H5 | Approve | H4 | Another person approves | Approved; once paid, books show Fee payable 600,000 | Created | W |
| H6 | Read the working | H4 | Open Fees & Carry | Same table, rates, "Owed to manager $600,000" | Created | W |
| H7 | Delete and redo | H4 unapproved | Delete, create again | Old working and entries gone; new ones made | Deleted | W |

**Edge cases**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Loss and break-even | Setup | $1,200,000; $2,000,000 | Carry 0; Asha 60,000; 100,000 | No profit | W |
| E2 | Zero-rate class | Asha in "Manager" 0 / 0 / 0 | $5,000,000 | Asha 250,000; carry 570,000 | Zero-rate class | W |
| E3 | Cents | Three equal investors, $10 paid in each | $100 | Carry $4.67 each, $14.01 in total | Exit without fees | W |
| E4 | Too much carry before | Asha: H4 paid, then $50,000 more paid in | Her share is $20,000 | Carry 0; excess 6,000 shown; net 20,000 | Too much carry taken before | W |
| E5 | Earlier upload, no deductions | $500,000 imported | $4,500,000 | Asha carry 30,000, net 195,000; warning names the upload | Several payouts equal one | W |
| E6 | Fees on top of the call | Asha paid in 101,000 | Her share is $250,000 | Profit 149,000, carry 29,800, net 220,200 | Exit without fees | W |
| E7 | One-day period | From = to | Preview | Asha management fee $5.48 | Fees at exit | W |
| E8 | Double click | H1 preview | Create twice | One distribution | Created | W |
| E9 | Everything else unchanged | Ordinary fund; SPV with New Distribution | Create | No button on the fund; no working; full payments | Others unchanged | W |
| E10 | Allocation run | H4 | Run over the same dates, recompute fees | Entries and payments unchanged | Created | W |

**Error cases**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Fees above a share | 1% setup fee | $10,000 | Refused, names investors | Problem listed | W |
| X2 | Money outstanding | Ben paid 400,000 | Preview | "Ben has $100,000 still to pay…" | Problem listed | W |
| X3 | Earlier one unapproved | A draft distribution | Preview | "Approve or delete … first" | Problem listed | W |
| X4 | Unusable rates | Class missing; class with a hurdle | Preview | Refused, names the class | Problem listed | W |
| X5 | Fee twice | H2 done | Setup again; overlapping dates | Refused, names title or date | Fee charged twice | W |
| X6 | Unexplained deductions | Upload with an Expense line | Preview | Refused, names it | Problem listed | W |
| X7 | Changed since preview | H1 preview; a receipt recorded | Create | Nothing created; new preview | Figures changed | W |
| X8 | No tie-out | H4, then a payment edited; an investor added; payments not made yet | Approve | Refused with the reason | Approval checks the working | W |
| X9 | Locked parts | H4 | Change date; edit fee line; delete an entry, singly and in bulk; delete with a later payout | Each refused | Locked parts | W |
| X10 | Bad input | — | Amount 0, −1, blank; title blank or taken; date blank; "to" before "from" | Message per field | Problem listed | W |
| X11 | Not allowed | Investor; staff without create; another firm; an ordinary fund's id | Open or post directly | Refused, nothing made | Refused users | S |

### Testing

- Cucumber only, through the real screens, reusing `spv_steps.rb`; each scenario carries its ID and path in a comment.
- Code comments name the IDs they implement.

### Risks and open questions

| Risk | Mitigation |
|---|---|
| **Returns overstate after a payout.** Investor and fund IRR use the gross payment (`fund_ratio_calcs.rb`), so carry taken is not subtracted unless an "Estimated Carry" entry stays | Q5 |
| Wrong legal reading of the operating agreement | Preview states the order; your counsel or fund accountant confirms Q1–Q3 |
| **Notice shows a shared split.** In E4 Asha's $20,000 is all money back, but her notice shows face value $1,000 and income $19,000. The amount paid is right | Q7 |
| Large SPV: existing payments job works per investor | Unchanged; time it at 100 investors |

| # | Decision needed | Recommendation |
|---|---|---|
| Q1 | Leave the hurdle out of the first version? | Yes; SPVs with one are stopped |
| Q2 | Return all money paid in, fees included, before carry? | Yes; matches the example in `us_spv.md` |
| Q3 | Management fee on commitment, days ÷ 365, dates typed by the manager? | Yes |
| Q4 | Approve the [changes to existing code](#changes-to-existing-code-needs-approval)? | Yes; none acts without a working |
| Q5 | Returns after carry: leave as is for now? | Yes, and plan a separate change, since ratios are shared by all funds |
| Q6 | Require a second approver for these payouts even when the firm's setting is off? | No; advise SPV firms to switch the setting on |
| Q7 | Paid-in money not in proportion to commitments: accept the shared split on the notice? | Yes, with a warning on the preview; an exact split needs a change to the payment arithmetic all funds use |

### Post-deploy steps

| Step id | Environment | What to do | Why | Done when |
|---|---|---|---|---|
| maker-checker-advice | production_us | Ask each SPV firm whether to switch on maker–checker | Carry pays the firm itself | Answer recorded per firm |
| qa | staging_in | Run [qa-checklist.md](qa-checklist.md) | Money feature | Signed off |

**FAQ**

| Question | Answer |
|---|---|
| Does this need a backfill? | No. Old distributions get no working |
| Can it be switched off? | It shows only for `enable_spv` firms and US SPVs |

## Approval (2026-12-29)

Approved by the user with the recommended answers to the open questions. Build after the current tests and review fixes are committed.
