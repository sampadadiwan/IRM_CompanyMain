# US SPV Exit, Wind-Down and Closing — Design

> **Audience:** Engineering. **Companions:** [Proposal](proposal.md) · [Specs](specs/) · [LLD](lld.md) · [Mocks](mocks.html)
> **Planning only, no code changes.** Based on reading the code on `spv_phase0` on 2026-12-29; nothing was run.
> **Changes to existing code need approval:** [table](#changes-to-existing-code-needs-approval). **Legal dates and steps need a lawyer or accountant:** [table](#legal-facts-and-sources).

## Contents

- [1. The idea](#1-the-idea): [What this adds](#what-this-adds) · [Picture](#the-idea-in-one-picture) · [Key concepts](#key-concepts) · [Walkthrough](#walkthrough-one-example-start-to-finish) · [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names): [Picture](#picture) · [Boxes](#what-each-box-does) · [One run](#one-run-end-to-end) · [Lifecycles](#lifecycles) · [What users see](#what-users-see) · [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box): [①](#-exit) · [②](#-wind-down-record) · [③](#-checklist) · [④](#-final-filings) · [⑤](#-close-and-reopen) · [⑥](#-lock) · [⑦](#-screens)
- [4. Reference](#4-reference): [What exists](#what-exists-today) · [Legal facts](#legal-facts-and-sources) · [Classes](#class-diagram) · [Schema](#data-model-and-schema-changes) · [Existing code](#changes-to-existing-code-needs-approval) · [Contracts](#component-contracts) · [Notifications](#notifications) · [Cross-cutting](#cross-cutting-concerns) · [Patterns](#architecture-and-design-patterns) · [Security](#security) · [Worked examples](#worked-examples) · [Testing](#testing) · [Risks and open questions](#risks-and-open-questions) · [Post-deploy](#post-deploy-steps)

## 1. The idea

### What this adds

- One record per SPV that holds its stage, plus a checklist read from data CapHive already has.
- One lock, asked by the fund policies and by record creation.
- A share payout built on the [carry change's](../us-spv-carry-and-fees/design.md) working.

### The idea in one picture

```mermaid
flowchart LR
    A["① Exit<br/>cash or shares out"]
    B["② Wind-down record<br/>which stage is it in"]
    C["③ Checklist<br/>what is still open"]
    D["④ Final filings<br/>last return, state"]
    E["⑤ Close and reopen<br/>all or nothing"]
    F["⑥ Lock<br/>may this happen"]
    G["⑦ Screens<br/>what to do next"]
    A -- "holdings,<br/>payouts" --> C
    B -- "confirmed<br/>items" --> C
    D -- "filed or not" --> C
    B -- "last tax day" --> D
    C -- "nothing open" --> E
    E -- "stage" --> F
    C -- "items" --> G
```

### Key concepts

```mermaid
flowchart TB
    subgraph REC["One SPV"]
        W["Wind-down"] --> S["Stage"]
        W --> CF["Confirmations"]
        W --> TE["Final tax year end"]
    end
    subgraph SEEN["Read each time"]
        I["Items"]
    end
    CF --> I
    I --> CL["May close"]
    S --> L["Lock"]
```

| Concept | What it is | Example | Stored in |
|---|---|---|---|
| Stage | active, winding down or closed | winding down | `spv_wind_downs.stage`; no row = active |
| Item | One line of the checklist | Bank account closed | Not stored; fixed list in code |
| Worked-out item | CapHive reads the answer | 0 shares left | Not stored |
| Confirmed item | A person says so | Bank closed Jul 20 | `spv_wind_down_confirmations` |
| Final distribution | The payout chosen as last | Escrow release | `spv_wind_downs.final_distribution_id` |
| Final tax year end | The day the SPV's affairs ended | Apr 30, 2030 | `spv_wind_downs.tax_end_on` |
| State cancellation | The filing that ends the company | Delaware | `spv_filings`, new kind `state_dissolution` |
| Lock | The answer to "may this happen now?" | no: closed | Not stored |
| Share payout | A distribution paid in shares | 100,000 shares | `spv_in_kind_transfers` and lines |
| Working | Fees and carry per investor | carry change | `spv_waterfalls` |

#### The lock

- **What:** closed means no fund record is added, changed or deleted. **Why:** a late entry would change figures already filed.

| Kind of change | Winding down | Closed |
|---|---|---|
| New commitment | refused | refused |
| Other fund records | allowed | refused |
| Reading, downloads, open tracking | allowed | allowed |
| Investor's contacts, KYC, K-1 consent | allowed | allowed |

- **Does NOT cover:** records shared by several funds (valuations, instruments); recalculated figures on old holdings, which other funds' revaluations trigger.
- **Undo:** Reopen.

```mermaid
sequenceDiagram
    actor P as Priya
    participant L as Lock
    participant W as Wind-down
    P->>L: upload corrected K-1
    L-->>P: refused, SPV is closed
    P->>W: reopen, with a reason
    P->>L: upload corrected K-1
    L-->>P: allowed
    P->>W: close again
```

### Walkthrough: one example, start to finish

Northstar SPV I ([setup](#worked-examples)). ✓ done, ● we are here (not done yet), ○ later.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Mar 15, 2030 | Shares sold for $5,000,000, paid out with carry | The exit (①) is the carry change's normal path | ✓ Exit<br>**● Start wind-down**<br>○ Settle money<br>○ File<br>○ Close |
| 2 | Mar 18 | Priya starts the wind-down with the members' consent | The record (②) is made; final filings (④) add the state cancellation | ✓ Exit<br>✓ Start wind-down<br>**● Settle money**<br>○ File<br>○ Close |
| 3 | Apr 30 | $40,000 comes out of escrow; $32,000 to investors, $8,000 carry. She picks it as final | The checklist (③) sees three completed payments | ✓ Settle money<br>**● File**<br>○ Close |
| 4 | Apr 30 | She sets the final tax year end | Final filings (④) date Form 1065 and K-1s Jul 15 | Same as row 3 |
| 5 | May 6 | The lawyer files the cancellation; proof uploaded | Existing filing proof | Same as row 3 |
| 6 | Jun 10 | She tries to close | The checklist (③) has two open items, so Close is disabled | Same as row 3 (stalled on K-1s) |
| 7 | Jul 8 | Final K-1s released, Form 1065 proof uploaded | The K-1 change closes its own task | ✓ File<br>**● Close** |
| 8 | Jul 22 | Bank account confirmed closed; SPV closed | Close (⑤) checks again, sets the stage, tells investors | ✓ all five |
| 9 | Sep 16 | Ben's K-1 was wrong. Upload is refused; she reopens, corrects, closes | The lock (⑥), then reopen (⑤) | ✓ all five, closed again |

```
Closed Jul 22, 2030 by Priya Rao.  Nothing new can be recorded. Everything stays readable.   [Reopen]
```

**What to notice**

- Six items were never typed in.
- The last return was due in July, not the next March.
- A mistake after closing needs a reason, and leaves a trace.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Read, don't record | An item is true only while the data says so | [③](#-checklist) |
| 2 | One lock | Every screen, import and job asks the same question | [⑥](#-lock) |
| 3 | Nothing on `funds` | Ordinary funds have no new column, query or rule | [②](#-wind-down-record) |
| 4 | Same working for shares | Value first, shares second | [①](#-exit) |

**FAQ**

| Question | Answer |
|---|---|
| Does CapHive check that the company is legally dissolved? | No. It holds the proof a person uploads |

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    A["① SpvInKindPlan / Create<br/>SpvWaterfallCreate<br/><i>pays out shares</i>"]:::new
    B["② SpvWindDown<br/>+ confirmations<br/><i>holds the stage</i>"]:::new
    C["③ SpvWindDownChecklist<br/><i>works out ten items</i>"]:::new
    D["④ SpvFiling,<br/>SpvTaxTaskSync<br/><i>dates the last year</i>"]:::mod
    E["⑤ SpvWindDownStage<br/><i>start, close, reopen</i>"]:::new
    F["⑥ SpvLock<br/>FundBasePolicy<br/><i>refuses changes</i>"]:::mod
    G["⑦ Wind-down tab,<br/>SPVs list<br/><i>shows what is next</i>"]:::mod
    A -- "holdings,<br/>payouts" --> C
    B -- "confirmations" --> C
    D -- "row status" --> C
    B -- "tax_end_on" --> D
    C -- "open items" --> E
    E -- "stage" --> F
    C -- "items" --> G
    click A "#-exit"
    click B "#-wind-down-record"
    click C "#-checklist"
    click D "#-final-filings"
    click E "#-close-and-reopen"
    click F "#-lock"
    click G "#-screens"
```

Green new, amber modified. New code sits in the existing pack `app/packs/funds/spv`.

### What each box does

| # | Box | What it does | When | What it decides | Details |
|---|---|---|---|---|---|
| ① | `SpvInKindPlan`, `SpvInKindCreate` | Shares per person; sale, distribution, lines | request | whole shares | [→](#-exit) |
| ② | `SpvWindDown`, `SpvWindDownConfirmation` | Stage, dates, what people confirmed | request | nothing | [→](#-wind-down-record) |
| ③ | `SpvWindDownChecklist` | Ten items | tab, close | done, open, not needed | [→](#-checklist) |
| ④ | `SpvFiling`, `SpvTaxTaskSync` | Cancellation row; last tax year | start, date set, nightly | due dates | [→](#-final-filings) |
| ⑤ | `SpvWindDownStage` | Start, cancel, close, reopen | request | may it close | [→](#-close-and-reopen) |
| ⑥ | `SpvLock` | One answer for policies and models | every change | allowed or refused | [→](#-lock) |
| ⑦ | tab, list, notices | Show and tell | request, job | what to do next | [→](#-screens) |

### One run, end to end

```mermaid
sequenceDiagram
    actor P as Priya
    participant C as SpvWindDownsController
    participant S as SpvWindDownStage
    participant K as SpvWindDownChecklist
    participant DB as Database
    participant J as SpvClosedNoticeJob
    P->>C: close
    C->>S: close(fund, user)
    S->>DB: lock the fund row
    S->>K: items, read again
    K-->>S: none open
    S->>DB: stage closed, date, user
    DB-->>J: after commit
    J->>DB: one notice per contact
    S-->>P: closed
```

### Lifecycles

Stage (stored; no row means active):

```mermaid
stateDiagram-v2
    [*] --> winding_down: start
    winding_down --> cancelled: cancel
    cancelled --> winding_down: start again
    winding_down --> closed: close,<br/>nothing open
    closed --> winding_down: reopen,<br/>with reason
```

Item (worked out each time):

```mermaid
stateDiagram-v2
    open --> done: data or<br/>person says so
    open --> not_needed: reason given,<br/>or not relevant
    done --> open: data changed<br/>or undone
    not_needed --> open: undone
```

### What users see

| Where | Today | After | Who |
|---|---|---|---|
| SPVs list | No stage | Stage column, filter | firm staff |
| SPV details card | No stage | Stage, **Start wind-down** | firm staff |
| Wind-down tab | — | Checklist, close, reopen | firm staff |
| Filings tab | Form D, state, tax | + state cancellation | firm staff |
| Distributions tab, share page, Shares tab | cash only | shares | firm staff |
| Investor SPV page, payment page | — | closed line; shares received | that investor |

```
① Winding down since Mar 18, 2030 · 8 of 10 done      ② [Cancel wind-down] [Close SPV: 2 items open]
③ Item                      Status    Detail                          Next
   Investment fully exited   Done      0 of 100,000 shares left
   Bank account closed       Open      You confirm this              ④ [Confirm]
```

| Step | The user… | They see |
|---|---|---|
| ① | opens the tab | stage and progress |
| ② | tries to close | disabled until nothing is open |
| ③ | reads a line | who or what decided it |
| ④ | acts on it | a small form, or the page where the work is done |

[mocks.html](mocks.html) has all screens. Difference from GTM mock S19: ten items instead of six; reopen, cancel and "Not needed" added.

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| SPVs list | index | itself, `spvs/index` | unchanged | — | unchanged | same two, = rows shown | + stage | New SPV, Templates | column ⓘ | yes |
| SPV details | card | itself, `spvs/_details` | — | — | — | — | — | + Start wind-down | row ⓘ | — |
| Wind-down | tab | Filings tab `spv_offerings/show` | fund | lazy pill | frame; actions redraw it | none: progress is in the title | none: ten rows | header Close, Cancel or Reopen; row button | title ⓘ, item ⓘ | yes |
| Start, confirm, not needed, final distribution, tax year, reopen | modal | `spv_filings/_modal` | — | — | stream closes modal | — | — | Save | field text | — |
| Close | confirm | `spv_offerings/new_close` (action-summary) | — | — | stream | — | — | Close SPV | cards | — |
| Distribute shares | form + preview | carry change's page, `spv_conversions/new` | SPVs › SPV › page | — | preview frame | 4, = table totals | none: one SPV | Create | ⓘ per field | yes |
| Shares tab | table | `capital_distributions/_details` strip | as the page | lazy pill | frame | same 4 | none | Tell investors | ⓘ | as the page |
| Investor SPV page, payment page | one line | `spvs/_details` alert, `capital_distribution_payments/_show` | unchanged | — | — | — | — | — | — | unchanged |

### Design decisions

| # | Decision | Why |
|---|---|---|
| D1 | Own table, nothing on `funds` | Ordinary funds stay as they are |
| D2 | A small checklist class, not a journey template | A journey advises; this must refuse |
| D3 | Lock in the base policy and on create | One place, and imports and jobs are covered |
| D4 | State cancellation is a filing | Proof, folder and list exist |
| D5 | Share payout = sale + ordinary distribution | Holdings, books and history stay right |
| D6 | Reopen, no exceptions to the lock | One rule to remember |

#### D1. Own table
- **Problem:** the gap note suggests a status on `funds`.
- **Decision:** `spv_wind_downs`, one row per SPV.
- **Why:** the lock first asks `fund.spv?`, already loaded; ordinary funds stop there with no query.
- **Not chosen:** `funds.status` (a core table, read by every firm and by irm-rs); a column on `spv_settings` (mixes facts with a process).
- **Where:** ②.

#### D2. Checklist class
- **Problem:** the app has journeys (`WorkflowEvaluator`), which also show "done from data".
- **Decision:** `SpvWindDownChecklist`, ten fixed items.
- **Why:** journeys are advisory, editable per firm and need a template and rules per firm. A firm that deleted a step could close too early.
- **Not chosen:** a journey on `Fund`; general `Task` rows (nothing re-checks them).
- **Where:** ③.

#### D3. Where the lock sits
- **Problem:** hiding buttons leaves imports, the API and jobs open.
- **Decision:** `FundBasePolicy#permissioned_employee?` refuses create, update and destroy on a closed SPV; seven models refuse to be created.
- **Why:** 35 policies inherit it, and financial statements, SPV settings, filings and tax documents ask `FundPolicy#update?`.
- **Not chosen:** `readonly?` as snapshots do. Closing totals, `touch` and revaluations still write to old rows.
- **Where:** ⑥.

#### D4. Cancellation is a filing
- **Problem:** it needs proof, a filed date and a place in the Filings list.
- **Decision:** kind `state_dissolution`, no due date, state = `spv_settings.formation_state`.
- **Not chosen:** a file on the wind-down (a second proof screen).
- **Where:** ④.

#### D5. Shares are a sale plus a distribution
- **Problem:** a distribution holds money only.
- **Decision:** a sale at the entered price, linked by the existing `portfolio_investments.capital_distribution_id`; payments in dollars of value; share counts in new lines.
- **Why:** net holding, return figures and later carry workings need no change.
- **Not chosen:** a quantity on payments (a very large table, for one rare case).
- **Limit:** the books show a gain at the transfer price. The accountant decides the tax side ([Q6](#risks-and-open-questions)).
- **Where:** ①.

#### D6. Reopen instead of exceptions
- **Problem:** a corrected K-1 can arrive after closing.
- **Decision:** reopen with a reason, fix, close again.
- **Not chosen:** letting tax documents through the lock. Each exception weakens "closed".
- **Where:** ⑤ ⑥.

**FAQ**

| Question | Answer |
|---|---|
| Can someone skip an item? | Only four confirmed items, the final distribution and statements, with a reason. Filings have their own "Not required" |

## 3. One card per box

### ① Exit

| Owns | Reads | Produces |
|---|---|---|
| Share transfer and lines | Holding, carry working | Sale, distribution, lines |

- **Cash:** nothing new. Record the sale, use the carry change's page.
- **Shares:** value = shares × price → `SpvWaterfallPlan` → net dollars per investor → whole shares.

```mermaid
flowchart TD
    A["shares × price"] --> B["fees and carry<br/>working"]
    B --> C["net ÷ price<br/>per person"]
    C --> D["round everyone<br/>down"]
    D --> E{"shares left?"}
    E -- "yes" --> F["one each to investors<br/>with the largest<br/>fraction"]
    E -- "no" --> G["done"]
    F --> G
```

- The payment keeps the working's dollars, so approval still ties out. A share count can differ from it by less than one share.
- Equal fractions: lower commitment id first, so a preview and a create agree.
- The distribution is made with "Send notification on complete" off. **Tell investors** sends the share notice.
- `PayoutEligibility` leaves out every payment: "Paid in shares, not cash".

**Worked examples:** H8–H11, E10–E12, X8–X10. **FAQ**

| Question | Answer |
|---|---|
| Cash for part shares? | Not in this version ([Q5](#risks-and-open-questions)) |
| Several share classes? | One payout per holding |

### ② Wind-down record

| Owns | Reads | Produces |
|---|---|---|
| Stage, decision, final distribution, tax end, confirmations | — | One row per SPV |

- `audited`; stage changes only in ⑤. The signed decision is a document of this record, in a folder outside the fund's own, as `SpvFiling#folder_path` does.

**Worked examples:** H1, H3, E1. **FAQ**

| Question | Answer |
|---|---|
| Why not keep closed dates in a list? | `audits` already has every change with person and reason |

### ③ Checklist

| Owns | Reads | Produces |
|---|---|---|
| The ten items and their rules | Records below | Items: status, detail, next action |

| # | Item | Who decides | Done when |
|---|---|---|---|
| 1 | Investment fully exited | CapHive | Purchases exist and quantities add up to 0 for every holding |
| 2 | Nothing more to come in | person | Confirmed: escrow, holdback, refunds |
| 3 | Bills, reserve and manager paid | person | Confirmed |
| 4 | Final distribution paid | CapHive | One is chosen; every distribution is approved with all payments completed; no call money is outstanding |
| 5 | Offering marked closed | CapHive | `spv_offerings.closed_on` is set |
| 6 | Final statements made | CapHive | Every commitment has a document from an `SOA Template` or `Investor Statement Template`, `as_of` on or after the final distribution date |
| 7 | Final return and K-1s | CapHive | `tax_end_on` is set; that year's Form 1065 and K-1 rows are proven or not required; no other filing is open |
| 8 | State cancellation filed | CapHive | The `state_dissolution` row is proven or not required |
| 9 | Bank account closed | person | Confirmed |
| 10 | Registered agent and IRS account closed | person | Confirmed |

- Item 7 leaves out the item 8 row, so nothing is counted twice.
- "Not needed" with a reason: items 2, 3, 4, 6, 9, 10.
- Not relevant by itself: 1 with no purchase; 4 and 6 with no commitment; 5 with no first sale; 7 with no first sale.

**Worked examples:** H2, H3, E2–E6, X1. **FAQ**

| Question | Answer |
|---|---|
| Is a holding worth $0 "exited"? | No. Record a sale at $0; the existing form accepts it |

### ④ Final filings

| Owns | Reads | Produces |
|---|---|---|
| Cancellation row; last tax year | `tax_end_on`, `UsTaxRule` | Filing rows |

- Setting `tax_end_on` also sets `spv_settings.final_tax_year` (K-1 change), which stops later years.
- For that year only, `SpvTaxTaskSync` does not wait for January. Due date: the 15th of the third month after the month the year ended, moved off weekends. **Accountant to confirm.**
- For Dec 31 this gives Mar 15, the same as the normal rule.
- State annual tax may be owed before the state accepts the cancellation; the row's help text says so. **Lawyer to confirm.**

**Worked examples:** H4, E7–E9. **FAQ**

| Question | Answer |
|---|---|
| K-1 change not live yet? | Item 7 then can't be done. Build that change first |

### ⑤ Close and reopen

| Owns | Reads | Produces |
|---|---|---|
| Stage changes | Checklist | Closed SPV, notices |

- All under `fund.with_lock`. Close reads the checklist again inside the lock.
- Cancel: only while winding down; confirmations stay; the open cancellation row becomes "Not required".
- Reopen: stage back to winding down; every item keeps its state. Investors are not told, and are not told twice on the second close.

| Role | See the tab | Confirm, set dates | Start, cancel, close, reopen |
|---|---|---|---|
| Company admin of the firm | yes | yes | yes |
| Staff who can edit the SPV | yes | yes | no |
| Staff who can only view | yes | no | no |
| Investor, advisor, other firm | no | no | no |

**Worked examples:** H5, H7, E1, X1–X3. **FAQ**

| Question | Answer |
|---|---|
| Second person to close? | Not now ([Q3](#risks-and-open-questions)) |

### ⑥ Lock

| Owns | Reads | Produces |
|---|---|---|
| The answer | `fund.vehicle_type`, stage | Allowed, or a message |

```mermaid
flowchart TD
    A{"fund.spv?"} -- "no" --> Y["allowed,<br/>no query"]
    A -- "yes" --> B{"closed?"}
    B -- "yes" --> N["refused"]
    B -- "no" --> C{"winding down and<br/>a new commitment?"}
    C -- "yes" --> N
    C -- "no" --> Y
```

| Layer | Covers |
|---|---|
| `FundBasePolicy#permissioned_employee?` with create, update or destroy | Screens, API, bulk actions, support staff |
| Policies that ask `FundPolicy#update?` | Financial statements and ledger, SPV details, filings, tax documents, documents, access rights |
| Create check on `CapitalCommitment`, `CapitalCall`, `CapitalRemittance`, `CapitalDistribution`, `CapitalDistributionPayment`, `PortfolioInvestment`, `AllocationRun` | Imports, jobs, consoles |
| `SpvFilingAccess.active_us_spvs`, `SpvComplianceNightlyJob` | Nightly work and reminders |

- `SpvWindDownPolicy` must not ask `FundPolicy#update?` for Reopen: it would be refused by its own lock.
- `AccountEntry` has no check (bulk writes); allocation runs are stopped instead.

**Worked examples:** H6, E13–E15, X4–X7. **FAQ**

| Question | Answer |
|---|---|
| Can an import still *edit* rows of a closed SPV? | The import screen is refused; an import already running can finish edits. Task 2.3 checks each import type |

### ⑦ Screens

| Verb and path | Action | Responds |
|---|---|---|
| GET `/funds/:fund_id/spv_wind_down` | tab | frame |
| POST, DELETE same | start, cancel | stream |
| PATCH same | final distribution, tax end | stream |
| PATCH `…/close` · `…/reopen` | stage | stream |
| POST, DELETE `…/confirmations/:item` | confirm, not needed, undo | stream |
| GET, POST `/spvs/:id/in_kind_distributions` | page, create | html |
| GET `/spv_in_kind_transfers/:id` · POST `…/notify` | Shares tab, tell investors | frame, stream |

- The tab pill shows only once a wind-down exists.

**Worked examples:** H5, H11, E16. **FAQ**

| Question | Answer |
|---|---|
| New menu entry? | No |

## 4. Reference

### What exists today

| Piece | Where (`app/packs/`) | Verdict |
|---|---|---|
| Closed state, wind-down, in-kind | searched `app`, `lib`, `docs` | missing |
| Share sale linked to a distribution | `funds/portfolios/models/portfolio_investment.rb` | reused (D5) |
| Sale takes shares from purchases | `AttributionService` | reused |
| Deleting a distribution unlinks its sales, keeps them | `CapitalDistributionDestroy` | the transfer removes its own sale |
| Filing rows, proof, folder | `funds/spv_filings` | reused, one kind added |
| Offering closed | `SpvOfferingsController#close` | reused |
| Statement date | `documents.as_of`, set by `DocumentGeneratorBase#upload` | reused (item 6) |
| Investor contacts and notices | `SpvMemberNotifier`, `SpvMemberNoticeJob` | pattern copied |
| Base fund policy | `FundBasePolicy`, 35 subclasses | extended (D3) |
| Snapshot read-only | `WithSnapshot#readonly?` | not suitable (D3) |

### Legal facts and sources

**Every row needs a lawyer or accountant to confirm it before clients rely on it.** Pages read 2026-12-29 through a summarising reader; quotes were not checked against the originals.

| Fact | Source | Used as | Status |
|---|---|---|---|
| A partnership's tax year ends on the date it terminates, which is the date it winds up its affairs | [Form 1065 instructions (2025)](https://www.irs.gov/instructions/i1065) | `tax_end_on` | **Accountant**: which day is it for this SPV? |
| Form 1065 is due the 15th day of the 3rd month after the date the tax year ended | same | Final due date | **Accountant** |
| K-1s are due with the return | [K-1 change, legal facts](../us-spv-k1-and-tax-tasks/design.md#legal-facts-and-sources) | Same date | **Accountant** |
| Tick the final-return box, and "final K-1" on each K-1 | [IRS, Closing a business](https://www.irs.gov/businesses/small-businesses-self-employed/closing-a-business) | Help text, item 7 | **Accountant** |
| The IRS closes the account by letter, after all returns are filed | same | Item 10 | **Accountant** |
| Delaware: dissolution by the events in the LLC agreement, or by default a vote of more than 2/3 of profits | [6 Del. C. § 18-801](https://delcode.delaware.gov/title6/c018/sc08/index.html) | Decision date and file | **Lawyer**, against the operating agreement |
| Delaware: pay or reserve for creditors before members | § 18-804(a), (b), same page | Items 2 and 3 before 4 | **Lawyer** |
| Delaware: certificate of cancellation on dissolution **and** completion of winding up | [§ 18-203](https://delcode.delaware.gov/title6/c018/sc02/index.html) | Item 8 | **Lawyer**: order against the final K-1s |
| Delaware LLC tax: $400, due June 1 for the prior year | [Division of Corporations](https://corp.delaware.gov/alt-entitytaxinstructions/) | K-1 change's rule | **Lawyer** |
| Tax due before a cancellation is accepted | Not found in what was read | Help text only | **Unconfirmed; lawyer** |
| Other formation states | Not researched | Generic row | **Lawyer** |
| Handing shares to investors: company consent, transfer limits, securities rules, tax effect | Not researched | Text on the share page | **Lawyer and accountant** |
| How long records must be kept | General IRS text only | Nothing is deleted | **Lawyer** |

### Class diagram

```mermaid
classDiagram
    namespace WindDown {
        class SpvWindDown {
            +closed?()
            +winding_down?()
        }
        class SpvWindDownConfirmation
        class SpvWindDownChecklist {
            <<service>>
            +items(fund)
            +open_items()
        }
        class SpvWindDownStage {
            <<service>>
            +start()
            +cancel()
            +close()
            +reopen()
        }
        class SpvLock {
            <<module>>
            +refusal(fund, action)
        }
        class SpvWindDownPolicy
        class SpvClosedNoticeJob
    }
    namespace Shares {
        class SpvInKindPlan {
            <<service>>
        }
        class SpvInKindCreate {
            <<service>>
        }
        class SpvInKindTransfer
        class SpvInKindLine
    }
    namespace Other_changes {
        class SpvWaterfallPlan
        class SpvWaterfallCreate
        class SpvTaxTaskSync
    }
    namespace Existing {
        class Fund
        class FundBasePolicy
        class SpvFiling
        class PortfolioInvestment
        class CapitalDistribution
    }
    Fund "1" --> "0..1" SpvWindDown
    SpvWindDown *-- SpvWindDownConfirmation
    SpvWindDownStage --> SpvWindDownChecklist
    SpvWindDownStage --> SpvWindDown
    SpvWindDownStage --> SpvClosedNoticeJob
    SpvWindDownChecklist ..> SpvFiling : reads
    SpvTaxTaskSync ..> SpvWindDown : tax_end_on
    FundBasePolicy --> SpvLock
    SpvLock ..> SpvWindDown
    SpvInKindPlan --> SpvWaterfallPlan
    SpvInKindCreate --> SpvWaterfallCreate
    SpvInKindCreate --> SpvInKindTransfer
    SpvInKindTransfer *-- SpvInKindLine
    SpvInKindTransfer --> PortfolioInvestment
    SpvInKindTransfer --> CapitalDistribution
```

### Data model and schema changes

```mermaid
erDiagram
    funds ||--o| spv_wind_downs : "winds down"
    spv_wind_downs ||--o{ spv_wind_down_confirmations : has
    capital_distributions ||--o| spv_in_kind_transfers : "paid in shares"
    portfolio_investments ||--o| spv_in_kind_transfers : "the sale"
    spv_in_kind_transfers ||--|{ spv_in_kind_lines : has
    capital_commitments ||--o{ spv_in_kind_lines : receives
```

**`spv_wind_downs`** (new): the stage of one SPV and the facts its end needs.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `fund_id` (unique) | New | Tenancy; one row per SPV |
| `stage` | New | winding_down, closed, cancelled |
| `decided_on` | New | Date the members decided |
| `started_by_id` | New | Who started it |
| `final_distribution_id` | New, null | Item 4; date for item 6 |
| `tax_end_on` | New, null | Dates the last return |
| `closed_on`, `closed_by_id` | New, null | Shown on the tab and list |
| `document_folder_id` | New | Signed decision (`WithFolder`) |
| timestamps | New | Standard |

**`spv_wind_down_confirmations`** (new): what a person said about one item.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `spv_wind_down_id` | New | Tenancy, parent |
| `item` (unique with parent) | New | Which item; stops a double click |
| `outcome` | New | done or not_needed |
| `confirmed_on`, `note`, `user_id` | New | When, why, who |
| timestamps | New | Standard |

**`spv_in_kind_transfers`** (new): one payout in shares.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `fund_id` | New | Tenancy, listing |
| `capital_distribution_id` (unique) | New | The payout; marks it as shares |
| `portfolio_investment_id` | New | The sale it made |
| `aggregate_portfolio_investment_id` | New | Which holding |
| `shares`, `price`, `price_source` | New | What was handed over, at what value, and why that value |
| `notified_at` | New, null | Tell investors once |
| `user_id`, timestamps | New | Who, when |

**`spv_in_kind_lines`** (new): shares per person.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `spv_in_kind_transfer_id` | New | Tenancy, parent |
| `capital_commitment_id` (null = manager; unique with parent) | New | Who receives |
| `shares`, `value_cents` | New | Count, and the working's net |
| index `capital_commitment_id` | New | Investor's payment page |

No existing table changes. `spv_filings.kind` gets one more allowed value.

### Changes to existing code (needs approval)

| # | Existing item | Change | Effect on today's users |
|---|---|---|---|
| 1 | `SpvFund` (concern of `Fund`) | `has_one :spv_wind_down` | None |
| 2 | `FundBasePolicy#permissioned_employee?` | Refuses create, update, destroy on a closed SPV | None: other funds stop at `spv?` |
| 3 | Seven models in card ⑥ | One shared check on create | None for ordinary funds |
| 4 | `SpvFiling`, `SpvFilingSync` | Kind `state_dissolution`; the sync must leave it alone (the K-1 change already plans to limit the sync to securities rows) | None |
| 5 | `SpvFilingAccess.active_us_spvs`, `SpvComplianceNightlyJob` | Leave out closed SPVs | Fewer reminders |
| 6 | `SpvTaxTaskSync` (K-1 change, not built) | Last year dated from `tax_end_on` | — |
| 7 | `SpvWaterfallPlan`, `SpvWaterfallCreate` (carry change, not built) | Callable from `SpvInKindCreate`; "Owed to manager" shows shares | — |
| 8 | `PayoutEligibility` | One more left-out reason | None |
| 9 | `PortfolioInvestmentPolicy` | Linked sale can't be edited or deleted by hand, as `LoanMadeRows` does | None |
| 10 | SPVs list, SPV details, fund tabs, Distributions tab, distribution tabs, investor pages | As in [What users see](#what-users-see) | US SPVs only |

Not changed: `funds` table, `AccountEntry`, allocation engine, ledger, payment arithmetic, existing mailers, irm-rs.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ③ | holdings and payments | ③ only reads |
| ② → ③ | confirmations by item | ③ only reads |
| ② → ④ | `tax_end_on` | ④ writes filing rows |
| ③ → ⑤ | `open_items` | ⑤ never trusts the page |
| ⑤ → ⑥ | stage | only ⑤ writes it |
| ⑥ → policies, models | `SpvLock.refusal(fund, action)` → message or nil | ⑥ knows no caller |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| SPV closed, documents stay available | First close | Contacts of each investor (advisors only if approved for the SPV) | in-app + email | No, as `SpvMemberNotifier` | On | Per contact and SPV, also after a reopen |
| Shares received | **Tell investors** on a completed share payout | Contacts tagged Distribution, as for cash | in-app + email | No | Off until clicked | `notified_at` |
| Distribution paid (existing) | — | — | — | — | **Off** for share payouts | — |
| Final tax tasks due, overdue (K-1 change) | Daily job | Compliance tag, else admins | in-app + email | No | On | As there |
| Wind-down started, cancelled, reopened | — | No one: one person's own action, shown on the tab | — | — | — | — |

New mailer views in the `spv` pack; no existing mailer is touched. Links need sign-in; no attachments.

### Cross-cutting concerns

**Transactions:** every stage change and the share payout run in one transaction with the fund row locked; jobs and emails wait for commit (`DeferJobsToCommit`).

| Failure | Handling | Who knows |
|---|---|---|
| Item reopened during close | Rolled back, item named | User |
| Share payout fails part-way | Nothing saved | User; error tracker (ids only) |
| Closing email fails | Retried; SPV stays closed | Error tracker |

**Query budget**

| Page / job | Rows | Queries | Preloads / grouped | Per-row avoided |
|---|---|---|---|---|
| Wind-down tab | ≤ 2,000 investors | ≤ 20 | One grouped query per item | Payment or statement per investor |
| Close | same | ≤ 30 | Same checklist | — |
| SPVs list | ≤ 200 | today's + 1 | `spv_wind_down` | Stage per row |
| Any page of an ordinary fund | — | + 0 | — | — |
| Any page of an SPV | — | + 1 | Association cached on the fund | Stage per policy call |
| Share preview, create | ≤ 2,000 | ≤ 25, ≤ 50 | Lines inserted 500 at a time | Saving each line |
| Shares tab | same | ≤ 10 | Commitment, investor | — |
| Closing notices job | same | ≤ 10 + 3 per investor | Already-told ids in one query | — |

Asserted in the features with 30 investors.

### Architecture and design patterns

| # | Pattern | Application | Reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | Inside `funds/spv` | SPV conversion | all |
| 2 | Thin controllers | Services with `.call` or named actions | `SpvFirstSale` | ⑤ |
| 3 | Single responsibility | Read, decide, lock apart | `SpvConversionPlan` / `Run` | ③ ⑤ ⑥ |
| 4 | Reuse first | Filings, statements, waterfall, `WithFolder` | yes | all |
| 5 | Config as data | Tax rule rows; items are fixed on purpose | `UsTaxRule` | ④ |
| 6 | State machine | Moves only in `SpvWindDownStage` | diagram above | ⑤ |
| 7 | Append-only | `audited`; share lines never edited | carry working | ② ① |
| 8 | Background work | Notices | `SpvMemberNoticeJob` | ⑤ |
| 9 | Notifications | Noticed, own mailer views | `SpvMemberNotifier` | ⑦ |
| 10 | UI | Named screens copied | Screen standards | ⑦ |
| 11 | Queries, money | Grouped SQL, cents | `SpvsController#index` | ③ |
| 12 | AI | Not needed: exact rules | — | — |
| 13 | Rollout | `enable_spv` and US SPV; phases ship alone | `SpvFeature` | all |
| 14 | YAGNI/DRY | No reserve ledger, no fund-wide status | — | all |

### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization | Fund through `policy_scope`, then `SpvWindDownPolicy` / `SpvInKindTransferPolicy` | policies | X3, X10 |
| 2 | Tenant isolation | Ids copied from the fund; chosen distribution and holding must be in the same fund | ② ① | X3 |
| 3 | Mass assignment | Never stage, closed fields, user, shares per person | controllers | X3 |
| 4 | No code from data | Item names from a fixed list | ③ | X3 |
| 5 | Injection | Bound values; escaped notes and price source | views | N/A — standard escaping |
| 6 | Jobs | Id only; re-reads the stage before sending | `SpvClosedNoticeJob` | H5 |
| 7 | Files | Decision file: PDF or image, size limit, existing viewer, staff only | ② | X2 |
| 8 | AI | N/A — none; no lookup tool added | — | — |
| 9 | Webhooks, tokens | N/A — none | — | — |
| 10 | Rate and cost | Bounded queries, signed-in staff | ③ | N/A |
| 11 | Audit | `audited`; reopen reason in the audit comment | ② | H7 |
| 12 | Verification | Brakeman, bundler-audit, security feature | — | X3, X5, X10 |
| 13 | Stored paths | N/A — none | — | — |
| 14 | File names | N/A — no zip or import | — | — |
| 15 | Hosts and URLs | N/A — none stored | — | — |
| 16 | Endpoint, not button | Lock in policy and on create | ⑥ | X4–X7 |
| 17 | Impersonation | Close and reopen record the support person, as other audits do | ⑤ | N/A — unchanged |
| 18 | Second person on money | Share payouts use the distribution's maker–checker; closing moves no money | ① | H9 |
| 19 | Flags | Stage never accepted from a request | ⑤ | X3 |
| 20 | Security events | N/A — no access is granted or removed | — | — |
| 21 | PII | None new; errors carry ids only | — | N/A |
| 22 | Emails | Sign-in links, no attachment | ⑦ | H5, H11 |
| 23 | Front end | Escaped ERB only | views | N/A |
| 24 | Inbound / switch-on | N/A — no inbound, no log-only flag | — | — |

### Worked examples

Shared setup: Northstar SPV I, Delaware LLC. Asha $100,000 (5%), Ben $500,000 (25%), Chen $1,400,000 (70%), all paid in. 100,000 shares. Class Member: carry 20%, no fees due. Exit of $5,000,000 paid Mar 15, 2030. Users: Priya (admin), Sam (can edit), Uma (view only), Rival Ventures user.
**W** = `features/funds/spv/spv_wind_down.feature`, **K** = `features/funds/spv/spv_in_kind.feature`, **S** = `features/security/spv_wind_down_access.feature`.

**Happy path**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Start | Exit paid | Start, Mar 18, 2030, file attached | Tab with 10 items; open cancellation row for Delaware | Started | W |
| H2 | Worked-out items | H1; escrow $40,000 distributed and completed | Choose it as final; close the offering; generate statements as of Apr 30 | Items 1, 4, 5, 6 done; "3 of 3" | Worked out by the system | W |
| H3 | Confirm | H1 | Sam confirms item 9 with a note, then undoes it | Name and date shown; then open again | Confirmed by a person | W |
| H4 | Final tax year | H2 | Set Apr 30, 2030 | Form 1065 and K-1 due Jul 15, 2030, pending legal review; nightly run makes no 2031 rows | Short final year | W |
| H5 | Close | All items done | Close on Jul 22 | Closed; one email per contact | Closed | W |
| H6 | Read after closing | H5 | Asha opens the SPV, her statement and K-1 | All open; line "This SPV closed on…" | Closed but readable | W |
| H7 | Reopen | H5 | Reopen with a reason, release a corrected K-1, close | Allowed; closed again; no second email; reason in history | Reopened | W |
| H8 | Shares preview | 100,000 shares, no earlier payout | $50 per share | 4,400 / 22,000 / 61,600; manager 12,000 | Even split | K |
| H9 | Shares created | H8 | Create; Dev approves; completed | One distribution, one linked sale, holding 0, payments 220,000 / 1,100,000 / 3,080,000 | Created | K |
| H10 | Delete | H8 created, unapproved | Delete the distribution | Sale, lines and working gone; 100,000 shares held | Deleted | K |
| H11 | Tell investors | H9 | Click twice | One email each; Asha sees "4,400 shares"; no "distribution paid" email | Investors told | K |

**Edge cases**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Cancel and restart | H1 with item 9 confirmed | Cancel; start again | Active, then winding down; item 9 kept; one cancellation row | Cancelled | W |
| E2 | Item reopens | H2 | Add another distribution, unpaid | Item 4 open | Item reopens | W |
| E3 | Total loss | Sale at $0, no payout | Mark item 4 "Not needed" with a reason | Item 1 done; item 6 asks for a statement on or after the sale date | Confirmed by a person | W |
| E4 | Never raised | No commitment, purchase or first sale | Start | Items 1, 4, 5, 6, 7 not needed, each with why | Item does not apply | W |
| E5 | Statement too early | Ben's statement is as of Mar 31 | Open the tab | Item 6 "2 of 3" | Worked out by the system | W |
| E6 | Filing still open | A state renewal is open | Open the tab | Item 7 open and names it | Worked out by the system | W |
| E7 | Year-end finish | — | Tax end Dec 31, 2030 | Due Mar 17, 2031 (Mar 15 is a Saturday) | Full final year | W |
| E8 | Date corrected | H4, Form 1065 proven | Change to May 31 | K-1 row due Aug 15; Form 1065 unchanged | End date changed | W |
| E9 | Not Delaware | Formation state blank | Start | Cancellation row without a state; asks for it in SPV details | Started | W |
| E10 | Left-over shares | H8 at $51 | Preview | 4,392 / 21,961 / 61,491; manager 12,156; total 100,000 | Left-over shares | K |
| E11 | Part of the holding | — | 40,000 shares at $50 | Value 2,000,000, no carry: 2,000 / 10,000 / 28,000; 60,000 held | Part of the holding | K |
| E12 | Bank file | H9 before completion | Prepare the bank file | 3 left out: "Paid in shares, not cash" | Bank file | K |
| E13 | Winding down still works | H1 | Distribution; tax document; receipt on an old call | Allowed | Winding down | W |
| E14 | Nightly jobs | H5 and an overdue W-8 | Run filing, reminder and compliance jobs | Nothing for this SPV; an active SPV is reminded | Reminders stop | W |
| E15 | Shared revaluation | H5; another fund holds the company | New valuation | Other fund updated, no error | Shared records still update | W |
| E16 | List | One active, one winding down, one closed SPV | Open the list; choose Closed; All | 2, 1, 3 rows; cards match | Filtered | W |
| E17 | Others unchanged | Ordinary fund; active SPV | Add commitment, call, distribution | As before, no extra query on the ordinary fund | Other funds unchanged | W |

**Error cases**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Close too early | Two items open; or one reopened after the page loaded | Close directly | Refused, items named | Items open | W |
| X2 | Bad input | — | Future decision date; "Not needed" without a reason; tax end before the final payout; reopen without a reason; an `.exe` file | A message each | Confirmed by a person | W |
| X3 | Not allowed | Sam (stage actions), Uma, Asha, Rival user; ordinary fund id; unknown item; another fund's distribution; posted stage | Send each request | Refused, nothing changes | Refused users | S |
| X4 | Commitment while winding down | H1 | Form, import | "…is winding down. It takes no new commitments." | Winding down | W |
| X5 | Closed to staff | H5 | Direct requests: call, distribution, sale, edit, delete, document upload, SPV details, filing proof | "…is closed. Reopen it to make changes." | Closed to changes | S |
| X6 | Closed to imports and API | H5 | Import remittances; API create | Row error; refused | Closed to changes | S |
| X7 | Closed to jobs | H5; an allocation run queued before | Run it | Stops with the message; no entries | Closed to changes | W |
| X8 | Bad share input | — | 100,001 shares; 10.5; price 0; no source | A message each | Bad input | K |
| X9 | Linked sale | H9 | Edit or delete the sale | Refused | Linked sale protected | K |
| X10 | Shares not allowed | Investor, Uma, Rival user, closed SPV, ordinary fund | Open and post | Refused | Refused users (in-kind) | S |

### Testing

- Cucumber only, through the screens, reusing `spv_steps.rb`. Scenarios and code branches carry the IDs.

### Risks and open questions

| Risk | Mitigation |
|---|---|
| A write path that skips policy and create check | Task 2.3 lists every route, import and job that writes fund records and tests each group |
| Wrong final due date | Shown with source and "Pending legal review"; the user enters the day |
| Shares priced wrongly | Price source required; second person approves the distribution |
| GP closes without a real bank closure | Confirmation names the person |

| # | Decision needed | Recommendation | Who |
|---|---|---|---|
| Q1 | Approve the [existing-code changes](#changes-to-existing-code-needs-approval), above all row 2 (base fund policy)? | Yes | User |
| Q2 | Are the ten items right, with calls still allowed while winding down? | Yes | User |
| Q3 | Second person to close? | No; reopening is easy | User |
| Q4 | Hide closed SPVs from the Funds list too? | No; that list is shared by all funds and irm-rs | User |
| Q5 | Shares: build now, or only cash first? Whole shares with no cash top-up? | Build wind-down first, shares second; whole shares | User, then lawyer |
| Q6 | Is a gain at the transfer price right in the books? | Ship with a note | Accountant |
| Q7 | Final tax year end, due dates, and whether cancellation may be filed before the final K-1s | As designed, marked pending | Lawyer, accountant |

### Post-deploy steps

| Step id | Environment | What to do | Why | Done when |
|---|---|---|---|---|
| `wind-down-legal-review` | production_us | Send the [legal facts](#legal-facts-and-sources) to lawyer and accountant; record answers | Unconfirmed steps | Every row answered |
| `qa` | staging_in | Run [qa-checklist.md](qa-checklist.md) | Lock affects many screens | Signed off |

**FAQ**

| Question | Answer |
|---|---|
| Backfill? | None. Every SPV starts active |
| Switch it off? | Shown only for `enable_spv` firms and US SPVs |

## Approval (2026-12-29)

Approved by the user with the recommended answers to the open questions. Build after the current tests and review fixes are committed.
