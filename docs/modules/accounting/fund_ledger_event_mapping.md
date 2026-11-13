# Fund Ledger — how every CapHive event becomes ledger entries

How the derived fund ledger turns each CapHive record (capital calls, payments, distributions, trades, valuations,
journals, uploaded account entries) into the two or more sides of a transaction; which parts of each record it reads and
which it ignores; the gaps found in the production data copy; and how custom fields could feed finer-grained entries in
future.

- **Code:** `app/packs/funds/financial_statements/services/ledger/fund_ledger_leg_deriver.rb` (the recipes),
  `fund_ledger_mirror.rb` (settles-against), `fund_ledger_legs.rb` (the transactions the screens show).
- **Design:** `openspec/changes/fund-ledger-derived/` (business-rules.md has the worked examples H/E/X named below).
- **Hands-on:** [fund_ledger_local_walkthrough.md](fund_ledger_local_walkthrough.md).
- **How it runs (no callbacks, no jobs on save; SQL on read):** [fund_ledger_technical_mechanism.md](fund_ledger_technical_mechanism.md).
- **Data:** the counts in sections 5 and 6 come from the production copy (`mysql-restored`, port 33066,
  read-only, 2026-11-12). Funds and clients are not named; only counts are given. The ledger is not live there yet
  (its tables don't exist in the copy), so the gaps are what *would* happen when a fund switches it on.

## Status (2026-11-12) — built

The recommended order (section 8) is built; see `openspec/changes/fund-ledger-derived/business-rules.md` section 7
(H30–H35, E79–E85, X28) and `features/funds/fund_ledger/splits.feature`.

| Gap / option | Status | Where the user sees it |
|---|---|---|
| G1 Other Fees | **Fixed**: Drawdown receivable +Other Fees · new system account **Other fees collected** +Other Fees; needed at switch-on only when a call charged Other Fees | Ledger tab → System accounts (row and tooltip); How each event is recorded → Capital call; system account form's "What CapHive writes" |
| G2 Stock conversions | **Fixed**: the converted row is not a purchase | How each event is recorded → *Not recorded by the ledger* |
| Options A + B + C | **Built as one rule, a split** (`fund_ledger_splits`): part of a recipe line → an account, by a fee's name (A), a number custom field (B) or a choice field's value (C). No new fee table: fee amounts come from the fee audit CapHive already keeps; no existing model changed | Ledger tab → **How each event is recorded** → **Add split** under the line; split form (help card with a worked example in the fund's currency, the firm's custom fields listed) |
| G3 / G4 / G7 checks | **Built** as statement warnings: *Distribution deductions*, *Negative distribution deductions*, *Splits that didn't fit*, *Portfolio income* | Statements → Checks panel → Warnings (tooltip each); **How checks work** popup; Lock popup |
| G8 Asset / liability entries | **Not built** (known gap): settles against is only for income and expense accounts, so TDS receivable, liquid funds, prepaid expenses and deposits need a manual journal per entry; fix proposed in CFO review B1 | Ledger tab → Switch on (conflict); Statements → Balance check; Journals |
| Q3 Lock | **Built**: Lock asks for a reason with any ledger warning (not for *Portfolio income*), as for a cash difference | Lock popup lists each warning and asks "Why lock with these warnings?" |
| Q1 / Q2 defaults | Templates now include **Other fees collected** (system account) and, in the Indian AIF template, **Carry payable** | Ledger tab → Apply template |

## Table of contents

1. [Key concepts](#1-key-concepts)
2. [The big picture](#2-the-big-picture)
3. [Every event at a glance](#3-every-event-at-a-glance)
4. [Event by event, with worked examples](#4-event-by-event-with-worked-examples)
5. [Gaps: where a fixed rule gets it wrong](#5-gaps-where-a-fixed-rule-gets-it-wrong)
6. [Custom fields today: how funds add them, and what is in the data](#6-custom-fields-today)
7. [Future: mapping custom fields and fees to granular ledger entries](#7-future-granular-ledger-entries)
8. [Recommended order and open questions](#8-recommended-order-and-open-questions)

---

## 1. Key concepts

Read the rows in order: each builds on the one before. Every row gives the idea in plain words, an everyday comparison,
a worked example on **Alpha AIF I** (the fund in the deck `docs/presentations/fund_ledger/`, amounts in ₹ lakh
unless shown in ₹), and what goes wrong without it.

| Term | The idea, in plain words | Everyday comparison | Worked example | Why it matters / what goes wrong without it |
|---|---|---|---|---|
| **Two sides of every event** | Money never appears from nowhere. Every event changes **at least two accounts by the same amount**: if one goes up, another goes down, or two go up on opposite sides of the equation (see *Balances*). | Moving ₹500 from your wallet to a savings jar: wallet −500, jar +500. You are no richer; the money only moved. | 15 Apr: investors pay 95 of the call.<br>• Bank **+95** (cash in)<br>• Drawdown receivable **−95** (they owe 95 less) | If only Bank +95 were recorded, the fund would look 95 richer than it is, and the books would no longer balance. |
| **Account** | A named box holding a running total of one kind of thing the fund **owns**, **owes**, holds **for investors**, **earns** or **spends**. The fund's list of boxes (its chart of accounts) is in Financial Statements → Mapping. | The labelled envelopes of a household budget: *Rent*, *Groceries*, *Savings*. | Alpha's *Bank* box holds 50 on 31 Mar and 30.23 on 30 Jun.<br>• Its *Audit fees* box holds 2 for the quarter. | A Balance Sheet or P&L is just these boxes' totals, arranged in order. |
| **System account** | One of the 11 boxes the ledger **fills by itself** from CapHive events. The fund says once which of its own boxes plays each part:<br>• Bank · Drawdown receivable · Investments at cost · FV adjustment<br>• Contributions · Distributions<br>• Realised gain · Change in unrealised gain<br>• TDS payable · Fee payable · Other fees collected | Telling your banking app which account is your *salary account*. From then on salary credits land there without anyone asking each month. | Alpha says its *Bank* is **HDFC Current A/c 0123**. When investors pay 95, the collections rule puts +95 into that box automatically. | Without the choice, the rules don't know where to write. **Switch on** stays disabled until every part the fund needs has a box. |
| **Ordinary account** | Any other box: expenses (audit, legal), income (bank interest), other payables. **No CapHive event fills it.** It gets its figures from:<br>• **uploaded lines** (account entries), through mapping rules<br>• **manual journals** | Envelopes you fill by hand from receipts, unlike your salary account, which fills itself. | *Audit fees* is filled by the uploaded line **"Audit fee, 2, 30 Jun"**.<br>• Its other side comes from *Settles against* (below). | Tells you which figures are automatic (system accounts) and which depend on someone uploading or typing them. If the audit fee is never uploaded, *Audit fees* stays 0. |
| **Recipe** | A **fixed rule in code** for one kind of CapHive event: which numbers to read from the record, and which boxes to change by how much. There are six: calls, collections, distributions, trades, holdings (valuations) and journals.<br>• Recipes run **whenever figures are needed**; nothing they produce is saved. | A spreadsheet formula such as `=SUM(B2:B9)`. It reads cells and shows the answer whenever you look; nobody types the answer in. | The distribution recipe on the 25 May payout (gross 50, tax 2, paid 48):<br>• Distributions **−50**<br>• Bank **−48**<br>• TDS payable **+2** | The same event is always booked the same way, nobody re-types events, and the ledger can't fall out of step with the records.<br>• **Limit:** a recipe reads only fixed totals, so detail inside them (e.g. carry inside the deductions) needs a *Split*. |
| **Leg** | **One line of a transaction**: an amount on one box. A transaction has two or more legs, and together they always balance. | A bank transfer shows up twice: as money out on the sender's statement and money in on the receiver's. Each showing is a leg. | The 25 May payout has **3 legs**: Distributions −50, Bank −48, TDS payable +2.<br>• Clicking *Bank* on the statement lists Bank's legs: +50 opening, +95, −120, +60, **−48**, −4.72, −2, −0.05 = **30.23** | Every figure on a statement can be traced back to the legs that made it, down to the record each came from. |
| **Natural sign** | Each box shows a **positive** number when it holds **more of its own kind of thing**:<br>• more cash: *Bank* positive<br>• more owed: *TDS payable* positive<br>• more cost: *Audit fees* positive<br>• Debit or credit is worked out from the box's type only when a screen needs it. | A list titled *Loans* shows ₹5,000 owed as **5,000**, not −5,000. You know it is a debt because of the list it is in. | The payout:<br>• Bank **−48** (less cash)<br>• TDS payable **+2** (more owed)<br>• Distributions **−50** (investors' share paid back)<br>• As debits and credits: Distributions **debit** 50 = Bank **credit** 48 + TDS payable **credit** 2 | Every rule is written as simple additions, and one fixed rule turns any line into a debit or a credit. That means no sign mistakes from rule to rule. |
| **Balances (the equation)** | **What the fund owns = what it owes + what belongs to investors.** Because every event moves both sides by the same amount, this stays true after every event. | A house worth 80 = home loan 50 + your share 30. Pay 10 of the loan from the house fund: you own 70 = owe 40 + your share 30. Still equal. | 31 Mar: **480 = 5 + 475**.<br>• The payout: owns −48 (cash), owes +2 (tax), investors' share −50, so −48 = +2 − 50 ✓<br>• 30 Jun: **550.23 = 7 + 543.23** | If the two sides differ, something is missing or counted twice. The **Balance** check on every statement tests exactly this. |
| **Settles against** | An uploaded line says **what** money was for ("Audit fee, 2"), but not **where it went**: did it leave the bank, or is it still owed?<br>• *Settles against* is the fund's standing answer, set **once per income or expense account**: "paid from **Bank**" or "owed until paid, in **Fee payable** (or another payable)"<br>• Every uploaded line on that account then gets its missing second leg automatically. | An expense notebook says "Dinner ₹2,000". Your bank balance or your credit-card bill must also change, but the note doesn't say which. If dinners always go on the card, you decide once (*dinners → credit card*), and every dinner note also adds ₹2,000 to what you owe the card. | **Paid at once.** *Audit fees* settles against **Bank**:<br>• uploaded Audit fees **+2**, plus the added Bank **−2**<br>• Owns −2 = investors' share −2 (less profit) ✓<br><br>**Billed now, paid later.** *Management fee* settles against **Fee payable**:<br>• 10 Jun bill: Management fee **+4.72**, plus the added Fee payable **+4.72** (owed to the manager; bank unchanged)<br>• 10 Jun payment, journal #7: Fee payable **−4.72** · Bank **−4.72**, so nothing is owed any more<br><br>**Income** works the same way: Interest income +1.2 settling against Bank gives Bank **+1.2**. | **What if an account has no rule?**<br>• **Before switch-on it can't happen.** *Switch on* stays disabled with "Set 'settles against' on Legal fees" until every income and expense account has one.<br>• **Afterwards** (say a new *Legal fees* account gets an uploaded 3 L bill and nobody sets the rule): only Legal fees **+3** is recorded. Profit falls by 3 but no other box moves, so the sides are 3 apart. The **Balance** check fails with the note *"Legal fees: ₹3,00,000 has no 'settles against' rule"*, and **Lock stays disabled**.<br>• **The fix:** set the rule (e.g. Bank) and Regenerate. Because the ledger is worked out, not saved, every past bill on that account gets its second leg at once, with nothing to repost.<br>• An account with no rule and a 0 balance fails nothing.<br><br>**Related cases:**<br>• An entry with **no mapping rule at all** goes to the *Unmapped* list, not to any account. Lock stays disabled until it is mapped or excluded.<br>• An entry for an **asset or liability** (e.g. TDS receivable, a prepaid expense) can't use settles against, which is only for income and expense accounts. Today it needs a manual journal ([CFO review B1](fund_ledger_cfo_review.md) proposes allowing it).<br><br>**How to choose:**<br>• **Bank** if lines are uploaded only once paid<br>• **a payable** if bills are uploaded when they arrive and paid later by a journal<br>• **Never both**, or the bank is reduced twice<br><br>Set on the Ledger tab → account form (`FundLedgerMirror`). |
| **Call fee** | An amount added to each investor's share of a capital call. Its type decides where it goes:<br>• **Fees Part Of Capital**: inside the call amount (`capital_fee`)<br>• **Investment Amount**: inside the call amount (`investment_amount`)<br>• **Other Fees**: charged **on top** of the call (`other_fee`) | A concert ticket: the price may *include* a booking fee, or a convenience fee may be *added on top* at checkout. | One investor's call of ₹1,00,000, plus *Management Fees* ₹4,000 (Fees Part Of Capital) and *Stamp Duty Expenses* ₹50 (Other Fees). The investor owes **₹1,04,050**:<br>• Drawdown receivable **+1,04,050**<br>• Contributions **+1,04,000**<br>• Other fees collected **+50**<br>• If the fund's drawdown fees are *collected for the manager*: Contributions **+1,00,000** and Fee payable **+4,000** instead | The type decides whether the fee is investors' capital, owed to the manager, or held to pay onward (stamp duty to the government). |
| **Distribution fee** | An amount added to or taken from each investor's distribution payment, picked up from account entries. Six types:<br>• **Income**, **FV For Redemption**: raise gross and net<br>• **Tax**, **Expense**: lower net, not gross<br>• **Reinvestment**: lowers net; the money stays in the fund as capital<br>• **Display Only**: shown, no effect | A payslip: gross pay, minus tax deducted at source and other deductions, equals take-home pay. | Gross **10 L**; Tax **0.3 L**; Expense fees *Carry Paid in distribution* **0.5 L** and *Fund admin charge* **0.05 L**; net paid **9.15 L**:<br>• Distributions **−10**<br>• Bank **−9.15**<br>• TDS payable **+0.3**<br>• Fee payable **+0.55** (all the Expense fees together) | The ledger reads only the totals: tax goes to TDS payable, every other deduction to Fee payable. To send the carry to its own account, add a *Split*. |
| **Custom field** | An extra field a fund adds to a CapHive record type, such as:<br>• a number *exit_cost* on a sale<br>• a choice *Distribution Type* = Income / Return of capital<br>• Values are kept in the record's `json_fields` (section 6). | Adding your own column to a shared spreadsheet. | Alpha adds *Distribution Type* to distributions and marks D1 as **Income**. | The recipes ignore custom fields. A *Split* can use one to move part of a line (a number field) or a whole line (a choice field) to another account. |
| **Split** (section 7 calls it *carve-out*; built) | Moves **part of one recipe line** into a more specific account. The line shrinks by exactly that amount, so the transaction still balances. What moves is matched by:<br>• a fee's name<br>• a number custom field<br>• a choice custom field's value | Splitting a bill line *Food and drinks ₹3,000* into *Food ₹2,200* and *Drinks ₹800*: the same total, with more detail. | The distribution above, with the split *fee "Carry Paid in distribution" → Carry payable*:<br>• Fee payable **+0.55** becomes **+0.05**<br>• Carry payable **+0.5**<br>• Distributions, Bank and TDS payable are unchanged | Adds detail without ever adding or losing money (*carve out, never add*). Without it, carry owed to the GP is lumped with admin charges in Fee payable. |

---

## 2. The big picture

```mermaid
flowchart LR
    subgraph REC["CapHive records"]
        CR["Capital remittances<br/>(call amount, fees)"]
        CP["Remittance payments"]
        DP["Distribution payments<br/>(gross, net, tax, reinvestment)"]
        PI["Portfolio investments<br/>(buys, sales)"]
        VA["Valuations"]
        AE["Uploaded account entries"]
        MJ["Manual journals<br/>(approved)"]
    end
    subgraph RCP["Recipes (fixed rules)"]
        R1["Calls"]
        R2["Collections"]
        R3["Distributions"]
        R4["Trades"]
        R5["Holdings"]
        R6["Journals"]
        MAP["Mapping rules<br/>+ settles against"]
    end
    subgraph ACC["Accounts"]
        SYS["System accounts<br/>Bank · Receivable · Contributions ·<br/>Distributions · TDS payable · Fee payable ·<br/>Investments · FV adj · Gains"]
        ORD["Ordinary accounts<br/>expenses · income · other payables"]
    end
    CR --> R1 --> SYS
    CP --> R2 --> SYS
    DP --> R3 --> SYS
    PI --> R4 --> SYS
    VA --> R5 --> SYS
    MJ --> R6 --> SYS
    R6 --> ORD
    AE --> MAP --> ORD
    MAP -->|other side| SYS
```

- **The recipes read only fixed columns** of each record (the totals CapHive already computes). They never read custom
  fields, fee-by-fee breakdowns, or notes.
- **Every recipe balances by construction**: whatever it adds on one side it adds on the other. So the Balance Sheet
  always balances — even when an amount lands in the wrong account. A balanced ledger is not proof the split is right.
- **Detail comes from elsewhere today**: uploaded account entries (through mapping rules) and manual journals.

---

## 3. Every event at a glance

✓ = handled · ⚠ = handled but lumped or assumed · ✗ = wrong or missing (section 5) · — = no ledger effect, correctly

| # | CapHive event | Record and fields read | Dated | Ledger entries (natural sign) | Status |
|---|---|---|---|---|---|
| 1 | Capital call | `capital_remittances.call_amount`, `capital_fee`, `other_fee` | call due date | Drawdown receivable +(call + Other Fees) · Contributions +call (or +(call − fee) and Fee payable +fee when the fee is collected for the manager) · **Other fees collected** +Other Fees | ✓ (G1 fixed; Other Fees splittable by fee name) |
| 2 | Investor pays | `capital_remittance_payments.amount` | payment date | Bank +paid · Drawdown receivable −paid | ✓ (but see G1) |
| 3 | Distribution paid | `capital_distribution_payments.gross_payable`, `net_payable`, `tax_with_fees`, `reinvestment_with_fees` — completed payments only | payment date | Distributions −gross · Bank −net · TDS payable +tax · Contributions +reinvested · Fee payable +(the rest) | ✓ with splits; else lumped, and the statements warn (G3, G4) |
| 4 | Investment bought | `portfolio_investments.amount` where quantity > 0 | investment date | Investments at cost +amount · Bank −amount | ⚠ capitalised expenses assumed paid from Bank (G5) — splittable by a number field |
| 5 | Investment sold | `amount` (proceeds) and `cost_of_sold` where quantity < 0 | investment date | Bank +proceeds · Investments at cost −cost sold · Realised gain +(proceeds − cost) | ✓ with a split on a number field (exit cost); else gross (G6) |
| 6 | Stock conversion | none — the new row (with a conversion date) is skipped | — | None: the converted shares carry the cost already paid | ✓ (G2 fixed) |
| 7 | Valuation | holdings' fair value − remaining cost (`AggregatePortfolioInvestment#as_of`) | each cut-off | FV adjustment +Δ · Change in unrealised gain +Δ | ✓ |
| 8 | Portfolio income (dividend, interest from a company) | not read (`portfolio_cashflows`) | — | Nothing unless uploaded as an account entry or a journal | ⚠ the statements warn (G7) |
| 9 | Manual journal / opening balance | approved journal lines | journal date | Exactly as typed | ✓ |
| 10 | Uploaded account entry (expense, income) | `account_entries` through mapping rules | reporting date | The mapped account ± amount · its settles-against account takes the other side | ✓ |
| 11 | Commitment top-up, arrear, exchange-rate adjustment | — | — | None: a commitment is a promise, not money | — |
| 12 | Commitment transfer between investors | — | — | None at fund level: capital moves between investors, the fund's total doesn't change | — |
| 13 | Distribution fee of type **Display Only** | — | — | None: shown on the notice only | — |
| 14 | Call or distribution not yet paid / completed | — | — | Calls count from the due date (receivable); distributions only once completed | ✓ |


### Where each event shows up on screen

Every event appears in up to four places. All of them read the same transactions (`FundLedgerLegs`), so they always agree.

```mermaid
flowchart LR
  EV["CapHive event<br/>(call, payment, distribution, trade…)"] --> R["① Ledger tab →<br/>How each event is recorded<br/>(the rule, in your account names)"]
  EV --> T["② Transactions page<br/>(each real occurrence, both sides)"]
  EV --> D["③ Statements → click a figure<br/>(drill-down: lines behind it)"]
  EV --> W["④ Statements → Checks → Warnings<br/>(what the rule can't get right)"]
```

- **① Ledger tab → How each event is recorded:** the rule for each event, in the fund's own account names, with its splits and **Add split**. There is one row per event. The 💡 bulb on System accounts tells the same story as a slideshow with made-up figures.
- **② Transactions page:** Ledger tab → **Transactions**. Each real occurrence is a card with its debit and credit lines; the **Source** filter picks the kind.
- **③ Drill-down:** on a generated statement (or the preview), click an account's figure. Each line names its **Other side**, and **Both sides** opens the transaction on the Transactions page.
- **④ Warnings:** in the Checks panel of the statements and the preview.

| # | Event | ① Ledger tab row | ② Transactions page card (Source filter) | ③ Drill-down of | ④ Warning |
|---|---|---|---|---|---|
| 1 | Capital call | **Capital call** (Other Fees line + Add split) | "Capital call — *call name*" on the due date (**Capital calls**); notes *fee*, *other fees* | Drawdown receivable, Contributions, Fee payable, Other fees collected | — |
| 2 | Investor pays | **Investor pays** | "Collections — *call name*", one per payment date (**Collections**) | Bank, Drawdown receivable | — |
| 3 | Distribution | **Distribution** (Gross, Tax withheld, Other deductions + Add split) | "Distribution — *title*", one per payment date (**Distributions**); notes *gross*, *paid (net)*, *tax withheld*, *reinvested*, *deducted from distribution*, *split: …* | Distributions, Bank, TDS payable, Contributions, Fee payable, any split's account | Distribution deductions · Negative distribution deductions · Splits that didn't fit |
| 4 | Investment bought | **Investment bought** (bank line + Add split) | "Purchase — *company*" (**Trades**) | Investments at cost, Bank | Splits that didn't fit |
| 5 | Investment sold | **Investment sold** (bank line + Add split) | "Sale — *company*" (**Trades**) | Bank, Investments at cost, Realised gain | Splits that didn't fit |
| 6 | Stock conversion | *Not recorded by the ledger* list | not shown (no entry) | — | — |
| 7 | Valuation | **Valuation** | "Valuation change since *date*", one on the last date shown (**Valuations**) | FV adjustment, Change in unrealised gain — one line "Change in the holdings' fair value minus cost (valuations)" | — |
| 8 | Portfolio income | *Not recorded by the ledger* list | only if uploaded as an entry or a journal | the income account it was uploaded to | Portfolio income (reminder) |
| 9 | Manual journal / opening balance | **Manual journal** | "Journal #*n* — *description*" (**Manual journals**); also Ledger tab → **Manual journals** list and the journal's page | every account on its lines | — |
| 10 | Uploaded bill or income | **Uploaded bill or income** | "Entry: *type* · *name*" (**Uploaded entries**); note *settles against*, or **One side only** with no rule | the mapped account and its settles-against account | Balance check names accounts with no settles-against rule |
| 11–13 | Commitment changes, transfers, Display Only fees | *Not recorded by the ledger* list | not shown | — | — |

---

## 4. Event by event, with worked examples

All examples are in ₹ for a fund that is live on the ledger. A US-dollar fund works the same in dollars.

### 4.1 Capital call (Calls recipe — H16, E36, E37)

What CapHive computes on each remittance (`capital_remittance_call_basis.rb`, `capital_remittance_fees.rb`):

```
call_amount   = capital part + capital fee (Fees Part Of Capital) + investment amount (Investment Amount)
other_fee     = Other Fees  — charged ON TOP of the call
investor owes = call_amount + other_fee            (CapitalRemittance#net_call_amount; due_amount = that − collected)
```

**Example.** A call of ₹1,00,000 for one investor, with a Fees Part Of Capital fee "Management Fees" of ₹4,000 and an
Other Fees fee "Stamp Duty Expenses" of ₹50. The investor owes ₹1,04,050.

| Account | Ledger today |
|---|---|
| Drawdown receivable | +1,04,000 |
| Contributions | +1,04,000 (fee treatment "fund") — or +1,00,000 and Fee payable +4,000 (treatment "manager") |
| *Stamp duty ₹50* | *not recorded* — see G1 |

### 4.2 Investor pays (Collections recipe — H16, E35)

The investor pays ₹1,04,050 on 15 April.

| Account | Ledger |
|---|---|
| Bank | +1,04,050 |
| Drawdown receivable | −1,04,050 → balance **−50** (G1) |

### 4.3 Distribution paid (Distributions recipe — E38, E39)

What CapHive computes on each payment (`capital_distribution_fees.rb`):

```
gross_payable = income + cost of investment + Income fees + FV For Redemption fees
net_payable   = gross − Tax fees − Expense fees − Reinvestment fees − reinvestment
tax_with_fees = Tax fees                     reinvestment_with_fees = reinvestment + Reinvestment fees
expense_with_fees = Expense fees             (Display Only fees: shown only)
```

The ledger reads gross, net, tax and reinvestment; **the rest (gross − net − tax − reinvested) goes to Fee payable**.
When CapHive computed the payment from its fees, the rest is exactly the Expense fees.

**Example.** Gross ₹10,00,000 (income ₹3,00,000 + cost of investment ₹7,00,000); Tax fee ₹30,000; Expense fees
"Carry Paid in distribution" ₹50,000 and "Fund admin charge" ₹5,000. Net paid ₹9,15,000.

| Account | Ledger | Right? |
|---|---|---|
| Distributions | −10,00,000 | ✓ total — but income and return of capital aren't split |
| Bank | −9,15,000 | ✓ |
| TDS payable | +30,000 | ✓ |
| Fee payable | +55,000 | ⚠ carry (owed to the GP) and the admin charge lumped as "owed to the manager" |

### 4.4 Investment bought / sold (Trades recipe — E45, E46, D12)

- **Buy** ₹1,20,00,000 of PortCo A on 2 May: Investments at cost +1,20,00,000 · Bank −1,20,00,000.
- **Sell** PortCo B for ₹60,00,000, cost ₹40,00,000: Bank +60,00,000 · Investments at cost −40,00,000 ·
  Realised gain +20,00,000. The gain is computed (proceeds − cost), never read from CapHive's own gain column.

### 4.5 Valuation (Holdings recipe — E46, E47, D13)

At each cut-off: Σ (fair value − remaining cost) of all holdings, compared with the go-live eve. A rise of ₹5,00,000:
FV adjustment +5,00,000 · Change in unrealised gain +5,00,000. A sold holding leaves the sum, so its earlier paper gain
reverses exactly once. Stock conversions are handled correctly here (the aggregate subtracts the transferred cost).

### 4.6 Manual journals and the opening balance (Journals recipe — H9)

Approved lines, as typed, from the go-live eve. This is the escape hatch for everything a recipe can't know: a fee paid,
TDS deposited, a reclassification (e.g. move ₹50,000 from Fee payable to Carry payable).

### 4.7 Uploaded account entries (mapping + settles against — H8, E17, E18)

An uploaded entry "Audit fee ₹2,00,000" mapped to Professional fees (expense, settles against Bank):
Professional fees +2,00,000 · Bank −2,00,000. Balance-sheet accounts don't take uploaded entries in ledger mode (D6):
the recipes fill them.

---

## 5. Gaps: where a fixed rule gets it wrong

Each gap: what happens, an example, how many funds in the production copy would see it, how to spot it today, and the
fix direction. None is fixed yet.

### G1 — Other Fees on calls are never owed, so the receivable goes negative ✗

- **What happens.** The investor owes call amount + Other Fees, and pays both. The Calls recipe books only the call
  amount as owed; the Collections recipe books everything paid. The difference drives Drawdown receivable below zero,
  and the fee itself (stamp duty, setup fees, default interest, compensating contribution, transaction fees) never
  reaches any income, expense or payable account.
- **Example.** Section 4.1–4.2: receivable ends at −₹50; stamp duty owed to the government is nowhere.
- **In the data.** 4,668 live remittances in **177 funds** have Other Fees; 154 Other Fees call-fee rows in 87 funds
  (names: Compensating Contribution, Default Interest Expense, Management Fees, Notional interest, Setup Expenses,
  Setup Fees, Stamp Duty Expenses, Transaction Fees).
- **Spot it today.** Drawdown receivable negative while every call is fully paid.
- **Fix direction.** Calls recipe: Drawdown receivable +other_fee, with the other side by fee name (section 7, option A)
  — default to a "Call fees collected" system account so it balances from day one.

### G2 — A stock conversion is counted as a second purchase ✗

- **What happens.** Converting shares (e.g. CCPS → equity) creates a new investment row with a positive quantity and
  the converted cost, dated on the **original** investment date. The Trades recipe sums every positive-quantity row as
  a buy: Investments at cost and Bank both move a second time. (The original row isn't reduced; it carries a
  `transfer_quantity`, which the recipe doesn't read.)
- **Example.** Bought ₹50,00,000 of CCPS on 1 May (after go-live), converted to equity on 1 August. Ledger: Investments
  at cost +1,00,00,000, Bank −1,00,00,000 — both doubled. Valuations (Holdings recipe) stay right.
- **In the data.** 31 converted rows in **9 funds**, all with an amount. Only conversions of investments bought after
  go-live are affected (rows dated before go-live are excluded).
- **Spot it today.** Bank below the bank statement by the converted cost (Cash check fails); Investments at cost above
  the portfolio's cost.
- **Fix direction.** Trades recipe: leave out rows with `conversion_date` set (the converted cost is not new money).

### G3 — The distribution "rest" lands in Fee payable, whatever it is ⚠

- **What happens.** Everything between gross and net that isn't a Tax or Reinvestment fee goes to Fee payable.
- **Three real shapes in the data:**
  - **Carry and catch-up as Expense fees** — 27 Expense fees in 5 funds ("Carry Paid in distribution", "Catchup Paid in
    distribution", "Realized Carry GP share paid"). Carry is owed to the GP, not a fee owed to the manager.
  - **TDS kept in a custom field instead of a Tax fee** — a "TDS" custom field holds values on 13,620 payments in
    10 funds. In one live fund its total matches the "rest" (₹49,684 vs ₹50,153): the ledger would show that tax as
    Fee payable, and TDS payable would be short.
  - **Uploaded net payable with no breakdown** — in 4 more live funds net was uploaded below gross with no fee
    explaining the difference (2,173 payments in 10 funds overall). The ledger can't know what the difference is.
- **Spot it today.** Fee payable grows with each distribution; click it — every distribution line is a lump.
- **Fix direction.** Map each distribution fee to an account (section 7, option A); a check listing payments whose
  "rest" isn't explained by fees.

### G4 — Negative Expense fees make Fee payable a debit ✗

- **What happens.** An Expense fee picking up *negative* account entries raises net above gross; the "rest" is
  negative and Fee payable becomes a debit (the fund "is owed" by the manager).
- **In the data.** 2,081 payments in 8 funds have net > gross; one fund's Expense fees total −₹590 crore.
- **Fix direction.** A ledger check that flags a negative "rest"; then fix the fee setup (sign of the entries), not the
  ledger.

### G5 — Capitalised purchase expenses are assumed paid from the bank on the investment date ⚠

- **What happens.** `amount` includes capitalised deal expenses (`amount ≠ ex_expenses_amount` on 521 rows in
  **67 funds**). The ledger puts the whole amount through Bank on the investment date. If the advisor was paid later,
  or the expense is still owed, Bank is wrong for that period.
- **Fix direction.** Split the leg: Bank −ex_expenses_amount, and the expense part to a payable (or Bank on its own
  date) — needs the expense's payment status, which CapHive doesn't hold. Today: a manual journal.

### G6 — Exit costs are not deducted from sale proceeds ⚠

- **What happens.** Several funds record exit costs in custom fields ("Exit Cost", "Exit Related Costs": 4,858
  investment rows in 8 funds have the key). The recipe uses gross proceeds: Bank and Realised gain are both too high
  unless the costs are uploaded as account entries.
- **Fix direction.** Section 7, option B (a typed amount carved out of the sale's Bank leg).

### G7 — Portfolio income (dividends, interest from companies) has no recipe ✗

- **What happens.** `portfolio_cashflows` tagged **Actual** (107 rows in 4 funds) are money received, but no recipe
  reads them. They reach the ledger only if also uploaded as account entries — and if both ever happen, it's double.
- **Fix direction.** A Portfolio income recipe: Bank +amount · Portfolio income +amount (one more system account),
  with a check that refuses the same income also uploaded as an account entry.

### G8 — Uploaded entries for an asset or liability have no way to get their other side ✗

**The idea.** *Settles against* (section 1) gives an uploaded line its missing second leg, but only for **income
and expense** accounts. Many everyday entries are neither. Some examples:

- tax deducted at source *by an investee* (TDS receivable, an asset);
- money parked in a liquid fund or fixed deposit;
- a prepaid expense or a security deposit;
- GST input credit, or advance tax paid.

The accountant already uploads these as account entries, but the ledger cannot place them.

**What happens today.**

| When | What CapHive does | Code |
|---|---|---|
| Before switch-on | A mapping rule into any asset, liability or capital account counts as a **conflict**, and *Switch on* stays disabled until it is excluded | `FundLedgerSwitchCheck#conflicts` (`LEDGER_FILLED_TYPES`) |
| After switch-on | Nothing refuses such a rule if one is added. The entry lands with **one leg only**, so the **Balance** check fails and Lock stays disabled | `FundLedgerMirror` mirrors income and expense only (`SETTLING_TYPES`) |
| The only route | A **manual journal** for every such entry, prepared by one person and approved by another | `FundLedgerJournal` |

**Worked example (a debt fund, every month).** An NCD pays interest of **1.20 L**. The investee deducts TDS of
**0.12 L**, so the bank receives **1.08 L**. The accountant uploads two lines: *Interest income 1.20* and *TDS
receivable 0.12*.

| Line | What the fund needs | What the ledger can do today |
|---|---|---|
| Interest income 1.20 (settles against Bank) | Interest income +1.20 | Interest income +1.20 ✓ |
| | Bank +1.08 | Bank **+1.20** ✗ (0.12 too much, because the whole income settles against Bank) |
| TDS receivable 0.12 | TDS receivable +0.12 · Bank −0.12 | Can't be mapped. Needs a journal: TDS receivable +0.12 · Bank −0.12 |

- **Without the journal:** Bank is 0.12 too high, and the **cash check** against the bank statement (when
  configured) shows the difference.
- **With the journal:** the figures are right, but someone types and someone approves a journal **every month,
  for every such receipt**.

**Why it matters.** Manual journals are meant for events that have no record. These *have* a record: the uploaded
entry. For a debt fund, or a fund holding undeployed cash in liquid funds, these are the most frequent entries of
all. Forcing a journal for each makes the ledger more work than the spreadsheet it replaces.

**Fix direction** ([CFO review B1](fund_ledger_cfo_review.md), size S–M, not built):

- Allow *settles against* on a plain **asset** account, with Bank (or another asset) as the target. The mirror rule
  is *asset +x → target −x*.
- Exempt such ruled accounts from the switch-on conflict check. System accounts stay ledger-only.
- **The same case afterwards:** TDS receivable +0.12 settles against Bank, giving Bank +1.20 − 0.12 = **+1.08**. The
  books balance and Bank agrees with the bank statement.

**Workarounds until then:**

- **Liquid funds and fixed deposits:** record them as portfolio investments of an "instrument" company. The Trades
  and Holdings recipes then handle the purchase, redemption and valuation, with no journal needed.
- **TDS receivable, prepaid expenses, deposits, advance tax:** a manual journal per entry. A batch can be imported
  from Excel (Manual journals list → **Import from Excel**).

### What is correct and stays as it is

- Commitment adjustments (Top Up 497 in 119 funds; Arrear, Exchange Rate, Transfer): no money moves.
- Commitment transfers between investors: fund totals unchanged.
- Display Only distribution fees: shown, no effect.
- Pending distributions and unpaid calls: dated by completion and due date.

---

## 6. Custom fields today

### 6.1 How a fund adds custom fields (product knowledge)

```mermaid
flowchart LR
    FT["Form type<br/>(per firm, per record type,<br/>e.g. CapitalDistributionPayment)"] --> FCF["Custom fields<br/>name · label · field type ·<br/>required · read-only · internal ·<br/>condition · validation rules"]
    UP["Excel import:<br/>extra columns"] -->|"auto-created<br/>as text fields"| FCF
    UI["Company menu → Customize Forms<br/>(add by hand)"] --> FCF
    FCF --> JF["record.json_fields<br/>{ 'tds' => '49684', 'exit_cost' => '…' }"]
    CALC["Calculation fields<br/>(formula over the record)"] -->|"computed on save"| JF
    FEES["Call fees / distribution fees"] -->|"one key per fee name,<br/>+ an audit array"| JF
```

- **Where they attach.** A **form type** is one firm's form for one record type (the model name, e.g.
  `CapitalRemittance`). Its **custom fields** add fields to that record's form, show page, grids, exports and
  templates. Models that support them include Fund, Capital commitment, Capital call, Capital remittance, Remittance
  payment, Capital distribution, Distribution payment, Portfolio investment, Aggregate portfolio investment, Portfolio
  cashflow, Valuation, Investment instrument, Account entry and Fund unit setting (`include WithCustomField`).
- **Three ways fields get created:**
  1. **By hand**: Company menu (house icon) → **Customize Forms** → the record type's form (any field type; needs the "form types" permission).
  2. **By an Excel import**: every column the import doesn't know becomes a custom field on that form type,
     automatically, as a **text field** (`FormType.save_cf_from_import`). This is how most fund-money fields appear —
     which is why "TDS", "Net of TDS", "Cost Of Investment" are text, not numbers.
  3. **By fees**: each call fee and distribution fee writes its amount into the remittance / payment under the fee's
     name (plus an audit array of the account entries behind it). These are not form fields, but they are in
     `json_fields` with the rest.
- **Field types.** TextField, NumberField, Money, DateField, TextArea, CheckBox, Radio, Select, DataList,
  MultiSelect, File, Header, GridColumns, **Calculation** (a formula over the record, evaluated on save, hidden from
  the form). Validation rules (min/max, pattern, format), conditional display, read-only and internal flags exist.
- **What the values are.** Stored as JSON on the record. Money-like values are often **formatted text**
  (fee amounts are written as display strings like "₹4,000.00"; imported columns keep whatever the sheet had).
  Nothing guarantees a custom amount is a number, in the fund's currency, or consistent with the record's totals.

### 6.2 What is in the production copy

Custom fields defined on the fund-money record types:

| Record type | Firms | Fields | Of which Number / Money / Calculation | Examples (labels) |
|---|---|---|---|---|
| Capital commitment | 25 | 326 | 6 / 3 / 18 | — (not a money event) |
| Portfolio investment | 16 | 99 | 8 / 4 / 6 | Capitalised Expense, Exit Cost, Exit Related Costs, Other Cost, Advisory fees, One time fee, Exchange Rate, Amount In Other Currency, Tax provision in USD (calc) |
| Capital distribution | 18 | 77 | 0 / 0 / 0 | Tds, Exchange Rate, From / To Currency, Skip Distribution for Hurdle |
| Valuation | 10 | 40 | 11 / 4 / 5 | FMV (INR / USD) (calc), Net Debt, multiples |
| Distribution payment | 11 | 34 | 3 / 0 / 0 | TDS, Net of TDS, Cost Of Investment, Distribution Type, Reinvestment Type, Compensating contribution |
| Account entry | 8 | 33 | 0 / 0 / 0 | Expense Head, Income Code, Ledger Name, Capitalized, Exit Related Costs |
| Capital remittance | 4 | 8 | 0 / 0 / 4 | GST (calc), Setup Fees (calc), Investment amount (calc), USD call amount (calc) |
| Remittance payment | 2 | 7 | 0 / 0 / 0 | Amount in other currency, drawdown call type |
| Capital call | 3 | 5 | 0 / 0 / 0 | Notes, deployment date |

Values actually filled (keys in `json_fields`, live rows):

| Record | Key | Rows | Funds | Meaning for the ledger |
|---|---|---|---|---|
| Distribution payment | `ae_audit` (fee breakdown) | 49,000 | 59 | the per-fee detail CapHive already has |
| Distribution payment | `tds` | 13,620 | 10 | tax kept back — not in TDS payable today (G3) |
| Distribution payment | `amount_in_other_currency`, `exchange_rate` | 21,164 | 10 | FX — informational |
| Distribution payment | `reinvestment_type`, `drawdown_code`, `fund_level_udr_code` | 16,653 | 6 | classification (dimension, not amount) |
| Capital remittance | `capital_fees_audit`, `other_fees_audit`, `investment_amount_audit` | ~53,500 | ~190 | per-fee detail of every call |
| Capital remittance | `setup_fees`, `gst`, `management_fees` | 2,141 / 202 / 348 | 87 / 15 / 5 | fee amounts by name |
| Portfolio investment | `capitalised_expenses`, `exit_cost` | 4,858 | 8 | G5, G6 |
| Portfolio investment | `other_cost`, `one_time_fee`, `advisory_fees` | 300 / 25 / 10 | 7 / 7 / 6 | costs on a deal |

Fees (typed, computed by CapHive — the reliable source of detail):

| Fee rows | Type | Rows | Funds |
|---|---|---|---|
| Call fees | Other Fees · Fees Part Of Capital · Investment Amount | 154 · 16 · 3 | 87 · 9 · 2 |
| Distribution fees | Tax · Income · FV For Redemption · Expense · Reinvestment · Display Only | 81 · 51 · 33 · 27 · 17 · 2 | 23 · 12 · 6 · 5 · 5 · 2 |

**Take-away.** The detail exists in two very different qualities:

- **Fees** — typed, computed by CapHive from account entries, already inside the totals the recipes read. Safe to
  split by.
- **Free custom fields** — mostly text from imports, unchecked against the record's totals, sometimes duplicating a fee
  (TDS) or describing a category (Distribution Type). Safe only as a *category*, or as an amount after it is made a
  typed field and checked.

---

## 7. Future: granular ledger entries

### 7.1 The principle: carve out, never add

Any finer split must take its amount **out of a leg the recipe already writes**, leaving the rest where it was. Then:

- the transaction still balances (the parent leg shrinks by exactly what the child takes);
- Bank never changes because of a mapping (it comes from paid amounts only);
- an unmapped or blank field changes nothing (the rest stays in the default account);
- a check can refuse a carve-out bigger than its parent leg.

```mermaid
flowchart TB
    G["Distribution payment<br/>gross 10,00,000 · net 9,15,000"] --> D["Distributions −10,00,000"]
    G --> B["Bank −9,15,000"]
    G --> T["TDS payable +30,000"]
    G --> R["Rest +55,000<br/>(default: Fee payable)"]
    R -->|"carve-out: fee 'Carry Paid in distribution'"| C["Carry payable +50,000"]
    R -->|"what is left"| F["Fee payable +5,000"]
```

### 7.2 Option A — map each fee to an account (recommended first)

- **What.** On the Ledger tab, a "Fees" card lists every call fee and distribution fee name the fund uses, with its
  type, and lets you pick the account each goes to. Unmapped fees keep today's default.
- **Defaults:** Other Fees → a new **Call fees** system account (fixes G1); Fees Part Of Capital → Fee payable (as now);
  Tax → TDS payable (as now); Expense → Fee payable (as now); Reinvestment → Contributions (as now).
- **Example (G3 carry).** Map "Carry Paid in distribution" → Carry payable. The distribution in 4.3 becomes:
  Distributions −10,00,000 · Bank −9,15,000 · TDS payable +30,000 · Carry payable +50,000 · Fee payable +5,000.
- **Example (G1 stamp duty).** Map "Stamp Duty Expenses" → Stamp duty payable. The call in 4.1 adds:
  Drawdown receivable +50 · Stamp duty payable +50; after payment the receivable is 0.
- **Data needed.** A per-fee amount the recipe can **sum in SQL** (the distribution-payment and remittance tables are
  large: no row-by-row Ruby). Today the per-fee amounts are display strings in `json_fields`. Two ways:
  1. *(Not chosen when built — see 2.)* A small new table `fund_fee_amounts` (record, fee id, fee name, amount_cents, date), written where the fees are
     computed (`setup_call_fees`, `setup_distribution_fees`). Indexed, summable, additive. **This changes existing
     models' save path — needs your approval** (memory: ask before changing existing models).
  2. Read the numeric audit arrays (`ae_audit`, `*_fees_audit` hold cents). No schema change. **Built this way**
     (`FundLedgerSplitter`): one query per split line, fund-scoped, plucking only ids, dates, amounts and
     `json_extract` of the audit key (portable to SQLite), summed in Ruby — and only when the fund has splits.
- **Why first.** Fees are typed and already inside the totals, so a split by fee is always consistent; it fixes G1 and
  the carry part of G3; 87 + 23 funds already have the fees set up.

### 7.3 Option B — a typed custom amount as a carve-out

- **What.** Mark a **Money/Number** custom field as a ledger amount: "carve out of *which leg* into *which account*".
  E.g. Distribution payment "TDS" → out of the *rest* into TDS payable; Portfolio investment "Exit Cost" → out of the
  sale's *Bank* leg into Exit costs (expense, and the realised gain drops by the same).
- **Guards.** Only Money/Number fields (text fields first converted — an import column would need to become typed);
  a value larger than its parent leg is refused by a check; blank = 0.
- **Covers** G3 (TDS custom field), G6 (exit costs), part of G5.
- **Cost.** Needs summing JSON values in SQL across large tables — the same problem as A.2 but worse (values are text).
  Realistic only after A's table exists, by writing these amounts there too on save.

### 7.4 Option C — a custom field as a category (sub-accounts)

- **What.** A **Select** custom field (e.g. Distribution payment "Distribution Type": Income / Return of capital /
  Gain) splits one leg into sub-accounts by its value: Distributions — Income, Distributions — Return of capital…
  The amount doesn't change, only which sub-account it lands in.
- **Safe by construction**: no amounts are read from the field, so nothing can fail to balance. A value the fund hasn't
  mapped stays in the parent account.
- **Covers** "how much of what we returned was capital vs income" — a common LP and tax question — without trusting any
  custom amount. In the data, `reinvestment_type`, `drawdown_code` and Distribution Type already exist as categories.
- **Cost.** GROUP BY a JSON value in the recipe's SQL (one extra column per mapped field).

### 7.5 Option D — Calculation custom fields

Calculation fields are formulas evaluated on save and stored like any other value. They can feed B or C exactly as a
typed field does; nothing extra is needed beyond B/C, and the formula's result must still pass the carve-out check.

### 7.6 Comparison

| | A. Fee → account | B. Custom amount carve-out | C. Custom category | D. Calculation |
|---|---|---|---|---|
| Reads | typed fee amounts | Money/Number field | Select value | formula result |
| Can break balance? | no | no (carve-out) | no | no (carve-out) |
| Can be wrong? | only if the fee setup is | yes, if the typed value is wrong (checked ≤ parent) | no | as B |
| Fixes | G1, G3 (carry) | G3 (TDS field), G5, G6 | return-of-capital split | as B |
| Needs | fee-amounts table | A's table + typed fields | JSON group-by | as B |
| Existing models changed | fee setup writes a row | form custom field gets a "ledger" setting | form custom field gets a "ledger" setting | — |

---

## 8. Recommended order and open questions

1. **Fix G2 (stock conversions)** — a one-line recipe filter plus a test; a plain bug.
2. **Fix G1 (Other Fees)** with a default **Call fees** system account — 177 funds would otherwise see a negative
   receivable.
3. **Option A (fee → account)** — the reliable source of detail; fixes carry/catch-up in G3. *Built reading the fee
   audit (A.2) only for funds that have splits, so no existing model changed.*
4. **Checks**: a distribution "rest" not explained by fees, a negative rest (G4), portfolio income in two places (G7).
5. **Option C (categories)**, then **B** for the few typed amounts that matter (exit cost, TDS field).

### Open questions for the business — with recommendations

**Q1. Carry and catch-up paid from a distribution — a payable to the GP, or a separate distribution to the GP class?**

- **Recommendation: a payable to the GP by default ("Carry payable"), chosen per fee with a split (option A).**
- Why:
  - CapHive computes carry as an **Expense fee deducted from the LP's payout** — the money is kept back from the LP,
    not paid to anyone yet. Until it is paid to the GP it is owed: a liability.
  - Many GPs take carry through a separate GP entity that is not an investor in CapHive, so "a distribution to the GP
    class" often has no commitment or unit class to post to.
  - When it is paid, a manual journal clears it: Carry payable − · Bank −. That is the same flow as the management fee.
- Not chosen as the default: a distribution to a GP class. Funds that model the GP as a unit class can still split the
  fee to a **Distributions — GP** capital account; the split works the same way.

**Q2. Other Fees on calls — the fund's income, or passed through?**

- **Recommendation: passed through by default — a liability "Other fees collected" — and income only when the fund
  chooses so per fee name (option A).**
- Why:
  - Most Other Fees in the data are owed onward: stamp duty (to the government), setup fees and management fees (to
    the manager), transaction fees (to the bank or advisor). Showing them as income would overstate the fund's profit.
  - A liability default is safe: nothing reaches the Profit & Loss until someone decides it belongs there. The fund's
    own income fees — default interest, notional interest, compensating contribution — are split to an income account
    by name, once.
  - When a pass-through fee is paid onward, a manual journal clears it (Other fees collected − · Bank −).
- Not chosen: income by default (wrong for most fees, and silently inflates profit); or no default at all (the
  receivable goes negative — G1).

**Q3. Switch the ledger on while a G3 / G4 check fails?**

- **Recommendation: allow switching on; show G3 / G4 / G7 as warnings on the statements; locking statements that
  carry any ledger warning needs a reason — the same rule as locking with a cash difference.**
- Why:
  - The checks are about specific past distributions (an uploaded net with no breakdown, a fee set up with the wrong
    sign). Blocking switch-on would stop a fund from ever using the ledger for history it can't change.
  - The point where accuracy matters is the **lock**: the reason travels with the frozen statements, so an auditor
    sees why a warning was accepted.
  - Most warnings have a fix the fund can make itself: a split (G3), a corrected fee setup (G4), an account entry or
    journal (G7).
- Not chosen: refusing switch-on (too strict, no way out for old data); ignoring the checks (silent errors in locked
  statements).
