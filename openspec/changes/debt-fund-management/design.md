# Debt Fund Management — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Business rules](business-rules.md) · [LLD](lld.md) · [Specs](specs/) · [Mocks](mocks/)

> **Planning phase — no code changes.** Design, not code.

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
  - [① Terms drafting](#①-terms-drafting)
  - [② Terms](#②-terms)
  - [③ Dues and receipts](#③-dues-and-receipts)
  - [④ Loan position](#④-loan-position)
  - [⑤ Credit](#⑤-credit)
  - [⑥ Loans screen](#⑥-loans-screen)
  - [⑦ Period close](#⑦-period-close)
  - [⑧ Holdings, ratios, ledger](#⑧-holdings-ratios-ledger)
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

- A new pack, `app/packs/funds/debt`, that adds loan terms, dues, receipts and credit records **beside** the existing holding.
- One Loans screen under the fund's **Portfolio** tab, built from existing screen patterns.
- It follows two existing patterns: derivatives (a side feature on a fund, behind an entity and a fund switch) and the compliance "Describe in words" draft.

### The idea in one picture

```mermaid
flowchart LR
    W["① Terms drafting<br/>type or describe"]
    T["② Terms<br/>what was agreed"]
    S["③ Dues and receipts<br/>expected against paid"]
    P["④ Loan position<br/>where each loan stands now"]
    C["⑤ Credit<br/>how worried are we?"]
    U["⑥ Loans screen<br/>what needs me today"]
    B["⑦ Period close<br/>fix the figures"]
    H["⑧ Holdings, ratios, ledger<br/>what CapHive already has"]
    W -- "approved terms" --> T
    T -- "payments due" --> S
    S -- "paid and unpaid" --> P
    P -- "days overdue" --> C
    C -- "status, value" --> P
    P -- "stored figures" --> U
    P -- "interest, value" --> B
    S -- "money received" --> H
    B -- "journal, price" --> H
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph AG["What was agreed"]
        I["Instrument"] --> V["Terms version"]
        V --> BL["Blocks"]
    end
    subgraph LN["One loan in one fund"]
        L["Loan"] --> D["Due"]
        RC["Receipt"] -- "match" --> D
        L --> CV["Covenant"]
    end
    V --> L
    D --> PO["Position<br/>refreshed daily and on change"]
    PO --> AT["Attention item"]
    PO --> CL["Period close"]
```

- Top: terms belong to the instrument, because two funds can hold the same NCD.
- Middle: dues, receipts and covenants belong to one fund's loan.
- Bottom: everything on screen reads the stored position.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Loan | One holding with loan terms; exactly one per holding | Nila Foods in Alpha Credit Fund I | `loans` |
| Terms version | The approved blocks, from a date | Version 1 from 01/04/2026 | `loan_terms_versions` |
| Block | One kind of term CapHive can calculate | `interest`: 14%, quarterly | `loan_terms_versions.terms` |
| Due | One dated payment owed | ₹35.00 lakh, 01/04/2027 | `loan_dues` |
| Charge | A one-off due the terms don't schedule | Penal interest, ₹5,917.81 | `loan_dues`, `kind: charge` |
| Receipt | Money that arrived | ₹31.50 lakh + ₹3.50 lakh TDS | `loan_receipts` |
| Match | How much of a receipt settled a due | ₹35.00 lakh of receipt 7 → due 5 | `loan_receipt_matches` |
| On account | Money received beyond what was due | ₹2.00 lakh | Derived: receipt less matches |
| Accrued interest | Interest earned since the last due date | ₹34.61 lakh | Derived; saved at close |
| Position | Outstanding, overdue, next due and accrued, as of a time | Kaveri: ₹24.00 lakh, since 14/02/2027 | `loans` position columns |
| Attention item | Something a person should act on | "45 days overdue" | Not stored; read from positions |
| Credit decision | A suggested or requested status or value change | Orion: default | `loan_credit_decisions` |
| Non-accrual | Interest is no longer counted as income | From 11/12/2026 | `loans.non_accrual_from` |
| Covenant test | One result on one date | 4.3x against 4.0x | `loan_covenant_tests` |
| Period close | Saved interest, principal and value for a period | Jan–Mar 2027 | `loan_period_closes`, `loan_period_figures` |
| Benchmark rate | A reference rate on a date | SOFR 4.30% | `benchmark_rates` |
| Facility | Money the fund itself can borrow | ₹5.00 cr | `fund_facilities` |

#### Approval

- **What:** any user with the Approver role approves, including the person who prepared it.
- **Why:** a wrong rate or a missed default changes every later figure.

| Needs approval | Doesn't need approval |
|---|---|
| Terms version, including an uploaded payment list | Receipt, or its reversal; a charge, or its cancellation |
| Default, non-accrual, restructuring, return to performing | Watch status |
| Value reduction, write-off, covenant waiver | Covenant result |
| Period close and reopening | Benchmark rate |

```mermaid
sequenceDiagram
    actor M as Meera
    participant App as CapHive
    actor R as Rahul
    M->>App: Submit Vela Solar terms
    App-->>R: Approval request
    R->>App: Approve
    App-->>M: Terms approved, by Rahul
    Note over M,App: Meera has no Approver role, so Approve is refused for Meera
```

- It is always on for loans, as for ledger journals. The firm's calls-and-distributions setting doesn't affect it.
- Support acting as Meera counts as Meera.
- Rejecting returns the record to draft with a reason.

#### Due, received, earned

Nila Foods' coupon due 01/04/2027, seen on 31/03/2027:

```
Due        ₹35.00 lakh on 01/04/2027
Received   ₹0.00
Earned     ₹35.00 lakh × 89 days ÷ 90 days = ₹34.61 lakh
Overdue    ₹0.00   (not due until tomorrow)
```

- **Dues** never change because of a receipt; only the match does.
- **Earned** is worked out when needed, and saved only at a period close.

### Walkthrough: one example, start to finish

Alpha Credit Fund I and Kaveri Logistics: ₹6 cr at 16%, ₹24.00 lakh each quarter.

**Legend:** ✓ done · ● we are here: waiting on this, not done yet · ○ later · ↺ went back

| # | When | What happens | Behind the scenes | Result&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; |
|---|---|---|---|---|
| 1 | 10/05/2026 | Meera describes the loan and submits it | Terms drafting (①) fills blocks; code builds a preview | ✓&nbsp;Draft&nbsp;terms<br>**●&nbsp;Approve&nbsp;terms**<br>○&nbsp;Record&nbsp;draw<br>○&nbsp;Collect&nbsp;dues |
| 2 | 11/05/2026 | Rahul rejects: maturity is wrong | Terms (②) return to draft with the reason | ↺&nbsp;**Draft&nbsp;terms**<br>○&nbsp;Approve&nbsp;terms<br>○&nbsp;Record&nbsp;draw<br>○&nbsp;Collect&nbsp;dues |
| 3 | 12/05/2026 | Corrected, and Rahul approves | Terms (②) lock; dues (③) are written | ✓&nbsp;Draft&nbsp;terms<br>✓&nbsp;Approve&nbsp;terms<br>**●&nbsp;Record&nbsp;draw**<br>○&nbsp;Collect&nbsp;dues |
| 4 | 14/05/2026 | ₹6 cr is lent | A holding purchase is created (⑧); the position (④) starts | ✓&nbsp;Draft&nbsp;terms<br>✓&nbsp;Approve&nbsp;terms<br>✓&nbsp;Record&nbsp;draw<br>**●&nbsp;Collect&nbsp;dues** |
| 5 | 14/08 and 14/11/2026 | Both coupons are paid | Receipts (③) settle dues and add Actual income (⑧) | Same as row 4 |
| 6 | 15/02/2027 | The February coupon hasn't arrived | The daily job refreshes the position (④): 1 day overdue | Same as row 4, now Overdue |
| 7 | 31/03/2027 | 45 days late; a covenant is breached | Credit (⑤) suggests Watch; the Loans screen (⑥) ranks it second | Same as row 6 |
| 8 | 05/04/2027 | The quarter is closed | Period close (⑦) saves ₹12.40 lakh accrued and the ₹24.00 lakh unpaid | Same as row 6 |

```
 2  Kaveri Logistics   45 days overdue · ₹24.00 lakh   45 more days to 90    [Record receipt]
 3  Kaveri Logistics   Covenant breached · 4.3x        Fix by 15/04/2027     [Review covenant]
```

**What to notice**

- Lateness is noticed by a job, with no one opening the loan.
- The app suggests; people decide.
- One receipt updates the due, the holding, the income and the screen.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Beside the holding | A loan adds to a holding and never replaces it | [②](#②-terms) |
| 2 | One list of payments | Receipts sit under the due they settled | [③](#③-dues-and-receipts) |
| 3 | Stored position | Screens read saved figures, refreshed daily and on change | [④](#④-loan-position) |
| 4 | Suggest, then decide | No status changes by itself | [⑤](#⑤-credit) |
| 5 | Attention first | The tab opens on what to do next | [⑥](#⑥-loans-screen) |
| 6 | Nothing counted twice | The close handles discount, PIK and accrued interest | [⑦](#⑦-period-close) |

**FAQ**

| Question | Answer |
|---|---|
| Why not build a separate loan system? | IRR, LP allocation, statements and the ledger already read holdings. A second system would need a second path for each ([D1](#d1-a-loan-sits-beside-the-holding)) |
| Is anything calculated by AI? | No. AI proposes blocks; `LoanScheduleBuilder` calculates |
| What if the daily job fails? | Positions show their "as of" time, and any receipt or Refresh updates them |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    W["① LoanTermsDraft<br/>LoanTermsDrafter · Reviser<br/><i>turns words into blocks</i>"]:::new
    T["② Loan · LoanTermsVersion<br/>LoanScheduleBuilder<br/><i>keeps what was agreed</i>"]:::new
    S["③ LoanDue · LoanReceipt<br/>LoanReceiptPoster<br/><i>matches money to dues</i>"]:::new
    P["④ LoanPositionRefresher<br/>LoanDailyJob<br/><i>saves where a loan stands</i>"]:::new
    C["⑤ LoanCovenant · Decision<br/>DebtRatioCalcs<br/><i>flags and records trouble</i>"]:::new
    U["⑥ Debt controllers<br/>LoanAttentionList<br/><i>shows what to do</i>"]:::new
    B["⑦ LoanPeriodClose<br/>LoanCloseApprover<br/><i>fixes a period's figures</i>"]:::new
    H["⑧ Holdings · FundRatioCalcs<br/>FundLedgerJournal · catalog<br/><i>existing figures</i>"]:::mod
    W -- "terms JSON" --> T
    T -- "dues" --> S
    S -- "matches" --> P
    P -- "oldest unpaid" --> C
    C -- "decision" --> P
    P -- "loans columns" --> U
    P -- "accrual" --> B
    S -- "income, sale" --> H
    B -- "journal, price" --> H
    click W "#①-terms-drafting" "Open card ①"
    click T "#②-terms" "Open card ②"
    click S "#③-dues-and-receipts" "Open card ③"
    click P "#④-loan-position" "Open card ④"
    click C "#⑤-credit" "Open card ⑤"
    click U "#⑥-loans-screen" "Open card ⑥"
    click B "#⑦-period-close" "Open card ⑦"
    click H "#⑧-holdings-ratios-ledger" "Open card ⑧"
```

**Green** new, **amber** modified. Files are in the [LLD file map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Terms drafting | `LoanTermsDraft`, `LoanTermsDrafter`, `LoanTermsReviser` | Drafts and corrects blocks | Job | Nothing; proposes | [card ① →](#①-terms-drafting) |
| ② | Terms | `Loan`, `LoanTermsVersion`, `LoanTermsValidator`, `LoanScheduleBuilder` | Validates, versions, builds dues | Request | Whether terms are valid | [card ② →](#②-terms) |
| ③ | Dues and receipts | `LoanDue`, `LoanReceipt`, `LoanReceiptPoster` | Settles dues, creates income and sales | Request | Which due is settled first | [card ③ →](#③-dues-and-receipts) |
| ④ | Loan position | `LoanPositionRefresher`, `LoanDailyJob` | Saves outstanding, overdue, accrued | Daily job, after each change | Days overdue | [card ④ →](#④-loan-position) |
| ⑤ | Credit | `LoanCovenant`, `LoanCreditDecision`, `DebtRatioCalcs` | Suggests, records, measures | Daily job, request | What to suggest | [card ⑤ →](#⑤-credit) |
| ⑥ | Loans screen | Debt controllers, `LoanAttentionList` | Shows and acts | Request | The order of the list | [card ⑥ →](#⑥-loans-screen) |
| ⑦ | Period close | `LoanPeriodClose`, `LoanCloseApprover` | Fixes interest and value | Request | What blocks a close | [card ⑦ →](#⑦-period-close) |
| ⑧ | Existing figures | `PortfolioInvestment`, `FundRatioCalcs`, `FundLedgerJournal` | Returns, books, compliance | As today | – | [card ⑧ →](#⑧-holdings-ratios-ledger) |

### One run, end to end

Recording Nila Foods' coupon from the attention list:

```mermaid
sequenceDiagram
    actor M as Meera
    participant U as LoanReceiptsController
    participant P as LoanReceiptPoster
    participant H as PortfolioCashflow
    participant R as LoanPositionRefresher
    M->>U: Record receipt, 31.50 + 3.50 TDS
    U->>U: authorize, loan from policy scope
    U->>P: call(loan, attributes, user)
    P->>P: lock loan, match oldest due first
    P->>H: Actual income 35.00 lakh
    P->>R: refresh(loan)
    R-->>P: outstanding, overdue, next due
    P-->>U: receipt
    U-->>M: Turbo streams: row, cards, list
```

### Lifecycles

**Terms version (stored)**

```mermaid
stateDiagram-v2
    [*] --> draft
    draft --> submitted: submit, nothing open
    submitted --> draft: reject or edit
    submitted --> active: approver approves
    active --> superseded: newer version<br/>approved
```

**Loan status (stored)**

```mermaid
stateDiagram-v2
    state "default" as in_default
    [*] --> draft
    draft --> performing: first draw
    performing --> watch: person decides
    watch --> performing: person decides
    performing --> in_default: approved
    watch --> in_default: approved
    in_default --> restructured: new terms<br/>approved
    in_default --> performing: cured and<br/>approved
    restructured --> performing: approved
    performing --> closed: repaid
    watch --> closed: repaid
    restructured --> closed: repaid
    in_default --> closed: settled or<br/>written off
```

- **Overdue is derived**, not a stored status: a performing or watch loan with an unpaid due shows an Overdue badge.
- That avoids a stored status going stale overnight.

**Credit decision (stored)**

```mermaid
stateDiagram-v2
    [*] --> suggested: daily job
    [*] --> requested: person
    suggested --> requested: person agrees
    suggested --> withdrawn: borrower pays
    suggested --> dismissed: person, reason
    requested --> approved: approver
    requested --> rejected: approver
```

**Period close (stored)**

```mermaid
stateDiagram-v2
    [*] --> draft
    draft --> submitted: no blockers
    submitted --> draft: rejected
    submitted --> closed: approver approves
    closed --> reopen_requested: latest only,<br/>with a reason
    reopen_requested --> closed: rejected
    reopen_requested --> reopened: approver approves
```

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Fund page, Portfolio tab | Opens investments | A menu: **Investments** (today's screen) and **Loans**, with a count of overdue loans. Without loans it stays a plain tab | Staff who can see the fund |
| Loan page | – | One page per loan | Same |
| Holding page | Trades, income, documents | Adds an **Open loan** button | Same |
| Company menu | – | Nothing: loans live inside the fund | – |
| Email | – | One morning summary; approval and breach alerts | Tagged staff, approvers |
| LP pages | Portfolio and statements | Unchanged | LPs |
| Fund › Ratios, and a ratio's page | Existing ratios | Adds loan ratios, each with **How it's worked out**: the definition, the figures and the loans | Staff who can see the fund; never LPs |

**Main everyday journey**

```
┌ Alpha Credit Fund I › Loans ─────────────────────────────── as of 31/03/2027 08:05  ⟳ ┐
│ [Overview] [Loan book] [Dues ④] [Credit ②] [Period close]                              │
│ ① Outstanding │ Overdue │ Received │ Running yield │ At risk 90+ │ Accrued             │
│ ② What needs attention (6)                          [All] [Payments] [Credit] [Approvals]│
│    Orion Textiles    200 days overdue · ₹54.00 lakh           [Open Credit]             │
│    Kaveri Logistics  45 days overdue · ₹24.00 lakh            [Record receipt] ③        │
│ ④ Expected and received, by month   │ ⑤ By days late: 0 · 1–30 · 31–60 · 61–90 · 90+   │
└────────────────────────────────────────────────────────────────────────────────────────┘
```

| Step | The user… | They see |
|---|---|---|
| J1.1 | Opens the fund's Portfolio tab and picks Loans | ① Six cards and ② the ordered list |
| J1.2 | Hovers over a card's ⓘ | How the figure is worked out |
| J1.3 | Clicks ③ Record receipt on Kaveri's row | A popup, pre-filled with ₹24.00 lakh |
| J1.4 | Changes the amount to ₹15.00 lakh | "₹9.00 lakh will stay overdue from 14/02/2027" |
| J1.5 | Saves | The row, cards and ⑤ change in place |
| J1.6 | Clicks the Overdue card | Dues, filtered to the rows that add up to it |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help (title ⓘ intro, field tooltips, empty state, What's next) | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Loans screen shell | tab group | `evergreen/funds/_fund_details` | Fund's own | 5 pills, 6 with a facility | One frame per pill | – | – | Refresh | Title ⓘ | mw-100 |
| Overview | dashboard | `compliance_home` | Fund › Portfolio › Loans | – | Receipt: replace row, cards, list | 6, each opens its rows | Pills by kind | Row buttons | Card tooltips; "Nothing needs attention" | mw-100 |
| Loan book | index | `capital_calls/_index` | Fund › Portfolio › Loans | – | Grid frame | Outstanding, undrawn, value | `layouts/filter`, `SearchComponent` | Add loan · Download · Actions (Benchmark rates) | Column tooltips; empty state | mw-100 |
| Dues | index | `capital_calls/_index` | Fund › Portfolio › Loans › Dues | – | Receipt: replace row and cards | Due, received, overdue | Status, borrower, dates | Record receipt · Download | "Nothing is overdue" | mw-100 |
| Credit | index | `compliance_register_items` index | Fund › Portfolio › Loans › Credit | Watchlist / Covenants | Result: replace row | Watch, default, breached | Status, borrower | Record result | Column tooltips | mw-100 |
| Period close | show + list | ledger close checklist (`FundLedgerClose` steps) | Fund › Portfolio › Loans › Period close | – | Value saved: replace row | Income, receivable, value | – | Prepare · Approve · Reopen | Step ⓘ; blockers link to the fix | mw-100 |
| Loan page | show | `capital_calls/show` + `_show` | Fund › Portfolio › Loans › name | Payments / Terms / Income / Credit / Activity (Notes, Tasks, Calendar, Documents, History) | Per action, by `dom_id` | 5 | On Payments | Main action + Actions | What's next line | mw-100 |
| Add loan / change terms | wizard | shared `wizard` controller, `capital_distributions` wizard | Fund › Portfolio › Loans › Add loan | 4 steps | Schedule preview frame | – | – | Back · Save draft · Next | Step intro with example | mw-100 |
| Describe in words | form page | `compliance_check_drafts/show` | Loan › Describe | – | Draft and each round: streams | – | – | Draft terms · Undo · Use these terms | Source tooltips | mw-100 |
| Record receipt, draw, charge, covenant result; upload a payment list | popup form | KYC Request Updates modal cards | – | – | Stream on save | – | – | Save | Result preview | – |
| Borrowing | index | `capital_calls/_index` | Fund › Portfolio › Loans › Borrowing | – | Grid frame | Limit, drawn, available | – | Record draw / repayment | Empty state | mw-100 |
| Ratio page (loan ratios) | show | `fund_ratios/show`, plus the [mock](mocks/ratios.html) | As today | – | – | – | – | As today | How it's worked out; the reason when a ratio can't be calculated | As today |

- Badges use `bg-X-subtle text-X`: Performing success · Watch info · Overdue danger · Default danger · Restructured secondary · Closed secondary.
- Consequential actions (approve, write off, reopen) use the action-summary popup with 3 or 4 cards.
- No new CSS or colours.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | A loan sits beside the holding | Reuses returns, LP allocation and statements |
| D2 | Terms belong to the instrument, dues to the loan | Two funds can hold the same NCD |
| D3 | Terms are a fixed set of blocks | Bespoke loans fit; nothing runs as code |
| D4 | Dues are a new table, not "Expected" income rows | Existing income sums would count them |
| D5 | A receipt creates today's income and sale records | One source, existing figures keep working |
| D6 | Accrued interest is worked out, and saved only at close | No daily rows to go stale |
| D7 | The position is stored on the loan | Fast lists, one definition of overdue |
| D8 | Statuses are suggested, never set | A default is a judgement |
| D9 | The close proposes a journal | Journals are already balanced and approved |
| D10 | One screen under Portfolio, opening on the attention list | Staff need the next action, not a menu |
| D11 | AI returns changes, not a fresh draft | A fix can't disturb other terms |
| D12 | Benchmark rates are entered, not fed | Smallest thing that makes floating loans work |
| D13 | Ratios are definitions read by one calculator | A firm's own definition can come later without a rewrite |
| D14 | Loan ratios are hidden from LPs | The working names late borrowers |

#### D1. A loan sits beside the holding

- **Problem:** loans need a rate, dues and a status; holdings only have quantity and price.
- **Decision:** `Loan` belongs to one `AggregatePortfolioInvestment`. Existing records stay the money record.
- **Why:**
  - Portfolio IRR, LP allocation, statements and SEBI reports already read holdings.
  - A mixed fund has one portfolio.
- **Not chosen:** a separate `LoanFacility` with its own value, as in `docs/gtm/us_gtm/private_credit_funds.md`, because a fund would have two values.
- **Where:** `Loan`, `loans.aggregate_portfolio_investment_id`.
- **Status:** recommended; **approve or change this before phase 1**.

#### D2. Terms belong to the instrument, dues to the loan

- **Problem:** two funds of one firm can each buy part of the same NCD.
- **Decision:** `LoanTermsVersion` belongs to `InvestmentInstrument`; each fund's `Loan` has its own dues, scaled to what it lent.
- **Why:** terms are approved once; each fund still tracks its own money.
- **Not chosen:** terms per loan, because the copies would drift.
- **For now:** one fund per loan. A second fund is refused (X19), because prices belong to the instrument and no screen records each fund's share.
- **Where:** `loan_terms_versions.investment_instrument_id`, `loan_dues.loan_id`.

#### D3. Terms are a fixed set of blocks

- **Problem:** loans vary, but free-form formulas are unsafe and can't be checked.
- **Decision:** JSON made of known blocks, checked by `LoanTermsValidator`. Fields used in lists are also columns.
- **Why:** new combinations need no code; the schema is versioned; nothing is evaluated.
- **Not chosen:** a formula per loan (code from data), or a column per term (never complete).
- **Only for terms:** ratios may be defined as data (D13), because they only read figures and never create a payment.
- **Where:** `loan_terms_versions.terms`, `.schema_version`.

#### D4. Dues are a new table

- **Problem:** `PortfolioCashflow` can already be tagged "Expected".
- **Decision:** dues live in `loan_dues` and never create a `PortfolioCashflow`.
- **Why:** some existing totals sum every tag (P2, P3 in the gap analysis), so expected money would look received.
- **Not chosen:** fixing the tags first, because it changes equity figures and needs its own approval.
- **Where:** `LoanDue`.

#### D5. A receipt creates today's income and sale records

- **Problem:** existing returns read `PortfolioCashflow` and `PortfolioInvestment`.
- **Decision:** `LoanReceiptPoster` writes one Actual income row for interest and one sale for principal, both linked to the receipt.
- **Why:** nobody enters money twice, and a reversal can undo exactly what was made.
- **Not chosen:** teaching every report to read receipts.
- **Where:** `loan_receipts.portfolio_cashflow_id`, `.portfolio_investment_id`.

#### D6. Accrued interest is worked out, and saved only at close

- **Problem:** interest grows daily; 60 loans would write 21,900 rows a year, wrong as soon as terms change.
- **Decision:** `LoanAccrual` calculates to a date. The daily figure is one column on the loan; closes save a row per loan.
- **Why:** open periods always follow current terms, and closed ones never move.
- **Not chosen:** a row per loan per day.
- **Where:** `loans.accrued_interest_cents`, `loan_period_figures`.

#### D7. The position is stored on the loan

- **Problem:** ranking 60 loans would otherwise read every due and match on each page view.
- **Decision:** `LoanPositionRefresher` is the only writer of the position columns. It runs daily, after each change, and on Refresh.
- **Why:** one definition of overdue; the list, cards and email agree; page cost is fixed.
- **Not chosen:** calculating per view, or an alerts table that could disagree with the loans.
- **Where:** `loans` position columns, `loans.position_at`.

#### D8. Statuses are suggested, never set

- **Problem:** a loan can be 90 days late because of a bank error.
- **Decision:** the daily job creates a suggested `LoanCreditDecision`; people request and approve it.
- **Why:** default stops income and can trigger rights; the reason must be on record.
- **Not chosen:** automatic default on day 90.
- **Where:** `loan_credit_decisions`.

#### D9. The close proposes a journal

- **Problem:** the ledger derives purchases and sales but ignores portfolio income, so loan interest never arrives.
- **Decision:** receipts and closes create `FundLedgerJournal`s. Receipt journals wait for approval; a close's journal is approved with the close.
- **Why:** journals already balance, need approval, and are reversible.
- **To settle in phase 5:** the ledger refuses a journal's own preparer. A close follows this change's rule (any approver), so its journal needs an agreed exception, or the ledger rule applies to it.
- **Not chosen:** new posting code in the derived ledger, or `AccountEntry` rows as derivatives do.
- **Where:** `LoanJournalBuilder`, `loan_period_closes.fund_ledger_journal_id`.

#### D10. One screen under Portfolio, opening on the attention list

- **Problem:** debt work is spread over payments, covenants, approvals and closes.
- **Decision:** one Loans screen, under Portfolio beside Investments, using the `layouts/_dropdown_tab` pattern of Cash flows and Financials. Overview ranks every item from all four and gives each one button.
- **Why:** staff start each day from one place; the other views are for looking things up.
- **Why under Portfolio:** a loan is a holding, and derivatives already sit there.
- **Not chosen:** a top-level Loans tab (it splits one portfolio in two), separate tabs for each view, or a customisable dashboard first.
- **Where:** `LoanAttentionList`, Overview.

#### D11. AI returns changes, not a fresh draft

- **Problem:** re-drafting to fix one term can alter another unnoticed.
- **Decision:** `LoanTermsReviser` returns a list of path → value changes from an allowlist; each round is saved.
- **Why:** before and after can be shown, locks can be enforced, and undo is exact.
- **Not chosen:** sending the whole description again.
- **Where:** `loan_terms_rounds`.

#### D12. Benchmark rates are entered, not fed

- **Problem:** US loans usually float over SOFR.
- **Decision:** a small `benchmark_rates` table, typed or imported.
- **Why:** quarterly resets need about four rates a year.
- **Not chosen:** a feed through `MarketDataProvider`; it can be added later without changing loans.
- **Where:** `BenchmarkRate`.

#### D13. Ratios are definitions read by one calculator

- **Problem:** firms disagree on what to count. Running yield is 13.6% on fair value, 11.8% on principal, and 8.1% if overdue loans are left out too.
- **Decision:** each ratio is a definition: a top figure, a bottom figure, and loan filters picked from a fixed list. One calculator reads them all.
- **In phase 4:** the definitions are a file in the code. Nobody can edit them, so there's no table, screen or approval.
- **Why:** all 13 ratios are one figure divided by another, and a firm's own definition can be added later without rewriting the calculator. Harder maths (yield to maturity, accrual, average life) stays in code.
- **Not chosen:**
  - A method per ratio: rewritten as soon as a firm wants its own.
  - `RatioFormula`: it only adjusts existing ratios with account entries, and can't read loans.
  - Fund formulas: they run as Ruby.
  - A formula language now: Dentaku comes in only when formulas are typed. The options are compared in [the phase 4 design, section 3](phase4-ratio-definitions.md#3-decisions).
- **Where:** `config/debt_ratios.yml`, `DebtRatioDefinitions`, `DebtRatioFigures`, `DebtRatioCalcs`.

#### D14. Loan ratios are hidden from LPs

- **Problem:** when a fund has "Show Fund Ratios to LPs" on, its LPs can open every fund-level ratio. The working would name late borrowers.
- **Decision:** investors never get loan ratios or their working, in lists, on the ratio page, in the API or through the assistant (X37).
- **Why:** the proposal promises that LPs don't see loans or late payers.
- **Not chosen:** showing LPs the percentage without the working. A fund may want that later, as its own switch.
- **Where:** `FundRatioPolicy`, both its scope and `show?`.

**FAQ**

| Question | Answer |
|---|---|
| Why isn't Overdue a status? | It changes by itself at midnight. A derived badge can't go stale |
| Why does the whole pack stay behind two switches? | Support turns it on per firm; the fund manager per fund, as with derivatives |
| Why no company-wide loans page? | One fund at a time covers the need. It can be added over the same stored positions |

---

## 3. One card per box

### ① Terms drafting

Turns words into blocks, and corrections into small changes.

| Owns | Reads / receives | Produces |
|---|---|---|
| `loan_terms_drafts`, `loan_terms_rounds` | Description, answers, nudges, known figures | Terms JSON for a draft version |

```mermaid
flowchart TD
    A["Description or nudge"] --> J["LoanTermsDraftJob"]
    J --> M["LlmService, structured output"]
    M --> K{"Known path,<br/>has a source?"}
    K -- "no" --> N["Listed as not used"]
    K -- "yes" --> L{"Locked by<br/>a person?"}
    L -- "yes" --> Q["Ask first"]
    L -- "no" --> V["Show before and after"]
    V --> F{"Known figure<br/>given?"}
    F -- "yes" --> T["Rebuild and compare"]
    T -- "no match" --> Z["Nothing changed"]
    T -- "match" --> O["Offer it"]
    F -- "no" --> O
    O --> U["Person accepts"]
```

| Part | Job / queue | Retry | Idempotency |
|---|---|---|---|
| `LoanTermsDrafter` | `LoanTermsDraftJob`, `:default` | None; the user retries | One running round per draft |
| `LoanTermsReviser` | Same | None | Refused if the round number moved on (E41) |

- **Known figures:** AI may propose up to 3 readings; code rebuilds the schedule for each and keeps only exact matches.
- **What is sent:** the description, block definitions, and up to 3 of the firm's own approved terms. No LP or borrower financial data.
- **Ready to use** when no question or assumption is open, every sentence is linked or not modelled, the schedule builds, and known figures match.

**Worked examples:** H41–H46, E37–E42, X27–X33 ([business-rules § 4](business-rules.md#4-describing-a-loan-in-words--phase-3))

**FAQ**

| Question | Answer |
|---|---|
| Can AI submit terms? | No. It has no tools; a person presses "Use these terms", then submits |
| Which model? | The firm's own provider through `LlmService` |

### ② Terms

Keeps what was agreed, and turns it into payments.

| Owns | Reads / receives | Produces |
|---|---|---|
| `loans`, `loan_terms_versions`, `benchmark_rates` | Blocks from the form, a draft or an uploaded schedule | `loan_dues`; a holding purchase per draw |

| Block | Phase 1 supports |
|---|---|
| `principal` | Face value, issue price, several draws |
| `interest` | Fixed, step-up, floating with floor and cap; cash or PIK; 5 frequencies; 4 interest methods; charged on principal or face value |
| `moratorium` | Paused payments; interest waived or added to principal |
| `repayment` | Bullet, equal principal, custom dates |
| `fees` | Upfront, exit |
| `penal` | A yearly rate on late amounts; used to suggest a charge |
| `redemption_premium` | Amount or percentage; target IRR when all cashflows are fixed |
| `grace_days` | Days before a late payment asks for attention. The due date never moves |
| `weekend_rule` | Keep the date, or move it to the next working day. Weekends only; bank holidays come later |
| Recorded, not calculated | Calls, puts, conversion, revenue share, rate triggers, cash sweep |

- **Upload a payment list**, instead of building one, in Add loan or Change terms:

| Step | What happens |
|---|---|
| Template | An xlsx with four columns: Due on, Interest, Principal, Fees |
| Checks | Dates are valid, in order and after the issue date; no negative amounts; principal equals the loan amount. Every problem is listed by row, and nothing is saved until all are fixed |
| Preview | The same Check schedule step as a built loan |
| Approval | A user with the Approver role, as for any terms. `schedule_source` becomes `uploaded` |
| Afterwards | Interest is earned evenly between the dates. A corrected list is a new version, and paid payments stay |
| Drawing it | One draw for the full amount, because the list assumes all of it is lent |
- **Original:** the first approved schedule is saved on version 1 (`schedule_snapshot`) and never changes. Payments compares it with the latest.
- **Source:** a version can name its agreement: document, clause and page.
- **Rebuild:** a new version replaces only unpaid dues on or after its date.
- **Draw:** `LoanDrawRecorder` runs the existing `PortfolioInvestmentCreate`. A `loan_draws` row links each draw to its purchase and holds the form token. Drawing needs approved terms.
- **Units:** one unit is ₹100 of face value, or 1 in other currencies. This can't change after the first draw, and small units keep odd amounts exact because holdings keep 2 decimals for units bought.
- **Units sold on repayment:** units held × principal repaid ÷ principal outstanding. PIK makes principal larger than face value, so dividing by the unit size would sell more units than the fund holds (E58).
- **Currency:** a loan has its own currency, taken from its instrument, as holdings do (H17).
  - Terms, dues, draws and outstanding stay in the loan's currency.
  - Currencies without hundredths, such as yen, aren't offered.
  - The holding converts each purchase at the fund's accepted rate on its date (`FxRateResolver`). With no rate, the draw is refused (X11).
  - Loan book totals are in the fund's currency, at the latest accepted rate.
  - A receipt's income is converted at the rate on the day it is received (H25). The gain or loss from rate moves on principal comes from the holding, as today.
- **Price guard:** each purchase saves a cost price, and the latest price wins (P5). A draw on a loan already valued below cost therefore re-saves the last approved price for that date.

**Worked examples:** H1–H17, E1–E18, X1–X20 ([business-rules § 1](business-rules.md#1-terms-schedule-and-draws--phase-1))

**FAQ**

| Question | Answer |
|---|---|
| What if a firm needs a block we don't have? | Upload the schedule now; add the block in code later |
| Can active terms be edited? | No. A change is a new version |

### ③ Dues and receipts

Matches money to what was owed.

| Owns | Reads / receives | Produces |
|---|---|---|
| `loan_dues`, `loan_receipts`, `loan_receipt_matches` | Date, cash, TDS, chosen dues | Actual income row, holding sale, receipt journal |

```mermaid
flowchart TD
    A["Receipt"] --> B["Oldest unpaid due first"]
    B --> C["Fees, then interest,<br/>then principal"]
    C --> D{"Money left?"}
    D -- "more dues" --> B
    D -- "no dues left" --> E{"User's choice"}
    E -- "keep" --> F["On account"]
    E -- "repay early" --> G["Reduce principal,<br/>rebuild later dues"]
    D -- "none" --> H["Refresh position"]
    F --> H
    G --> H
```

- **Charges:** `LoanChargeRecorder` adds one due with `kind: charge`. Matching, overdue, the position and the ledger then treat it like any other due.

| Question | Rule |
|---|---|
| Which types? | Penal interest, revenue share, other fee |
| Who works out the amount? | Staff type it. For penal interest CapHive suggests: late amount × penal rate × days ÷ 365 (360 for actual/360 loans), following any part-payments |
| Charged twice for the same days? | No. `charged_to` records how far penal interest has been charged, and the next suggestion starts there |
| Needs approval? | No, like a receipt: a reason is required, it's logged, and it can be cancelled while unpaid. An approver sees it at the period close |
| When is it income? | In the period of its due date. For a loan in default, only when received |
| New terms approved? | Charges stay; only scheduled dues are rebuilt |

- **One transaction** covers the receipt, matches, income row and sale, holding a lock on the loan.
- **Double submit:** a form token with a unique index makes the second save return the first receipt (E28).
- **Upload receipts:** a file goes through the same matcher, one receipt per row, and shows the result before saving. `[loan_id, reference]` can't repeat among receipts that aren't reversed.
- **Reversal** is a new receipt row pointing at the original. It deletes the linked income row and sale through their own models, so counters update.

**Worked examples:** H18–H34, E19–E30, X21–X26 ([business-rules § 2](business-rules.md#2-dues-receipts-and-overdue--phase-2))

**FAQ**

| Question | Answer |
|---|---|
| Why does a receipt not need approval? | It's a fact from the bank, fully reversible and logged. Its ledger journal still follows the ledger's own approval rule |
| Bank matching? | Not in this change. The amount and date fields are what a later bank feed would fill |

### ④ Loan position

Saves where each loan stands, once, for every screen.

| Owns | Reads / receives | Produces |
|---|---|---|
| Position columns on `loans` | Dues, matches, terms, decisions | Outstanding, overdue, oldest unpaid date, next due, accrued |

| Part | Queue | Retry | Idempotency |
|---|---|---|---|
| `LoanDailyJob` (one per firm with loans) | `:low` | 3 | Recalculates; same result |
| `LoanSummaryNotifier` | `:default` | 3 | `loan_daily_runs` unique per firm and date |

- **Days overdue** aren't stored. `oldest_unpaid_on` is, and the count is today minus that date.
- **Income by month:** `LoanIncomeStatement` reads `LoanAccrual` at each month end. A month's income is what fell due plus the change in accrued interest, so months add up to the close.
- **Order in the job:** refresh positions, create or withdraw suggestions, mark missed covenant tests, send one summary.

**Worked examples:** H18–H34, E19–E30, X21–X26 ([business-rules § 2](business-rules.md#2-dues-receipts-and-overdue--phase-2))

**FAQ**

| Question | Answer |
|---|---|
| What if someone edits the holding directly? | The refresh compares units held with units drawn less units sold, and lists a mismatch as an attention item |

### ⑤ Credit

Finds trouble early and records what was decided.

| Owns | Reads / receives | Produces |
|---|---|---|
| `loan_covenants`, `loan_covenant_tests`, `loan_credit_decisions` | Positions, typed results, last approved KPI value as a hint | Suggestions, statuses, values, `FundRatio` rows and their working |

| Trigger | Suggestion |
|---|---|
| Covenant breached, or early warning twice running | Watch |
| 30 days overdue | Watch |
| Fund's non-accrual point reached | Default and non-accrual |
| All overdue paid while in default | Return to performing |

**Kinds of covenant**

| Kind | Example | How it's checked |
|---|---|---|
| Figure | Net debt at most 4.0x | Code compares the figure with the limit in force on the test date |
| Document | Audited accounts within 90 days | Due date; a person accepts the document |
| Confirmation | No new borrowing | A person answers, with evidence |

| Result | Meaning |
|---|---|
| Pass | Within the limit |
| Early warning | Within the limit, past the warning level |
| Breach | Outside the limit. Never a default by itself |
| Can't be tested | Figure missing or not trusted. Never a pass |

- **Room left (headroom):** the gap between the result and the limit.
- **Corrections and waivers** add rows; a failed result is never overwritten. A waiver has an end date.
- **KPIs:** a covenant can name a KPI. The latest approved value is filled in, with its report, for a person to confirm.

- **Non-accrual:** accrued interest shows zero from the date, and unpaid accrued interest is reversed. Dues stay owed.
- **Value change:** saves a manual `Valuation` for the instrument, so every fund holding it is listed in the popup first.
- **Loan ratios** are definitions (D13), listed in [the phase 4 design, section 4](phase4-ratio-definitions.md#4-named-figures-and-standard-definitions). `FundRatiosJob` calls `DebtRatioCalcs` only for funds with loans, and saves each value in `FundRatio` and its working in `FundRatioWorking`.
- **Ratios in this change:** R1, R2, R4–R10, R12–R15. R3 (yield to maturity) shows on the loan page. R11 (security cover) and R16 (projected IRR) come later.

```mermaid
flowchart LR
    A["Loans, dues,<br/>decisions, values"] --> B["DebtRatioFigures<br/>adds up named figures"]
    D["debt_ratios.yml<br/>standard definitions"] --> C["DebtRatioCalcs"]
    B --> C
    C --> R["FundRatio<br/>the value"]
    C --> W["FundRatioWorking<br/>the working"]
```

| Ratio term | What it is | Example |
|---|---|---|
| Named figure | One amount that code adds up from loans, in the fund's currency | `fair_value` = ₹17.30 cr |
| Loan filter | Which loans a figure counts, chosen from a fixed list | Accruing; 90+ days overdue |
| Definition | Name, top figure, bottom figure, filters, display and help text | Running yield: yearly interest on accruing loans ÷ fair value |
| Working | The figures and loans behind one saved ratio | ₹2.36 cr ÷ ₹17.30 cr; Orion not counted |

| Situation | Result |
|---|---|
| The bottom figure is zero | n/a, never 0% (E54) |
| A figure is missing, such as a loan with no value | "Can't be calculated", naming the loan. Never treated as zero (E53) |
| A definition names an unknown figure or filter | Refused when the tests run, before release |
| One ratio fails | The others are still saved, and the failure is logged |
| A standard definition changes in a release | Its version goes up; saved ratios keep the version they used |
| Overview card and saved ratio | Both use the same definition, so they can't disagree (H62) |

**Worked examples:** H47–H62, E43–E54, X34–X37 ([business-rules § 5](business-rules.md#5-credit-covenants-and-ratios--phase-4))

**FAQ**

| Question | Answer |
|---|---|
| Why not read covenants straight from KPIs? | Definitions differ from loan to loan. The KPI is shown as a hint; a person confirms the result |
| Can a firm change how a ratio is worked out? | Not in phase 4. The definitions ship with CapHive |

### ⑥ Loans screen

Shows what needs doing, and lets staff do it there.

| Owns | Reads / receives | Produces |
|---|---|---|
| Views, `LoanAttentionList`, `LoanOverviewFigures` | Stored positions, decisions, covenants, closes | HTML, Turbo streams, xlsx |

**Order of the attention list**

| Rank | Item | Main action |
|---|---|---|
| 1 | In default, most days overdue first | Review recovery (the Overview button says Open Credit) |
| 2 | Overdue, most days overdue first | Record receipt |
| 3 | Covenant breached, nearest fix date first | Review covenant |
| 4 | Borrowing due within 7 days (phase 6) | Record repayment |
| 5 | Waiting for approval, oldest first | Review |
| 6 | Data gaps: rate missing, test missed, holding mismatch | Fix |
| 7 | Period ended or ending today, not closed | Prepare close |
| 8 | Due within 7 days | Record receipt |

- Ties use the larger amount, then the borrower's name.
- The first 10 rows show, with "Show all". The tab badge counts ranks 1 and 2 by loan.

**Routes**

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET `/funds/:fund_id/loans/overview` | `LoanWorkspaces#overview` | Overview | Frame |
| GET `/funds/:fund_id/loans` | `Loans#index` | Loan book | Frame, xlsx |
| GET `/funds/:fund_id/loan_dues` | `LoanDues#index` | Dues | Frame, xlsx |
| GET `/funds/:fund_id/loans/credit` | `LoanWorkspaces#credit` | Watchlist, covenants | Frame |
| POST `/funds/:fund_id/loans/refresh` | `LoanWorkspaces#refresh` | Queues a refresh | Stream |
| GET, POST, PATCH `/loans…` | `Loans` | Page, add, edit draft | HTML |
| POST `/loans/:id/draws` | `LoanDraws#create` | Records a draw | Stream |
| POST `/loans/:id/receipts`, `/receipts/preview` | `LoanReceipts` | Records or previews | Stream |
| GET, POST `/loans/:id/charges`; PATCH `/loan_dues/:id/cancel` | `LoanCharges#new, #create, #cancel` | Suggests, adds or cancels a charge | Stream |
| POST `/loan_receipts/:id/reverse` | `LoanReceipts#reverse` | Reverses | Stream |
| PATCH `/loan_terms_versions/:id/submit`, `approve`, `reject` | `LoanTermsVersions` | Moves the version | Stream |
| POST `/loan_terms_drafts…` | `LoanTermsDrafts` | Draft, revise, accept, undo | Stream |
| PATCH `/loan_credit_decisions/:id/…` | `LoanCreditDecisions` | Request, approve, reject, dismiss | Stream |
| POST `/loan_covenants/:id/tests` | `LoanCovenantTests#create` | Records a result | Stream |
| `/funds/:fund_id/loan_period_closes…` | `LoanPeriodCloses` | Prepare, submit, approve, reopen | HTML, stream |
| `/funds/:fund_id/fund_facilities…` | `FundFacilities` | Borrowing | Stream |

**Who can do what**

| Role | See | Add, record, prepare | Approve |
|---|---|---|---|
| Staff who can edit the fund | ✓ | ✓ | Only with the Approver role, their own work included |
| Staff who can only see the fund | ✓ | ✗ | ✗ |
| LPs and advisors | ✗ | ✗ | ✗ |
| Another firm | ✗ | ✗ | ✗ |

- `LoanPolicy` delegates to `FundPolicy`, then requires the user's own firm to own the fund. That keeps LPs with fund access out.
- A feeder's tab shows the master's loans read-only, as its portfolio does today.

**Loan page journey**

| Step | The user… | They see |
|---|---|---|
| J2.1 | Opens Kaveri from the list | Status, five figures, and "₹24.00 lakh has been overdue for 45 days" |
| J2.1b | Opens Income | Interest earned, cash and overdue by month, and how the balances moved |
| J2.1c | Opens Activity | Notes, tasks, calendar, documents and history, as on an investor |
| J2.2 | Reads Payments | Each due, with its receipts beneath |
| J2.3 | Opens Terms | Plain-words terms, and older versions |
| J2.4 | Opens Credit | Covenants, the suggestion, past decisions |
| J2.5 | Clicks Add a charge | ₹5,917.81 suggested, with its working; on save, a new row in Payments |

**Add loan journey**

| Step | The user… | They see |
|---|---|---|
| J3.1 | Picks the borrower and names the loan | Step 1 of 4 |
| J3.2 | Types terms, or chooses Describe in words | Plain-words summary beside the form |
| J3.2b | Or uploads a payment list | Each problem by row, or the payments to check |
| J3.3 | Checks the schedule | Every payment, totals, yearly return |
| J3.4 | Submits | "Waiting for approval", and who can approve |

**Build notes:** pills are lazy frames; popups load by frame; stream targets are `dom_id(loan, :attention)`, `loan_cards` and `loan_attention_count`. The chart uses the app's existing chart helper with theme colours.

**Worked examples:** H35–H40, E31–E36 ([business-rules § 3](business-rules.md#3-monitoring-screens--phase-2))

**FAQ**

| Question | Answer |
|---|---|
| Can someone hide a row? | No. A row goes when its cause is dealt with. A credit suggestion can be dismissed with a reason |
| Why is an overdue loan ranked above a covenant breach? | Unpaid money is a fact; a breach is a warning |

### ⑦ Period close

Fixes interest and value once per period.

| Owns | Reads / receives | Produces |
|---|---|---|
| `loan_period_closes`, `loan_period_figures` | Positions as of the end date, values, last close | Saved figures, a manual price, one journal |

**How Jan–Mar 2027 adds up (₹ lakh)**

| | Nila | Kaveri | Total |
|---|---|---|---|
| Fell due in the quarter | 35.00 | 24.00 | 59.00 |
| + Accrued at the end of 31/03/2027 | 35.00 | 12.40 | 47.40 |
| − Accrued at the end of 31/12/2026 | 35.00 | 12.52 | 47.52 |
| **= Income** | **35.00** | **23.88** | **58.88** |

A month's last day counts in that month, so equal payments give equal months. The loan page counts today only once it is over, so on 31/03/2027 it shows ₹34.61 lakh for Nila.

```
Receivable:  47.52 opening + 58.88 income − 35.00 received = 71.40 closing
             71.40 = 47.40 accrued + 24.00 overdue (Kaveri)
```

**How nothing is counted twice**

| Risk | What stops it |
|---|---|
| Accrued interest in the price **and** as receivable | Loan prices exclude accrued interest |
| Discount booked at a close, then again as **unrealised** gain when the price rises | The close journal moves the recognised part out of unrealised gain (E60) |
| The same discount again as **realised** gain on repayment | The receipt journal moves it out of realised gain (H68) |
| PIK booked as income, then again as a gain | Same two rules |
| Interest typed into "Net Current Assets" as well | The close warns and asks for it to be removed |
| Interest as portfolio income **and** in the journal | The ledger ignores portfolio income today; the journal is the only entry |

- **Blockers:** value missing, rate missing, unapproved decision dated in the period, earlier period open, statement locked.
- **Journal:** created and submitted by the person who submits the close, so the person approving the close can approve it too.
- **Reopen:** the latest close only. One person asks with a reason, which prepares the reversal; another approves both. The old figures are kept.

**Worked examples:** H63–H71, E55–E61, X38–X42 ([business-rules § 6](business-rules.md#6-period-close-and-the-books--phase-5))

**FAQ**

| Question | Answer |
|---|---|
| Monthly or quarterly? | Set per fund; quarterly by default |
| What happens to interest between closes? | Overview shows today's figure. Fund value uses the last close |

### ⑧ Holdings, ratios, ledger

What CapHive already has, and the few places it changes.

| Owns | Reads / receives | Produces |
|---|---|---|
| Existing models | Income, sales, prices, journals, saved interest | Returns, statements, compliance results |

- The changes are listed in [Changes to existing models](#data-model-and-schema-changes).
- **Compliance:** `ComplianceDataCatalog` gains `loans` and `fund_borrowings` sources. That lets India's borrowing limits and US fund-agreement limits be written as packs.

**Worked examples:** H72–H75, E62–E64, X43–X44 ([business-rules § 7](business-rules.md#7-fund-borrowing-and-compliance--phase-6)); also H8 and H18 for draws and income

**FAQ**

| Question | Answer |
|---|---|
| Does MOIC change? | No. It still leaves income out (P1) |
| Can equity figures move? | The one shared calculation adds saved loan interest, which is zero without loans (E14) |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Terms {
        class Loan {
            <<Model>>
            +days_overdue(on)
            +overdue?()
            +current_terms(on)
        }
        class LoanTermsVersion {
            <<Model>>
            +submit!(user)
            +approve!(user)
            +reject!(user, reason)
        }
        class LoanTermsValidator {
            <<Service>>
            +call(terms)
        }
        class LoanScheduleBuilder {
            <<Service>>
            +call(terms, draws, rates)
        }
        class LoanDrawRecorder {
            <<Service>>
            +call(loan, attrs, user)
        }
        class BenchmarkRate {
            <<Model>>
        }
    }
    namespace Drafting {
        class LoanTermsDraft {
            <<Model>>
            +ready_to_use?()
        }
        class LoanTermsDrafter {
            <<Service>>
            +call(draft)
        }
        class LoanTermsReviser {
            <<Service>>
            +call(draft, input)
        }
        class LoanTermsDraftJob {
            <<Job>>
        }
    }
    namespace Collections {
        class LoanDue {
            <<Model>>
        }
        class LoanReceipt {
            <<Model>>
        }
        class LoanChargeRecorder {
            <<Service>>
            +suggest(loan, on)
            +call(loan, attrs, user)
            +cancel(due, user, reason)
        }
        class LoanReceiptMatch {
            <<Model>>
        }
        class LoanReceiptPoster {
            <<Service>>
            +call(loan, attrs, user)
            +preview(loan, attrs)
            +reverse(receipt, user, reason)
        }
        class LoanPositionRefresher {
            <<Service>>
            +call(loan, on)
        }
        class LoanDailyJob {
            <<Job>>
        }
    }
    namespace Credit {
        class LoanCovenant {
            <<Model>>
        }
        class LoanCovenantTest {
            <<Model>>
        }
        class LoanCreditDecision {
            <<Model>>
        }
        class LoanCreditSuggester {
            <<Service>>
            +call(loan, on)
        }
        class DebtRatioDefinitions {
            <<Service>>
            +all()
        }
        class DebtRatioFigures {
            <<Service>>
            +call(fund, end_date)
        }
        class DebtRatioCalcs {
            <<Service>>
            +call(fund, end_date)
        }
    }
    namespace Close {
        class LoanPeriodClose {
            <<Model>>
        }
        class LoanPeriodFigure {
            <<Model>>
        }
        class LoanCloseBuilder {
            <<Service>>
            +call(fund, period)
            +blockers()
        }
        class LoanCloseApprover {
            <<Service>>
            +approve(close, user)
            +reopen(close, user, reason)
        }
        class LoanJournalBuilder {
            <<Service>>
        }
    }
    namespace Workspace {
        class LoanPolicy {
            <<Policy>>
        }
        class LoanAttentionList {
            <<Service>>
            +call(fund, user)
        }
        class LoanOverviewFigures {
            <<Service>>
            +call(fund)
        }
    }
    LoanTermsVersion --> LoanTermsValidator
    LoanTermsVersion --> LoanScheduleBuilder
    LoanTermsDraftJob --> LoanTermsDrafter
    LoanTermsDraftJob --> LoanTermsReviser
    LoanTermsDraft --> LoanTermsVersion
    Loan --> LoanDue
    LoanDrawRecorder --> LoanPositionRefresher
    LoanReceiptPoster --> LoanReceiptMatch
    LoanChargeRecorder --> LoanDue
    LoanChargeRecorder --> LoanPositionRefresher
    LoanReceiptPoster --> LoanPositionRefresher
    LoanDailyJob --> LoanPositionRefresher
    LoanDailyJob --> LoanCreditSuggester
    LoanCreditSuggester --> LoanCreditDecision
    LoanCovenant --> LoanCovenantTest
    DebtRatioCalcs --> DebtRatioDefinitions
    DebtRatioCalcs --> DebtRatioFigures
    LoanOverviewFigures --> DebtRatioCalcs
    LoanCloseApprover --> LoanJournalBuilder
    LoanCloseBuilder --> LoanPeriodFigure
    LoanAttentionList --> Loan
```

### Data model and schema changes

```mermaid
erDiagram
    investment_instruments ||--o{ loan_terms_versions : "has"
    aggregate_portfolio_investments ||--o| loans : "is a"
    loans ||--o{ loan_dues : "owes"
    loans ||--o{ loan_draws : "lent"
    funds ||--o| loan_settings : "sets"
    loans ||--o{ loan_receipts : "received"
    loan_receipts ||--o{ loan_receipt_matches : "split into"
    loan_dues ||--o{ loan_receipt_matches : "settled by"
    loans ||--o{ loan_covenants : "promises"
    loan_covenants ||--o{ loan_covenant_tests : "tested"
    loans ||--o{ loan_credit_decisions : "decided"
    funds ||--o{ loan_period_closes : "closes"
    loan_period_closes ||--o{ loan_period_figures : "saves"
    loans ||--o{ loan_terms_drafts : "drafted"
    loan_terms_drafts ||--o{ loan_terms_rounds : "corrected"
    funds ||--o{ fund_facilities : "can borrow"
    fund_facilities ||--o{ fund_borrowings : "drew"
    loans {
        bigint id PK
        bigint fund_id FK
        bigint aggregate_portfolio_investment_id FK
        string status
        decimal outstanding_cents
        decimal overdue_cents
        date oldest_unpaid_on
        date next_due_on
        decimal accrued_interest_cents
        datetime position_at
    }
    loan_terms_versions {
        bigint id PK
        integer version_no
        string status
        date effective_from
        json terms
    }
    loan_dues {
        bigint id PK
        bigint loan_id FK
        date due_on
        decimal interest_cents
        decimal principal_cents
        decimal fee_cents
        decimal settled_cents
    }
    loan_receipts {
        bigint id PK
        bigint loan_id FK
        date received_on
        decimal cash_cents
        decimal tax_cents
        bigint reversal_of_id FK
    }
```

**Indexes:** listed with each table's columns in the [LLD schema detail](lld.md#schema-detail).

**Schema changes**

| Table | Why it exists | Key columns, and why |
|---|---|---|
| `loans` (new) | Gives a holding its loan status and position | `aggregate_portfolio_investment_id` unique: one loan per holding · `live_key` unique: one loan per fund and instrument, even before the first draw · position columns: fast lists (D7) · `non_accrual_from`: stops income |
| `loan_terms_versions` (new) | Keeps approved terms and their history | `terms`: the blocks · `effective_from`: which dues to rebuild · `maturity_on`, `rate_type`, `rating`, `seniority`: lists and compliance |
| `loan_dues` (new) | One row per payment owed | `kind`: scheduled or charge, so new terms never remove a charge · `charged_to`: stops charging the same days twice · `original_on` and original amounts: what was first promised · `settled_cents`: avoids summing matches |
| `loan_draws` (new) | One row per amount lent | `client_token` unique: double submit · `portfolio_investment_id`: the purchase it made |
| `loan_settings` (new) | Per-fund choices, as `FundLedgerSetting` does | Non-accrual point; monthly or quarterly close. `funds` isn't touched |
| `loan_receipts` (new) | One row per payment received | `tax_cents`: TDS isn't a shortfall · `client_token` unique: double submit · links to what it created |
| `loan_receipt_matches` (new) | One receipt can settle several dues, and the reverse | Amount per part, so interest and principal stay separate |
| `benchmark_rates` (new) | Floating loans need a dated rate | Unique per firm, benchmark and date |
| `loan_daily_runs` (new) | One summary a day | Unique per firm and date |
| `loan_terms_drafts`, `loan_terms_rounds` (new) | Corrections must be visible and undoable | `sent_context`: what went to AI · `locked_paths`: a person's edits win |
| `loan_covenants`, `loan_covenant_tests` (new) | Promises, and results on dates | `compare`, `limit_value`; `fix_by` for breaches |
| `loan_credit_decisions` (new) | Append-only record of each suggestion and decision | `kind`, `status`, `reason`, `amount_cents` |
| `loan_period_closes`, `loan_period_figures` (new) | Reported figures must not move | Unique per fund and end date; one figure row per loan |
| `fund_facilities`, `fund_borrowings` (new) | The fund's own debt | Limit; drawn, due and repaid dates |

Every column and index, with its reason, is in the [LLD schema detail](lld.md#schema-detail).

**Changes to existing models — each needs approval:**

| Where | Change | Effect without loans |
|---|---|---|
| `Entity` permissions | Append `enable_debt_funds`, `enable_loan_ai` | None |
| `Fund` features + `FundFeatureGuard` | Append `enable_loans`; refused on open-ended funds | None |
| `funds/_owner_fund_details`, `funds/_features` | Portfolio becomes a dropdown with Investments and Loans; one toggle | Portfolio stays a plain tab |
| `layouts/_dropdown_tab` (shared) | Optional count badge on the tab and row | No change |
| Holding page | **Open loan** button | Hidden |
| `QuickCaptureOwner::ATTACHABLE_TYPES`, `DOCUMENT_OWNER_TYPES` | Add `Loan`, so documents, tasks, notes and events can hang off one | None |
| `FundRatioCalcs` (fund value) | Add accrued interest from the last loan close | Adds zero |
| `FundRatiosJob`, `FundRatio` help lists | Call `DebtRatioCalcs`; names and explanations | Not called |
| `FundRatioWorking` | A new kind of working, `definition`. No column change | None |
| `RatioReview::StoredWorking` | Reads that kind, so the existing assistant can explain loan ratios to staff | None |
| `fund_ratios/show` | How it's worked out, for loan ratios only | None |
| `FundRatioPolicy`, scope and `show?` | Hides loan ratios from investors (D14) | None: every other ratio shows as today |
| `ComplianceDataCatalog` | Two sources | No change to packs |

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | Validated terms JSON on a draft version | Drafting never touches active terms |
| ② → ③ | Dues with date and amounts | Only ② creates or rebuilds scheduled dues; ③ adds charges |
| ③ → ④ | `LoanPositionRefresher.call(loan)` | ③ never writes position columns |
| ④ → ⑤ | `oldest_unpaid_on`, `overdue_cents` | ⑤ reads, never recalculates |
| ⑤ → ④ | Approved decision | ④ applies the non-accrual date |
| ④ → ⑥ | `loans` columns | ⑥ never opens a schedule for a list |
| ④ → ⑦ | `LoanAccrual.as_of(loan, date)` | Same code for today and for a close |
| ③ → ⑧ | Existing create operations | Never direct SQL on holdings |
| ⑦ → ⑧ | `FundLedgerJournal`, `Valuation` | Through existing models only |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Morning loan summary | Daily job, one or more items | FundOps and FundAccounting users who can see the fund | Email + in-app | No | On; none when nothing needs attention | `loan_daily_runs` per firm and day |
| Approval needed | Terms, decision or close submitted | Users with the Approver role who can see the fund | Email + in-app | No | On | Per submission |
| Approved or rejected | Decision made | The preparer | In-app | No | On | Per decision |
| Covenant breached | Breach recorded | FundOps users of the fund | Email + in-app | No | On | Per test |
| Draft ready | AI round finished | The person who asked | In-app | No | On | Per round |

- **Investors and advisors:** nothing. An interest distribution uses the existing distribution notices.
- **Borrowers:** nothing.
- New mailer and notifier classes only. `ApplicationMailer` isn't touched. Dates read "Mar 31, 2027".

### Cross-cutting concerns

#### Transactions and queries

- Receipt, matches, income, sale and position: one transaction, with the loan locked.
- Terms approval and dues rebuild: one transaction per loan using the instrument.
- Close approval: figures, prices and journal together. Ratio recalculation is queued after commit.

#### Exception handling and monitoring

| Failure | Who is told | Detail |
|---|---|---|
| Daily job fails for one loan | Support, through existing job alerts | Other loans continue; the loan's "as of" stays old and it joins the list as a data gap |
| AI timeout | The user, on the page | Description kept (X31) |
| Exchange rate missing for a foreign loan | The user, on the form | Existing message naming the currencies |
| Holding and loan principal differ | Staff, in the attention list | Never corrected automatically |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | New pack `funds/debt`, depends on `core` and `funds` | `funds/derivatives` | All |
| 2 | Thin controllers | Load, authorize, call one service | `DerivativeContractsController` | ⑥ |
| 3 | Deep modules | `LoanScheduleBuilder` and `LoanAccrual` are pure: no database | – | ② ④ |
| 4 | Reuse before you add | `WithApprovalMakers`, `WithFolder`, `WithExchangeRate`, `PriceResolver` | Ledger journals | ② ⑤ ⑦ |
| 5 | Configuration as data | Non-accrual point and close frequency per fund; ratio definitions in a file | Entity and fund settings | ⑤ ⑦ |
| 6 | Explicit state machines | Allowed moves in one place per model | `FundLedgerJournal` | ② ⑤ ⑦ |
| 7 | Append-only records | Decisions, receipts, reopened closes | `ApprovalMaker` | ③ ⑤ ⑦ |
| 8 | Background work | Daily job per firm, by id, repeatable | `DerivativeExpiryJob` | ④ |
| 9 | Notifications | Noticed, one recipient rule | `MarketDataOpsNotifier` | ④ |
| 10 | UI | Turbo frames and streams; no new CSS | Screen standards | ⑥ |
| 11 | Queries and data | `_cents` decimals, SQL sums, Ransack allowlists | `RansackerAmounts` | ⑥ |
| 12 | AI | `LlmService`, schema output, job | `ComplianceCheckDrafter` | ① |
| 13 | Rollout | Firm switch, then fund switch; six phases | Derivatives | All |
| 14 | YAGNI / DRY | No feed, no pricing model, no company-wide page | – | – |

#### Performance

- **Volume:** 60 loans a fund, about 12 to 40 dues each.
- **Heavy work** (accruals, suggestions) runs in the daily job or for one loan after a change.
- **`account_entries`** isn't read by any loan screen.

**Query budget** (each row is a test on 60 loans and 720 dues, E34)

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Fund page, Loans screen badge | 1 count | ≤ 1 | `count` on `loans` | – |
| Overview | 10 items, 6 cards, 12 months | ≤ 22 | One query per item kind (credit decisions and covenants added in phase 4, the fund’s own debt and its last period close after that); grouped sums | Borrower names from `loans` |
| Loan book | 25 a page | ≤ 15 | Holding, current version | Status, days late |
| Dues | 25 a page | ≤ 14 | Loan; matches with receipts | Settled amount is stored |
| Credit | 25 a page | ≤ 14 | Covenant, latest test by grouped max | Latest result |
| Income pane | 12 months | ≤ 10 | Dues, matches, versions | Monthly accruals are worked out in memory |
| Loan page + Payments | 40 dues | ≤ 32, login and page frame included; the same for any number of dues | Matches, receipts | Settlement |
| Terms / Credit / History panes | 25 | ≤ 12 each | Users | Approver names |
| Receipt and charge popups | Unpaid dues | ≤ 20 for the popup and its preview, two requests | – | – |
| Receipt save | 1 | ≤ 95; about 170 more when principal is repaid, nearly all in the existing holding sale, which stays as it is | – | – |
| Describe in words page | 1 draft, 20 rounds | ≤ 12 | Rounds | – |
| Period close page | 60 loans | ≤ 40, login and page frame included | Figures, prices by grouped max | Price per loan |
| Close approval | 60 loans | ≤ 30 + 2 per 100 loans, bulk insert | `insert_all` | Per-loan insert |
| Borrowing | 25 | ≤ 10 | – | – |
| Loan ratios, per fund and date | 13 ratios, 60 loans | ≤ 12 | `DebtRatioFigures`: grouped sums | Per ratio, per loan |
| Daily job, per loan | 1 | ≤ 8 + 1 update | – | Each loan is read again under its lock, so a receipt saved at that moment is never lost. Background only |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Every action authorizes; records load through `policy_scope` | `LoanPolicy` and children | X15, X16, X17 |
| 2 | Tenant isolation | Scope through the funds the user can see; investors and switched-in advisors get nothing; loan ratios are hidden from investors (D14); `entity_id`, `fund_id` read-only; borrower and instrument must be the same firm | Models, policies | X15, X16, X37 |
| 3 | Mass assignment | Never status, approver, position, `entity_id` or created-record ids | Controllers | X7, X35 |
| 4 | No code from data | Blocks and paths come from allowlists; ratio definitions ship with the code; nothing is evaluated | `LoanTermsValidator`, `DebtRatioDefinitions` | X29 |
| 5 | Injection | Bound SQL; Ransack allowlists; descriptions escaped | ⑥ | X28 |
| 6 | Background jobs | Take ids, reload through the firm, re-check access | ① ④ | E29 |
| 7 | Files and documents | Schedule upload: xlsx only, 2 MB, 600 rows | ② | H10, X2 |
| 8 | AI / LLM | Text is data; no tools; schema output checked again; own firm's examples | ① | X28, X29, X33 |
| 9 | Webhooks, tokens, links | N/A — none added | – | – |
| 10 | Rate limiting and cost | 30 AI rounds per user an hour, 200 per firm a day | ① | X32 |
| 11 | Audit and logging | `audited` on terms, receipts, decisions, closes; no descriptions in logs | All | H23, H55 |
| 12 | Verification | Brakeman, bundler-audit, isolation feature | – | X15 |
| 13 | Stored paths | Change paths match a fixed list; read by `dig`, never `send` | ① | X29 |
| 14 | File names from data | N/A — single file upload, no names from cells | – | – |
| 15 | Hosts and URLs | N/A — no stored URLs or fetches | – | – |
| 16 | Enforce at the endpoint | The same policy rule for button, action and job | Policies | X4, X17 |
| 17 | Impersonation | Support acting as a user has only that user's roles; the audit trail names both | `support_user_id` in the audit | X4 |
| 18 | Approval on money | Terms, decisions and closes always need the Approver role. Self-approval is allowed, by decision; the page names who prepared and who approved | ② ⑤ ⑦ | X4, X35, X39 |
| 19 | Verification flags | `approved_by` and `status` set only by services | ② ⑤ ⑦ | X35 |
| 20 | Security events | Switching AI drafting on is recorded | `SecurityEventCatalogue` | X30 |
| 21 | PII and secrets | Description and `sent_context` in `filter_parameters`; `DevPiiScrubber` clears them | ① | X31 |
| 22 | Emails that carry access | Links need sign-in; no attachments | ④ | H24 |
| 23 | Front end | No unescaped names; no new CDN scripts | ⑥ | X28 |
| 24 | Inbound and switch-on | No inbound. Both switches start off; post-deploy steps below | – | E13 |

### Worked examples

Every H/E/X row, with shared setup, spec scenario and feature, lives in [business-rules.md](business-rules.md) (H1–H75, E1–E64, X1–X44). The cards above cite the IDs; the QA checklist and tasks reuse them.

### Testing

- Cucumber only, driving the real screens in Playwright. Every scenario carries a comment with its ID and path; code comments name the same IDs.
- New steps in `features/step_definitions/debt_steps.rb`; AI replies are stubbed at `LlmService`.
- One setup step builds the four loans of the shared setup.
- Schedules are also checked against figures worked out by hand in business-rules.md.

### Risks and open questions

- Interest maths differs from the borrower's by a few rupees → each loan states its method, and the schedule is checked before approval.
- Existing holding screens can still edit a loan's trades → the daily check lists mismatches; loan holdings show a warning on those forms.
- Ledger double counting → rows H68, E58 and H69 compare the ledger with cash.
- Reversing interest on non-accrual may not match a firm's policy → confirm with the fund's auditor before phase 5.
- The product requirements document asks for more than this change delivers → [prd-comparison.md](prd-comparison.md) lists each item and where it goes.
- Regulatory limits → counsel must confirm the packs; this change only supplies data.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Extend holdings (D1), or a separate module? | Extend | **Decided**; built this way |
| 2 | Non-accrual: reverse unpaid interest, or stop from the date only? | Reverse | **Decided 26/12/2026**; auditor to confirm |
| 3 | Which firm pilots it, and in which country? | Decides holiday calendars and rate import | Deferred |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| enable-pilot-firm | production | `/admin/entities` › the pilot firm › tick `enable_debt_funds` | Everything is off by default | The pilot fund's form shows the Loans toggle |
| pilot-roles | production | Check the pilot has a second user with the Approver role, and FundOps and FundAccounting tags | Nothing can be approved, and no summary is sent, otherwise | Both confirmed |
| enable-loan-ai | production | After the firm agrees in writing, tick `enable_loan_ai` | Term sheets go to an AI provider | Security event recorded |
| qa-checklist | staging_in | Run `qa-checklist.md` and record the sign-off | Manual proof before the pilot | Sign-off table filled |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | D1, then the table of changes to existing models, then card ⑦ |
| Can phases ship separately? | Yes. Phases 1 and 2 already give a usable daily view |
