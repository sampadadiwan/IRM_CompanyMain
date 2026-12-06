# Fund Ledger (derived) — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/) · [Business rules](business-rules.md) · [LLD](lld.md)
> **Background:** [docs/modules/accounting/minimal_fund_ledger.md](../../../docs/modules/accounting/minimal_fund_ledger.md) (accounting primer §2, decision record §13).

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Design, not code.** Mermaid diagrams and tables only; real class, table and method names inside them.

> **Zoom one picture.** Part 1 draws the idea in plain words; Part 2 redraws the same picture with
> real names; Part 3 has one card per box (①–⑧); Part 4 is reference material.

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
  - [① Ledger setup](#①-ledger-setup)
  - [② Chart builder](#②-chart-builder)
  - [③ CapHive records](#③-caphive-records)
  - [④ Manual journals](#④-manual-journals)
  - [⑤ Leg deriver](#⑤-leg-deriver)
  - [⑥ Statement calculator](#⑥-statement-calculator)
  - [⑦ Statements run and lock](#⑦-statements-run-and-lock)
  - [⑧ Screens](#⑧-screens)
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

- An optional, per-fund **derived ledger** inside the Financial Statements pack: it works out the
  other side of every transaction CapHive already records and feeds those legs into the existing
  `FinancialStatementCalculator` as a second figure source.
- It follows the FS pattern of "**compute in grouped SQL, store only what a person decides**": the
  only new stored rows are settings, system accounts, per-account rules and manual journals.
- Manual journals reuse the **maker–checker preparer log** built for capital calls and distributions
  (`WithApprovalMakers`, `ApprovalMaker`).

### The idea in one picture

```mermaid
flowchart LR
    S["① Ledger setup<br/>switches, system accounts,<br/>settles-against rules"]
    C["② Chart builder<br/>templates and<br/>copy from fund"]
    R["③ CapHive records<br/>entries, calls, payments,<br/>distributions, holdings"]
    J["④ Manual journals<br/>opening balance, payments,<br/>approved by a 2nd person"]
    D["⑤ Leg deriver<br/>both sides of every<br/>transaction since go-live"]
    K["⑥ Statement calculator<br/>figures, Balance check,<br/>cash check"]
    L["⑦ Statements run and lock<br/>stored lines, frozen copy,<br/>lock reason"]
    U["⑧ Screens<br/>Ledger pill, journals,<br/>drill-down, tax summary"]
    C -- "accounts<br/>and system accounts" --> S
    S -- "go-live, system accounts,<br/>rules" --> D
    R -- "records since<br/>go-live" --> D
    J -- "approved<br/>lines" --> D
    D -- "balances per<br/>account" --> K
    K -- "figures<br/>and checks" --> L
    L -- "statements" --> U
    D -- "itemised legs" --> U
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph SETUP["Set once per fund"]
        MODE["Ledger mode<br/>off / on from go-live"]
        SYSACCT["System account<br/>fixed part → fund's account"]
        SA["Settles against<br/>per income/expense account"]
        FEE["Drawdown fee treatment"]
    end
    subgraph SOURCES["Where legs come from"]
        AE["Account entry<br/>(leg 1 only)"]
        REC["Recipe<br/>call · collection · distribution ·<br/>purchase · sale · holding value"]
        MJ["Manual journal<br/>(approved)"]
    end
    AE -->|"+ settles against"| LEG["Legs"]
    REC --> LEG
    MJ --> LEG
    SYSACCT -.-> REC
    SA -.-> LEG
    FEE -.-> REC
    MODE -.->|"only dates ≥ go-live"| LEG
    LEG --> BAL["Balances at cut-off dates<br/>end · start−1 · FY start−1"]
    BAL --> FIG["FS figures<br/>period · ytd · balance · opening · ytd_opening"]
    FIG --> CHK["Balance check · cash check"]
```

- **Top:** what a fund configures once. Nothing here is a number.
- **Middle:** the three sources of legs. Account entries supply one side; settles-against supplies the other; recipes and journals supply both.
- **Bottom:** legs are never stored. They are summed at three cut-off dates and turned into the five figures FS already uses.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Ledger mode | Per fund: statements-only (default) or ledger from a go-live date | Alpha AIF I: on from 1 Apr 2026 | `fund_ledger_settings.enabled`, `go_live_date` |
| Fund ledger permission | Per entity: whether the ledger is offered at all | Golden Capital: on | `entities.permissions` bit `enable_fund_ledger` |
| Go-live date | First day of a financial year from which the ledger counts | 1 Apr 2026 | `fund_ledger_settings.go_live_date` |
| Go-live eve | The day before go-live; the base date every ledger figure is measured from | 31 Mar 2026 | Not stored (derived) |
| Natural sign | FS convention: each account positive in its normal direction | Expense +2, liability +5, distribution −50 | Not stored |
| Leg | One change to one account on one date | Bank −2 on 30 Jun 2026 | Not stored (derived), except journal lines |
| Capital effect | How a P&L figure changes capital: +x income/gain, −x expense | Audit fee 2 → −2 | Not stored |
| System account | Fixed part an account plays for recipes | Bank → "HDFC Current A/c 0123" | `fund_ledger_system_accounts` |
| Settles against | Per income/expense account: the account that takes its other leg | Professional fees → Bank | `fund_ledger_account_settings.settles_against_account_id` |
| Recipe | Fixed rule turning one kind of record into balanced legs | Collection 95 → Bank +95, Drawdown receivable −95 | Code (`FundLedger::Recipes::*`) |
| Drawdown fee treatment | Fees called with capital: part of capital, or collected for the manager | "part of capital" | `fund_ledger_settings.drawdown_fee_treatment` |
| Manual journal | Approved, balanced set of lines for what has no record | Fee paid: Fee payable −4.72, Bank −4.72 | `fund_ledger_journals`, `fund_ledger_journal_lines` |
| Opening balance | The one journal at go-live eve with every balance-sheet account | Bank 50 … Accumulated P&L 25 | `fund_ledger_journals.kind = "opening"` |
| Preparer | Anyone who created or edited a journal | Meera | `approval_makers` (reused) |
| Approver | User with the `:approver` role (a user permission, not a system account) and update access who is not a preparer | Ravi | rolify roles (reused) |
| Gap check | Switch-on check: every required system account has an account | TDS payable missing | Not stored |
| Conflict check | Switch-on check: no mapping rule feeds an account the ledger fills itself | Cash In Hand → Bank | Not stored |
| Bank statement balance | The entry (type + name) whose latest value is the real bank balance | Cash In Hand | `fund_ledger_settings.bank_statement_entry_type/_name` |
| Cash check | Bank system account balance at end vs bank statement balance | 30.28 vs 30.23 | Result in `financial_statements.checks` |
| Lock reason | Text required to lock with a cash difference | "Bank charges awaited" | `financial_statements.lock_reason` (new) |
| Tax type | Optional label on income/gain accounts (AIF pass-through) | Realised gain → LTCG | `fund_ledger_account_settings.tax_type` |
| Drill-down | Itemised legs behind one statement line | Bank → 9 legs | Not stored |

#### Ledger mode and go-live

- **What:** a fund in ledger mode measures every figure **from its go-live eve**. The opening balance journal stands in for everything before.
- **Why:** account entries go back years; without a base date, profit earned before go-live would be counted twice (once in the opening balance's Accumulated P&L, once in the P&L accounts' since-inception balances).

| Situation | Figures computed | Example |
|---|---|---|
| Ledger off, or permission off | Exactly today's path | Beta Fund |
| Ledger on, statement ends before go-live | Today's path | Q4 FY26 for Alpha |
| Ledger on, statement starts on/after go-live | Entries, records and journals dated ≥ go-live eve | Q1 FY27 for Alpha |
| Ledger on, statement spans go-live | Refused at Generate | 1 Jan – 30 Jun 2026 |

**What it does NOT cover:** going live mid-year (D5), or replaying history before go-live.

```mermaid
timeline
    title Alpha AIF I — financial year April to March
    31 Mar 2026 : Go-live eve : opening balance journal dated here
    1 Apr 2026 : Go-live : first date whose records count
    30 Jun 2026 : Q1 FY27 end : first ledger statement
    31 Mar 2027 : FY27 end : YTD column starts at go-live, so it is complete
```

**Rules**
- Go-live is the first day of the fund's financial year (`FinancialStatementSetting#fiscal_year_start`).
- Switch-on is refused while a locked statement set ends on or after go-live.
- Switch-off keeps every setting and journal; unlocked sets regenerate statements-only.

#### Settles against and the capital effect

- **What:** every income/expense account has one settles-against account. For each figure the account produces, the target gets the mirror leg.
- **Why:** account entries are one-legged; one rule per account handles every future entry, including new names.

| Source type | Target type | Target leg | Example |
|---|---|---|---|
| expense x | asset | −x | Audit fee 2 → Bank −2 |
| expense x | liability | +x | Mgmt fee 4.72 → Fee payable +4.72 |
| income x | asset | +x | Interest 1.2 → Bank +1.2 |
| income x | liability | −x | Fee rebate 0.5 → Fee payable −0.5 |

- Rule in one line: **asset target += capital effect; liability target −= capital effect**, where capital effect is +x for income and gain, −x for expense.

**What it does NOT cover:** gain/loss accounts (their legs come from recipes), and paying a payable later (a manual journal).

```mermaid
sequenceDiagram
    participant AE as Entry Audit Fees 2
    participant FS as Professional fees (expense)
    participant B as Bank (asset)
    AE->>FS: mapped (existing rule) +2
    FS->>B: settles against Bank<br/>capital effect −2 → Bank −2
    Note over FS,B: Δassets −2 = Δcapital −2 ✓
```

**Rules**
- The flip-sign setting is applied first; the mirror follows the natural sign.
- An income/expense account with no rule: no mirror; the Balance check fails and its note names the account.

#### Recipes

- **What:** fixed code per record kind, producing legs on system accounts.
- **Why:** these records carry both sides already (a payment says money arrived *and* which call it settles).

| Recipe | Record and date | Legs |
|---|---|---|
| Call | `capital_remittances` by call, `capital_calls.due_date` | Drawdown receivable +call · Contributions +call (or Contributions +(call − fee) · Fee payable +fee) |
| Collection | `capital_remittance_payments.payment_date` | Bank +paid · Drawdown receivable −paid |
| Distribution | `capital_distribution_payments.payment_date` | Distributions −gross · Bank −net · TDS payable +tax · Contributions +reinvested · Fee payable +other deductions |
| Purchase | `portfolio_investments` (bought), `investment_date` | Investments at cost +amount · Bank −amount |
| Sale | `portfolio_investments` (sold), `investment_date` | Bank +proceeds · Investments at cost −cost of sold · Realised gain +(proceeds − cost of sold) |
| Holding value | `AggregatePortfolioInvestment#fmv_on_date` at each cut-off | FV adjustment balance = fair value − remaining cost; Change in unrealised gain = its change |

**What it does NOT cover:** foreign-exchange revaluation; derivative contracts (they already post account entries, handled by settles-against).

**Rules**
- Each recipe's legs balance by construction (e.g. realised gain is *computed* as proceeds − cost, never read separately).
- Records dated before go-live are ignored.

#### Manual journals and maker–checker

- **What:** a stored, dated, balanced set of lines. Only approved journals count.
- **Why:** opening balances, payments of payables, TDS deposits and audit adjustments have no CapHive record.

| Kind | Used for | Example |
|---|---|---|
| Opening | Position at go-live eve (balance-sheet accounts only) | Bank 50, Investments cost 400 … |
| Payment | Settling a payable or receivable | Fee payable −4.72, Bank −4.72 |
| Adjustment | Auditor's or accountant's correction | FV adj −10, Unrealised −10 |
| Reversal | Undoing an approved journal | Negated copy of #14 |

**What it does NOT cover:** auto-reversing accruals; editing after approval.

```mermaid
sequenceDiagram
    actor M as Meera (preparer)
    participant App as CapHive
    actor R as Ravi (approver)
    M->>App: Save draft (lines balance)
    App->>App: ApprovalMaker row (created)
    M->>App: Submit for approval
    App-->>R: email + bell "Journal #14 waiting"
    R->>App: Approve
    App->>App: approved_by Ravi; status approved
    App-->>M: "Journal #14 approved"
```

**Rules**
- Approve/reject: `:approver` role, update access to the fund, not in the journal's preparer log. **Always on** — not gated by the firm's maker–checker setting (D7).
- Editing a submitted journal returns it to draft and adds the editor to the preparer log.
- Approve, reject and reverse into a locked statement's period are refused.

#### Cash check

- **What:** Bank system account balance at the end date vs the latest bank statement balance entry on or before it.
- **Why:** the Balance check can't see a transaction nobody recorded.

| Result | When | Lock |
|---|---|---|
| passed | difference < 1.00 | allowed |
| warning | difference ≥ 1.00 | allowed with a reason |
| skipped | no bank statement entry configured or none on/before end | allowed |

**What it does NOT cover:** several bank accounts separately (D9); line-by-line reconciliation.

### Walkthrough: one example, start to finish

**Setup:** Alpha AIF I (Golden Capital), INR, financial year April–March, figures in ₹ lakh. Meera
(fund admin), Ravi (approver, *FundAccounting* tag), Sam (CapHive support). Shared setup in
[business-rules.md](business-rules.md#shared-setup).

**Legend:** ✓ done · ● we are here (waiting on this, not done yet) · ○ not started.

```mermaid
timeline
    title Alpha AIF I goes live
    July 2026 : Sam enables Fund ledger : Meera applies template, system accounts, rules
    July 2026 : Opening balance at 31 Mar : Ravi approves
    July 2026 : Switch on : conflict fixed, ledger on
    July 2026 : Q1 FY27 generated : cash check warns
    July 2026 : Bank charges uploaded : regenerate, lock
```

**Phase 1 — setup**

| # | When | What happens | Behind the scenes | Result&nbsp;(setup&nbsp;items) |
|---|---|---|---|---|
| 1 | 2 Jul | Sam ticks Fund ledger | Ledger setup (①) reads the entity permission | ○&nbsp;Chart<br>○&nbsp;System accounts<br>○&nbsp;Rules<br>○&nbsp;Opening&nbsp;balance<br>○&nbsp;Switch&nbsp;on |
| 2 | 3 Jul | Meera applies the Indian AIF template | Chart builder (②) creates 9 missing accounts, assigns 8 system accounts, sets rules | ✓&nbsp;Chart<br>●&nbsp;**System accounts&nbsp;(8&nbsp;of&nbsp;10)**<br>✓&nbsp;Rules<br>○&nbsp;Opening&nbsp;balance<br>○&nbsp;Switch&nbsp;on |
| 3 | 3 Jul | Meera points Bank at "HDFC Current A/c 0123" and TDS payable at the new account | Ledger setup (①) saves two `fund_ledger_system_accounts` rows | ✓&nbsp;Chart<br>✓&nbsp;System accounts<br>✓&nbsp;Rules<br>●&nbsp;**Opening&nbsp;balance**<br>○&nbsp;Switch&nbsp;on |
| 4 | 4 Jul | Meera enters the opening balance (Bank 50, Investments cost 400, FV adj 30, Payables 5, Unit capital 450, Accumulated P&L 25) and submits | Manual journals (④) validates balance 480 = 5 + 475; preparer log row; notifier to Ravi | Same as row 3 |
| 5 | 4 Jul | **Mistake:** Meera tries to approve it herself via a bookmarked URL | Manual journals (④) policy: Meera is a preparer → refused | Same as row 3 |
| 6 | 5 Jul | Ravi approves | Manual journals (④) sets approved | ✓&nbsp;Chart<br>✓&nbsp;System accounts<br>✓&nbsp;Rules<br>✓&nbsp;Opening&nbsp;balance<br>●&nbsp;**Switch&nbsp;on** |
| 7 | 5 Jul | Meera clicks Switch on | Ledger setup (①) conflict check: rule "Cash In Hand → Bank" | Same as row 6 (refused) |
| 8 | 5 Jul | Meera clicks "Use as bank statement balance", then Switch on | Ledger setup (①) sets bank statement entry, excludes the rule, enables | ✓&nbsp;Chart<br>✓&nbsp;System accounts<br>✓&nbsp;Rules<br>✓&nbsp;Opening&nbsp;balance<br>✓&nbsp;Switch&nbsp;on |

**Phase 2 — first quarter**

| # | When | What happens | Behind the scenes | Result&nbsp;(statement) |
|---|---|---|---|---|
| 9 | 10 Jul | Meera enters "Fee paid 10 Jun: Fee payable −4.72, Bank −4.72"; Ravi approves | Manual journals (④) | Statement:&nbsp;○&nbsp;not&nbsp;generated |
| 10 | 12 Jul | Meera generates Q1 FY27 | Statements run (⑦) → calculator (⑥) → leg deriver (⑤) over records (③) and journals (④) | **Draft**<br>Balance&nbsp;✓<br>Cash&nbsp;⚠&nbsp;30.28&nbsp;vs&nbsp;30.23 |
| 11 | 12 Jul | **Stall:** Ravi can't explain 0.05; drills into Bank | Screens (⑧) ask the leg deriver (⑤) for itemised Bank legs | Same as row 10 |
| 12 | 14 Jul | Meera uploads "Bank Charges 0.05" and regenerates | Settles-against mirror in leg deriver (⑤) | **Draft**<br>Balance&nbsp;✓<br>Cash&nbsp;✓ |
| 13 | 15 Jul | Ravi locks | Lock (⑦) freezes figures; no reason needed | **Locked&nbsp;15&nbsp;Jul&nbsp;by&nbsp;Ravi** |

**Snapshot at row 10:**

```
  Checks — Q1 FY27
  ✓ Balance      assets 550.28 = liabilities 7.00 + capital 543.28
  ⚠ Cash check   CapHive's Bank 30.28 vs Cash In Hand 30.23 — difference 0.05 (less cash than expected)

  Bank = journal 50 + collections 95 − purchase 120 + sale 60 − distribution net 48
         − journal 4.72 − Audit Fees mirror 2                                    = 30.28
```

**What to notice**
- Nothing is stored for the quarter except one approved journal; every other Bank leg is derived (⑤).
- The Balance check passed at row 10: consistency. The cash check caught a missing transaction: completeness.
- The conflict at row 7 would otherwise have double-counted cash.
- The preparer refusal (row 5) is enforced in the policy, not by hiding the button.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Measure from go-live eve | Every ledger figure = value(date) − value(go-live eve); the opening journal covers before | [⑤](#⑤-leg-deriver) |
| 2 | One rule per account | Settles-against mirrors every income/expense figure | [⑤](#⑤-leg-deriver) |
| 3 | Recipes balance by construction | Each record kind yields both legs from its own fields | [⑤](#⑤-leg-deriver) |
| 4 | Second figure source, same calculator | Ledger balances merge into FS figures; checks/lock/drift unchanged | [⑥](#⑥-statement-calculator) |
| 5 | Ledger off = today's code path | No ledger table is queried for a ledger-off fund | [⑥](#⑥-statement-calculator) |
| 6 | Balance-sheet accounts are ledger-only | In ledger mode only P&L accounts take uploaded entries | [①](#①-ledger-setup) |

**FAQ**

| Question | Answer |
|---|---|
| Why not store legs? | Decided derived (exploration note §13): a stored copy must be kept in step with records; the FS lock already freezes figures |
| Does anything block users? | Generate is refused for periods spanning go-live; Lock needs a reason only when the cash check warns |
| What if a record is corrected after lock? | The existing drift banner shows it; nothing else changes |
| Is the statements run slower? | A handful of grouped queries per run plus holding values per company (see Query budget) |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    S["① FundLedgerSetting · FundLedgerSystemAccount ·<br/>FundLedgerAccountSetting · FundLedgerSwitch<br/><i>switches, system accounts, rules, gap/conflict checks</i>"]:::new
    C["② FundLedgerChartBuilder +<br/>config/fund_ledger/templates/*.yml<br/><i>templates and copy from fund</i>"]:::new
    R["③ AccountEntry · CapitalRemittance ·<br/>CapitalRemittancePayment ·<br/>CapitalDistributionPayment · PortfolioInvestment ·<br/>AggregatePortfolioInvestment<br/><i>read only</i>"]:::reuse
    J["④ FundLedgerJournal · FundLedgerJournalLine ·<br/>FundLedgerJournalAction · WithApprovalMakers<br/><i>approved journals</i>"]:::new
    D["⑤ FundLedger::LegDeriver ·<br/>FundLedger::Recipes::*<br/><i>legs since go-live eve</i>"]:::new
    K["⑥ FinancialStatementCalculator<br/><i>+ ledger source, cash check</i>"]:::mod
    L["⑦ GenerateFinancialStatementLines ·<br/>FinancialStatementLock · FinancialStatementGenerate<br/><i>stored lines, frozen copy, lock reason</i>"]:::mod
    U["⑧ FundLedgerSettingsController ·<br/>FundLedgerJournalsController ·<br/>FundLedgerLegsController · FS views<br/><i>pill, journals, drill-down</i>"]:::new
    C -- "creates FS accounts,<br/>system accounts, settings" --> S
    S -- "FundLedger::<br/>Context" --> D
    R -- "grouped SUMs<br/>≥ go-live" --> D
    J -- "approved lines" --> D
    D -- "FundLedger::<br/>Balances" --> K
    K -- "Result figures,<br/>checks" --> L
    L -- "Financial<br/>Statement" --> U
    D -- "legs_for<br/>(account)" --> U
    click S "#①-ledger-setup" "Open card ①"
    click C "#②-chart-builder" "Open card ②"
    click R "#③-caphive-records" "Open card ③"
    click J "#④-manual-journals" "Open card ④"
    click D "#⑤-leg-deriver" "Open card ⑤"
    click K "#⑥-statement-calculator" "Open card ⑥"
    click L "#⑦-statements-run-and-lock" "Open card ⑦"
    click U "#⑧-screens" "Open card ⑧"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in
[lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Ledger setup | `FundLedgerSetting`, `FundLedgerSystemAccount`, `FundLedgerAccountSetting`, `FundLedgerSwitch` op, `FundLedgerSwitchCheck` | Holds mode, go-live, fee treatment, bank statement entry, system accounts, rules; switches on/off | Request | Is the fund ready? Which conflicts? | [card ① →](#①-ledger-setup) |
| ② | Chart builder | `FundLedgerChartBuilder`, template YAML | Creates missing FS accounts with system accounts and rules | Request | Which names to skip | [card ② →](#②-chart-builder) |
| ③ | CapHive records | existing models | Source data | — | — | [card ③ →](#③-caphive-records) |
| ④ | Manual journals | `FundLedgerJournal(+Line)`, `FundLedgerJournalAction` ops, `FundLedgerJournalNotifier` | Draft → submitted → approved; reverse | Request | Balanced? Who may approve? Locked period? | [card ④ →](#④-manual-journals) |
| ⑤ | Leg deriver | `FundLedger::LegDeriver`, `FundLedger::Recipes::{Calls, Collections, Distributions, Trades, Holdings, Journals}`, `FundLedger::Mirror` | Sums legs per account at cut-off dates; itemises for drill-down | Statements run job; drill-down request | Which records count; leg signs | [card ⑤ →](#⑤-leg-deriver) |
| ⑥ | Statement calculator | `FinancialStatementCalculator` (modified) | Shifts entry figures to go-live eve, mirrors, merges ledger balances, adds cash check | Job / preview | Figures and checks | [card ⑥ →](#⑥-statement-calculator) |
| ⑦ | Statements run and lock | `GenerateFinancialStatementLines` (unchanged), `FinancialStatementGenerate` (span guard), `FinancialStatementLock` (reason) | Stores lines; freezes; requires reason | Job / request | Lockable? | [card ⑦ →](#⑦-statements-run-and-lock) |
| ⑧ | Screens | ledger controllers, FS account form, checks partial, xlsx | UI | Request | — | [card ⑧ →](#⑧-screens) |

### One run, end to end

```mermaid
sequenceDiagram
    actor M as Meera
    participant G as FinancialStatementGenerate
    participant Run as GenerateFinancialStatementLines
    participant Calc as FinancialStatementCalculator
    participant Ctx as FundLedger::Context
    participant LD as FundLedger::LegDeriver
    participant DB as MySQL
    M->>G: Generate Q1 FY27
    G->>Ctx: for(fund, start, end)
    Ctx-->>G: on, go-live 1 Apr 2026 (no span)
    G->>Run: statements allocation run (job)
    Run->>Calc: call(fund, start, end)
    Calc->>Ctx: for(fund, start, end)
    Calc->>DB: entry pair figures at end, start−1, FY−1 and go-live eve
    Calc->>Calc: shift to go-live eve; mirror via settles-against
    Calc->>LD: balances(context, cut_offs)
    LD->>DB: 5 grouped SUM queries + holdings fmv_on_date
    LD-->>Calc: FundLedger::Balances
    Calc->>Calc: merge; checks incl. cash check
    Calc-->>Run: Result(figures, checks)
    Run->>DB: insert "Financial Statement" entries
```

### Lifecycles

**Fund ledger mode** (stored: `fund_ledger_settings.enabled`)

```mermaid
stateDiagram-v2
    [*] --> Unavailable
    Unavailable --> Off: entity permission<br/>switched on
    Off --> On: Switch on<br/>(gap + conflict pass)
    On --> Off: Switch off
    Off --> Unavailable: permission off
    On --> Unavailable: permission off
```

- "Unavailable" is derived from the entity permission; turning it off hides the ledger and the calculator treats the fund as off, but `enabled` stays as it was.

**Manual journal** (stored: `fund_ledger_journals.status`)

```mermaid
stateDiagram-v2
    [*] --> draft: Save
    draft --> submitted: Submit
    submitted --> draft: Edit or<br/>Reject (reason)
    submitted --> approved: Approve<br/>(not a preparer)
    approved --> [*]
```

- `approved` is final. Reverse creates a new journal in `draft`. Every transition is `audited`.

**Statement lock** — unchanged states (draft/locked); locking with a cash warning additionally stores `lock_reason`.

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Entity › Edit › Permissions | — | "Fund ledger" checkbox | CapHive support |
| Fund › Financial Statements | Statements · Mapping · Layout · Settings | + **Ledger** pill (entity permission on) | Fund users |
| FS account form | name, type, behaviour, flip sign | + Settles against, Tax type (ledger available) | Update access |
| Statement › Checks | 4 checks + warnings | + Cash check (ledger on) | Fund users |
| Statement lines | static | clickable → drill-down modal (ledger on) | Fund users |
| Statement › Excel | one sheet per statement | + Ledger sheet, Income by tax type sheet | Fund users |
| Lock popup | confirm warnings | + reason field when cash warns | Update access |

**Main everyday journey — the Ledger pill**

```
┌─ Alpha AIF I › Financial Statements ───────────────────────────────────────┐
│ Statements  Mapping  Layout  Settings  [Ledger] ①                          │
│ Ledger: ● On from 1 Apr 2026 ②                          [ Switch off ]    │
│ ┌ Setup ③ ──────────────────────┐ ┌ System accounts ④ ────────────────────────────┐ │
│ │ ✓ Chart  22 accounts          │ │ Bank ........ HDFC Current A/c 0123 │ │
│ │ ✓ System accounts  10 of 10             │ │ TDS payable . TDS payable u/s 194LBB│ │
│ │ ✓ Opening balance (Ravi)      │ │ …                                   │ │
│ └───────────────────────────────┘ └─────────────────────────────────────┘ │
│ Manual journals ⑤  2 approved · 0 waiting                [ New journal ]   │
└────────────────────────────────────────────────────────────────────────────┘
```

| Step | The user… | They see |
|---|---|---|
| ① | opens the pill | lazy turbo-frame loads setup |
| ② | reads status | On/Off with go-live |
| ③ | fixes a setup row | modal; row refreshes by turbo stream |
| ④ | assigns a system account | modal select of accounts of the right type |
| ⑤ | opens journals | journal index frame |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help (title ⓘ intro, field tooltips, empty state, What's next) | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Ledger tab | tab page | `financial_statements/_tabs` (plain-link pill, like the other FS tabs, so it is deep-linkable) + `financial_statements/show` status card · mocks/ledger_tab.html | Fund › Financial Statements › Ledger | existing FS tab bar, new "Ledger" link | each setup action streams its row | none | none | Switch on/off (header) | ⓘ intro; tooltips per setup row; empty "Ledger is off — set up below" | mw-100 |
| Manual journals index | index | `capital_calls/_index` | … › Ledger › Manual journals | — | grid frame; approve/reject stream the row | Draft · Waiting · Approved (= grid counts) | status, kind, date | New journal; Actions: Download | ⓘ; empty "No journals yet — start with the opening balance" | mw-100 |
| Journal show | show | `capital_calls/show` + `_show` | … › Manual journals › #14 | Lines · Attachments · History (lazy) | Approve/Reject/Reverse stream the header card | none | — | Submit · Approve · Reject · Reverse; Actions: Edit | tooltips on natural sign | container-fluid mw-100 |
| Journal form | form | FormCard (`financial_statement_accounts/_form` style) | … › New journal | — | line add/remove via Stimulus; balance line live | — | — | Save draft | tooltip "amounts in the account's natural sign" | — |
| System account / rule modals | modal form | FormCard in Bootstrap modal (`financial_statement_layout_rows/new`) | — | — | stream replaces setup row | — | — | Save | field tooltips | — |
| Drill-down | modal table | `financial_statement_mappings` preview table | — | — | frame loaded on click | total row = line figure | — | Download | ⓘ "every leg behind this figure" | — |
| Checks panel row | partial | `financial_statements/_checks` | — | — | regenerated with statement | — | — | Drill down | tooltip per check | — |

- Every action that changes one row answers `format.turbo_stream` (replace by `dom_id`, flash) with an HTML redirect fallback; Switch on/off does a full reload (the whole FS page changes).
- Help text is a tooltip; a coloured box only for conflicts and the cash warning.
- Icons: one per concept (ledger `ti-book`, journal `ti-notebook`, drill-down `ti-list-search`); badges `bg-X-subtle text-X` with success/info/danger/secondary only.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Derived legs, never stored | Decided with the product owner; FS lock already freezes |
| D2 | Ledger lives inside the financial_statements pack | Calculator and ledger depend on each other; one pack avoids a cycle |
| D3 | Ledger is a second figure source inside `FinancialStatementCalculator` | One calculator keeps preview, run, drift and checks consistent |
| D4 | Measure every ledger figure from go-live eve | Avoids double-counting pre-go-live profit |
| D5 | Go-live only at a financial-year start | YTD columns never straddle go-live |
| D6 | In ledger mode, only P&L accounts take uploaded entries | Balance-sheet accounts come from recipes/journals only — no double count |
| D7 | Journal approval always two-person | Money figures; independent of the firm's maker–checker toggle |
| D8 | Reuse `WithApprovalMakers` preparer log | Same rule and tooltip as calls/distributions |
| D9 | One Bank system account | Simplest; cash check against total bank balance |
| D10 | Bank statement balance = an existing entry, configured | No new upload; 21 funds already upload Cash In Hand |
| D11 | Cash difference warns and needs a lock reason | Funds must be able to close; the reason is the audit trail |
| D12 | Realised gain computed as proceeds − cost | Sale legs always balance |
| D13 | FV adjustment from holding values at each cut-off | Unrealised reversal on exit falls out; no event-level reversal logic |
| D14 | Templates as YAML seed data | New template = new file (configuration as data) |
| D15 | New columns/tables only; three flagged touches on existing models | Additive per product-owner rule |

#### D1. Derived legs, never stored

- **Problem:** legs could be written per period (posted) or computed when statements are built (derived).
- **Decision:** `FundLedger::LegDeriver` computes; nothing but journals is stored.
- **Why:**
  - corrections to records show up immediately;
  - `FinancialStatementLock` + `frozen_data` already freeze period-end figures;
  - far smaller build.
- **Not chosen:** posted journals with generate/approve/adjust — duplicates the FS lock.
- **Where:** `FundLedger::LegDeriver`, `FinancialStatementCalculator`.

#### D2. Ledger lives inside the financial_statements pack

- **Problem:** the calculator needs ledger balances; ledger setup needs FS accounts. Two packs would depend on each other.
- **Decision:** new code under `app/packs/funds/financial_statements/` (subfolder `ledger/` for services; models alongside).
- **Why:** no Packwerk cycle; the ledger is an extension of statements, not a separate product.
- **Not chosen:** a `funds/fund_ledger` pack with an injected source interface — an abstraction with one caller.
- **Where:** `app/packs/funds/financial_statements/package.yml` (adds dependencies on capital_remittances, capital_distribution_payments, portfolios, maker_checker).

#### D3. A second figure source inside the calculator

- **Problem:** where do derived legs enter statements?
- **Decision:** `FinancialStatementCalculator#call` merges `FundLedger::Balances` into `figures` before checks.
- **Why:** preview, statements run, drift banner and AI reconciliation all use the calculator, so they agree; checks need no change.
- **Not chosen:** a separate "ledger formula" writing its own lines — two sources of statement lines to reconcile.
- **Where:** `FinancialStatementCalculator#call`, `#ledger_figures`.

#### D4. Measure from go-live eve

- **Problem:** P&L accounts' since-inception balances include profit before go-live, which the opening journal also carries.
- **Decision:** for ledger funds, every entry pair figure at date p becomes value(p) − value(go-live eve); recipes and journal lines count only from go-live (opening journal at go-live eve).
- **Why:** one rule fixes periodic and running-total entries alike; the opening journal is the single source for "before".
- **Not chosen:** asking funds to delete or exclude old entries — destructive and error-prone.
- **Where:** `FinancialStatementCalculator#pair_figures` (extra cut-off), `FundLedger::Context#base_date`.

#### D5. Go-live only at a financial-year start

- **Problem:** with a mid-year go-live, YTD columns would start before the ledger exists.
- **Decision:** `go_live_date == setting.fiscal_year_start(go_live_date)`; Generate refuses periods spanning go-live.
- **Why:** removes a whole class of partial-YTD cases. Deviates from the ops suggestion (any quarter start), recorded in the proposal.
- **Not chosen:** opening journal carrying YTD P&L — works for P&L but not for YTD capital movements on the Changes statement.
- **Where:** `FundLedgerSetting` validation, `FinancialStatementGenerate` guard.

#### D6. Only P&L accounts take uploaded entries in ledger mode

- **Problem:** an uploaded "Cash In Hand" mapped to Bank plus derived Bank legs double-counts; same for uploaded gains vs the sale recipe.
- **Decision:** switch-on conflict check refuses while any non-excluded mapping rule targets an asset/liability/capital account or the Realised gain / Change in unrealised gain system account.
- **Why:** one source per account; the fix is a click (Exclude / Use as bank statement balance).
- **Not chosen:** netting uploaded balances against derived ones — ambiguous and unexplainable.
- **Where:** `FundLedgerSwitchCheck#conflicts`.

#### D7. Journal approval always two-person

- **Problem:** the firm-wide maker–checker setting is optional; journals move money figures.
- **Decision:** `FundLedgerJournalPolicy#approve?` requires `:approver`, update access and `!record.prepared_by?(user)` regardless of the firm setting.
- **Why:** security checklist item 18 (second person on money); simple, predictable.
- **Not chosen:** a one-approver fallback — not needed in v1 (ops QB4 assumption).
- **Where:** `FundLedgerJournalPolicy`.

#### D8. Reuse the preparer log

- **Problem:** who prepared a journal?
- **Decision:** `FundLedgerJournal` includes `WithApprovalMakers`; `FundLedgerJournalLine` uses `ApprovalFigureWatch` (`watches_approval_figures %i[amount_cents financial_statement_account_id], parent: :journal`).
- **Why:** existing, tested, append-only; same "Prepared by" tooltip.
- **Not chosen:** a `prepared_by_id` column — loses later editors.
- **Where:** `app/packs/funds/maker_checker` (reused unchanged).

#### D9. One Bank system account

- **Problem:** funds may have several bank accounts.
- **Decision:** one system account; the cash check compares against the configured bank statement entry, which the fund uploads as the total.
- **Why:** smallest model that works for the pilot shape (ops QA3 assumption).
- **Not chosen:** a system account per bank account — needs bank-account tagging on every payment record.
- **Where:** `FundLedgerSystemAccount::KINDS`.

#### D10. Bank statement balance from an existing entry

- **Problem:** the cash check needs the real bank balance.
- **Decision:** `fund_ledger_settings.bank_statement_entry_type/_name`, read with `FinancialStatementCalculator.latest_value(..., folio: false)`.
- **Why:** reuses an upload funds already make and the NAV tie-out's reader.
- **Not chosen:** a new "bank balance" form — another place to type numbers.
- **Where:** `FinancialStatementCalculator#cash_check`.

#### D11. Cash difference warns and needs a reason

- **Problem:** blocking would stop a fund closing while waiting on a bank letter.
- **Decision:** check status `warning`; `FinancialStatementLock.call(statement, user:, reason:)` refuses a blank/short reason when the cash check warns; reason stored in `financial_statements.lock_reason` and in `frozen_data`.
- **Why:** matches the existing "warnings never block, popup confirms" rule; leaves an audit trail.
- **Not chosen:** a hard block (ops QB1 suggestion was warn).
- **Where:** `FinancialStatementLock`, `financial_statements/_lock_modal`.

#### D12. Realised gain computed

- **Problem:** `portfolio_investments.gain_cents` may include items (expenses) that make proceeds − cost ≠ gain.
- **Decision:** realised gain leg = proceeds − cost of sold, always.
- **Why:** the recipe balances by construction; any difference to the portfolio report shows in drill-down.
- **Not chosen:** reading `gain_cents` and plugging the difference — hides data issues.
- **Where:** `FundLedger::Recipes::Trades`.

#### D13. FV adjustment from holding values

- **Problem:** on exit, the earlier paper gain must be reversed exactly once.
- **Decision:** FV adjustment balance at date d = Σ holdings (`fmv_on_date(d)` − remaining cost at d); unrealised change = difference between cut-offs.
- **Why:** a sold lot leaves the sum automatically; no per-event reversal.
- **Not chosen:** event-level valuation legs — needs carrying-value bookkeeping per lot.
- **Where:** `FundLedger::Recipes::Holdings`.

#### D14. Templates as YAML

- **Problem:** Indian AIF and VC/PE need different starter charts; more will follow.
- **Decision:** `config/fund_ledger/templates/indian_aif.yml`, `vc_pe_us.yml` (account name, type, system account, settles_against key, tax_type).
- **Why:** configuration as data; reviewable; a new template needs no code.
- **Not chosen:** a DB-managed template editor — no second caller yet.
- **Where:** `FundLedgerChartBuilder`.

#### D15. Additive storage; flagged touches

- **Problem:** the product owner asked to approve any change to existing models.
- **Decision:** five new tables; three flagged touches: `entities.permissions` (append `enable_fund_ledger`), `financial_statements.lock_reason` (new column), `FinancialStatementCalculator` / `FinancialStatementLock` / `FinancialStatementGenerate` behaviour for ledger funds only. `AccountEntry` untouched.
- **Why:** minimal footprint; ledger-off path unchanged.
- **Not chosen:** columns on `financial_statement_accounts` — would widen an existing table for an optional feature.
- **Where:** [Data model](#data-model-and-schema-changes).

#### Changed during the build

| Log # | What changed | Why |
|---|---|---|
| 1 | Flat class names: `FundLedgerContext`, `FundLedgerLegDeriver`, `FundLedgerMirror`, `FundLedgerLegs` (drill-down), `FundLedgerTaxSummary`, `FundLedgerChartBuilder`, `FundLedgerNotices`, `FundLedgerFormat`, `FundLedgerDemoSeeder` instead of a `FundLedger::` module; balances are a plain Hash | Every directory under `app/packs` is a Zeitwerk root (config/application.rb), so a `FundLedger::` folder would need a config exclusion |
| 2 | The six recipes are private methods of `FundLedgerLegDeriver` (one grouped query each); the drill-down is `FundLedgerLegs`, which ends with one labelled line for what isn't itemised (valuations, running totals) so its total always equals the figure | One caller each; the drill-down must never disagree with the statement |
| 3 | Journal actions are a module (`FundLedgerJournalAction.save/submit/approve/reject/reverse`), each under the journal's row lock; `FundLedgerSwitch` stays a Trailblazer operation | Five small transitions; no shared steps to compose |
| 4 | D8 changed: journals include `WithApprovalMakers` and the actions call `record_preparer!`; `ApprovalFigureWatch` is not included | It is wired to calls/distributions (`approved`, withdrawal, open-ended settlement exemption) |
| 5 | Setup forms (ledger settings, system account) are FormCard pages like the other FS forms; the Ledger tab is a plain link tab like Statements · Mapping · Layout · Settings; confirm popups use `confirm#popup` action-summary cards | Same patterns as the Financial Statements pages around them |
| 6 | Conflict resolution is `FundLedgerSettingsController#resolve_conflict`, not the mapping-rules controller; an any-name rule asks for the entry name (suggestions from the fund's entry names) | Keeps the existing mapping controller untouched |
| 7 | Holding values (`AggregatePortfolioInvestment#as_of`) are cached per fund, date and data version for one hour | The statement page recomputes figures for its drift check |
| 8 | Attachments use the existing documents panel and upload; `FundLedgerJournal` added to `DocumentsController::DOCUMENT_OWNER_TYPES`. The 10 MB cap (X14) is an opt-in, owner-defined limit on `Document` (`validate :file_within_owner_limit`, reads `owner.max_document_size`); owners that don't define it are unchanged (E58) | Product owner: "attachment size should work as is, but be flexible enough to also handle journal" |
| 9 | Cash check shows as passed / skipped among the checks and as a warning when it differs; "No entries" warnings are suppressed for accounts the ledger fills | Without it every system account warned "no entries feed this line" |
| 10 | Ledger messages (journal difference, Balance note, cash check) use the app's currency format (₹30,28,000.00) via `FundLedgerFormat` | Matched the statements on the same page |
| 11 | Drill-down: `FinancialStatementsController#legs` + `FinancialStatementPolicy#legs?`, loaded with the `remote_modal` pattern (kpi_reports); `FinancialStatementPresenter` rows carry `account_id` | A Bootstrap modal toggle on a link swallows the Turbo frame click |
| 12 | A mapping preview over a period spanning go-live shows statements-only figures with a "Ledger go-live" warning; only Generate refuses (X8) | The Mapping tab's default period must never error |
| 13 | Distribution recipe counts `completed` payments only; the residual (gross − net − tax − reinvested) goes to Fee payable — from the task 1.2 spike (LLD) | 7% of real payments carry other deductions |
| 14 | Added task 4.4a: `bin/rails fund_ledger:seed_demo FUND_ID=… [EXECUTE=1]` (`FundLedgerDemoSeeder`), dry run by default, refused in production | User request during apply |
| 16 | Code-review fixes (E49–E57): go-live fixed once an opening balance is approved and switch-on requires the opening on the go-live eve; account type can't change under a system account or settles-against rule; drill-down entries start at go-live; journals destroyed newest first (reversal FK); approvals refused on or before a locked set's end; recipes ignore payments of deleted calls / distributions; switch-off on a never-on fund is a no-op; exact FundAccounting tag; journal grid size uses the model's rule | Reviewed before the first commit |
| 17 | After review: X14 restored as an opt-in owner limit on `Document` (`max_document_size`; journals 10 MB; other owners unchanged, E58). Excel Ledger sheet shares one query per source across accounts (`FundLedgerLegs shared:`). sqlite3 2.10.2 (advisory). N+1s removed from existing FS code: `FinancialStatementSetup` (one insert for missing core statements, rows appended in memory), AI mapping approve (accounts / statements / rules / layout rows loaded once), unlock guard preloads runs | Product owner: "fix the issues above"; Prosopite reports 0 N+1s across ledger + FS features |
| 18 | "Roles" renamed **System accounts** everywhere (2026-11-11): screens, messages, user guide, code (`FundLedgerRole` → `FundLedgerSystemAccount`, `ROLES` → `KINDS`, column `role` → `kind`, `/fund_ledger_roles/:role` → `/fund_ledger_system_accounts/:kind`) and a rename migration (`20261111150000`, rows and audits kept). "Role" now only means a user's permission (Approver, Company admin) | Product owner: "The term roles is getting confusing… as there is a role for user in app"; the journal screens show both meanings side by side |
| 19 | Screens polished from approved mocks (`mocks/polish_*.html`, 2026-11-11): explainer line per page, standard icon-strip stats cards (links), numbered Setup steps with a More menu, an icon per system account and journal kind, "what happens next" per journal status, the working under journal lines, help cards in empty right halves, popups for Submit / Delete / Create account, "Waiting for approval" in info (theme colours), drill-down summary + source icons, cash check as a card with both figures and a "See Bank's lines" button, tax summary total. `FundLedgerHelper` holds the icons and help text; the cash check result also stores `bank` / `statement` (cents) for the card | Product owner: "make the screens prettier, icons, popups, info msgs"; Setup's System accounts step and the stats card now link to the card ("Unable to navigate to the System Accounts from here?") |
| 15 | Touches on existing code (beyond D15's list): `Fund` and `FinancialStatementAccount` associations + delete guard, `FinancialStatementPresenter` (`account_id`), `FinancialStatementRefreshJob` (cash check, Balance note), `FinancialStatementXlsx` (two sheets), FS views, one SCSS rule, `UserGuideHelper` mapping, documents owner allowlist | Listed here for the product owner's review |

**FAQ**

| Question | Answer |
|---|---|
| Why not a gem, as the Oct questionnaire planned? | Derived legs are only meaningful with CapHive's records and FS accounts; a generic gem has no caller (exploration note §14) |
| Why is go-live restricted? | D5 — YTD correctness; revisit if clients need mid-year |
| Can a fund still upload a balance-sheet figure? | Not to an account in ledger mode (D6); use a manual journal |
| Does the drift banner see derived legs? | Yes — drift recomputes through the same calculator |

---

## 3. One card per box

> Same order and numbers as the picture.

### ① Ledger setup

Holds the per-fund switch and the configuration recipes read; runs switch-on checks.

| Owns | Reads / receives | Produces |
|---|---|---|
| `fund_ledger_settings`, `fund_ledger_system_accounts`, `fund_ledger_account_settings` | entity permission, FS accounts and mapping rules, opening journal status, locked statements | `FundLedger::Context` (on?, go-live eve, system accounts, rules, fee treatment, bank statement entry) |

**Switch-on decision**

```mermaid
flowchart TD
    A["Switch on"] --> P{"entity permission?"}
    P -- "no" --> X1["refused (policy)"]
    P -- "yes" --> G{"go-live = FY start?"}
    G -- "no" --> X2["refused: go-live"]
    G -- "yes" --> L{"locked set ends<br/>≥ go-live?"}
    L -- "yes" --> X3["refused: unlock first"]
    L -- "no" --> R{"every required<br/>system account set?"}
    R -- "no" --> X4["gap list"]
    R -- "yes" --> S{"every income/expense<br/>has settles-against?"}
    S -- "no" --> X5["rule list"]
    S -- "yes" --> O{"approved opening<br/>journal at eve?"}
    O -- "no" --> X6["opening needed"]
    O -- "yes" --> C{"conflicting<br/>mapping rules?"}
    C -- "yes" --> X7["conflict list"]
    C -- "no" --> ON["enabled = true<br/>audited; notify"]
```

- **Required system accounts:** Bank, Drawdown receivable, Contributions, Distributions always; Investments at cost, FV adjustment, Realised gain, Change in unrealised gain when the fund has portfolio investments; TDS payable when any distribution payment since go-live has tax; Fee payable when a rule or the fee treatment uses it. Computed by `FundLedgerSwitchCheck#required_roles`.
- **Conflict fixes:** "Exclude" sets the mapping rule's `excluded` (an FS record the user already edits today); "Use as bank statement balance" stores the rule's entry type and the chosen name on the setting and excludes the rule.
- **Responsibility:** `FundLedgerSwitch` (Trailblazer op): `step :authorize_and_load`, `step :run_checks`, `step :enable`, `step :notify`; one transaction around enable; idempotent (already on → no-op success).

**Routes**

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET `/funds/:fund_id/fund_ledger_setting` | show | Ledger pill frame | HTML frame |
| GET/PATCH `/funds/:fund_id/fund_ledger_setting/edit` | edit/update | go-live, fee treatment, bank statement entry | modal / stream |
| POST `/funds/:fund_id/fund_ledger_setting/switch_on` · `switch_off` | switch | `FundLedgerSwitch` | redirect (full reload) |
| GET/PATCH `/funds/:fund_id/fund_ledger_system_accounts/:kind` | edit/update | set a system account | modal / stream |
| POST `/funds/:fund_id/fund_ledger_system_accounts/:kind/create_account` | create_account | create FS account + assign | stream |
| PATCH `/funds/:fund_id/financial_statement_mapping_rules/:id/resolve_conflict` | resolve | exclude / use as bank statement | stream |

**Access**

| System account | Show | Edit / switch | Notes |
|---|---|---|---|
| Read access to fund | ✓ | — | `FundLedgerSettingPolicy#show?` → `FundPolicy#show?` + entity permission |
| Update access | ✓ | ✓ | `#update?` → `FundPolicy#update?` + permission |
| Other entity | — | — | `policy_scope` by `entity_id`; fund loaded through scope |

**Worked examples:** H1–H6, E1–E14, X1–X9 ([business-rules § 1](business-rules.md#1-availability-mode-and-switch-on--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Why not let switch-on auto-exclude conflicts? | Excluding changes what the mapping preview shows; the user should see each one |
| What if the permission is turned off while a fund is on? | Calculator treats the fund as off (statements-only); `enabled` is kept for when it's turned back on |
| Can go-live change after switch-on? | Only while off; switching off and on again re-runs every check |

### ② Chart builder

Creates FS accounts, system accounts and settles-against rules from a template or another fund.

| Owns | Reads / receives | Produces |
|---|---|---|
| template YAML | target fund's existing accounts (names); source fund's accounts, system accounts, account settings | new `financial_statement_accounts` (placed via `FinancialStatementSetup#place_account`), system accounts, account settings; result counts |

- **Skip rule:** a name that exists (case-insensitive, normalised like `FinancialStatementAccount#name`) is skipped; an existing system account assignment is never overwritten.
- **Copy scope:** source fund must be in the same entity and pass `FundPolicy#update?` for the user; mapping rules, journals, settings are not copied.
- **Transaction:** one transaction per apply; a failure creates nothing.

**Worked examples:** H20–H22, E30–E34, X15–X16 ([business-rules § 4](business-rules.md#4-chart-builder--phase-4)).

**FAQ**

| Question | Answer |
|---|---|
| Why not overwrite an account with the template's type? | Existing mappings and layouts depend on it |
| Can a template be applied twice? | Yes; the second run creates nothing ("0 created, 22 skipped") |

### ③ CapHive records

Existing records, read only. Listed so the recipes' inputs are explicit.

| Owns | Reads / receives | Produces |
|---|---|---|
| — | — | rows for grouped SUMs |

| Record | Fields read | Date | Index used |
|---|---|---|---|
| `account_entries` (fund-level, mapped) | via existing `pair_figures` | `reporting_date` | existing FS indexes |
| `capital_remittances` ⋈ `capital_calls` | `call_amount_cents`, `capital_fee_cents` | `capital_calls.due_date` | `capital_call_id`, `fund_id` |
| `capital_remittance_payments` | `amount_cents` | `payment_date` | `fund_id`, `payment_date` |
| `capital_distribution_payments` | `gross_payable_cents`, `net_payable_cents`, `tax_with_fees_cents`, `reinvestment_with_fees_cents` | `payment_date` | `fund_id` |
| `portfolio_investments` | `amount_cents`, `cost_of_sold_cents`, `quantity` sign | `investment_date` | `fund_id` |
| `aggregate_portfolio_investments` | `fmv_on_date(d)`, cost of remaining as of d | cut-off | `fund_id` |

- All amounts in fund currency (`amount_cents` columns, not `folio_`/`tracking_`).
- Soft-deleted rows excluded (`deleted_at IS NULL`).
- Exact fee/deduction column semantics confirmed in task 1.2 (spike on the dev copy) before recipes are coded.

**Worked examples:** covered by ⑤.

**FAQ**

| Question | Answer |
|---|---|
| Any write to these tables? | None |
| Why the call's due date, not the remittance date? | Recognise the receivable when it is due (Oct questionnaire §6 default) |

### ④ Manual journals

Stored, approved, balanced journals.

| Owns | Reads / receives | Produces |
|---|---|---|
| `fund_ledger_journals`, `fund_ledger_journal_lines`, journal folder documents | FS accounts, locked statements, preparer log | approved lines for ⑤; notifications |

**Responsibility**

| Op | Steps | Transaction | Idempotent |
|---|---|---|---|
| `FundLedgerJournalAction::Save` | validate balance, account ownership, kind rules → save → record preparer | yes | n/a |
| `::Submit` | draft → submitted → notify approvers | yes | already submitted → no-op |
| `::Approve` | policy; locked-period guard → approved, approved_by/at → notify preparer | yes, `with_lock` | already approved → no-op |
| `::Reject` | reason required → draft → notify preparer | yes | — |
| `::Reverse` | approved only → new draft with negated lines, `reversal_of_id` | yes | — |

- **Balance validation:** Σ asset lines = Σ liability lines + Σ capital lines + Σ income/gain lines − Σ expense lines, |difference| < 1 cent.
- **Opening journal:** `kind = "opening"`, unique per fund (DB unique partial index emulated by `opening_key`), date = go-live eve, balance-sheet accounts only.
- **Locked-period guard:** refuse if any `financial_statements` with `status: locked` has `start_date ≤ journal_date ≤ end_date`.
- **Attachments:** `WithFolder` (journal folder under the fund), uploaded through the existing documents flow (type + size validation).

**Access**

| System account | View | Create / edit draft / submit | Approve / reject | Reverse |
|---|---|---|---|---|
| Read access | ✓ | — | — | — |
| Update access | ✓ | ✓ | — | — |
| Update + `:approver`, not preparer | ✓ | ✓ | ✓ | ✓ |

**Worked examples:** H10–H15, E20–E29, X10–X14 ([business-rules § 3](business-rules.md#3-manual-journals--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Why is reverse restricted to approvers? | It creates a draft that still needs a second person; restricting avoids spam drafts. The draft's creator is a preparer of the reversal |
| What if an approver later edits nothing but re-approves? | Approved is final; no re-approval |

### ⑤ Leg deriver

The core: turns ① configuration, ③ records and ④ journals into balances per account.

| Owns | Reads / receives | Produces |
|---|---|---|
| recipe logic, sign rules | `FundLedger::Context`, cut-off dates | `FundLedger::Balances` {account_id → {cut_off → cents}}; `legs_for(account, from, to)` itemised |

**Cut-offs:** go-live eve (base), start − 1, FY start − 1, end. For each recipe a leg counts at cut-off c when `go_live ≤ date ≤ c` (journals: `go_live_eve ≤ date ≤ c`).

**One grouped query per recipe** (conditional sums), e.g. collections:

| Query | Groups | Sums |
|---|---|---|
| Calls | `fund_id` (join calls for due date) | call ≤ each cut-off; fee ≤ each cut-off |
| Collections | `fund_id` | amount ≤ each cut-off |
| Distributions | `fund_id` | gross, net, tax, reinvested ≤ each cut-off |
| Trades | `fund_id`, buy/sell | amount, cost of sold ≤ each cut-off |
| Journals | `financial_statement_account_id` | amount ≤ each cut-off (approved only) |
| Holdings | per aggregate holding (Ruby over ≤ ~100 holdings) | fmv − remaining cost at each cut-off and at eve |

**Mirror** (`FundLedger::Mirror`, called by ⑥ with entry figures): asset target += capital effect; liability target −= capital effect.

**Drill-down:** same queries grouped one level finer (call, payment date, distribution, trade, journal line, entry name+date, holding), paged 200.

**Worked examples:** H7–H9, H16–H19, E15–E19, E35–E48 ([business-rules § 2](business-rules.md#2-legs-and-figures--phase-2)).

**FAQ**

| Question | Answer |
|---|---|
| Why Ruby for holdings? | `fmv_on_date` is existing domain logic; re-implementing in SQL would fork it. Bounded by holdings per fund |
| What about distribution deductions other than tax? | gross − net − tax − reinvested goes to Fee payable with label "deducted from distribution" (risk R3) |

### ⑥ Statement calculator

Existing calculator, extended only for ledger funds.

| Owns | Reads / receives | Produces |
|---|---|---|
| figure assembly, checks | entry pair figures, `FundLedger::Context`, `FundLedger::Balances` | `Result` (figures, checks incl. `cash`, unmapped, warnings) |

```mermaid
flowchart TD
    A["call"] --> B{"FundLedger::Context<br/>on for this period?"}
    B -- "no" --> T["today's path<br/>(no ledger query)"]
    B -- "yes" --> C["pair_figures with extra<br/>cut-off at go-live eve"]
    C --> D["shift: value − value(eve)"]
    D --> E["map pairs to accounts<br/>(existing rules)"]
    E --> F["Mirror via settles-against"]
    F --> G["+ LegDeriver balances<br/>→ five figures per account"]
    G --> H["checks: balance (with no-rule note),<br/>NAV, capital, roll-forward, cash"]
```

- **Five figures from balances:** balance = B(end); opening = B(start−1); ytd_opening = B(FY−1); period = B(end) − B(start−1); ytd = B(end) − B(FY−1).
- **Cash check:** Bank system account balance vs `latest_value(base, fund, bank_statement_entry_type, _name, end, folio: false)`; |diff| < 100 cents passes.
- **Balance check note:** lists income/expense accounts with non-zero figures and no settles-against.

**Worked examples:** H7, H16, E15, E16, E45–E48 ([business-rules § 2](business-rules.md#2-legs-and-figures--phase-2)).

**FAQ**

| Question | Answer |
|---|---|
| How is "ledger off = today" guaranteed? | The first branch returns before any ledger code; E45 compares figures with the ledger capability present and absent |
| Does the mapping preview show ledger legs? | Yes for ledger funds (same calculator) |

### ⑦ Statements run and lock

Existing run and lock with two small additions.

| Owns | Reads / receives | Produces |
|---|---|---|
| span guard, lock reason | calculator result | stored "Financial Statement" entries (unchanged writer), `lock_reason` |

- `FinancialStatementGenerate`: refuse when ledger on and `start < go_live ≤ end`.
- `FinancialStatementLock.call(statement, user:, reason: nil)`: when `checks` has `cash` with status `warning`, require 10–500 chars; store in `lock_reason` and `frozen_data["lock_reason"]`.
- Statements run writer `GenerateFinancialStatementLines`: unchanged (it calls the calculator).

**Worked examples:** H17, X8, X18 ([business-rules § 2](business-rules.md#2-legs-and-figures--phase-2)).

**FAQ**

| Question | Answer |
|---|---|
| Is the reason cleared on unlock? | Kept until the next lock overwrites it, like `frozen_data` |

### ⑧ Screens

Ledger pill, journals, drill-down, account form fields, checks row, Excel sheets.

| Owns | Reads / receives | Produces |
|---|---|---|
| controllers, views, Stimulus `fund-ledger-journal` (live balance line) | ①④⑤⑥ | HTML / turbo streams / xlsx |

**Routes (journals, drill-down)**

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET `/funds/:fund_id/fund_ledger_journals` | index | grid | HTML / frame |
| GET/POST `/funds/:fund_id/fund_ledger_journals/new` | new/create | Save draft | redirect / stream |
| GET/PATCH `…/:id/edit` | edit/update | draft or submitted only | stream |
| POST `…/:id/submit` · `approve` · `reject` · `reverse` | op | `FundLedgerJournalAction::*` | stream (header card) |
| GET `/funds/:fund_id/financial_statements/:id/legs?account_id=&column=` | legs | drill-down | frame |

- **Build notes:** journal lines are a nested form (`accepts_nested_attributes_for :lines`, permitted: account id + amount); account select limited to the fund's accounts (`policy_scope`).
- **Excel:** `FinancialStatementXlsx` adds "Ledger" (account, legs summary per source) and "Income by tax type" sheets for ledger funds.
- **Tax summary:** computed from figures of accounts with `tax_type` (no extra query).

**Worked examples:** H18, H19, E40–E44, X19–X22 ([business-rules § 2](business-rules.md#2-legs-and-figures--phase-2), [§ 5](business-rules.md#5-security--all-phases)).

**FAQ**

| Question | Answer |
|---|---|
| Why a modal drill-down, not a page? | Users stay on the statement; same as mapping preview |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Setup {
        class FundLedgerSetting {
            <<Model>>
            +enabled
            +go_live_date
            +drawdown_fee_treatment
            +go_live_eve()
            +on_for?(start_date, end_date)
        }
        class FundLedgerSystemAccount {
            <<Model>>
            +KINDS
            +system account
        }
        class FundLedgerAccountSetting {
            <<Model>>
            +settles_against_account_id
            +tax_type
        }
        class FundLedgerSwitch {
            <<Operation>>
            +call(fund, user, on)
        }
        class FundLedgerSwitchCheck {
            <<Service>>
            +gaps()
            +conflicts()
            +required_roles()
        }
        class FundLedgerChartBuilder {
            <<Service>>
            +apply_template(fund, key)
            +copy_from(source, target)
        }
    }
    namespace Journals {
        class FundLedgerJournal {
            <<Model>>
            +kind
            +status
            +balanced?()
        }
        class FundLedgerJournalLine {
            <<Model>>
            +amount_cents
        }
        class FundLedgerJournalAction {
            <<Operation>>
            +Save
            +Submit
            +Approve
            +Reject
            +Reverse
        }
        class FundLedgerJournalNotifier {
            <<Notifier>>
        }
    }
    namespace Ledger {
        class FundLedgerContext {
            <<Value>>
            +for(fund, start, end)
            +base_date
            +role_account(system account)
        }
        class LegDeriver {
            <<Service>>
            +balances(context, cut_offs)
            +legs_for(context, account, from, to)
        }
        class Mirror {
            <<Service>>
            +apply(figures, context)
        }
        class Balances {
            <<Value>>
            +at(account_id, cut_off)
        }
    }
    namespace Statements {
        class FinancialStatementCalculator {
            <<Service>>
            +call()
            +cash_check()
        }
        class FinancialStatementLock {
            <<Service>>
            +call(statement, user, reason)
        }
        class FinancialStatementGenerate {
            <<Service>>
        }
    }
    FundLedgerSwitch --> FundLedgerSwitchCheck
    FundLedgerChartBuilder --> FundLedgerSystemAccount
    FundLedgerJournalAction --> FundLedgerJournal
    FundLedgerJournal "1" --> "*" FundLedgerJournalLine
    FinancialStatementCalculator --> FundLedgerContext
    FinancialStatementCalculator --> Mirror
    FinancialStatementCalculator --> LegDeriver
    LegDeriver --> Balances
    LegDeriver --> FundLedgerJournal
```

(`FundLedgerContext`, `LegDeriver`, `Mirror`, `Balances` live under the `FundLedger::` module.)

### Data model and schema changes

```mermaid
erDiagram
    funds ||--o| fund_ledger_settings : "has"
    funds ||--o{ fund_ledger_system_accounts : "has"
    financial_statement_accounts ||--o| fund_ledger_account_settings : "has"
    financial_statement_accounts ||--o{ fund_ledger_system_accounts : "plays"
    funds ||--o{ fund_ledger_journals : "has"
    fund_ledger_journals ||--o{ fund_ledger_journal_lines : "has"
    financial_statement_accounts ||--o{ fund_ledger_journal_lines : "posted to"
    financial_statements {
        text lock_reason "NEW"
    }
    fund_ledger_settings {
        bigint id PK
        bigint entity_id FK
        bigint fund_id FK "UK"
        boolean enabled
        date go_live_date
        string drawdown_fee_treatment "capital | manager"
        string bank_statement_entry_type
        string bank_statement_entry_name
    }
    fund_ledger_system_accounts {
        bigint id PK
        bigint entity_id FK
        bigint fund_id FK
        string kind "UK with fund_id"
        bigint financial_statement_account_id FK
    }
    fund_ledger_account_settings {
        bigint id PK
        bigint entity_id FK
        bigint fund_id FK
        bigint financial_statement_account_id FK "UK"
        bigint settles_against_account_id FK
        string tax_type
    }
    fund_ledger_journals {
        bigint id PK
        bigint entity_id FK
        bigint fund_id FK
        string kind "opening | payment | adjustment | reversal"
        date journal_date
        string description
        string status "draft | submitted | approved"
        bigint approved_by_id FK
        datetime approved_at
        text rejection_reason
        bigint reversal_of_id FK
        bigint document_folder_id FK
        string opening_key "UK"
    }
    fund_ledger_journal_lines {
        bigint id PK
        bigint entity_id FK
        bigint fund_id FK
        bigint fund_ledger_journal_id FK
        bigint financial_statement_account_id FK
        decimal amount_cents
    }
```

**Indexes:** `fund_ledger_settings(fund_id)` unique · `fund_ledger_system_accounts(fund_id, kind)` unique · `fund_ledger_account_settings(financial_statement_account_id)` unique · `fund_ledger_journals(fund_id, status, journal_date)` · `fund_ledger_journals(opening_key)` unique (NULL except opening: `"#{fund_id}"`) · `fund_ledger_journal_lines(fund_ledger_journal_id)` · `fund_ledger_journal_lines(financial_statement_account_id)`.

**Schema changes**

**`fund_ledger_settings`** (new): the per-fund switch and the few choices recipes need.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` | Added, attr_readonly | tenant scoping |
| `fund_id` | Added, unique, attr_readonly | one row per fund |
| `enabled` | Added, boolean, default false | ledger mode |
| `go_live_date` | Added, date | base for every figure (D4, D5) |
| `drawdown_fee_treatment` | Added, string(10), default "capital" | fees inside drawdowns |
| `bank_statement_entry_type` / `_name` | Added, string(60)/(125) | cash check source (D10) |
| `fund_id` unique index | Added | one setting per fund |

**`fund_ledger_system_accounts`** (new): binds fixed system accounts to the fund's accounts.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `fund_id` | Added, attr_readonly | scoping |
| `kind` | Added, string(30), inclusion in `KINDS` | which fixed part (`bank`, `tds_payable`, …) |
| `financial_statement_account_id` | Added, FK, same-fund validation, type validation | the account playing it |
| `(fund_id, kind)` unique | Added | one account per system account |

**`fund_ledger_account_settings`** (new): per-account ledger settings kept off the FS table (D15).

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `fund_id` | Added, attr_readonly | scoping |
| `financial_statement_account_id` | Added, unique FK | one row per account |
| `settles_against_account_id` | Added, FK (asset/liability of same fund) | the mirror target |
| `tax_type` | Added, string(20), inclusion | AIF pass-through summary |

**`fund_ledger_journals`** (new): manual journals.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `fund_id` | Added, attr_readonly | scoping |
| `kind` | Added, string(12) | opening rules, reversal link |
| `journal_date` | Added, date | when the legs count |
| `description` | Added, string(250) | shown in drill-down |
| `status` | Added, string(10), default "draft" | lifecycle |
| `approved_by_id`, `approved_at` | Added | second person record |
| `rejection_reason` | Added, text | shown to preparer |
| `reversal_of_id` | Added, FK self | trace a reversal |
| `document_folder_id` | Added (WithFolder) | attachments |
| `opening_key` + unique index | Added | at most one opening per fund |
| `(fund_id, status, journal_date)` index | Added | approved lines by date in ⑤ |

**`fund_ledger_journal_lines`** (new): one line per account.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `fund_id` | Added | scoping, grouped sums by fund |
| `fund_ledger_journal_id` | Added, FK | parent |
| `financial_statement_account_id` | Added, FK, same-fund validation | where the leg lands |
| `amount_cents` | Added, decimal(20,2), natural sign | the leg |

**`financial_statements`** (existing): one column.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `lock_reason` | Added, text, nullable | reason when locking with a cash warning (D11) |

**Changes to existing models** (⚠ flagged for approval):
- `Entity` permissions: append `enable_fund_ledger` at the **end** of `flag :permissions` (bit positions unchanged).
- `FinancialStatement`: `lock_reason` column; `FinancialStatementLock` signature gains `reason:`.
- `FinancialStatementCalculator`, `FinancialStatementGenerate`, `FinancialStatementXlsx`, FS account form and checks partial: ledger-only branches.
- `FinancialStatementMappingRule`: no schema change; conflict resolution sets its existing `excluded`.
- `AccountEntry` and all capital/portfolio models: **no change**.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ② → ① | creates `FinancialStatementAccount`, `FundLedgerSystemAccount`, `FundLedgerAccountSetting` rows; returns `{created:, skipped:}` | ② never edits existing rows |
| ① → ⑤ | `FundLedger::Context.for(fund, start, end)` → nil when off/unavailable/before go-live; else value object | read only |
| ③ → ⑤ | grouped SUM rows | read only, `deleted_at IS NULL`, fund currency |
| ④ → ⑤ | approved journal lines by account and date | `status = approved` only |
| ⑤ → ⑥ | `FundLedger::Balances#at(account_id, cut_off)` in cents | ⑤ never writes |
| ⑥ → ⑦ | existing `Result` struct; `checks` gains `cash` | unchanged keys for ledger-off |
| ⑦ → ⑧ | `FinancialStatement` record | — |
| ⑤ → ⑧ | `legs_for(context, account, from, to)` → array of `{date, source_label, source_path, amount_cents}` | paged 200 |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Journal waiting for approval | `Submit` | users of the entity with `:approver`, update access to the fund, tag `FundAccounting`, excluding preparers | email + in-app (`FundLedgerJournalNotifier`) | No (internal) | On | Only on draft→submitted transition (guarded by status) |
| Journal approved | `Approve` | the journal's preparers (`approval_makers` users) | email + in-app | No | On | approved is final |
| Journal rejected | `Reject` | preparers | email + in-app | No | On | per reject transition |
| Ledger switched on / off | `FundLedgerSwitch` | `FundAccounting`-tagged users with fund access | in-app + email | No | On | per transition; no-op switch sends nothing |
| Investor notifications | — | none: no investor-facing record changes; ledger is internal | — | — | — | — |
| Existing FS unlock notification | unchanged | unchanged | — | — | — | — |

### Cross-cutting concerns

#### Transactions and queries

- Switch on/off: one transaction (setting update + audit); notifications after commit.
- Journal ops: `with_lock` on the journal; lines saved with the header; preparer log in the same transaction (existing concern behaviour).
- Conflict resolution: rule update + setting update in one transaction.
- Calculator: read-only; all ledger reads are grouped.

#### Exception handling and monitoring

| Failure | Who is alerted | Channel | Detail |
|---|---|---|---|
| Recipe query error in statements run | run fails as today; FS shows the run error | existing allocation-run failure path | error names "Fund ledger: <recipe>" |
| Holding fmv error for one holding | run fails | same | names the company |
| Notifier delivery error | none (Noticed retries) | Noticed | — |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All new code in `funds/financial_statements`; declared deps on capital_*, portfolios, maker_checker | FS pack | ①–⑧ |
| 2 | Thin controllers | Controllers authorize/load/render; `FundLedgerSwitch`, `FundLedgerJournalAction::*` are Trailblazer ops; `LegDeriver`, `ChartBuilder` services | `CapitalRemittanceAction` | ①④⑤ |
| 3 | Single responsibility | One recipe class per record kind; Mirror separate | FS calculator split | ⑤ |
| 4 | Reuse before you add | `WithApprovalMakers`, `ApprovalFigureWatch`, `WithFolder`, `audited`, `FinancialStatementSetup#place_account`, `latest_value`, `fmv_on_date`; existing-model touches flagged (D15) | maker_checker pack | ②④⑥ |
| 5 | Configuration as data | Templates YAML; system accounts/rules as rows | FS mapping rules | ②① |
| 6 | Explicit state machines | Journal status + transitions in `FundLedgerJournalAction`, `audited` | capital call approval | ④ |
| 7 | Append-only audit records | Approved journals immutable; reversal is a new row; preparer log append-only | `ApprovalMaker` | ④ |
| 8 | Background work | Legs computed inside the existing statements-run job; drill-down bounded and paged in request | statements run | ⑤⑦ |
| 9 | Notifications | `FundLedgerJournalNotifier` (Noticed); recipients in one method | `MakerCheckerNotifier` | ④ |
| 10 | UI | Turbo frames/streams, one Stimulus controller, copied screens | FS screens | ⑧ |
| 11 | Queries and data | Grouped SUMs, money in `_cents`, CLAUDE.md large-table rules | `FinancialStatementCalculator` | ⑤ |
| 12 | AI | not needed — no AI in this change (the existing AI mapping draft is untouched) | — | — |
| 13 | Rollout | entity permission + per-fund switch; four build phases (setup + journals, legs, drill-down, chart); permission stays off in production until phase 2 | `enable_derivatives` | ① |
| 14 | YAGNI / DRY | no pack, no gem, no posting tables, no template editor | — | — |

#### Performance

- Statements run: +6 grouped queries per fund-period, + holdings (≤ ~100 aggregates × 4 cut-offs, each `fmv_on_date` bounded by valuations per holding).
- `capital_remittances` and `capital_distribution_payments` are large: always filtered by `fund_id` and date, summed in SQL, never loaded.
- Drill-down: one grouped query per recipe, finer grouping, `LIMIT 200` per page.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Ledger pill frame | 10 system accounts, ≤ 50 accounts | ≤ 10 | system accounts `includes(:account)`; accounts settings `index_by`; journal counts `group(:status).count` | per-account setting lookup → hash |
| Journals index | 10–500 | ≤ 8 | `includes(:approved_by)`; line sums `group(:fund_ledger_journal_id).sum` | per-row line sum |
| Journal show | ≤ 30 lines | ≤ 10 | `lines.includes(:account)`; preparer log once | per-line account |
| Drill-down frame | ≤ 200 legs | ≤ 8 | one grouped query per recipe | per-leg source lookup → labels built from grouped row |
| Statements run (per fund) | all records of the fund | ≤ 12 + holdings | conditional SUMs per recipe; journals grouped | per-record loops |
| Switch-on check | rules, system accounts | ≤ 8 | rules `includes(:account)`; distribution tax `exists?` once | per-rule account |
| Transactions page, one transaction ("Both sides") | 1 | ≤ 25 incl. layout (QB1) | only that transaction's kind is built (`FundLedgerDayBook only:`) | every other source and the holdings' valuation |
| Transactions page, one account | its lines | ≤ 45 incl. layout (QB2) | every source but the valuation unless the account is FV adjustment / unrealised gain | per-holding valuation |
| Transactions page, whole range | all transactions | sources: one grouped query each; valuation: ~13 per holding per date (existing `AggregatePortfolioInvestment#as_of`), cached 1 h per fund and holdings version | `holdings_version` scoped to this fund's holdings and instruments | — (batching `as_of` is open: shared valuation code) |
| Statements list | locked sets | ≤ 35 incl. layout (QB3), flat in the number of locked sets | "Changed since locked" read from `drift_lines` | a full recalculation per locked row |
| `FinancialStatementDriftJob` (nightly + Check now) | every locked set, one at a time | one statement calculation per set | `find_each` | — |

Each phase gate runs its features under `PROSOPITE=1` and fixes every N+1 in the change's code.

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Every action `authorize`; records via `policy_scope`; policies delegate to `FundPolicy` + entity permission; approve adds the approver role + not-preparer | `FundLedgerSettingPolicy`, `FundLedgerSystemAccountPolicy`, `FundLedgerJournalPolicy`, `FinancialStatementPolicy#legs?` | X19–X22 |
| 2 | Tenant isolation | `entity_id`/`fund_id` attr_readonly; account ids (system accounts, rules, lines, settles-against) validated same fund; copy-from source same entity | models + `FundLedgerChartBuilder` | X5, X16, X21 |
| 3 | Mass assignment | Permit only form fields: setting (go_live_date, fee treatment, bank statement entry), system account id, journal (date, kind, description, lines[account id, amount]); never status/approved_by/entity | controllers | X20 |
| 4 | No code from data | Recipe and system account names are allowlisted constants; template keys allowlisted | `FundLedgerSystemAccount::KINDS`, ChartBuilder | E33 |
| 5 | Injection | Conditional sums via Arel/bound params; no interpolated identifiers; no new Ransack attributes | ⑤ | code review + Brakeman |
| 6 | Background jobs | Legs computed inside the existing statements-run job, which reloads by id; no new job | ⑦ | existing |
| 7 | Files and documents | Journal attachments through the existing documents panel and upload (its rules; `FundLedgerJournal` added to `DocumentsController::DOCUMENT_OWNER_TYPES`), served by existing authorized URLs; owner access = `FundLedgerJournalPolicy` | `WithFolder` | H15 |
| 8 | AI / LLM | N/A — no AI call added | — | — |
| 9 | Webhooks, tokens, links | Notification links point to in-app pages that require sign-in; no tokens | notifier | — |
| 10 | Rate limiting and cost | Drill-down paged; no expensive endpoint added beyond existing statements run | ⑧ | — |
| 11 | Audit and logging | `audited` on settings, system accounts, account settings, journals, lines; lock reason stored; no PII | models | H5, H13 |
| 12 | Verification | Brakeman + bundler-audit clean; `features/security/fund_ledger_security.feature` per new controller | — | X19–X22 |
| 13 | Stored paths and merge fields | N/A — no user-saved paths; Excel sheets built from figures | — | — |
| 14 | File names from data | N/A — no file-name columns | — | — |
| 15 | Hosts and URLs | Drill-down `source_path` built with route helpers from ids, never stored URLs | ⑤⑧ | — |
| 16 | Enforce at the endpoint | Approve/switch/system account refused in policy at the action even when the button is hidden | policies | X11, X19 |
| 17 | Impersonation | Journal preparer = real person (`Current.user` / support user via existing concern); support signed in as client counts as preparer | `WithApprovalMakers` | E27 |
| 18 | Second person on money | Journal approval needs a non-preparer approver; edit after submit withdraws to draft | `FundLedgerJournalPolicy`, ops | X10, E24 |
| 19 | Verification flags | `status`, `approved_by_id` never permitted; set only by ops | controllers | X20 |
| 20 | Security events | N/A — no user role, credential, 2FA, support-access or new export change; switching the ledger is `audited` and notified (H5) | `FundLedgerSwitch` | H5 |
| 21 | PII and secrets | N/A — no PII columns added | — | — |
| 22 | Emails that carry access | Emails link to sign-in pages; no attachments | notifier | — |
| 23 | Front end | Stimulus balance line uses `textContent`; account names escaped by Rails | `fund_ledger_journal_controller.js` | — |
| 24 | Inbound and switch-on | N/A — no inbound; feature is off by default per entity | — | — |

### Worked examples

Every H/E/X row — shared setup, happy path, edge and error cases, with their spec scenario and
feature — lives in [business-rules.md](business-rules.md) (H1–H22, E1–E48, X1–X22). The cards above
cite the IDs; the QA checklist and tasks reuse them.

### Testing

- Cucumber only. Features under `features/funds/fund_ledger/` (setup, legs, journals, chart, cash check) and `features/security/fund_ledger_security.feature`.
- Shared Background builds Alpha AIF I via factories (fund, FS accounts + mapping, call + remittances + payments, distribution + payments, portfolio investments + valuations). Reuse existing FS step files; new steps in `features/step_definitions/fund_ledger_steps.rb` (grep for clashes first).
- Traceability: every scenario has `# H7 — Happy path: …` above it; code comments name the IDs of the paths they implement.

### Risks and open questions

- Distribution column semantics (gross vs net vs `_with_fees`) → task 1.2 spike on the dev copy before coding the recipe; E39 asserts gross = net + tax + reinvested + deductions.
- `gain_cents` ≠ proceeds − cost for some trades → D12 computes the gain; drill-down shows the computed figure.
- Distribution deductions other than tax (fees, expenses) → routed to Fee payable with a label; revisit with ops (R3).
- Derivative entries (premium, margin) mapped to P&L accounts get a Bank mirror; margin is not P&L → document in the user guide: map "Derivative Margin" to Excluded or treat via a journal.
- Holdings valuation cost per run → bounded; measure on the largest fund in the dev copy during phase 1 gate.
- Mid-year go-live not supported (D5) → message names the next FY start.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Ops answers to §15 of the exploration note (QA1–QC1) | Defaults used; design changes only for QA5 (fees) and QA3 (banks) if answered differently | Deferred to ops |
| 2 | Mid-year go-live | Not in v1 | Deferred |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| ledger-off-check | production | `bin/rails runner 'puts Entity.where_permissions("enable_fund_ledger").count'` (read only) | Feature must start dark | prints 0 |
| pilot-enable | production_in | CS enables Fund ledger for the pilot client via Entity › Edit › Permissions (client named by product) | Pilot | permission on for one entity |
| demo-fund | staging_in | `bin/rails fund_ledger:seed_demo FUND_ID=<id>` (dry run), then with `EXECUTE=1` | A walkthrough fund with data on every screen | Ledger tab shows "On" with demo journals |
| qa-checklist | staging_in | Run qa-checklist.md on the staging build | Hand check before pilot | checklist signed |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Part 1 picture, then card ⑤ (recipes) and ⑥ (calculator branch), then business-rules § 2 |
| What's the riskiest part? | The calculator branch (must not change ledger-off figures) and the distribution recipe's columns |
