# The Ledger Showcase Fund: tick and tie

Every line the fund ledger shows for the [Ledger Showcase Fund](fund_ledger_showcase_fund.md) has been checked
against **the figure a person can actually see on the screen it came from**: the call page, the remittance pages, the
distribution payment pages, the portfolio investment pages, the account entries, the Mapping rules and the journals.

- **Who it's for:** anyone demoing or reviewing the showcase fund who needs to trust that the ledger and the rest
  of CapHive agree, screen for screen.
- **Where:** staging, fund **382** (`https://dev.altconnects.com`), plus the same fund on development (fund **395**).
- **Result:** development **120 / 120 lines tie**, on both the fixed fund (395) and a fresh build from the fixed
  builder (396). Fund 395 was re-run after the valuation panel was itemised by holding: **129 / 129** (the 120 plus
  9 per-holding checks: Northwind, Aurora and Saffron at 31/03 and 31/10, and each holding page's Unrealized Gain). Staging **115 / 120**. The 5 that don't tie are the two new
  breakdown boxes (the call's *Other Fees by name* and the distribution's *Kept back from the gross*). Those boxes
  aren't deployed to staging yet; [§6](#6-the-five-staging-lines-waiting-for-a-deploy) explains them.
- **Read only:** the check only opens pages. It never writes. It can be re-run at any time
  ([§5](#5-run-it-yourself)).

---

## Contents

1. [Key words](#1-key-words)
2. [The idea in one picture](#2-the-idea-in-one-picture)
3. [What was wrong, and how each was fixed](#3-what-was-wrong-and-how-each-was-fixed)
4. [How each kind of transaction is ticked](#4-how-each-kind-of-transaction-is-ticked)
5. [Run it yourself](#5-run-it-yourself)
6. [The five staging lines waiting for a deploy](#6-the-five-staging-lines-waiting-for-a-deploy)
7. [What a screen can't tie, and why](#7-what-a-screen-cant-tie-and-why)
8. [The full tie-out (staging, fund 382)](#8-the-full-tie-out-staging-fund-382)
9. [Frequently Asked Questions](#9-frequently-asked-questions)

---

## 1. Key words

| Word | What it means here |
|---|---|
| **Tick and tie** | An auditor's habit: for every figure in the books, find the document it came from and tick it off when it agrees. Here the "document" is the CapHive screen a person would open. |
| **Ledger line** | One account's share of a transaction on the **All transactions** page (Accounts › All transactions), e.g. *Distribution 1 → TDS payable ₹2,00,000*. The ledger works lines out from CapHive's records each time; it never stores them. |
| **Source screen** | The CapHive page for the record the line came from, e.g. the distribution payment page for a distribution line. |
| **Check line** | A row in the tie-out that isn't a ledger line. It confirms that one screen agrees with another, e.g. *the distribution page's Net Distribution = the sum of its payments' Net Payable*. If the ledger agrees with one screen but that screen disagrees with its neighbour, a reader still can't trust the figure. |
| **Roll-up (counter)** | A total CapHive keeps on a parent record so the page doesn't have to add up children each time. Examples: the call's *Collected*, a commitment's *Called*, the fund page's *Committed* card. counter_culture keeps them, and `CapitalRemittancesCountersJob` re-works them out after an import. |
| **Fee row** | One line a distribution payment keeps in `ae_audit`, shaped `[name, date, amount, type]`, with type Tax, Expense or Reinvestment. The payment page lists these under *Other Account Entries* and *Reinvestment Account Entries*. The ledger's TDS, carry and reinvested lines come from them. |
| **Custom field / form type** | Extra fields on a record (`json_fields`). A record's page **shows** a custom field only when the entity's *form type* for that record lists it (Settings › Form Types). |

---

## 2. The idea in one picture

```mermaid
flowchart LR
  R[("CapHive record\n(call, payment, sale,\nentry, journal)")] --> L["Ledger line\n(worked out on demand)"]
  R --> S["Source screen\n(what a person sees)"]
  L -- "tie-out: same figure?" --> T{✓ / ✗}
  S -- "read off the HTML" --> T
  S2["Neighbour screen\n(distribution ↔ payments,\ncall ↔ remittances,\nfund ↔ commitments)"] -- "check line" --> T
```

- **Both arrows start at the same record**, so if the record is complete, the ledger and the screen *must* agree.
- **When they don't, the record is incomplete.** Every mismatch found here was a showcase record built without a total,
  field or fee row that CapHive's normal flow (a form, an import, a callback) would have filled in. The ledger was right
  each time; the screens weren't.
- **The tie-out reads the rendered page**, as the fund's user, never the database columns. So it fails exactly when a
  person looking at the page would be confused.

---

## 3. What was wrong, and how each was fixed

The showcase builder (`lib/tasks/support/fund_ledger_showcase_fund.rb`) inserts records directly so their dates can
be fixed. That skips the callbacks and jobs that keep totals and fields in step. The ledger reads the detailed records
(remittances, payments, trades), so the ledger was right. Some screens read totals or fields that were never filled.

### 3.1 The list

| # | Screen (staging id) | Showed | Ledger | Root cause | Fix, using CapHive's own mechanism |
|---|---|---|---|---|---|
| 1 | Call page, Other Fees ([capital_calls/1347](https://dev.altconnects.com/capital_calls/1347)) | no Other Fees row; Due −₹30,000 | Other fees ₹10,000 + Interest ₹20,000 | call's `other_fee_cents` roll-up was 0 | `CapitalRemittancesCountersJob` (the job an import runs) |
| 2 | Distribution page, Net Distribution ([capital_distributions/482](https://dev.altconnects.com/capital_distributions/482)) | ₹50,00,000 (the gross) | Bank −₹42,00,000 | Net Distribution set to the gross | counter_culture reconciler for payments (`counter_culture_fix_counts`) |
| 3 | Payment page, TDS / reinvested ([capital_distribution_payments/10910](https://dev.altconnects.com/capital_distribution_payments/10910)) | only the carry row | TDS ₹80,000, reinvested ₹5,00,000 | no Tax / Reinvestment fee rows in `ae_audit` | fee rows written as `CapitalDistributionFees` writes them |
| 4 | Sale page, exit cost ([portfolio_investments/2660](https://dev.altconnects.com/portfolio_investments/2660)) | Amount ₹1,75,00,000, no exit cost | Bank ₹1,73,00,000 + Deal and exit costs ₹2,00,000 | `exit_cost` was in the data but no form type listed it | an *Exit cost* field on the entity's PortfolioInvestment form type |
| 5 | Payment page, Distribution Type ([capital_distribution_payments/10911](https://dev.altconnects.com/capital_distribution_payments/10911)) | no Distribution Type | Return of capital ₹20,00,000 (a split on that field) | same as 4 | a *Distribution Type* field on the CapitalDistributionPayment form type |
| 6 | Payment page, Net Income (Distribution 2's payments) | ₹0 under Income ₹12,00,000 | — (a reader sees 12 lakh vanish) | `income_with_fees` left at 0 | set as `CapitalDistributionFees` works it out: Income − Tax − Expense rows |
| 7 | Commitment pages, Called / Collected / Distributed ([capital_commitments/2880](https://dev.altconnects.com/capital_commitments/2880)) | ₹0 everywhere | Unit capital ₹5.05 Cr, distributions ₹70 lakh | commitment roll-ups never worked out | `CapitalRemittancesCountersJob` + payment reconciler |
| 8 | Fund page cards ([funds/382](https://dev.altconnects.com/funds/382)) | Committed / Called / Collected / Distributed ₹0.00 Cr | the same money | fund roll-ups never worked out | the same, plus the commitments' reconciler for *Committed* |

Items 1–3 were found first, by looking at screenshots. Items 4–8 were found by the tie-out itself: its first staging
run had **17 lines that didn't tie** (101 / 118).

### 3.2 One worked example: Distribution 1, Coastal Pension Trust

**The case.** Coastal's share of Distribution 1 is ₹20,00,000 gross. ₹80,000 TDS is withheld, ₹40,000 carry is kept
back, and ₹5,00,000 is reinvested in the fund, so ₹13,80,000 reaches Coastal's bank.

**Before.** The ledger showed all four parts: TDS payable +₹80,000, Carry payable +₹40,000, Unit capital
+₹5,00,000, Bank −₹13,80,000. The payment page listed **only the carry**, under *Other Account Entries*. A reader
saw ₹20,00,000 − ₹40,000 ≠ ₹13,80,000 and couldn't say where ₹5,80,000 went.

**Fix.** The payment got the two missing fee rows, written exactly as CapHive's own fee step writes them:
`["TDS", "2026-06-05", 8000000, "Tax"]` and `["Reinvested in the fund", "2026-06-05", 50000000, "Reinvestment"]`. It
also got the totals that step keeps (Net Income ₹18,80,000; the fee rows' net effect −₹6,20,000).

**After.** [capital_distribution_payments/10910](https://dev.altconnects.com/capital_distribution_payments/10910) shows:

| On the page | Amount | Ledger line it ticks |
|---|--:|---|
| Gross Payable | ₹20,00,000 | Distributions to unitholders (with Banyan's ₹30,00,000 → ₹50,00,000) |
| Other Account Entries · TDS · Tax | ₹80,000 | TDS payable |
| Other Account Entries · Carry Paid in distribution · Expense | ₹40,000 | Carry payable (a split) |
| Net Income | ₹18,80,000 | — (check: 20,00,000 − 80,000 − 40,000) |
| Reinvestment Account Entries · Reinvested in the fund | ₹5,00,000 | Unit capital contributed |
| Net Payable | ₹13,80,000 | HDFC Current A/c (with Banyan's ₹28,20,000 → ₹42,00,000) |

The distribution page ([capital_distributions/482](https://dev.altconnects.com/capital_distributions/482)) now says
**Gross ₹50,00,000 → Net ₹42,00,000**. On the new code it also shows the *Kept back from the gross* box (TDS ₹2,00,000 ·
carry ₹1,00,000 · reinvested ₹5,00,000), which adds the two payments together.

### 3.3 Where the fixes live

```mermaid
flowchart TB
  subgraph Builder["New showcase funds: lib/tasks/support/fund_ledger_showcase_fund.rb"]
    B1["distribution(): fee rows + Net Income\n+ net effect on every payment"]
    B2["sell() / distribution(): custom_fields_form_type()\nso Exit cost / Distribution Type show"]
    B3["roll_up_counters (last step):\nCapitalRemittancesCountersJob +\ncounter_culture_fix_counts"]
  end
  subgraph Existing["Funds already built (dev 395, staging 382)"]
    F1["one-off, idempotent data fix\n(same four steps, by fund id)"]
  end
  Builder --> OK["Screens and ledger agree"]
  Existing --> OK
```

- **No app code changed for the data.** Each fix reuses something CapHive already has: the counters job, counter_culture's
  reconciler scoped by fund (the way `CapitalRemittancesCountersJob` scopes it), the fee-row format, and form types.
- **The ledger didn't move.** Every ledger transaction was dumped before and after the fixes, and the two dumps are the same.
  That's expected: the ledger reads remittances, payments and trades, not roll-ups or form types.
- **Staging side effect:** on staging the entity already had PortfolioInvestment and CapitalDistributionPayment form
  types, so the two fields (*Exit cost*, *Distribution Type*) were added to them. Those forms now offer the two
  optional fields for that entity's other records too.

---

## 4. How each kind of transaction is ticked

```mermaid
flowchart LR
  subgraph Ledger["All transactions (31 on this fund)"]
    J[Journals]
    C[Capital call]
    K[Collections]
    D[Distributions]
    T[Trades]
    E[Uploaded entries]
    V[Valuation change]
  end
  J --> JS["journal page: account, Debit / Credit"]
  C --> CS["call page: Call Amount, Other Fees\n+ each remittance's fee rows"]
  K --> KS["remittance pages: Remittance Payments\nAmount on that date"]
  D --> DS["payment pages: Gross / Net Payable,\nfee rows by type, Distribution Type"]
  T --> TS["portfolio investment page: Amount,\nCost of Sold, Gain, Exit cost"]
  E --> ES["account entry page: Amount\n+ Mapping rules: Goes to"]
  V --> VS["purchase pages: Unrealized Gain\n− the opening Fair value adjustment"]
```

| Kind | Ledger line | Ticked against (on screen) | Check lines added |
|---|---|---|---|
| **Opening balance** (JE #21) | each line | the journal page's Debit / Credit | bank = the HDFC statement balance entry for 31/03; unit capital = Drawdown 1's Collected; investments = the purchase's Amount; fair value adjustment = Per Share Value × Quantity − Amount (valuation page × purchase page) |
| **Capital call** | Drawdown receivable | Call Amount + Other Fees | the call's Other Fees = the remittances' fee rows; the call's breakdown by name = the same rows; each remittance's Collected = its payments, Due = Call + Other − Collected; the call's Collected = the remittances' |
|  | Unit capital contributed | Call Amount | |
|  | Other fees collected | Other Fees − what the split moves | |
|  | Interest income (split) | the *Default Interest* rows on the remittance pages | |
| **Collection** | Bank, Drawdown receivable | the remittance pages' payments on that date | |
| **Distribution** | Distributions to unitholders | Σ Gross Payable | each payment: Net = Gross − fee rows, Net Income = Income − Tax − Expense; the distribution page's Gross / Net = the payments'; its *Kept back* box = the payments' fee rows |
|  | Bank | Σ Net Payable | |
|  | TDS payable | Σ fee rows of type Tax | |
|  | Unit capital (reinvested) | Σ Reinvestment fee rows | |
|  | Carry payable (split) | Σ fee rows named *Carry Paid in distribution* | |
|  | Return of capital (split) | Σ Gross Payable where Distribution Type = Return of capital | |
| **Purchase** | Investments – cost, Bank | Amount | |
| **Sale** | Bank | Amount − Exit cost | |
|  | Investments – cost | Cost of Sold | |
|  | Realised gain | Gain | |
|  | Deal and exit costs (split) | Exit cost | |
| **Uploaded entry** | the mapped account, and the other side | the entry page's Amount | the Mapping rules row for that entry type and name says *Goes to* that account |
| **Journal** | each line | the journal page's Debit / Credit | |
| **Valuation change** | Fair value adjustment, Change in unrealised gain | Σ Unrealized Gain on the purchase pages − the opening Fair value adjustment | per holding, at the opening and end dates: the **How was this worked out?** panel's paper gain = quantity (purchase / sale pages dated by then) × (the valuation page's Per Share Value − the holding page's Avg Cost Per Share), 0 when not valued yet; at the end date also = the holding page's Unrealized Gain when nothing was bought, sold or valued after it |
| **Totals** (not a transaction) | — | — | each commitment page's Called / Collected / Distributed = its remittances / payments; the fund page's four cards = the commitments (to the card's 0.01 Cr); the ledger's Unit capital = Σ Called + reinvested; the ledger's distributions + Return of capital = Σ Distributed |

---

## 5. Run it yourself

```bash
# Development (fund 395, read as Meera Iyer)
bin/rails fund_ledger:showcase_tieout FUND_ID=395 USER_ID=413
```

- **What it does:** opens every source page as `USER_ID` (an in-process request, signed in the way the Cucumber
  features sign in), reads the figures off the HTML, and prints one table per transaction, then a total. It exits 1 when
  any line doesn't tie.
- **What it never does:** write anything. It sends GET requests only and refuses to run in production.
- **Staging:** the task is on this branch. Until the branch is deployed, copy
  `lib/tasks/support/fund_ledger_showcase_tieout.rb` to the box and run it through `bin/rails runner` with
  `TIEOUT_HOST=dev.altconnects.com RAILS_ENV=staging`. The host has to be one the app answers to.
- **Code:** `lib/tasks/support/fund_ledger_showcase_tieout.rb` (the checks) and `lib/tasks/fund_ledger.rake`
  (`fund_ledger:showcase_tieout`). `#to_markdown` produced the tables in [§8](#8-the-full-tie-out-staging-fund-382).

---

## 6. The five staging lines waiting for a deploy

| Check | Why ✗ on staging today |
|---|---|
| call's Other Fees · Stamp Duty / · Default Interest | the call page's *Other Fees by name* box (`#capital_call_other_fees_breakdown`) is in this branch's uncommitted work, not on staging's release |
| Kept back · TDS / · Carry / · Reinvested | the same for the distribution page's *Kept back from the gross* box (`#capital_distribution_deductions`) |

- **The data behind them already ties:** the same amounts tick against the remittance and payment pages on staging.
- **On development**, where the boxes exist, all five tie (120 / 120).
- **After the next deploy, re-run** and the count should read 129 / 129. Until then the 9 per-holding checks also show ✗
  on staging: the valuation panel they read isn't on staging's release (the run notes the 404 and carries on).

---

## 7. What a screen can't tie, and why

- **Accrued expenses ₹5,00,000 and Accumulated P&L ₹10,00,000** (opening balance): CapHive keeps no record for these.
  They come from the audited balance sheet the opening journal was typed from, so the journal page is their only
  screen, and they tick against it. Attaching the auditor's letter to JE #21 would close the loop for a reviewer.
- **The bank statement balance against the ledger's bank:** that's a *check* in Close the period (step 3), not a
  tie-out. The showcase deliberately leaves a difference there to show what the check does. See
  [the tour](fund_ledger_showcase_fund.md).
- **The statements themselves** aren't ticked here. They add up the same lines (the drill-down and the All
  transactions page read the same transactions), so once every line ties, every statement figure does too.

---

## 8. The full tie-out (staging, fund 382)

Generated by `FundLedgerShowcaseTieout#to_markdown` from the staging run after the fixes. Dates are shown as staging
shows them (mm/dd/yyyy). Amounts are in rupees. Each *Screen* link opens the page the figure was read from.

**03/31/2026 · JE #21 — Audited Balance Sheet at 31/03/2026**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | HDFC Current A/c 0123 | Debit | [fund_ledger_journals/21](https://dev.altconnects.com/fund_ledger_journals/21) | 9,500,000.00 | 9,500,000.00 |
| ✓ | Investments – cost | Debit | [fund_ledger_journals/21](https://dev.altconnects.com/fund_ledger_journals/21) | 30,000,000.00 | 30,000,000.00 |
| ✓ | Fair value adjustment | Debit | [fund_ledger_journals/21](https://dev.altconnects.com/fund_ledger_journals/21) | 2,000,000.00 | 2,000,000.00 |
| ✓ | Accrued expenses | Credit | [fund_ledger_journals/21](https://dev.altconnects.com/fund_ledger_journals/21) | 500,000.00 | 500,000.00 |
| ✓ | Unit capital contributed | Credit | [fund_ledger_journals/21](https://dev.altconnects.com/fund_ledger_journals/21) | 40,000,000.00 | 40,000,000.00 |
| ✓ | Accumulated P&L | Credit | [fund_ledger_journals/21](https://dev.altconnects.com/fund_ledger_journals/21) | 1,000,000.00 | 1,000,000.00 |
| ✓ | (check) opening bank = bank statement balance 03/31/2026 | Amount | [account_entries/1639931](https://dev.altconnects.com/account_entries/1639931) | 9,500,000.00 | 9,500,000.00 |
| ✓ | (check) opening unit capital = calls collected before go-live | Collected Amount (sum) | [capital_calls/1346](https://dev.altconnects.com/capital_calls/1346) | 40,000,000.00 | 40,000,000.00 |
| ✓ | (check) opening investments = purchases before go-live | Amount (sum) | [portfolio_investments/2658](https://dev.altconnects.com/portfolio_investments/2658) | 30,000,000.00 | 30,000,000.00 |
| ✓ | (check) opening fair value adjustment = valuation × shares − cost | Per Share Value × Quantity − Amount | [valuations/3346](https://dev.altconnects.com/valuations/3346) | 2,000,000.00 | 2,000,000.00 |

**04/15/2026 · Capital call — Drawdown 2**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Drawdown receivable | Call Amount + Other Fees | [capital_calls/1347](https://dev.altconnects.com/capital_calls/1347) | 10,030,000.00 | 10,030,000.00 |
| ✓ | Unit capital contributed | Call Amount | [capital_calls/1347](https://dev.altconnects.com/capital_calls/1347) | 10,000,000.00 | 10,000,000.00 |
| ✓ | Other fees collected | Other Fees − what the adjustment moves | [capital_calls/1347](https://dev.altconnects.com/capital_calls/1347) | 10,000.00 | 10,000.00 |
| ✓ | Interest income | Other Fees · Default Interest (all remittances) | [capital_remittances/19643](https://dev.altconnects.com/capital_remittances/19643), [capital_remittances/19644](https://dev.altconnects.com/capital_remittances/19644) | 20,000.00 | 20,000.00 |
| ✓ | (check) Other Fees on the call = the remittances' fee rows | Other Fees | [capital_calls/1347](https://dev.altconnects.com/capital_calls/1347) | 30,000.00 | 30,000.00 |
| ✗ | (check) call's Other Fees · Stamp Duty = remittances' rows | Other Fees · Stamp Duty | [capital_calls/1347](https://dev.altconnects.com/capital_calls/1347) | — | 10,000.00 |
| ✗ | (check) call's Other Fees · Default Interest = remittances' rows | Other Fees · Default Interest | [capital_calls/1347](https://dev.altconnects.com/capital_calls/1347) | — | 20,000.00 |
| ✓ | (check) Banyan Family Office: Collected = its payments | Collected Amount | [capital_remittances/19643](https://dev.altconnects.com/capital_remittances/19643) | 6,006,000.00 | 6,006,000.00 |
| ✓ | (check) Banyan Family Office: Due = Call + Other − Collected | Due Amount | [capital_remittances/19643](https://dev.altconnects.com/capital_remittances/19643) | 0.00 | 0.00 |
| ✓ | (check) Coastal Pension Trust: Collected = its payments | Collected Amount | [capital_remittances/19644](https://dev.altconnects.com/capital_remittances/19644) | 4,024,000.00 | 4,024,000.00 |
| ✓ | (check) Coastal Pension Trust: Due = Call + Other − Collected | Due Amount | [capital_remittances/19644](https://dev.altconnects.com/capital_remittances/19644) | 0.00 | 0.00 |
| ✓ | (check) Collected on the call = the remittances' | Collected Amount | [capital_calls/1347](https://dev.altconnects.com/capital_calls/1347) | 10,030,000.00 | 10,030,000.00 |

**04/20/2026 · JE #22 — Opening accrued expenses paid**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Accrued expenses | Debit | [fund_ledger_journals/22](https://dev.altconnects.com/fund_ledger_journals/22) | 500,000.00 | 500,000.00 |
| ✓ | HDFC Current A/c 0123 | Credit | [fund_ledger_journals/22](https://dev.altconnects.com/fund_ledger_journals/22) | 500,000.00 | 500,000.00 |

**04/25/2026 · Collections — Drawdown 2**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | HDFC Current A/c 0123 | Remittance Payments · Amount on 04/25/2026 | [capital_remittances/19643](https://dev.altconnects.com/capital_remittances/19643) | 6,006,000.00 | 6,006,000.00 |
| ✓ | Drawdown receivable | Remittance Payments · Amount on 04/25/2026 | [capital_remittances/19643](https://dev.altconnects.com/capital_remittances/19643) | 6,006,000.00 | 6,006,000.00 |

**04/30/2026 · Collections — Drawdown 2**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | HDFC Current A/c 0123 | Remittance Payments · Amount on 04/30/2026 | [capital_remittances/19644](https://dev.altconnects.com/capital_remittances/19644) | 3,000,000.00 | 3,000,000.00 |
| ✓ | Drawdown receivable | Remittance Payments · Amount on 04/30/2026 | [capital_remittances/19644](https://dev.altconnects.com/capital_remittances/19644) | 3,000,000.00 | 3,000,000.00 |

**05/10/2026 · Purchase — Aurora Fintech**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Investments – cost | Amount | [portfolio_investments/2659](https://dev.altconnects.com/portfolio_investments/2659) | 8,000,000.00 | 8,000,000.00 |
| ✓ | HDFC Current A/c 0123 | Amount | [portfolio_investments/2659](https://dev.altconnects.com/portfolio_investments/2659) | 8,000,000.00 | 8,000,000.00 |

**05/20/2026 · Sale — Northwind Logistics**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | HDFC Current A/c 0123 | Amount − Exit cost | [portfolio_investments/2660](https://dev.altconnects.com/portfolio_investments/2660) | 17,300,000.00 | 17,300,000.00 |
| ✓ | Investments – cost | Cost of Sold | [portfolio_investments/2660](https://dev.altconnects.com/portfolio_investments/2660) | 15,000,000.00 | 15,000,000.00 |
| ✓ | Realised gain on investments | Gain | [portfolio_investments/2660](https://dev.altconnects.com/portfolio_investments/2660) | 2,500,000.00 | 2,500,000.00 |
| ✓ | Deal and exit costs | Exit cost | [portfolio_investments/2660](https://dev.altconnects.com/portfolio_investments/2660) | 200,000.00 | 200,000.00 |

**06/05/2026 · Distribution — Distribution 1**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Distributions to unitholders | Gross Payable (sum) | [capital_distribution_payments/10909](https://dev.altconnects.com/capital_distribution_payments/10909), [capital_distribution_payments/10910](https://dev.altconnects.com/capital_distribution_payments/10910) | 5,000,000.00 | 5,000,000.00 |
| ✓ | HDFC Current A/c 0123 | Net Payable (sum) | [capital_distribution_payments/10909](https://dev.altconnects.com/capital_distribution_payments/10909), [capital_distribution_payments/10910](https://dev.altconnects.com/capital_distribution_payments/10910) | 4,200,000.00 | 4,200,000.00 |
| ✓ | TDS payable | Other Account Entries · Tax (sum) | [capital_distribution_payments/10909](https://dev.altconnects.com/capital_distribution_payments/10909), [capital_distribution_payments/10910](https://dev.altconnects.com/capital_distribution_payments/10910) | 200,000.00 | 200,000.00 |
| ✓ | Unit capital contributed | Reinvestment Account Entries (sum) | [capital_distribution_payments/10909](https://dev.altconnects.com/capital_distribution_payments/10909), [capital_distribution_payments/10910](https://dev.altconnects.com/capital_distribution_payments/10910) | 500,000.00 | 500,000.00 |
| ✓ | Carry payable | Other Account Entries · Carry Paid in distribution (sum) | [capital_distribution_payments/10909](https://dev.altconnects.com/capital_distribution_payments/10909), [capital_distribution_payments/10910](https://dev.altconnects.com/capital_distribution_payments/10910) | 100,000.00 | 100,000.00 |
| ✓ | (check) Banyan Family Office: Net = Gross − fee rows | Net Payable | [capital_distribution_payments/10909](https://dev.altconnects.com/capital_distribution_payments/10909) | 2,820,000.00 | 2,820,000.00 |
| ✓ | (check) Banyan Family Office: Net Income = Income − Tax − Expense | Net Income | [capital_distribution_payments/10909](https://dev.altconnects.com/capital_distribution_payments/10909) | 2,820,000.00 | 2,820,000.00 |
| ✓ | (check) Coastal Pension Trust: Net = Gross − fee rows | Net Payable | [capital_distribution_payments/10910](https://dev.altconnects.com/capital_distribution_payments/10910) | 1,380,000.00 | 1,380,000.00 |
| ✓ | (check) Coastal Pension Trust: Net Income = Income − Tax − Expense | Net Income | [capital_distribution_payments/10910](https://dev.altconnects.com/capital_distribution_payments/10910) | 1,880,000.00 | 1,880,000.00 |
| ✓ | (check) Gross Distribution = payments' Gross Payable | Gross Distribution | [capital_distributions/482](https://dev.altconnects.com/capital_distributions/482) | 5,000,000.00 | 5,000,000.00 |
| ✓ | (check) Net Distribution = payments' Net Payable | Net Distribution | [capital_distributions/482](https://dev.altconnects.com/capital_distributions/482) | 4,200,000.00 | 4,200,000.00 |
| ✗ | (check) Kept back · TDS = payments' rows | Kept back from the gross · TDS | [capital_distributions/482](https://dev.altconnects.com/capital_distributions/482) | — | 200,000.00 |
| ✗ | (check) Kept back · Carry Paid in distribution = payments' rows | Kept back from the gross · Carry Paid in distribution | [capital_distributions/482](https://dev.altconnects.com/capital_distributions/482) | — | 100,000.00 |
| ✗ | (check) Kept back · Reinvested in the fund = payments' rows | Kept back from the gross · Reinvested in the fund | [capital_distributions/482](https://dev.altconnects.com/capital_distributions/482) | — | 500,000.00 |

**06/30/2026 · Entry: Fees · GST on Mgmt Fee**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Management fee (incl. GST) | Amount | [account_entries/1639933](https://dev.altconnects.com/account_entries/1639933) | 90,000.00 | 90,000.00 |
| ✓ | Management fee payable | Amount (other side: Management fee payable) | [account_entries/1639933](https://dev.altconnects.com/account_entries/1639933), [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | 90,000.00 | 90,000.00 |
| ✓ | (check) mapping rule Fees · GST on Mgmt Fee | Goes to | [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | Management fee (incl. GST) | Management fee (incl. GST) |

**06/30/2026 · Entry: Fees · Management Fee**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Management fee (incl. GST) | Amount | [account_entries/1639932](https://dev.altconnects.com/account_entries/1639932) | 500,000.00 | 500,000.00 |
| ✓ | Management fee payable | Amount (other side: Management fee payable) | [account_entries/1639932](https://dev.altconnects.com/account_entries/1639932), [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | 500,000.00 | 500,000.00 |
| ✓ | (check) mapping rule Fees · Management Fee | Goes to | [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | Management fee (incl. GST) | Management fee (incl. GST) |

**06/30/2026 · Entry: Income · Interest**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Interest income | Amount | [account_entries/1639936](https://dev.altconnects.com/account_entries/1639936) | 120,000.00 | 120,000.00 |
| ✓ | HDFC Current A/c 0123 | Amount (other side: HDFC Current A/c 0123) | [account_entries/1639936](https://dev.altconnects.com/account_entries/1639936), [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | 120,000.00 | 120,000.00 |
| ✓ | (check) mapping rule Income · Interest | Goes to | [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | Interest income | Interest income |

**06/30/2026 · Entry: Non Deal Expense · Audit Fees**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Professional fees | Amount | [account_entries/1639934](https://dev.altconnects.com/account_entries/1639934) | 150,000.00 | 150,000.00 |
| ✓ | HDFC Current A/c 0123 | Amount (other side: HDFC Current A/c 0123) | [account_entries/1639934](https://dev.altconnects.com/account_entries/1639934), [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | 150,000.00 | 150,000.00 |
| ✓ | (check) mapping rule Non Deal Expense · Audit Fees | Goes to | [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | Professional fees | Professional fees |

**06/30/2026 · Entry: Non Deal Expense · Bank Charges**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Bank and custody charges | Amount | [account_entries/1639935](https://dev.altconnects.com/account_entries/1639935) | 5,000.00 | 5,000.00 |
| ✓ | HDFC Current A/c 0123 | Amount (other side: HDFC Current A/c 0123) | [account_entries/1639935](https://dev.altconnects.com/account_entries/1639935), [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | 5,000.00 | 5,000.00 |
| ✓ | (check) mapping rule Non Deal Expense · Bank Charges | Goes to | [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | Bank and custody charges | Bank and custody charges |

**07/05/2026 · Collections — Drawdown 2**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | HDFC Current A/c 0123 | Remittance Payments · Amount on 07/05/2026 | [capital_remittances/19644](https://dev.altconnects.com/capital_remittances/19644) | 1,024,000.00 | 1,024,000.00 |
| ✓ | Drawdown receivable | Remittance Payments · Amount on 07/05/2026 | [capital_remittances/19644](https://dev.altconnects.com/capital_remittances/19644) | 1,024,000.00 | 1,024,000.00 |

**07/07/2026 · JE #25 — TDS on Distribution 1 deposited**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | TDS payable | Debit | [fund_ledger_journals/25](https://dev.altconnects.com/fund_ledger_journals/25) | 200,000.00 | 200,000.00 |
| ✓ | HDFC Current A/c 0123 | Credit | [fund_ledger_journals/25](https://dev.altconnects.com/fund_ledger_journals/25) | 200,000.00 | 200,000.00 |

**07/10/2026 · JE #24 — Management fee paid**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Management fee payable | Debit | [fund_ledger_journals/24](https://dev.altconnects.com/fund_ledger_journals/24) | 590,000.00 | 590,000.00 |
| ✓ | HDFC Current A/c 0123 | Credit | [fund_ledger_journals/24](https://dev.altconnects.com/fund_ledger_journals/24) | 590,000.00 | 590,000.00 |

**07/12/2026 · JE #26 — Carry paid to the GP**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Carry payable | Debit | [fund_ledger_journals/26](https://dev.altconnects.com/fund_ledger_journals/26) | 100,000.00 | 100,000.00 |
| ✓ | HDFC Current A/c 0123 | Credit | [fund_ledger_journals/26](https://dev.altconnects.com/fund_ledger_journals/26) | 100,000.00 | 100,000.00 |

**07/15/2026 · JE #27 — Stamp duty paid onward**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Other fees collected | Debit | [fund_ledger_journals/27](https://dev.altconnects.com/fund_ledger_journals/27) | 10,000.00 | 10,000.00 |
| ✓ | HDFC Current A/c 0123 | Credit | [fund_ledger_journals/27](https://dev.altconnects.com/fund_ledger_journals/27) | 10,000.00 | 10,000.00 |

**07/20/2026 · JE #28 — Legal opinion fee paid**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Professional fees | Debit | [fund_ledger_journals/28](https://dev.altconnects.com/fund_ledger_journals/28) | 300,000.00 | 300,000.00 |
| ✓ | HDFC Current A/c 0123 | Credit | [fund_ledger_journals/28](https://dev.altconnects.com/fund_ledger_journals/28) | 300,000.00 | 300,000.00 |

**07/25/2026 · JE #29 — Reversal of journal #28: Legal opinion fee paid**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Professional fees | Credit | [fund_ledger_journals/29](https://dev.altconnects.com/fund_ledger_journals/29) | 300,000.00 | 300,000.00 |
| ✓ | HDFC Current A/c 0123 | Debit | [fund_ledger_journals/29](https://dev.altconnects.com/fund_ledger_journals/29) | 300,000.00 | 300,000.00 |

**07/25/2026 · JE #30 — Legal opinion fee paid (corrected)**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Professional fees | Debit | [fund_ledger_journals/30](https://dev.altconnects.com/fund_ledger_journals/30) | 30,000.00 | 30,000.00 |
| ✓ | HDFC Current A/c 0123 | Credit | [fund_ledger_journals/30](https://dev.altconnects.com/fund_ledger_journals/30) | 30,000.00 | 30,000.00 |

**08/15/2026 · Distribution — Distribution 2**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | HDFC Current A/c 0123 | Net Payable (sum) | [capital_distribution_payments/10911](https://dev.altconnects.com/capital_distribution_payments/10911), [capital_distribution_payments/10912](https://dev.altconnects.com/capital_distribution_payments/10912) | 2,000,000.00 | 2,000,000.00 |
| ✓ | Return of capital | Gross Payable where Distribution Type = Return of capital | [capital_distribution_payments/10911](https://dev.altconnects.com/capital_distribution_payments/10911), [capital_distribution_payments/10912](https://dev.altconnects.com/capital_distribution_payments/10912) | 2,000,000.00 | 2,000,000.00 |
| ✓ | (check) Banyan Family Office: Net = Gross − fee rows | Net Payable | [capital_distribution_payments/10911](https://dev.altconnects.com/capital_distribution_payments/10911) | 1,200,000.00 | 1,200,000.00 |
| ✓ | (check) Banyan Family Office: Net Income = Income − Tax − Expense | Net Income | [capital_distribution_payments/10911](https://dev.altconnects.com/capital_distribution_payments/10911) | 1,200,000.00 | 1,200,000.00 |
| ✓ | (check) Coastal Pension Trust: Net = Gross − fee rows | Net Payable | [capital_distribution_payments/10912](https://dev.altconnects.com/capital_distribution_payments/10912) | 800,000.00 | 800,000.00 |
| ✓ | (check) Coastal Pension Trust: Net Income = Income − Tax − Expense | Net Income | [capital_distribution_payments/10912](https://dev.altconnects.com/capital_distribution_payments/10912) | 800,000.00 | 800,000.00 |
| ✓ | (check) Gross Distribution = payments' Gross Payable | Gross Distribution | [capital_distributions/483](https://dev.altconnects.com/capital_distributions/483) | 2,000,000.00 | 2,000,000.00 |
| ✓ | (check) Net Distribution = payments' Net Payable | Net Distribution | [capital_distributions/483](https://dev.altconnects.com/capital_distributions/483) | 2,000,000.00 | 2,000,000.00 |

**09/30/2026 · Entry: Fees · GST on Mgmt Fee**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Management fee (incl. GST) | Amount | [account_entries/1640131](https://dev.altconnects.com/account_entries/1640131) | 90,000.00 | 90,000.00 |
| ✓ | Management fee payable | Amount (other side: Management fee payable) | [account_entries/1640131](https://dev.altconnects.com/account_entries/1640131), [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | 90,000.00 | 90,000.00 |
| ✓ | (check) mapping rule Fees · GST on Mgmt Fee | Goes to | [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | Management fee (incl. GST) | Management fee (incl. GST) |

**09/30/2026 · Entry: Fees · Management Fee**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Management fee (incl. GST) | Amount | [account_entries/1640130](https://dev.altconnects.com/account_entries/1640130) | 500,000.00 | 500,000.00 |
| ✓ | Management fee payable | Amount (other side: Management fee payable) | [account_entries/1640130](https://dev.altconnects.com/account_entries/1640130), [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | 500,000.00 | 500,000.00 |
| ✓ | (check) mapping rule Fees · Management Fee | Goes to | [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | Management fee (incl. GST) | Management fee (incl. GST) |

**09/30/2026 · Entry: Income · Interest**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Interest income | Amount | [account_entries/1640134](https://dev.altconnects.com/account_entries/1640134) | 130,000.00 | 130,000.00 |
| ✓ | HDFC Current A/c 0123 | Amount (other side: HDFC Current A/c 0123) | [account_entries/1640134](https://dev.altconnects.com/account_entries/1640134), [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | 130,000.00 | 130,000.00 |
| ✓ | (check) mapping rule Income · Interest | Goes to | [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | Interest income | Interest income |

**09/30/2026 · Entry: Non Deal Expense · Audit Fees**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Professional fees | Amount | [account_entries/1640132](https://dev.altconnects.com/account_entries/1640132) | 150,000.00 | 150,000.00 |
| ✓ | HDFC Current A/c 0123 | Amount (other side: HDFC Current A/c 0123) | [account_entries/1640132](https://dev.altconnects.com/account_entries/1640132), [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | 150,000.00 | 150,000.00 |
| ✓ | (check) mapping rule Non Deal Expense · Audit Fees | Goes to | [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | Professional fees | Professional fees |

**09/30/2026 · Entry: Non Deal Expense · Bank Charges**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Bank and custody charges | Amount | [account_entries/1640133](https://dev.altconnects.com/account_entries/1640133) | 10,000.00 | 10,000.00 |
| ✓ | HDFC Current A/c 0123 | Amount (other side: HDFC Current A/c 0123) | [account_entries/1640133](https://dev.altconnects.com/account_entries/1640133), [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | 10,000.00 | 10,000.00 |
| ✓ | (check) mapping rule Non Deal Expense · Bank Charges | Goes to | [financial_statement_mappings](https://dev.altconnects.com/financial_statement_mappings?fund_id=382&view=rules) | Bank and custody charges | Bank and custody charges |

**10/12/2026 · JE #31 — Dividend received from Northwind Logistics**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | HDFC Current A/c 0123 | Debit | [fund_ledger_journals/31](https://dev.altconnects.com/fund_ledger_journals/31) | 150,000.00 | 150,000.00 |
| ✓ | Dividend income | Credit | [fund_ledger_journals/31](https://dev.altconnects.com/fund_ledger_journals/31) | 150,000.00 | 150,000.00 |

**10/20/2026 · Purchase — Saffron Foods**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Investments – cost | Amount | [portfolio_investments/2661](https://dev.altconnects.com/portfolio_investments/2661) | 3,000,000.00 | 3,000,000.00 |
| ✓ | HDFC Current A/c 0123 | Amount | [portfolio_investments/2661](https://dev.altconnects.com/portfolio_investments/2661) | 3,000,000.00 | 3,000,000.00 |

**10/31/2026 · Valuation change since 03/31/2026**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | Fair value adjustment | Σ Unrealized Gain − opening Fair value adjustment | [portfolio_investments/2658](https://dev.altconnects.com/portfolio_investments/2658), [portfolio_investments/2659](https://dev.altconnects.com/portfolio_investments/2659), [portfolio_investments/2661](https://dev.altconnects.com/portfolio_investments/2661), [fund_ledger_journals/21](https://dev.altconnects.com/fund_ledger_journals/21) | 800,000.00 | 800,000.00 |
| ✓ | Change in unrealised gain | Σ Unrealized Gain − opening Fair value adjustment | [portfolio_investments/2658](https://dev.altconnects.com/portfolio_investments/2658), [portfolio_investments/2659](https://dev.altconnects.com/portfolio_investments/2659), [portfolio_investments/2661](https://dev.altconnects.com/portfolio_investments/2661), [fund_ledger_journals/21](https://dev.altconnects.com/fund_ledger_journals/21) | 800,000.00 | 800,000.00 |

**10/31/2026 · Fund and commitment totals**

| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |
|---|---|---|---|--:|--:|
| ✓ | (check) Banyan Family Office: Called = its remittances' Call Amount | Called Amount | [capital_commitments/2880](https://dev.altconnects.com/capital_commitments/2880) | 30,000,000.00 | 30,000,000.00 |
| ✓ | (check) Banyan Family Office: Collected = its remittances' | Collected Amount | [capital_commitments/2880](https://dev.altconnects.com/capital_commitments/2880) | 30,006,000.00 | 30,006,000.00 |
| ✓ | (check) Banyan Family Office: Distributed = its payments' Gross | Distributed Amount | [capital_commitments/2880](https://dev.altconnects.com/capital_commitments/2880) | 4,200,000.00 | 4,200,000.00 |
| ✓ | (check) Coastal Pension Trust: Called = its remittances' Call Amount | Called Amount | [capital_commitments/2881](https://dev.altconnects.com/capital_commitments/2881) | 20,000,000.00 | 20,000,000.00 |
| ✓ | (check) Coastal Pension Trust: Collected = its remittances' | Collected Amount | [capital_commitments/2881](https://dev.altconnects.com/capital_commitments/2881) | 20,024,000.00 | 20,024,000.00 |
| ✓ | (check) Coastal Pension Trust: Distributed = its payments' Gross | Distributed Amount | [capital_commitments/2881](https://dev.altconnects.com/capital_commitments/2881) | 2,800,000.00 | 2,800,000.00 |
| ✓ | (check) fund Committed card = commitments' (₹ Cr) | Committed | [funds/382](https://dev.altconnects.com/funds/382) | 10.00 | 10.00 |
| ✓ | (check) fund Called card = commitments' (₹ Cr) | Called | [funds/382](https://dev.altconnects.com/funds/382) | 5.00 | 5.00 |
| ✓ | (check) fund Collected card = commitments' (₹ Cr) | Collected | [funds/382](https://dev.altconnects.com/funds/382) | 5.00 | 5.00 |
| ✓ | (check) fund Distributed card = commitments' (₹ Cr) | Distributed | [funds/382](https://dev.altconnects.com/funds/382) | 0.70 | 0.70 |
| ✓ | (check) ledger Unit capital = commitments' Called + reinvested | Σ Called Amount + Σ reinvested | [capital_commitments/2880](https://dev.altconnects.com/capital_commitments/2880), [capital_commitments/2881](https://dev.altconnects.com/capital_commitments/2881) | 50,500,000.00 | 50,500,000.00 |
| ✓ | (check) ledger distributions (incl. Return of capital) = commitments' Distributed | Σ Distributed Amount | [capital_commitments/2880](https://dev.altconnects.com/capital_commitments/2880), [capital_commitments/2881](https://dev.altconnects.com/capital_commitments/2881) | 7,000,000.00 | 7,000,000.00 |

---

## 9. Frequently Asked Questions

**Why did the ledger agree with the records while the screens didn't?**
The ledger works its lines out from the detailed records: each remittance, each payment, each trade. Several screens
show *totals* (roll-ups) or *custom fields* kept separately. The showcase builder wrote the detailed records but not
those totals and fields, so only the screens were wrong. A fund built through CapHive's forms and imports fills them
in through callbacks and `CapitalRemittancesCountersJob`.

**Does this mean real funds can have the same problem?**
Not from the ledger's side: it never reads roll-ups. A real fund's roll-ups can drift if an import is interrupted
before its counters job runs. The same job (`CapitalRemittancesCountersJob`) fixes it, and the tie-out would show it
as commitment or fund-card ✗ lines.

**How do I check after changing the showcase data?**
Run `bin/rails fund_ledger:showcase_tieout FUND_ID=… USER_ID=…` ([§5](#5-run-it-yourself)). It only reads. Anything
that doesn't tie is printed with ✗, the screen it read and the two figures.

**Why does the tie-out read the HTML instead of the database?**
Because the complaint was about what a person *sees*. A column can be right while the page hides it (the exit cost
was in the data all along). The HTML is the only test that fails when the page fails.

**What happens to a new showcase fund?**
The builder now writes the fee rows and Net Income, gives the split fields a form type, and runs the roll-ups as its
last step. A fresh build ties without the one-off fix: development fund **396** ("Ledger Showcase Fund (tie-out
check)"), built from the fixed builder, ties **120 / 120**.

**Why does the fund page round to ₹0.01 Cr?**
The fund cards are narrow, so they always show crores to two decimals. The tie-out compares them at that precision. The
exact figures tie on the commitment pages, one line up.
