# Fund Ledger (derived) — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Availability, mode and switch-on — Phase 1](#1-availability-mode-and-switch-on--phase-1)
- [2. Legs and figures — Phase 2 (drill-down and tax rows: Phase 3)](#2-legs-and-figures--phase-2)
- [3. Manual journals — Phase 1](#3-manual-journals--phase-1)
- [4. Chart builder — Phase 4](#4-chart-builder--phase-4)
- [5. Security — all phases](#5-security--all-phases)
- [6. Transactions page — Phase 5](#6-transactions-page--phase-5)
- [7. Splits and event checks — Phase 6](#7-splits-and-event-checks--phase-6)
- [8. CFO review — Phase 7](#8-cfo-review--phase-7)
- [9. Simplified screens — fund-ledger-simplify](#9-simplified-screens--fund-ledger-simplify)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1"]
        G1["1 Availability, mode,<br/>switch-on"]
        G3["3 Manual journals"]
    end
    subgraph P2["Phase 2"]
        G2["2 Legs and figures"]
    end
    subgraph P3["Phase 3"]
        G2b["2 Drill-down,<br/>tax summary"]
    end
    subgraph P4["Phase 4"]
        G4["4 Chart builder"]
    end
    G5["5 Security<br/>(every phase)"]
    G1 --> FL["FL fund-ledger"]
    G2 --> FL
    G2 --> GEN["GEN financial-statement-generation"]
    G2b --> FL
    G3 --> MJ["MJ manual-journals"]
    G4 --> COA["COA chart-of-accounts"]
    G5 --> FL
    G5 --> MJ
    G5 --> COA
```

- **ID legend:** **H** = happy path · **E** = edge case · **X** = error (exception) case. IDs run across the file.
- **Spec scenario** column: `<short name>: <scenario>`. Short names: **FL** = funds/fund-ledger, **MJ** = funds/fund-ledger-manual-journals, **COA** = funds/fund-ledger-chart-of-accounts, **GEN** = funds/financial-statement-generation.
- **Feature** column (under `features/funds/fund_ledger/` unless it says `security/`): `setup`, `legs`, `drilldown`, `journals`, `chart`, `security/fund_ledger_security`.
- Every scenario carries a comment above it: `# E12 — Edge case: …`.
- Figures are ₹ lakh in fund currency (INR), compared as displayed to 2 decimals. Dates are IST.

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Tenant | Golden Capital | Fund ledger permission **on** |
| Tenant (isolation) | Silver Partners | Fund ledger on; fund **Silver Fund I**; admin **Omar** |
| Users (Golden) | Meera | update access to all funds |
| | Ravi | update access, `:approver`, tag FundAccounting |
| | Kiran | update access, `:approver`, no FundAccounting tag |
| | Priya | read-only access |
| | Sam | CapHive support |
| Fund | **Alpha AIF I** | INR, FY starts April; go-live **1 Apr 2026** (when "ledger on") |
| FS accounts (Alpha) | assets | HDFC Current A/c 0123 · Drawdown receivable · Investments – cost · Fair value adjustment |
| | liabilities | Payables · Management fee payable · TDS payable u/s 194LBB |
| | capital | Unit capital contributed · Distributions to unitholders · Accumulated P&L |
| | P&L | Professional fees · Bank and custody charges · Management fee (expense) · Interest income (income) · Realised gain on investments · Change in unrealised gain (gain/loss) |
| System accounts (Alpha) | | Bank → HDFC Current A/c 0123 · Drawdown receivable · Investments at cost · FV adjustment · Contributions → Unit capital contributed · Distributions → Distributions to unitholders · Realised gain · Change in unrealised gain · TDS payable · Fee payable → Management fee payable |
| Settles against (Alpha) | | Professional fees → Bank · Bank and custody charges → Bank · Management fee → Fee payable · Interest income → Bank |
| Mapping rules (Alpha) | | Non Deal Expense·Audit Fees → Professional fees · Non Deal Expense·Bank Charges → Bank and custody charges · Fees·(any) → Management fee · Interest·(any) → Interest income · Portfolio Allocation·(any) → Excluded · Cash In Hand·(any) → **Excluded**, set as bank statement balance |
| Opening journal #12 (approved) | 31 Mar 2026 | Bank 50 · Investments – cost 400 · FV adj 30 · Payables 5 · Unit capital 450 · Accumulated P&L 25 |
| Call | Drawdown 3 | due 1 Apr 2026; called 100.00 (no fee unless stated) |
| Collection | | 95.00 paid 15 Apr 2026 |
| Holdings | PortCo A | bought 120.00 on 2 May 2026; FMV 135.00 on 30 Jun 2026 |
| | PortCo B | cost 40.00; FMV 50.00 on 31 Mar 2026; sold 20 May 2026 for 60.00 |
| | Others | cost 360.00; FMV 380.00 on 31 Mar and 30 Jun 2026 |
| Distribution | Distribution 2 | paid 25 May 2026: gross 50.00, tax 2.00, net 48.00 |
| Entries | | Fees·Management Fee 4.00 + Fees·GST on Mgmt Fee 0.72 (30 Jun) · Non Deal Expense·Audit Fees 2.00 (30 Jun) · Cash In Hand 30.23 (30 Jun) |
| Journal #14 (approved) | 10 Jun 2026 | Management fee payable −4.72 · Bank −4.72 |
| Statement set | Q1 FY27 | 1 Apr – 30 Jun 2026 |
| Fund (ledger off) | **Beta Fund** | Golden Capital; FS set up; ledger off |
| Fund (empty) | **Gamma AIF II** | Golden Capital; no FS accounts |
| Fund (sister) | **Alpha AIF II** | Golden Capital; has "Professional fees" only |

---

## 1. Availability, mode and switch-on — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Support enables the permission | Golden Capital permission off | Sam ticks Fund ledger | Alpha shows Ledger pill "Off"; Q4 FY26 figures unchanged | FL: Permission switched on | setup |
| H2 | Set a system account | Bank system account unassigned | Meera assigns Bank → HDFC Current A/c 0123 | System accounts card "10 of 10"; row refreshed without reload | FL: Successful switch on | setup |
| H3 | Set settles against | Professional fees has no rule | Meera sets Bank | account row shows "Settles against: HDFC Current A/c 0123" | FL: Expense paid from the bank | setup |
| H4 | Set fee treatment | default | Meera chooses "collected for the manager" | setting saved; Ledger pill shows it | FL: Fees collected for the manager | setup |
| H5 | Switch on | all preconditions hold | Meera clicks Switch on, confirms | "Ledger: On from 1 Apr 2026"; Ravi gets one in-app + email; audit row | FL: Successful switch on | setup |
| H6 | Resolve cash conflict | rule Cash In Hand → Bank (not excluded) | Meera clicks "Use as bank statement balance" | rule excluded; setting bank statement = Cash In Hand; conflict gone | FL: Conflict with uploaded cash | setup |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Permission off hides ledger | Silver-like tenant without permission | Meera opens Financial Statements | no Ledger pill | FL: Client without the permission | setup |
| E2 | Permission turned off while on | Alpha ledger on | Sam unticks Fund ledger, Q1 FY27 regenerated | figures computed statements-only; `enabled` still true; re-tick restores ledger figures | FL: Statements-only fund unchanged | legs |
| E3 | Go-live not FY start | FY April | Meera picks 1 Oct 2026 | refused "Go-live must be the first day of a financial year (1 Apr)" | FL: Go-live not at a financial-year start | setup |
| E4 | Go-live on FY start of a January fund | Beta FY January | picks 1 Jan 2027 | accepted | FL: Go-live not at a financial-year start | setup |
| E5 | Locked set after go-live | Q1 FY27 locked | Switch on, go-live 1 Apr 2026 | refused "Unlock Q1 FY27 first" | FL: Locked statement after go-live | setup |
| E6 | Locked set ending the day before go-live | Q4 FY26 (to 31 Mar 2026) locked | Switch on | allowed | FL: Statement before go-live | setup |
| E7 | TDS system account required only with tax | no distribution with tax since go-live; TDS payable unassigned | Switch on | not listed as a gap | FL: Missing system account | setup |
| E8 | TDS system account needed | Distribution 2 has tax 2.00; TDS payable unassigned | Switch on | gap list "TDS payable" with Create account / Use existing | FL: Missing system account | setup |
| E9 | Investment system accounts needed only with holdings | fund with no portfolio investments | Switch on without investment system accounts | allowed | FL: Missing system account | setup |
| E10 | Conflict: rule into a liability | rule Expense·Accrued Audit → Payables | Switch on | listed as conflict with Exclude | FL: Conflict with uploaded cash | setup |
| E11 | Conflict: uploaded gain | rule Gain·Realised Gain → Realised gain on investments | Switch on | listed as conflict | FL: Conflict with an uploaded gain | setup |
| E12 | Excluded rule into an asset | rule Portfolio Allocation → Excluded | Switch on | not a conflict | FL: Excluded entries | setup |
| E13 | Switch on twice (double click) | ledger already on | second Switch on request | no change, no second notification | FL: Successful switch on | setup |
| E14 | Switch off with a locked quarter | Q1 FY27 locked, Q2 FY27 draft | Switch off | Q1 keeps frozen figures; Q2 regenerates statements-only; system accounts/journals kept | FL: Switch off with a locked quarter | legs |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | System account on wrong type | — | assign Bank → Professional fees | "Bank must be an asset account" | FL: Wrong account type | setup |
| X2 | Missing settles-against at switch-on | Directors' fees has no rule | Switch on | refused; list "Directors' fees" | FL: Missing rule | setup |
| X3 | No opening balance | opening journal draft only | Switch on | refused "Approve the opening balance first" | FL: Successful switch on | setup |
| X4 | Conflict blocks switch-on | rule Cash In Hand → Bank | Switch on | refused "Cash In Hand is mapped to Bank, which the ledger now works out" | FL: Conflict with uploaded cash | setup |
| X5 | System account pointing at another fund's account | — | request system account → Silver Fund I account id | refused (not same fund) | FL: Account of another fund | security/fund_ledger_security |
| X6 | Settles against an expense account | — | Professional fees → Management fee | "Settles against must be an asset or liability account" | FL: Expense paid from the bank | setup |
| X7 | Settles against on an asset account | — | set rule on HDFC Current A/c | field not shown; direct request refused | FL: Expense paid from the bank | setup |
| X8 | Generate spanning go-live | ledger on, go-live 1 Apr 2026 | generate 1 Jan – 30 Jun 2026 | refused with the go-live message | FL: Period spanning go-live | legs |
| X9 | Change go-live while on | ledger on | edit go-live | field disabled; direct request refused "Switch the ledger off to change go-live" | FL: Successful switch on | setup |

---

## 2. Legs and figures — Phase 2

> Drill-down and tax rows (H18, H19, E40–E44) are **Phase 3**. E2, E14, E20 and E21 (rows from groups 1 and 3 that need statement figures) also run in the phase 2 `legs` feature.

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H7 | Full Q1 FY27 Balance Sheet | shared setup + "Bank Charges 0.05" (30 Jun) | generate Q1 FY27 | Bank 30.23; Drawdown receivable 5.00; Investments at FV 515.00; liabilities 7.00; capital 543.23; Balance ✓; cash ✓ | GEN: Ledger fund includes derived legs | legs |
| H8 | Expense paid from bank | shared setup | generate | Professional fees 2.00; Bank includes −2.00 | FL: Expense paid from the bank | legs |
| H9 | Expense owed then paid | shared setup | generate | Management fee 4.72; Fee payable 0.00 (4.72 − journal 4.72) | FL: Expense owed | legs |
| H16 | Call and collection | shared setup | generate | Drawdown receivable 5.00; Unit capital +100.00; Bank +95.00 | FL: Partly collected call | legs |
| H17 | Lock with cash difference and reason | no bank charges uploaded (cash ⚠ 0.05) | Ravi locks with "Bank charges awaited from bank" | locked; reason shown on the statement and in frozen copy | GEN: Lock with a cash difference needs a reason | legs |
| H18 | Bank drill-down (Phase 3) | H7 state | Priya clicks Bank 30.23 | 9 legs (opening, collection, purchase, sale, distribution, journal #14, audit fee, bank charges) totalling 30.23; no edit buttons | FL: Bank drill-down | drilldown |
| H19 | Tax summary (Phase 3) | Realised gain tagged LTCG | generate | Income by tax type: LTCG 20.00 | FL: Realised gain tagged LTCG | drilldown |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E15 | Ledger-off fund unchanged | Beta Fund | generate Q1 FY27 with and without the capability | identical "Financial Statement" entries; no cash check row | GEN: Statements-only fund unchanged | legs |
| E16 | Statement before go-live | Alpha ledger on | regenerate Q4 FY26 | computed statements-only | FL: Statement before go-live | legs |
| E17 | Flipped sign | Professional fees flip sign on; Audit Fees uploaded as −2.00 | generate | Professional fees 2.00; Bank −2.00 | FL: Flipped sign | legs |
| E18 | Income settles against bank | Interest 1.20 on 30 Jun | generate | Interest income 1.20; Bank +1.20 | FL: Expense paid from the bank | legs |
| E19 | Entry before go-live ignored | Audit Fees 3.00 dated 15 Mar 2026 | generate Q1 FY27 | not in Professional fees; no Bank leg | FL: Entry dated before go-live | legs |
| E35 | Payment after quarter end | call 20.00 due 25 Jun, paid 3 Jul | generate Q1 FY27 | Drawdown receivable includes 20.00; Bank unchanged by it | FL: Payment in a later quarter | legs |
| E36 | Fees part of capital | call 100.00 incl. fee 4.00, treatment "capital" | generate | Unit capital +100.00 | FL: Fees part of capital | legs |
| E37 | Fees for the manager | same call, treatment "manager" | generate | Unit capital +96.00; Fee payable +4.00 | FL: Fees collected for the manager | legs |
| E38 | Distribution with TDS | shared setup | generate | Distributions −50.00; Bank −48.00; TDS payable 2.00 | FL: Distribution with TDS | legs |
| E39 | Reinvested distribution | payment gross 10.00, reinvested 3.00, tax 0 | generate | Distributions −10.00; Bank −7.00; Unit capital +3.00 | FL: Reinvested distribution | legs |
| E40 | Drill-down paging (Phase 3) | 450 audit-fee entries in Q1 | open Professional fees drill-down | first 200 legs, pager, total shown 450 entries' sum | FL: Bank drill-down | drilldown |
| E41 | Drill-down of a period column (Phase 3) | — | click YTD Professional fees | legs from FY start (= go-live) to 30 Jun | FL: Bank drill-down | drilldown |
| E42 | Untagged income (Phase 3) | Interest income untagged, 1.20 | generate | "Not tagged 1.20" | FL: Untagged account | drilldown |
| E43 | Tax type on an expense refused (Phase 3) | — | set tax type on Professional fees | field not shown; direct request refused | FL: Realised gain tagged LTCG | drilldown |
| E44 | Ledger Excel sheet (Phase 3) | H7 | download Excel | sheets include "Ledger" and "Income by tax type" | FL: Bank drill-down | drilldown |
| E45 | Purchase | shared setup | generate | Investments – cost 480.00 (400 + 120 − 40); Bank −120 leg | FL: Purchase | legs |
| E46 | Exit reverses paper gain once | shared setup | generate | Realised gain 20.00; FV adj 35.00 (30 − 10 + 15); Change in unrealised 5.00 | FL: Exit with an earlier paper gain | legs |
| E47 | Valuation only | no trades; others FMV 380 → 395 | generate | FV adj +15; Change in unrealised 15.00 | FL: Valuation | legs |
| E48 | Cash check skipped | no Cash In Hand on/before 30 Jun | generate | "Skipped — no bank statement balance on or before 30 Jun 2026" | GEN: No bank statement balance | legs |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X17 | Missing rule fails Balance | new account Directors' fees, no rule, entry 0.80 | generate | Balance ✗ with note "Directors' fees: 0.80 has no 'settles against' rule" | FL: Missing rule | legs |
| X18 | Cash difference warns | no bank charges uploaded | generate | cash ⚠ "difference 0.05 — less cash in the bank than CapHive expects"; Lock asks reason; blank reason refused | GEN: Cash difference | legs |

---

## 3. Manual journals — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H10 | Save balanced payment | — | Meera enters Fee payable −4.72, Bank −4.72, 10 Jun | saved as draft; balance line ✓ | MJ: Balanced payment | journals |
| H11 | Submit notifies approvers | H10 | Meera submits | Ravi gets one email + one bell; Kiran (no tag) gets none | MJ: Waiting for approval | journals |
| H12 | Approve | H11 | Ravi approves | "Approved by Ravi"; lines count in Q1 FY27; Meera notified | MJ: Approver approves | journals |
| H13 | Opening balance | ledger off, go-live 1 Apr 2026 | Meera enters opening #12 dated 31 Mar 2026; Ravi approves | approved; setup row ✓ | MJ: Balanced payment | journals |
| H14 | Reverse | #14 approved | Ravi reverses, date 30 Jun | draft Reversal dated 30 Jun with +4.72/+4.72 linked to #14; #14 unchanged | MJ: Reverse a payment | journals |
| H15 | Attachments panel | journal saved | Meera opens it | Attachments panel shown (existing documents flow) | MJ: Attachments panel | journals |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E20 | Draft excluded | draft dated 20 Jun | generate Q1 FY27 | no effect on any figure | MJ: Draft journal excluded | legs |
| E21 | Submitted but not approved excluded | submitted dated 20 Jun | generate | no effect | MJ: Draft journal excluded | legs |
| E22 | Rounding tolerance | lines −4.72 and −4.72000004 lakh (0.4 paisa apart) | save | accepted (difference under one paisa) | MJ: Unbalanced journal | journals |
| E23 | Exactly one paisa off | lines −4.72 and −4.7200001 lakh | save | refused "Lines don't balance: difference ₹0.01" | MJ: Unbalanced journal | journals |
| E24 | Edit after submit | submitted #15 | Meera edits a line | back to draft; Meera is still a preparer | MJ: Preparer cannot approve | journals |
| E25 | Second editor becomes preparer | Kiran edits Meera's draft | Kiran tries to approve | refused (Kiran is a preparer) | MJ: Preparer cannot approve | journals |
| E26 | Reject | submitted #15 | Ravi rejects "Wrong bank account" | draft with reason; Meera notified once | MJ: Rejected | journals |
| E27 | Support as Meera prepares | Sam signed in as Meera saves | Meera approves | refused: Meera recorded as preparer (support acting as her) | MJ: Preparer cannot approve | journals |
| E28 | Journal on go-live eve not opening | payment dated 31 Mar 2026 | save | refused "Only the opening balance can be dated before go-live" | MJ: Wrong date | journals |
| E29 | Approve into a just-unlocked quarter | Q1 FY27 unlocked | Ravi approves a 20 Jun journal | allowed | MJ: Approve into a locked quarter | journals |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X10 | Preparer approves by URL | Meera prepared #14 | POST approve as Meera | refused "You prepared this journal, so someone else must approve it" | MJ: Preparer cannot approve | journals |
| X11 | Approve into locked quarter | Q1 FY27 locked | Ravi approves a 20 Jun journal | refused "Q1 FY27 statements are locked. Unlock them first." | MJ: Approve into a locked quarter | journals |
| X12 | Unbalanced | Fee payable −4.72, Bank −4.42 | save | refused "Lines don't balance: difference 0.30" | MJ: Unbalanced journal | journals |
| X14 | Oversized attachment | journal saved | attach a 12 MB PDF | refused "File can be up to 10 MB" | MJ: Oversized attachment | journals |
| X13 | One line / second opening / P&L line / wrong opening date | (four sub-cases as Scenario Outline rows) | save | "A journal needs at least two lines" · "This fund already has an opening balance" · "An opening balance holds balance-sheet accounts only" · "The opening balance must be dated 31 Mar 2026" | MJ: One line; MJ: Second opening balance; MJ: P&L line in an opening balance; MJ: Wrong date | journals |

---

## 4. Chart builder — Phase 4

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H20 | Template on empty fund | Gamma AIF II | apply Indian AIF | 24 accounts (Other fees collected and Carry payable added 2026-11-12); every system account set; each placed under its heading | COA: Template on an empty fund | chart |
| H21 | Copy from sister fund | Alpha AIF I set up | copy into Alpha AIF II | Alpha AIF II gets accounts, system accounts, rules; no mapping rules or journals | COA: Copy from a sister fund | chart |
| H22 | Create missing system account | gap "Drawdown receivable" | Create account | asset account created under Assets; system account set | COA: Create Drawdown receivable | chart |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E30 | Template skips existing names | Alpha AIF II has "Professional fees" | apply Indian AIF | "21 created, 1 skipped"; existing unchanged | COA: Template on a fund with accounts | chart |
| E31 | Template twice | H20 done | apply again | "0 created, 22 skipped" | COA: Template on a fund with accounts | chart |
| E32 | Existing system account kept | Bank already assigned to "Cash at SVB" | apply template | Bank system account still "Cash at SVB" | COA: Template on a fund with accounts | chart |
| E33 | Unknown template key | — | request template "foo" | refused (not in allowlist) | COA: Template on an empty fund | chart |
| E34 | Name differs only in case/spaces | "professional  fees" exists | apply | skipped as existing | COA: Template on a fund with accounts | chart |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X15 | Copy from fund without update access | Priya-level access on source | copy | source not listed; direct request refused | COA: Copy from a sister fund | chart |
| X16 | Copy from another tenant's fund | Silver Fund I id | copy into Alpha AIF II | refused | COA: Fund of another entity | security/fund_ledger_security |

---

### Found in code review (E49–E57)

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E49 | Go-live fixed after an approved opening | opening approved for 31 Mar 2026 | set go-live 1 Apr 2027 | refused "An approved opening balance is dated 31/03/2026, so go-live stays 01/04/2026" | FL: Successful switch on | setup |
| E50 | System account's type change | Bank system account on HDFC Current A/c | change it to liability | refused "…is the Bank system account…" | FL: Wrong account type | setup |
| E51 | Journal before a locked quarter | Q2 FY27 locked | approve a 20 Jun journal | refused naming 01/07/2026 – 30/09/2026 | MJ: Approve into a locked quarter | journals |
| E52 | Switch off a never-on fund | no ledger row | Switch off | nothing created, nobody notified | FL: Switch off with a locked quarter | setup |
| E53 | Deleted call | call 20 paid 26 Jun, then deleted | preview Q1 | receivable 5, Bank 30.28 | FL: Partly collected call | legs |
| E54 | Go-live-eve entry in drill-down | Interest 1 on 31 Mar 2026 | drill Interest income | 0 lines | FL: Bank drill-down | drilldown |
| E55 | Delete journals with a reversal | #14 and its reversal | delete the fund's journals | no foreign-key error | MJ: Reverse a payment | journals |
| E56 | Look-alike tag | Nina tagged "NotFundAccounting" | submit a journal | Nina not told; Ravi told | MJ: Waiting for approval | journals |
| E58 | Other owners keep today's uploads | a fund document | 12 MB PDF | not refused for size | MJ: Other owners unchanged | journals |
| E59 | Drill-down queries narrowed to the account | Interest 1.20, Bank Charges 0.05 | open Drawdown receivable, then Interest income | 0 `account_entries` queries, then 1 reading only Interest; Excel legs = popup legs for every account | FL: Drill-down queries narrowed | drilldown |
| E57 | Accrual journal size | Management fee 4.72 / Fee payable 4.72 | open the list | ₹4,72,000.00 | MJ: Balanced payment | journals |

## 5. Security — all phases

### Happy path

N/A — the allowed paths are covered in sections 1–4.

### Edge cases

N/A — covered by E1, E2, E25, E27.

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X19 | Read-only user changes a system account | Priya | PATCH system account | refused; no buttons on the pill | FL: Read-only user | security/fund_ledger_security |
| X20 | Mass assignment of status | Meera | PATCH journal with `status=approved, approved_by_id=Ravi` | ignored; journal stays draft | MJ: Preparer cannot approve | security/fund_ledger_security |
| X21 | Other firm's user | Omar | GET Alpha's ledger page, journals, drill-down | each refused | FL: Other firm's user | security/fund_ledger_security |
| X22 | Read-only user on journals | Priya | GET journals; POST new / approve | list visible; writes refused | MJ: Read-only user | security/fund_ledger_security |

## 6. Transactions page — Phase 5

> Added 2026-11-12 after the build, from the approved mock `mocks/day_book.html`: the ledger's statements only ever
> showed one account's side of a transaction (the drill-down popup). The Transactions page lists every transaction with
> **both** sides as Debit / Credit columns (chosen over the journal page's signed amounts). It reads the same
> transactions `FundLedgerLegs` builds for the drill-down and the Excel sheet — one place defines each recipe's lines, so
> the three can't disagree. Read only; nothing stored. Figures below are the shared setup's Q1 FY27 (₹ lakh).

```mermaid
flowchart LR
  R[CapHive records<br/>calls · payments · distributions · trades] --> T[FundLedgerLegs<br/>transactions, every line]
  E[Mapped account entries<br/>+ settles-against mirror] --> T
  J[Approved journals] --> T
  T --> P[Drill-down popup<br/>one account's lines + other side]
  T --> X[Excel Ledger sheet]
  T --> D[Transactions page<br/>Debit / Credit per transaction]
  V[Holding values D13] --> D
```

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H23 | Every transaction with both sides | shared setup, Q1 FY27 records | Meera opens Transactions from the Ledger tab, 31 Mar – 30 Jun 2026 | 11 transactions (opening, call, collection, purchase, sale, distribution, journal, three entries, valuation); e.g. Distribution: Dr Distributions 50 / Cr Bank 48 (paid, net), Cr TDS payable 2; totals 921.44 = 921.44, Balanced; cards 11 · 6 records · 3 entries · 2 journals | — (added after the build) | day_book |
| H24 | One account's ledger | H23 | filter Account = Bank | 7 rows; running balance 50 → 145 → 25 → 85 → 37 → 32.28 → 30.28 = the Balance Sheet figure (as E53); collection's other side "Drawdown receivable" | — | day_book |
| H25 | Drill-down names the other side | statements generated for Q1 FY27 | open the Bank figure's drill-down | each line names its other side (sale: "Investments – cost, Realised gain on investments"; audit fee: "Professional fees"); Both sides opens that one transaction | — | day_book |
| H26 | Import journals from Excel | ledger set up | Meera uploads 4 rows: J-1 (Payables Dr 2,00,000 / Bank Cr 2,00,000) and J-2 (TDS payable Dr / Bank Cr) | 2 journals **Waiting for approval**, lines in natural sign (Payables −2, Bank −2); Results file "Success" per row; Ravi (approver, FundAccounting) gets **one** alert "2 journals imported by Meera Golden for Alpha AIF I are waiting for your approval"; Kiran (no tag) none | — | journal_import |
| H27 | Uploader can't approve | H26 | Meera approves J-1; then Ravi | Meera refused "You prepared this journal, so someone else must approve it"; Ravi → Approved | — | journal_import |
| H28 | Ledger tab help | — | open the Ledger tab | **How CapHive fills your accounts**: the fixed recipes in the fund's own account names (e.g. "An investor pays the call: Drawdown receivable → HDFC Current A/c 0123") and what is yours; **Rename** beside **Change**; the system account form says "Currently: … · Rename it" | — | journal_import |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E60 | A sale's three lines | PortCo B sale 60, cost 40 | open Q1 FY27 | Dr Bank 60 / Cr Investments – cost 40, Cr Realised gain 20 | — | day_book |
| E61 | Source and search | H23 | Source = Distributions; then CapHive records; then search "portco" | 1, then 6, then 2 transactions; the stats cards still count every source (11 · 6 · 3 · 2) | — | day_book |
| E62 | Dates before go-live, bad filters | — | From 1 Jan 2025; Source "bogus"; From "not-a-date" | starts on the go-live eve 31 Mar 2026 (the opening balance); unknown values are ignored, never an error | — | day_book |
| E63 | Entry with no other side | rule Cash · Bank Interest → Bank (no settles-against), entry 1 on 30 Jun | open Q1 FY27 | that entry shows "One side only"; debits 922.44, credits 921.44, footer "Differ by" | — | day_book |
| E64 | One transaction | Bank's ledger | Both sides on the distribution row | only that transaction, with its three lines | — | day_book |
| E65 | Valuation change | holdings 30 at 31 Mar, 35 at 30 Jun | open Q1 FY27; then 31 Mar – 31 Mar | one transaction Dr Fair value adjustment 5 / Cr Change in unrealised gain 5 on 30 Jun; none when the range ends on the go-live eve | — | day_book |
| E66 | Ledger off | ledger not on | open Transactions | "The ledger is off for this fund"; no Transactions button on the Ledger tab | — | day_book |
| E67 | Download Excel | H23 | click Download Excel | "Your Excel download is being prepared…"; a background job (never the web request) saves the file as a Document and sends the "ready" alert with a 24-hour link and an email copy; sheet "Transactions": one row per line, a blank row between transactions, Total "11 transactions" with 921.44 = 921.44 | — | day_book |
| E68 | Download one account's ledger | H24 (Account = Bank) | click Download Excel | sheet "Account ledger": balance before, 7 rows with their running balance, closing 30.28 | — | day_book |
| E69 | No download while the ledger is off | ledger not on | POST download directly | "The ledger is off for this fund, so there are no transactions to download."; no file | — | day_book |
| E70 | Filtered account ledger keeps true balances | Bank's ledger | Source = Trades | 2 rows showing Bank after each (25, 85), not a balance of the trades alone; closing still 30.28 | — | day_book |
| E71 | Whole journal or nothing | J-2 credits 1,99,999.70 against 2,00,000 | upload | J-2 not saved; both its rows "Journal J-2 not imported: Lines don't balance…"; J-1 imported | — | journal_import |
| E72 | Rows of one journal disagree | J-3 rows dated 15 and 16 Jul | upload | "its rows have different dates" (same for kind and description) | — | journal_import |
| E73 | Account names | "payables", "hdfc current  a/c 0123"; and "HDFC bank" | upload | names match ignoring capitals and spaces; "account 'HDFC bank' isn't one of this fund's accounts" | — | journal_import |
| E74 | Debit and Credit on one line | Payables Dr and Cr 2,00,000 | upload | "each line needs an amount in Debit or in Credit, not both" | — | journal_import |
| E75 | Same file twice | J-1 imported | upload it again | "This Journal Ref was already imported (journal #…)"; still one J-1 (unique per fund) | — | journal_import |
| E76 | Opening balance from Excel | no opening yet | 4-line opening dated 31 Mar 2026 | imported, waiting for approval, under the form's opening rules | — | journal_import |
| E77 | Import screens | Meera may upload files | Import from Excel on the journals list | standard upload page "Upload : FundLedgerJournal" with "How the journal import works" and the sample file; the list filtered to the upload, each journal "Imported · J-…" | — | journal_import |
| E78 | Unknown upload in the journals filter | a typed journal | open the journals list for upload 999999 | no journals (never the typed ones, whose upload is empty) | — | journal_import |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X23 | Other firm's user | Omar | GET Alpha's Transactions page | refused | — | security/fund_ledger_security |
| X24 | No Fund ledger permission | Golden Capital without the permission | Meera GETs the page | refused; read-only Priya (permission on) can open it | — | security/fund_ledger_security |
| X25 | Download by another firm's user | Omar | POST download; and the job run for Omar | the request is refused; the job checks access again when it runs and makes no file | — | security/fund_ledger_security |
| X26 | Read-only user's upload | Priya (read access) | upload | nothing created; every row "You can't create manual journals for this fund" (checked when the job runs) | — | journal_import |
| X27 | Delete an upload's data | J-1 approved, J-2 waiting | Delete Imported Data | J-2 removed; J-1 stays Approved (an approved journal is final — only a reversal undoes it) | — | journal_import |

---

## 7. Splits and event checks — Phase 6

> Added 2026-11-12 from `docs/modules/accounting/fund_ledger_event_mapping.md` (the event-by-event review of every
> recipe against the production copy) and the user's acceptance of its recommendations (Q1 carry → a payable, Q2 Other
> Fees → passed through by default, Q3 → warnings, Lock asks for a reason). Two fixes to the recipes (G1 Other Fees, G2
> stock conversions), **splits** (`fund_ledger_splits`: part of a recipe line to an account the fund picks — by a fee's
> name, a number custom field or a choice custom field's value), and ledger warnings on the statements. The Ledger tab
> shows every event and its lines in the fund's own account names ("How each event is recorded"), with the splits under
> the lines they split. No existing model changes: fee amounts are read from the fee audit CapHive already keeps on
> each remittance and payment. Figures are the shared setup's Q1 FY27 (₹ lakh).

```mermaid
flowchart LR
  R[Recipe line<br/>e.g. distribution deductions → Fee payable 1] --> S{Split?}
  S -->|fee / number field / choice| C[Carve: line −x,<br/>split's account +x, same Dr/Cr side]
  S -->|none| K[Line unchanged]
  C --> B[Balances FundLedgerLegDeriver]
  C --> T[Transactions FundLedgerLegs]
  W[FundLedgerWarnings] --> L[Lock asks for a reason]
```

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H30 | Expense fee split to Carry payable | Q1 FY27; payment 5 Jun gross 10, net 9, Expense fee "Carry Paid in distribution" 1 | split *Distribution — Other deductions* by that fee to Carry payable | Carry payable 1, Management fee payable 0, Bank 21.28; the distribution's lines: Distributions −10, Bank −9, Carry payable 1; balanced; no unexplained-deductions warning | — (added after the build) | splits |
| H31 | Other Fee split to income | Other fees collected set; Drawdown 3 Other Fees "Default Interest" 0.5, paid | split *Capital call — Other Fees* by that fee to Interest income | Interest income 0.5, Other fees collected 0, Drawdown receivable 5; balanced | — | splits |
| H32 | Split by a number custom field | payment gross 10, net 9.8, custom field `tds` "20,000", no Tax fee | preview; then split *Other deductions* by amount `tds` to TDS payable | before: Management fee payable 0.2 and warning "₹20,000.00 deducted from distributions … isn't explained"; after: TDS payable 2.2, Management fee payable 0, no warning | — | splits |
| H33 | Split by a choice custom field | capital account "Return of capital"; payment gross 10 with `distribution_type` = "Return of capital" | split *Distribution — Gross* by `distribution_type` = "return of capital" (any case) | Return of capital −10, Distributions to unitholders −50 (unchanged from Q1); balanced | — | splits |
| H34 | Lock with a ledger warning (Q3) | H32's payment, no bank statement balance, statements generated | lock with no reason; then with one | refused "Give a reason (10–500 characters) for locking with these ledger warnings."; then locked with the reason kept in the frozen copy | — | splits |
| H35 | How each event is recorded | Carry payable exists | open the Ledger tab; Add split on *Other deductions*, fee "Carry Paid in distribution" → Carry payable | the Distribution event lists Management fee payable and TDS payable u/s 194LBB (the fund's names); "Stock conversion" under *Not recorded*; the split listed under its line | — | splits |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E79 | Other Fees on a call (G1) | Other fees collected set; Drawdown 3 (100, paid 95) also charged Other Fees 0.5, paid with the call | preview Q1 | Drawdown receivable 5 (not 4.5), Other fees collected 0.5, Bank 30.78; balanced | — | splits |
| E80 | Stock conversion is not a purchase (G2) | PortCo A's purchase (120, 2 May) converted on 1 Jun: new row 200 shares, cost 120, dated 2 May | preview Q1 | Bank 30.28 (unchanged); one "Purchase — PortCo A" transaction | — | splits |
| E81 | Other fees collected needed only with Other Fees | Q1 FY27 | gap list; then Drawdown 3 charges Other Fees | not named; then named | — | splits |
| E82 | A split bigger than its line | payment's deductions 0.2; `tds` = "5,00,000" split to TDS payable | preview | TDS payable 2.2 (takes only 0.2), Management fee payable 0; warning "₹4,80,000.00 from splits didn't fit"; balanced | — | splits |
| E83 | Negative deductions | payment gross 10, net 10.5 (deductions −0.5), `tds` "10,000" split | preview | no split applied (TDS payable 2); warning "1 distribution payment paid more than gross after tax" | — | splits |
| E84 | Deductions no fee or split explains | H32 before the split | preview | warning *Distribution deductions* naming the amount and Management fee payable (H32) | — | splits |
| E85 | Portfolio income received | PortCo A dividend 1.5 on 20 Jun (portfolio cashflow, Actual) | preview | informational warning "1 portfolio income receipt (₹1,50,000.00)…" (Lock doesn't ask for a reason) | — | splits |
| E91 | Holding bought, not valued yet | PortCo A bought 2 May (120), first valued 30 Jun; preview 1 Apr – 31 May | preview | no error: PortCo A at cost, adding no paper gain (FV adjustment 20 = opening 30 − the 10 paper gain of the shares sold 20 May); informational warning *Holdings at cost* "PortCo A (Equity) has no valuation on or before 31/05/2026…" (Lock doesn't ask for a reason). Before: "No valuation found for PortCo A, Equity prior to …" broke the preview, statements run and Transactions page | — | splits |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X28 | Read-only user adds a split | Priya (read access) | direct POST to create a split | refused; no split saved | — | splits |

---

## 8. CFO review — Phase 7

> Added 2026-11-12 from `docs/modules/accounting/fund_ledger_cfo_review.md` (items A1, A3, C1, C2, D1 — the pilot
> minimum plus the two cheapest). The user: "The screens from this feature are not used by anyone, so changes if it
> makes sense are welcome" and "Important to get this feature right". No new tables: the support file is a Document of
> the statement set; the trial balance reads the set's figures and the Transactions page's lines.

```mermaid
flowchart LR
  Q1[Q1 locked<br/>frozen figures] -->|E86 / E87 continuity| Q2[Q2 opening]
  Q1 -->|E89 at lock| S[Ledger support as locked<br/>Excel: statements · checks · TB · ledger · transactions]
  S -->|E90| P[Statement page button<br/>drill-down note when drifted]
  F[Statement figures] --> TB[H36 Trial balance<br/>opening · Dr · Cr · closing · not itemised]
  J[Journal form] -->|H37 Debit / Credit| N[natural sign stored]
```

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H36 | Trial balance | Q1 FY27 generated | read the trial balance (statements Excel → **Trial balance**) | Bank: opening Dr 50, debits 155, credits 174.72, closing Dr 30.28; Unit capital: opening Cr 450, credits 100, closing Cr 550; nothing not itemised; opening, period and closing totals each Dr = Cr | — (added after the build) | cfo_review |
| H37 | Debit / Credit on the journal form | — | post: Management fee payable Debit 4,72,000; Bank Debit 100 and Credit 4,72,100 | stored −4.72 and −4.72 (natural sign; a line with both is netted); the journal page shows Debit / Credit columns and totals; the JS form says "Balanced: debits 472,000.00 = credits 472,000.00" (H10) | — | cfo_review, journals |
| H38 | Accounts tab points to how CapHive records events | the ledger is on | open the Accounts tab (once Mapping); click **How CapHive records events** in the note at its top | the note, above the toolbar on both Accounts views, says "Mapping rules are for uploaded entries only" (calls, payments, distributions, purchases, sales and valuations need no rule; approved journal vouchers go straight to their accounts); the button opens Accounts → How CapHive records events | — (added after the build; mock `mocks/mapping_posting_rules_pointer.html`, then fund-ledger-simplify) | setup |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E86 | Continuity breaks | Q1 locked (Bank 30.28, receivable 5); then the April collection corrected 95 → 90 | generate Q2 | check **Continuity** failed: "HDFC Current A/c 0123: opening ₹25,28,000.00, but 01/04/2026 – 30/06/2026 was locked with closing ₹30,28,000.00; Drawdown receivable: opening ₹10,00,000.00 …"; Lock refused "Checks must pass before locking: Continuity failed." | — | cfo_review |
| E87 | Continuity passes / skipped | Q1 generated (no locked set before) → skipped; Q1 locked, nothing changed | generate Q2 | passed ("Openings agree with … locked") | — | cfo_review |
| E88 | Not itemised | an account fed by an uploaded running-total entry | trial balance | its row's **Not itemised** column holds the difference, so the row still reconciles to the statements (FundLedgerTrialBalance) | — | (unit of H36) |
| E89 | Support filed at lock | Q1 generated | lock with a reason | a Document "Ledger support as locked — Alpha AIF I — 01/04/2026 – 30/06/2026 (locked …)" owned by the set, in the firm's private **Ledger support** folder (no access rights); sheets: the statements, Checks (with the lock reason — D1), Trial balance, Ledger, Income by tax type, Transactions (every transaction since go-live); the PDF prints the reason too | — | cfo_review |
| E90 | Support on the page; drifted drill-down | E89, then the April collection corrected | open the locked set; click Bank | **Ledger support as locked** button; the drill-down says its lines are worked out from today's records and links the support | — | cfo_review |
| E92 | No posting rules note with the ledger off | the ledger is off | open the Accounts tab | the Accounts tab has no posting rules note: uploads are the only source of figures | — (added after the build) | setup |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X29 | Another firm's user fetches the support | Omar (Silver Partners) | direct GET of the support link | refused (the set isn't found in his firm) | — | cfo_review |

---


## 9. Simplified screens — fund-ledger-simplify

The ledger screens reworked around what people do (openspec/changes/fund-ledger-simplify; mocks
`mocks/simplify/`): Close the period · Statements · Journal vouchers · Accounts, with ⚙ Setup. Rows here cover the
behaviour the rework added; the earlier rows above keep their meaning on the new screens.

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H39 | Journals list opens on your own work | Meera's payment JV submitted; another of hers in draft | Ravi (Approver role) opens the list; Meera opens it | Ravi lands on **Needs my approval** listing the submitted JV only; Meera on **My drafts** listing her draft only | — (fund-ledger-simplify K7) | journals |
| H40 | Bank reconciliation itemises what the bank doesn't show yet | Q1 FY27 records; the bank statement balance uploaded is 37 on 31 May | generate Q1; open Close the period | step 3: balance as per books ₹30,28,000.00, Add: payment not yet in the bank statement · 10/06/2026 ₹4,72,000.00 and · 30/06/2026 ₹2,00,000.00, balance as per bank ₹37,00,000.00, no unexplained row; Lock asks "Why does the bank differ?" | — (fund-ledger-simplify K2) | close_period |
| H41 | A difference no line explains | Q1 FY27 records (bank statement 30.23 on 30 Jun) | generate Q1; open Close the period | step 3 has the row "Less: not explained by any line" ₹5,000.00; Lock asks for a reason | — (K2) | close_period |
| H42 | How a transaction was worked out | Drawdown 3 charged Other Fees "Default Interest" 0.5; the split "call_other_fees" by fee "Default Interest" → Interest income | open "How was this worked out?" on the call's transaction (All transactions) | 1 the record: the amount called and Other Fees by name (Default Interest ₹50,000.00); 2 the date; 3 the fixed recipe; 4 your accounts (job → account); 5 your adjustments: Default Interest → Interest income; each line says why it's there (Drawdown receivable "up by the amount called, and Other Fees"; Interest income "your adjustment moves it here") | — (option B, Layer 1 + 2) | day_book |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E93 | Receipt and Contra from Excel | the journal import | import a Receipt journal and a Transfer journal | 0 failed rows; the journals keep the types receipt and contra (Transfer is the US site's word for Contra) | — (D5) | journal_import |
| E94 | Lock reason only when needed | Q1 FY27; the bank statement agrees (30.28 on 30 Jun) | generate Q1; open Close the period | step 3 Agrees; no reason box; Lock opens the action-summary popup | — (K1) | close_period |
| E95 | Old Ledger tab address while off | the ledger is off | open Close the period (the old Ledger tab's address) | ⚙ Setup opens: Layouts, Statement settings, and the ledger "Off" | — (K9) | setup |
| E96 | Old wizard step links | six-step links in old emails and bookmarks | open ?step=system_accounts / offsets / start_date | the wizard opens on bank / bank / opening (the question that now asks it) | — (K9 / D2) | setup_wizard |
| E97 | The call page breaks Other Fees down by name | Drawdown 3 charged Other Fees "Default Interest" 0.5 | open the capital call | Financials → Other Fees ₹50,000.00, and under it "Default Interest (1 investor) ₹50,000.00", added up from the remittances' fee lines (CapitalCallFeesHelper) | — (fund-ledger-simplify, option A) | splits |
| E98 | Declared but not yet paid | Q1 FY27; bank agrees (30.28 on 30 Jun); a distribution of 6 approved 20 Jun, its payment completed 5 Jul | generate Q1; open Close the period | step 1 stays done (one line) and adds "₹6,00,000.00 declared, not yet paid: Distribution 2026-06-20" (linked; tooltip "Declared but not yet paid: ₹6,00,000.00 across 1 payment (…) — not in these figures; they count on their payment dates"); Lock asks for no reason — a reminder only (FundLedgerClose#declared_unpaid) | — (fund-ledger-simplify) | close_period |
| E99 | The valuation change, holding by holding | Q1 FY27 with real valuations: Others 360 at cost 360 valued 1.05 (31 Mar); PortCo B 50 at cost 40 valued 1.04 (31 Mar), all sold 20 May; PortCo A bought 2 May 100 for 120, valued 1.37 (30 Jun) | All transactions → the valuation change → How was this worked out? | one row per holding: Others 18 → 18; PortCo B 12 → *not held* (sold: that paper gain moved to realised gain); PortCo A *not held* → 17; total = Fair value adjustment 30 → 35, change 5 = the transaction's line (fl_explain_valuation, the ledger's as-of logic) | — (fund-ledger-simplify) | day_book |
| E100 | An uploaded entry links to the entries it sums | Q1 FY27 + Audit Fees 1 (cumulative blank) and 5 (cumulative) on 30 Jun, 7 on 31 May | All transactions → "Entry: Non Deal Expense · Audit Fees" → How was this worked out? → the record's link | the Account Entries list, searched for that type, name and date, fund-level, cumulative false or blank: 2 entries, 3 — the line; the entry's name in the record opens the same search (one ledger transaction is a sum of entries, so there is no single entry to open; fl_explain_entry_search_path) | — (fund-ledger-simplify) | day_book |
| E101 | A one-entry line links to the entry itself | Q1 FY27: Fees · Management Fee 4 on 30 Jun (one entry) | All transactions → "Entry: Fees · Management Fee" → How was this worked out? | the record's *Uploaded entry* name opens that account entry's own page; the button says "View 1 entry"; on the Transactions page (and in an account's lines) the card's label opens the Account Entries search in a new window | — (fund-ledger-simplify) | day_book |

## Coverage

> **Changed during the build:** X14's 10 MB limit is an owner-defined limit on `Document` (opt-in: only owners that
> define `max_document_size` are capped; E58 proves a fund's documents are unchanged). The demo-data rake task
> (task 4.4a) is covered by `features/funds/fund_ledger/demo_seed.feature` (two scenarios, no H/E/X ID: tooling).

| Spec | Scenarios | Covered by |
|---|---|---|
| FL | 34 | every FL scenario appears in at least one row above |
| MJ | 16 | every MJ scenario appears (X13 covers four) |
| COA | 5 | H20–H22, E30, X16 |
| GEN | 9 | "Lines written as account entries", "Stale balance", "Account with no entries" stay covered by the existing `features/funds/financial_statements/*.feature` scenarios (unchanged behaviour); the six new ones by H7, H17, E15, E48, X18 and E15 (no cash check row) |

| Group | H | E | X | Total |
|---|---|---|---|---|
| 1 Availability, mode, switch-on | 6 | 14 | 9 | 29 |
| 2 Legs and figures | 7 | 19 | 2 | 28 |
| 3 Manual journals | 6 | 10 | 5 | 21 |
| 4 Chart builder | 3 | 5 | 2 | 10 |
| 5 Security | 0 | 0 | 4 | 4 |
| Found in review | 0 | 11 | 0 | 11 |
| 6 Transactions page, journal import, help | 6 | 19 | 5 | 30 |
| 7 Splits and event checks | 6 | 8 | 1 | 15 |
| 8 CFO review | 3 | 6 | 1 | 10 |
| 9 Simplified screens | 4 | 7 | 0 | 11 |
| **Total** | **41** | **99** | **29** | **169** |
