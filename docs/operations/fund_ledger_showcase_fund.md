# The Ledger Showcase Fund: a guided tour of the fund ledger for someone new

This guide follows one small demo fund from the day it was set up to the end of October 2026. Along the way, every part
of the **fund ledger** is used at least once, and so is every part of producing **financial statements** with the
ledger switched on.

- **Who it's for:** anyone joining fund accounting, operations or client success who has never used the ledger, and
  who may be new to fund accounting itself.
- **What you need to know first:** nothing. Part 1 explains the fund words, the accounting words and the CapHive
  words before the tour uses them.
- **What's real:** every amount, check result and message below is what CapHive produced for this fund. Nothing was
  typed into this doc by hand.

> **Every figure ties to a screen.** Each ledger line of this fund has been checked against the figure shown on the
> page it came from (call, remittances, distribution payments, sale, entries, journals, commitments and the fund page):
> [The Ledger Showcase Fund: tick and tie](fund_ledger_showcase_tieout.md). It lists what didn't tie at first and how
> each was fixed, and has a read-only task to re-run the check.

---

## Contents

**Start here**
- [How to read this guide](#how-to-read-this-guide)
- [Concepts index](#concepts-index): every concept in this guide, with a link to where it's explained

**Part 1: Background**
1. [How a fund works, in five minutes](#1-how-a-fund-works-in-five-minutes)
2. [Financial statements, in five minutes](#2-financial-statements-in-five-minutes)
3. [Double entry, in five minutes](#3-double-entry-in-five-minutes)
4. [What the fund ledger adds](#4-what-the-fund-ledger-adds)
   - [Three words to know first: account entry, mapping rule, offset account](#three-words-to-know-first-account-entry-mapping-rule-offset-account)
   - [The relationship, drawn](#the-relationship-drawn)
   - [Worked out each time, never stored](#worked-out-each-time-never-stored)
   - [The four sources, and who does what](#the-four-sources-and-who-does-what)
   - [The posting rules](#the-posting-rules-what-caphive-works-out-for-each-event), [system accounts](#system-accounts-the-jobs-the-posting-rules-write-to) and [how a posting rule works](#how-a-posting-rule-works-inputs-the-steps-outputs)
   - [Splits](#splits-how-a-split-changes-a-posted-line) · [A journal's life](#a-journals-life-draft-to-approved)
   - [From lines to a statement figure](#from-lines-to-a-statement-figure)
   - [What each check compares](#what-each-check-compares)
   - [Time: start date, opening balance, periods and locks](#time-start-date-opening-balance-periods-and-locks)
   - [The four sources, worked through](#the-four-sources-worked-through)
5. [CapHive's ledger words](#5-caphives-ledger-words)

**Part 2: Meet the fund**
6. [The Ledger Showcase Fund in one picture](#6-the-ledger-showcase-fund-in-one-picture)

**Part 3: The tour**
7. [Before the ledger: the fund's statements-only past](#7-before-the-ledger-the-funds-statements-only-past)
8. [Setting the ledger up: the six steps](#8-setting-the-ledger-up-the-six-steps)
9. [Q1 FY27 (April–June 2026): every kind of event, then the first close](#9-q1-fy27-apriljune-2026-every-kind-of-event-then-the-first-close)
10. [Switching the ledger off and on again](#10-switching-the-ledger-off-and-on-again)
11. [Q2 FY27 (July–September 2026): clearing what Q1 left owing](#11-q2-fy27-julyseptember-2026-clearing-what-q1-left-owing)
12. [October 2026: a period still open](#12-october-2026-a-period-still-open)

**Part 4: Reference**
13. [Every journal voucher in the fund](#13-every-journal-voucher-in-the-fund)
14. [The four splits](#14-the-four-splits)
15. [The Day book and the downloads](#15-the-day-book-and-the-downloads)
16. [Every refusal: what CapHive said, why, and what to do](#16-every-refusal-what-caphive-said-why-and-what-to-do)
17. [What this fund does not show, and why](#17-what-this-fund-does-not-show-and-why)
18. [Issues found while building it](#18-issues-found-while-building-it)
19. [Who did what, and who was told](#19-who-did-what-and-who-was-told)
20. [Building it again](#20-building-it-again)
21. [Frequently Asked Questions](#21-frequently-asked-questions)

---

## Concepts index

Every concept this guide uses. Click a concept to jump to where it's explained; the last column says where in the
fund you can see it.

**Fund words**

| Concept | In one line | In this fund |
|---|---|---|
| [Commitment](#the-words) | What an investor promised to put in over the fund's life | Banyan 600, Coastal 400 |
| [Capital call (drawdown)](#the-words) | The fund asking investors to pay part of what they promised | Drawdown 2, 10% |
| [Collection](#the-words) | An investor paying a call | Banyan pays 60.06 |
| [Receivable](#the-words) | Money owed to the fund that hasn't arrived | Coastal's 10.24 at 30/06 |
| [Other Fees](#the-words) | Charges added on top of a call: stamp duty, default interest | 0.30 on Drawdown 2 |
| [Distribution, gross and net](#the-words) | Paying investors back; gross before anything is kept back, net what arrives | Distribution 1: 50 gross, 42 net |
| [TDS](#the-words) | Tax kept back from a payment and deposited with the government | 2.00 from Distribution 1 |
| [Carry](#the-words) | The manager's share of profits, often kept back from distributions | 1.00 from Distribution 1 |
| [Return of capital](#the-words) | Giving back money investors put in, as opposed to paying out profit | Distribution 2: 20 |
| [Cost, valuation, realised and unrealised gain](#the-words) | What was paid, what it's worth, profit locked in by selling, profit on paper | Northwind sale: +25 realised |
| [NAV](#the-words) | Everything owned minus everything owed: the investors' stake | 476.95 at 30/06 |

**Statements and accounting**

| Concept | In one line | In this fund |
|---|---|---|
| [Balance Sheet](#the-balance-sheet) | Owns = owes + investors' capital, at a date | [At each period end](#where-the-fund-stands-at-each-period-end-balance-sheet) |
| [P&L](#the-pl) | Income minus expenses for a period | [Q1: 11.95](#q1s-profit-1195) |
| [Closing a period: generate, check, lock](#the-close-from-draft-to-locked) | Draft statements, automatic checks, then frozen | [Q1's close](#q1-close-step-1-generating-the-statements) |
| [Double entry](#3-double-entry-in-five-minutes) | Every event changes two things, and the lines add up to zero | [One distribution, five lines](#worked-example-one-distribution-five-lines) |
| [Account types](#accounts-and-their-types) | Asset, liability, capital, income, expense: which part of the statements | — |
| [Debit and credit](#debit-and-credit) | The two sides; which one raises which type of account | Journal form, Day book |
| [Statements only (ledger off)](#before-the-ledger-statements-only) | Statements built from uploads alone | [The fund's past](#7-before-the-ledger-the-funds-statements-only-past) |

**Uploads: how an uploaded figure reaches the statements**

| Concept | In one line | In this fund |
|---|---|---|
| [Account entry (AE)](#1-account-entry-ae) | One uploaded row: entry type, name, date, amount | "Non Deal Expense · Audit Fees · 1.50" |
| [Statement account](#2-mapping-rule) | One line of the statements | Professional fees |
| [Mapping rule](#2-mapping-rule) | Rows with this entry type + name go on this statement account: gives line 1 | Audit Fees → Professional fees |
| [Excluded and Unmapped](#2-mapping-rule) | Deliberately left off; or no rule matches yet | NAV, bank balance excluded |
| [Offset account](#3-offset-account-with-the-ledger-only) | Where the other side of an account's uploads goes: gives line 2 | Professional fees → Bank |
| [How they fit together](#the-relationship-drawn) | Entry → mapping rule → account → offset account | [Source 2](#source-2-uploaded-account-entries-two-bills-one-paid-and-one-owed) |
| [Flip sign, tax type](#step-3-offset-accounts-paid-or-owed) | Turn negative uploads into costs; tag income for tax reporting | Bank charges; Interest → Interest |

**The ledger itself**

| Concept | In one line | In this fund |
|---|---|---|
| [Fund ledger](#with-the-ledger-caphive-works-out-both-sides) | CapHive works out both sides of every event | Switched on 01/04/2026 |
| [Worked out, not stored](#worked-out-each-time-never-stored) | Lines are computed from the records every time, never saved | Refusal 21: a locked-period correction |
| [The four sources](#the-four-sources-and-who-does-what) | CapHive records, uploads, journals, splits | [Each with one real event](#the-four-sources-worked-through) |
| [From lines to a statement figure](#from-lines-to-a-statement-figure) | Balance Sheet: opening + lines = closing; P&L: the period's lines added up, then into capital | Bank 95 + 135.71 = 230.71 |
| [Posting rule](#the-posting-rules-what-caphive-works-out-for-each-event) | Built-in recipe that turns a CapHive record into balanced lines. Not a mapping rule | Banyan's payment |
| [How a posting rule works](#how-a-posting-rule-works-inputs-the-steps-outputs) | Record → recipe on jobs → the fund's accounts → splits → lines | Distribution 1, step by step |
| [System account](#system-accounts-the-jobs-the-posting-rules-write-to) | One of 11 fixed jobs (Bank, Drawdown receivable…) and which account does it | Bank = HDFC Current A/c 0123 |
| [Split](#splits-how-a-split-changes-a-posted-line) | Moves part of a posted line to an account the fund picks | [Carry → Carry payable](#source-4-splits-carry-kept-back-from-distribution-1) |
| [Ledger start date](#time-start-date-opening-balance-periods-and-locks) | First day the ledger counts | 01/04/2026 |
| [Opening balance](#step-5-opening-balance-jv-21-dated-31032026) | The audited Balance Sheet the day before the start date | JV #21 |
| [Conflict](#step-6-conflicts-then-switch-on) | An old mapping rule that would count ledger figures twice | Bank balance and gain uploads |
| [Switching on and off](#10-switching-the-ledger-off-and-on-again) | Turning the ledger on or off for the fund; only freely while nothing is locked | Q1 off and on |

**Journals**

| Concept | In one line | In this fund |
|---|---|---|
| [Journal voucher](#source-3-journal-vouchers-paying-the-manager-jv-24) | Lines typed for what CapHive has no record of; no mapping rule, no offset | JV #24 |
| [Maker–checker](#5-caphives-ledger-words) | The preparer can never approve; a second person must | FM21 User prepares, FM7 User1 approves |
| [A journal's life](#a-journals-life-draft-to-approved) | Draft → waiting → approved, or rejected back to draft | October's #32, #33, #34 |
| [Reversal](#q2-c-correcting-an-approved-journal-jv-28--29--30) | Approved journals are never edited: reverse, then re-enter | JV #28 → #29 → #30 |
| [Importing from Excel](#q2-b-importing-journals-from-excel-jv-25-26-and-one-refused) | Many journals at once; each whole or not at all; never twice | JV #25, #26; J-COURIER refused |

**Checks, locking and reports**

| Concept | In one line | In this fund |
|---|---|---|
| [The checks](#what-each-check-compares) | Balance, NAV and capital tie-outs, roll-forward, bank reconciliation, continuity | Q1, Q2, October |
| [Bank statement balance and bank reconciliation](#what-each-check-compares) | The real bank's balance, compared with CapHive's bank | Q1: ₹10,000 apart |
| [Locking with a reason](#q1-close-step-3-locking-with-a-reason) | A warning makes Lock ask why; the reason stays with the figures | Q1 |
| [What a lock freezes](#time-start-date-opening-balance-periods-and-locks) | Figures frozen; lines still worked out from today's records; no regenerating or approving into it | Q1, Q2 |
| [Continuity](#time-start-date-opening-balance-periods-and-locks) | Each opening must equal the last locked closing | Q2 passes; refusal 21 fails |
| [Audit support as locked](#q1-close-step-4-audit-support-filed-automatically) | The Excel filed at lock: the lines exactly as they were | Q1 and Q2 |
| [Portfolio income warning](#what-each-check-compares) | A reminder that dividends from portfolio companies need a journal | Northwind's dividend, JV #31 |
| [This period card](#the-this-period-card-mid-close) | The Overview's checklist for closing the newest period | October, mid-close |
| [Day book, drill-down, trial balance](#15-the-day-book-and-the-downloads) | Every transaction with both sides; the lines behind a figure; every account's movements | 30 transactions |

---

## How to read this guide

**The parts build on each other.** Read them in order the first time.

```mermaid
flowchart LR
  P1["Part 1<br/>Background<br/>fund words, statements,<br/>double entry, the ledger"] --> P2["Part 2<br/>Meet the fund<br/>investors, holdings,<br/>people, timeline"]
  P2 --> P3["Part 3<br/>The tour<br/>setup, Q1, switch off/on,<br/>Q2, October"]
  P3 --> P4["Part 4<br/>Reference<br/>journals, splits, Day book,<br/>refusals, issues, FAQs"]
```

**Every step in the tour (Part 3) is laid out the same way:**

| Label | What it tells you |
|---|---|
| **Context** | Where things stand just before the step, and what led to it |
| **What we did** | The actual clicks or the real-world event |
| **Why** | The business reason: what would go wrong, or be missing, without this step |
| **What happened** | What CapHive did in response, with the figures |
| **If it's refused** | What CapHive said when something was missing or wrong, and how to fix it. Only where a refusal was met |

**Amounts and dates:**
- Amounts are in **₹ lakh** unless they show the ₹ sign. One lakh is ₹1,00,000, so 60.06 means ₹60,06,000.
- CapHive's own messages show full rupees. "₹2,30,71,000.00" is the same amount as 230.71 lakh.
- Dates are dd/mm/yyyy, so 05/07/2026 is 5 July 2026.
- The fund's financial year runs April to March. **FY27** is 01/04/2026 to 31/03/2027. **Q1 FY27** is April to June
  2026, and **Q2 FY27** is July to September 2026.

**Where to find the fund:**

| What | Value |
|---|---|
| Site | **Staging**: https://dev.altconnects.com |
| Firm (entity) | **Demo Fund**, entity id **157** |
| Fund | **Ledger Showcase Fund**, fund id **382** |
| How to open it | Sidebar → **Funds** → **Ledger Showcase Fund** → **Financials ▾ → Statements** → **Ledger** tab |
| Person who prepares | **FM21 User** (user 379, finance@caphive.com): prepares journals, uploads, generates statements |
| Person who approves | **FM7 User1** (user 103, fm1@demofund.com): approves journals and locks statements |

**Links into the app** (staging, https://dev.altconnects.com). Sign in as FM21 User first; open the approver's pages as FM7 User1.

| Page | What you'll see there | Link |
|---|---|---|
| The fund | The fund's own page | [/funds/382](https://dev.altconnects.com/funds/382) |
| Ledger → Overview | Switch on/off, the This period card, system accounts, **Posting rules** (splits) | [/fund_ledger_setting?fund_id=382](https://dev.altconnects.com/fund_ledger_setting?fund_id=382) |
| Ledger → Settings | Start date, bank statement balance | [/fund_ledger_setting/edit?fund_id=382](https://dev.altconnects.com/fund_ledger_setting/edit?fund_id=382) |
| Ledger → Journal vouchers | Every journal, with its status | [/fund_ledger_journals?fund_id=382](https://dev.altconnects.com/fund_ledger_journals?fund_id=382) |
| Ledger → Day book | Every transaction, both sides | [/fund_ledger_transactions?fund_id=382](https://dev.altconnects.com/fund_ledger_transactions?fund_id=382) |
| Setup wizard (all six steps) | One step per screen | [step 1](https://dev.altconnects.com/fund_ledger_setup?fund_id=382&step=accounts) · [2](https://dev.altconnects.com/fund_ledger_setup?fund_id=382&step=system_accounts) · [3](https://dev.altconnects.com/fund_ledger_setup?fund_id=382&step=offsets) · [4](https://dev.altconnects.com/fund_ledger_setup?fund_id=382&step=start_date) · [5](https://dev.altconnects.com/fund_ledger_setup?fund_id=382&step=opening) · [6](https://dev.altconnects.com/fund_ledger_setup?fund_id=382&step=review) |
| Mapping tab | Statement accounts and mapping rules | [/financial_statement_mappings?fund_id=382](https://dev.altconnects.com/financial_statement_mappings?fund_id=382) |
| Statements tab | The three statement sets | [/financial_statements?fund_id=382](https://dev.altconnects.com/financial_statements?fund_id=382) |
| Q1 FY27 statements (locked, with a reason) | Statement set 18 | [/financial_statements/9](https://dev.altconnects.com/financial_statements/9) |
| Q2 FY27 statements (locked, clean) | Statement set 19 | [/financial_statements/10](https://dev.altconnects.com/financial_statements/10) |
| October 2026 statements (draft) | Statement set 20 | [/financial_statements/11](https://dev.altconnects.com/financial_statements/11) |
| Account entries (the uploads) | Every uploaded entry | [/account_entries?fund_id=382](https://dev.altconnects.com/account_entries?fund_id=382) |
| Capital calls | Drawdown 1 and 2 | [/capital_calls?fund_id=382](https://dev.altconnects.com/capital_calls?fund_id=382) |
| Distributions | Distribution 1 and 2 | [/capital_distributions?fund_id=382](https://dev.altconnects.com/capital_distributions?fund_id=382) |
| Portfolio | Northwind, Aurora, Saffron | [/portfolio_investments?fund_id=382](https://dev.altconnects.com/portfolio_investments?fund_id=382) |

Further links sit next to each step in the tour: look for **Open in the app**.

> **Screen words and dates:** this guide uses the India site's words: **Bank**, **Journal voucher**, **Day book**, and
> dd/mm/yyyy dates. Staging runs as the US site, so its screens say **Cash**, **Journal entry** and **Journal report**
> for the same things, and show dates as mm/dd/yyyy (01/04/2026 here is 04/01/2026 there). See
> [Terms in India and the US](../user_guides/fund_ledger_user_guide.md#terms-in-india-and-the-us).

The site's own help pages are the [Fund Ledger User Guide](../user_guides/fund_ledger_user_guide.md) and the
[Financial Statements User Guide](../user_guides/financial_statements_user_guide.md).

---


# Part 1: Background

## 1. How a fund works, in five minutes

### The idea

A fund pools money from **investors**. A **manager** invests that money in companies and, when it sells, pays the
money back to the investors.

```mermaid
flowchart LR
  LP["Investors (LPs)<br/>promise money"] -->|"1 Capital call:<br/>'please pay 10%'"| F["The fund<br/>(its bank account)"]
  F -->|"2 Buys shares"| C["Portfolio companies"]
  C -->|"3 Sale proceeds,<br/>dividends"| F
  F -->|"4 Distribution:<br/>money paid back"| LP
  GP["The manager (GP)"] -.->|"runs the fund,<br/>charges a fee"| F
```

### The words

| Word | Plain meaning | In this fund |
|---|---|---|
| **AIF** | Alternative Investment Fund, the Indian legal form for private equity and venture funds | Ledger Showcase Fund is an Indian AIF |
| **GP / manager** | The firm that runs the fund and chooses the investments | Demo Fund |
| **LP / investor** | Someone who has put money into the fund | Banyan Family Office and Coastal Pension Trust |
| **Commitment** | The total an investor has promised to put in over the fund's life. It's paid in parts, when asked | Banyan 600, Coastal 400: 1,000 in all |
| **Capital call (drawdown)** | The fund asking investors to pay part of what they promised, by a due date | Drawdown 2 asked for 10% of each commitment |
| **Collection** | An investor actually paying a call | Banyan paid 60.06 on 25/04/2026 |
| **Receivable** | Money someone owes the fund that hasn't arrived yet | Coastal still owed 10.24 at 30/06/2026 |
| **Other Fees** | Small charges added on top of a call: stamp duty, or default interest for paying an earlier call late | 0.30 on Drawdown 2 |
| **Portfolio holding** | Shares the fund owns in a company | Northwind Logistics, Aurora Fintech, Saffron Foods |
| **CCPS** | Compulsorily Convertible Preference Shares. A kind of share that later turns into ordinary shares | Aurora Fintech CCPS |
| **Cost** | What the fund paid for a holding | Aurora: 80 |
| **Valuation / fair value** | What a holding is worth today. Different from what was paid | Northwind worth 165 at 30/06/2026 |
| **Realised gain** | Profit locked in by actually selling: sale price minus cost | Northwind sale: 175 − 150 = 25 |
| **Unrealised gain (paper gain)** | Profit on holdings not yet sold: value minus cost. It can still go away | 15 at 30/06/2026 |
| **Distribution** | The fund paying money back to investors | Distribution 1: 50 on 05/06/2026 |
| **Gross / net** | Gross is the amount before anything is kept back; net is what actually reaches the investor | Gross 50, net 42 |
| **TDS** | Tax Deducted at Source. Tax the fund must keep back from a payment and deposit with the government | 2.00 kept back from Distribution 1 |
| **Carry (carried interest)** | The manager's share of the fund's profits, often kept back from distributions | 1.00 kept back from Distribution 1 |
| **Reinvestment** | An investor choosing to put part of a distribution straight back into the fund instead of taking it | Coastal reinvested 5.00 |
| **Return of capital** | A distribution that gives back money investors put in, as opposed to paying out profit | Distribution 2: 20 |
| **Management fee** | What the manager charges the fund for running it, usually each quarter, plus GST | 5.00 + 0.90 GST each quarter |
| **NAV** | Net Asset Value: everything the fund owns minus everything it owes. It's what the investors' stake is worth | 476.95 at 30/06/2026 |
| **Lakh** | ₹1,00,000. Indian funds count in lakh and crore (100 lakh) | Every amount in this guide |

### One example

- Banyan promised 600.
- Drawdown 2 asked for 10%, so 60, plus 0.06 of stamp duty: **60.06 due by 15/04/2026**.
- Banyan paid on 25/04/2026, and the fund's bank went up by 60.06.
- Until Banyan paid, the fund was owed 60.06: that's the **receivable**.

---

## 2. Financial statements, in five minutes

### The idea

At the end of each period (here, each quarter), the fund produces **financial statements**. They answer two questions:

1. **Where does the fund stand today?** That's the **Balance Sheet**.
2. **Did it make or lose money this period?** That's the **Profit and loss (P&L)**.

### The Balance Sheet

It has three groups, and they must always balance:

```mermaid
flowchart LR
  A["What the fund OWNS<br/>(assets)<br/>bank, holdings,<br/>money owed to it"] --- EQ["="]
  EQ --- B["What it OWES<br/>(liabilities)<br/>unpaid fees,<br/>tax to deposit"]
  B --- PLUS["+"]
  PLUS --- C["What belongs to the investors<br/>(capital)<br/>money they put in,<br/>less paid back, plus profit"]
```

- **Why it must balance:** whatever the fund owns was paid for either by someone it owes or by its investors.
  There's no third source.
- **This fund at 30/06/2026:** owns 485.95 = owes 9.00 + investors' capital 476.95.

### The P&L

- **Income** (interest, dividends, gains) minus **expenses** (fees, charges) = **profit** for the period.
- The profit belongs to the investors, so it's added to the capital side of the Balance Sheet.
- **This fund in Q1:** income 21.40 − expenses 9.45 = **profit 11.95**.

### The close: from draft to locked

At each period end the team:

1. **Generates** the statements. That produces a draft.
2. **Reviews the checks.** These are automatic tests, for example "does the Balance Sheet balance?" and "does the bank
   agree with the bank statement?"
3. **Locks** the statements once they're right.

Locking freezes the figures. They never change again unless someone deliberately unlocks them. That matters because
locked statements are what investors, auditors and regulators see.

---

## 3. Double entry, in five minutes

### The idea

**Every money event changes two things.** When Banyan pays 60.06:
- the bank goes **up** by 60.06, **and**
- what Banyan owes the fund (the receivable) goes **down** by 60.06.

Accountants call this **double entry**: every event is written as at least two lines that add up to zero, one for each
side. It's how the Balance Sheet stays balanced. If every event is balanced, the total is balanced too.

**Everyday analogy: a bank passbook.** Every line has a date, an amount and who the money came from or went to. The
closing balance is simply the opening balance plus every line. The fund ledger keeps one such passbook for every
account, and each event appears in two (or more) of them at once.

### Accounts and their types

An **account** is one line of the statements: "HDFC Current A/c 0123", "Management fee", "Carry payable". Each account
has a type, and the type decides which part of the statements it appears in:

| Type | Appears in | Examples in this fund |
|---|---|---|
| **Asset** | Balance Sheet: what the fund owns | HDFC Current A/c 0123, Drawdown receivable, Investments – cost, Fair value adjustment |
| **Liability** | Balance Sheet: what it owes | Management fee payable, TDS payable, Carry payable, Accrued expenses, Other fees collected |
| **Capital** | Balance Sheet: what belongs to investors | Unit capital contributed, Distributions to unitholders, Return of capital, Accumulated P&L |
| **Income** | P&L | Interest income, Dividend income, Realised gain on investments, Change in unrealised gain |
| **Expense** | P&L | Management fee (incl. GST), Professional fees, Bank and custody charges, Deal and exit costs |

### Debit and credit

On the journal form and in the Day book, CapHive shows each line's amount in a **Debit** or **Credit** column. They're
just the two sides:

| Account type | A **debit** makes it… | A **credit** makes it… |
|---|---|---|
| Asset | go up | go down |
| Expense | go up | go down |
| Liability | go down | go up |
| Capital | go down | go up |
| Income | go down | go up |

- **The rule:** in every transaction, total debits = total credits.
- **In this guide** we mostly write "+" for "goes up" and "−" for "goes down", which is easier to read. The screens
  show the same lines as Debit and Credit.

### Worked example: one distribution, five lines

Distribution 1 paid investors 50 gross on 05/06/2026. Out of that, 2.00 of TDS and 1.00 of carry were kept back, and
Coastal reinvested 5.00. So 42.00 actually left the bank.

| Line | Account (type) | Moves | Debit | Credit | Why |
|---|---|---|---:|---:|---|
| 1 | Distributions to unitholders (capital) | −50 | 50.00 | | Investors were paid 50 of their stake |
| 2 | HDFC Current A/c 0123 (asset) | −42 | | 42.00 | Only 42 actually left the bank |
| 3 | TDS payable (liability) | +2 | | 2.00 | 2 is now owed to the government |
| 4 | Carry payable (liability) | +1 | | 1.00 | 1 is now owed to the manager |
| 5 | Unit capital contributed (capital) | +5 | | 5.00 | Coastal's 5 went straight back in as new capital |
| | **Total** | | **50.00** | **50.00** | Balanced |

---

## 4. What the fund ledger adds

### Before the ledger: "statements only"

Without the ledger, CapHive builds statements only from **account entries** (rows of figures the team uploads), placed on
the statements by **mapping rules**. Both words are explained properly just below, in "Three words to know first".

> **How statements are built from account entries alone** is explained in the
> [Financial Statements User Guide](../user_guides/financial_statements_user_guide.md). New to it? Read these three
> parts first:
> - [The idea in plain words](../user_guides/financial_statements_user_guide.md#the-idea-in-plain-words): entries,
>   statement accounts and mapping, explained as a seating plan.
> - [Mapping account entries to accounts](../user_guides/financial_statements_user_guide.md#mapping-account-entries-to-accounts):
>   the kinds of rule, and what "Excluded" and "Unmapped" mean.
> - [Generating statements for a period](../user_guides/financial_statements_user_guide.md#generating-statements-for-a-period):
>   how CapHive adds the entries up into a Balance Sheet and P&L.
>
> Everything below describes what the ledger **adds** on top of that.

- **What the team had to upload:** every number, including the bank balance, the gains and every Balance Sheet figure.
- **The problem:** an uploaded bank balance is just a number. Nothing proves it agrees with the calls, collections and
  distributions CapHive already holds, and nothing catches a missing payment.

### Three words to know first: account entry, mapping rule, offset account

Everything about uploads in this guide uses these three words.
- **Account entry** and **mapping rule** exist with or without the ledger.
- **Offset account** is what the ledger adds.

#### 1. Account entry (AE)

**What it is:** one row of figures the fund's team uploads into CapHive. It's how CapHive learns about anything it has
no record of: a bill, bank interest, the bank's balance, the NAV.

**What one row holds:**

| Field | Example | Meaning |
|---|---|---|
| Entry type | Non Deal Expense | The kind of figure: a fee, an expense, income, a balance |
| Name | Audit Fees | What it is, in the team's own words |
| Reporting date | 30/06/2026 | The date it belongs to |
| Amount | 1.50 | How much |

**Fund 382's expense and income rows for Q1** (all dated 30/06/2026):

| Entry type | Name | Amount |
|---|---|---:|
| Non Deal Expense | Audit Fees | 1.50 |
| Non Deal Expense | Bank Charges | −0.05 |
| Fees | Management Fee | 5.00 |
| Fees | GST on Mgmt Fee | 0.90 |
| Income | Interest | 1.20 |

> **Open in the app:** [Account entries](https://dev.altconnects.com/account_entries?fund_id=382)

#### 2. Mapping rule

**What it is:** a rule that says *"rows with this entry type and this name go on this line of the statements"*.

**Why it's needed:** the team names its uploads in its own words, and a fund can have hundreds of names. The statements
have only a few dozen lines, called **statement accounts** (Professional fees, Interest income…). Mapping rules connect
the two.

**Example:** the rule "Non Deal Expense · Audit Fees → Professional fees" means the 1.50 audit fee row adds 1.50 to
**Professional fees**.

**What else to know:**
- **Several names can go to one account.** "Fees · Management Fee" and "Fees · GST on Mgmt Fee" both go to Management
  fee (incl. GST), so that line shows 5.90.
- **Excluded:** a rule can deliberately keep rows off the statements. Fund 382 does this for figures it uploads only
  for the checks to compare against, such as the NAV.
- **Unmapped:** a row that no rule matches is listed as Unmapped, never silently dropped. The statements can't be
  locked until every row is mapped or excluded.

```mermaid
flowchart LR
  R1["Row<br/>Non Deal Expense · Audit Fees · 1.50"] -->|"mapping rule"| A1["Professional fees<br/>1.50"]
  R2["Row<br/>Fees · Management Fee · 5.00"] -->|"mapping rule"| A2["Management fee (incl. GST)<br/>5.90"]
  R3["Row<br/>Fees · GST on Mgmt Fee · 0.90"] -->|"mapping rule"| A2
```

> **Open in the app:** [Mapping tab](https://dev.altconnects.com/financial_statement_mappings?fund_id=382). More detail:
> [Mapping account entries to accounts](../user_guides/financial_statements_user_guide.md#mapping-account-entries-to-accounts).

**Without the ledger, that's the whole story.** Each row lands on one statement account and nothing else happens.
That's one side only, which is why the team also had to upload the bank balance and every Balance Sheet figure
(§3 explains why every event has two sides).

#### 3. Offset account (with the ledger only)

**The gap it fills:** a mapping rule gives an upload **one** line. Double entry needs **two**. "Audit fee 1.50"
doesn't say whether the money has left the bank or is still owed, so the ledger has to be told.

**What it is:** a setting on a **statement account**, not on an upload. It says *"whenever an amount lands on this
account, the other side goes to this account"*. On screen it's called **Offset account** ("settles against").

**The two usual answers:**
- **The bank:** paid (or, for income, received) straight away.
- **A payable:** owed, until someone pays it with a journal.

**Fund 382's offset accounts:**

| Statement account | Offset account | Meaning |
|---|---|---|
| Professional fees | HDFC Current A/c 0123 | Paid from the bank |
| Bank and custody charges | HDFC Current A/c 0123 | Paid from the bank |
| Deal and exit costs | HDFC Current A/c 0123 | Paid from the bank |
| Interest income | HDFC Current A/c 0123 | Received into the bank |
| Dividend income | HDFC Current A/c 0123 | Received into the bank |
| Management fee (incl. GST) | Management fee payable | Owed to the manager until paid |

**What else to know:**
- **It's set once per account** and covers every row that lands on that account, now and in future.
- **Only income and expense accounts have one.** Balance Sheet accounts (the bank, payables) are themselves the other
  side, so they don't need one.
- **Gains don't need one either.** Realised and unrealised gains are worked out from sales and valuations, not from
  uploads.

> **Open in the app:** all at once in [setup step 3](https://dev.altconnects.com/fund_ledger_setup?fund_id=382&step=offsets), or one account at a
> time in its **Ledger** box, e.g. [Professional fees](https://dev.altconnects.com/financial_statement_accounts/104/edit) or
> [Management fee (incl. GST)](https://dev.altconnects.com/financial_statement_accounts/122/edit).

#### How the three fit together

```mermaid
flowchart TB
  AE["Account entry (uploaded row)<br/>Non Deal Expense · Audit Fees · 1.50"] -->|"Mapping rule:<br/>which line?"| L1["Line 1<br/>Professional fees +1.50"]
  L1 -->|"Offset account of Professional fees:<br/>where's the other side?"| L2["Line 2<br/>HDFC Current A/c 0123 −1.50"]
```

| | Mapping rule | Offset account |
|---|---|---|
| Set on | An uploaded entry type + name | A statement account |
| Question it answers | Which line of the statements does this row go on? | When an amount lands on this line, where does the other side go? |
| How many | One per entry type + name | One per income or expense account |
| Gives | Line 1 | Line 2 |
| Exists without the ledger? | Yes | No: it's what the ledger adds |
| Where | Mapping tab | Setup step 3, or the account's **Ledger** box |

#### The relationship, drawn

**The one idea to take away:** an offset account isn't a new kind of thing. It's **another statement account**, one
on the Balance Sheet (the bank or a payable), picked as the other side for a P&L account.

**Layer 1: the shape, in general**

```mermaid
flowchart LR
  AE["Account entries<br/>(uploaded rows)<br/>entry type · name · date · amount"]
  MR["Mapping rules<br/>entry type + name<br/>→ an account, or Excluded"]
  PL["Statement accounts<br/>on the P&L<br/>(income, expense)"]
  BS["Statement accounts<br/>on the Balance Sheet<br/>(bank, payables)"]
  X["Excluded<br/>(left off the statements)"]
  AE -->|"each row is matched by<br/>at most one rule"| MR
  MR -->|"many rules can point<br/>to one account"| PL
  MR --> X
  PL -.->|"offset account:<br/>one per income or<br/>expense account"| BS
```

| Link | How many | Rule |
|---|---|---|
| Account entry → mapping rule | Each row matches **at most one** rule | Matched on entry type + name. A rule with the name left blank catches every name of that type; an exact-name rule wins over it. No match = **Unmapped** |
| Mapping rule → statement account | **Many** rules can point to **one** account | A rule points to exactly one account, or to **Excluded** |
| Statement account → offset account | **At most one** offset account per income or expense account | The offset account must be an **asset or liability** account: the bank, or a payable |
| Balance Sheet account → offset account | **None** | The bank and payables are themselves the other side, so they never have one |

**Layer 2: fund 382, for real**

Solid arrows are **mapping rules** (numbered as in Source 2's table). Dotted arrows are **offset accounts**.

```mermaid
flowchart LR
  subgraph AE["Account entries (uploaded rows)"]
    e1["Non Deal Expense · Audit Fees"]
    e2["Non Deal Expense · Bank Charges"]
    e3["Fees · Management Fee"]
    e4["Fees · GST on Mgmt Fee"]
    e5["Income · Interest"]
    e6["Cash In Hand · HDFC statement balance"]
  end
  subgraph PL["Statement accounts: P&L"]
    a1["Professional fees"]
    a2["Bank and custody charges"]
    a3["Management fee (incl. GST)"]
    a4["Interest income"]
  end
  subgraph BS["Statement accounts: Balance Sheet"]
    b1["HDFC Current A/c 0123"]
    b2["Management fee payable"]
  end
  X["Excluded"]
  e1 -->|"rule 1"| a1
  e2 -->|"rule 2"| a2
  e3 -->|"rule 3"| a3
  e4 -->|"rule 4"| a3
  e5 -->|"rule 5"| a4
  e6 -->|"rule 6"| X
  a1 -.->|"offset: paid"| b1
  a2 -.->|"offset: paid"| b1
  a4 -.->|"offset: received"| b1
  a3 -.->|"offset: owed"| b2
  X -.->|"only compared with,<br/>never added to"| b1
```

**Reading the picture:**
- **Follow one row from left to right** to get its two lines. Audit Fees goes to Professional fees (line 1, by rule 1),
  then to HDFC Current A/c 0123 (line 2, by the offset account).
- **Two rows, one account:** Management Fee and GST on Mgmt Fee both land on Management fee (incl. GST), and that one
  account's offset account gives both of them their line 2.
- **Three accounts, one offset account:** Professional fees, Bank and custody charges and Interest income all settle
  against the bank.
- **The bank balance row is mapped to Excluded,** so it never adds to the bank. The bank reconciliation only *compares*
  it with the bank that CapHive works out.

**See the same picture in the app:** the [Mapping tab](https://dev.altconnects.com/financial_statement_mappings?fund_id=382)
shows all three together once the ledger is on.
- **Accounts table:** an **Offset account** column next to every income and expense account.
- **Rules table:** **Goes to** (line 1, from the mapping rule) beside **Other side** (line 2, from that account's offset
  account).
- **The 💡 on a rule** opens "How this rule works": the rows it caught this period, and the two ledger lines each one
  makes.
- **Not on the Mapping tab: posting rules.** They read CapHive's own records, not uploads, so they live on the
  [Ledger Overview](https://dev.altconnects.com/fund_ledger_setting?fund_id=382#fl_events) (see "The posting rules" below).
  A blue note at the top of the Mapping tab says so, "Mapping rules are for uploaded entries only", and its
  **Posting rules** button opens that card.

### With the ledger: CapHive works out both sides

CapHive already holds most of the fund's money events: calls, collections, distributions, purchases, sales and
valuations. With the ledger switched on, it works out **both sides** of each of them itself, using fixed recipes called
**posting rules**.

```mermaid
flowchart LR
  subgraph CH["1 CapHive already knows"]
    A["Capital calls<br/>and collections"]
    B["Distributions"]
    C["Purchases, sales,<br/>valuations"]
  end
  subgraph UP["2 The team uploads"]
    D["Expenses and income<br/>(account entries)"]
  end
  subgraph JV["3 People type in"]
    E["Journal vouchers<br/>(prepared + approved)"]
  end
  subgraph SP["4 Fund's own rules"]
    F["Splits"]
  end
  A --> L["Fund ledger<br/>both sides of<br/>every event"]
  B --> L
  C --> L
  D -->|"+ the other side,<br/>from the offset account"| L
  E -->|"only once approved"| L
  F -.->|"move part of a line<br/>to a better account"| L
  L --> S["Balance Sheet, P&L,<br/>checks, trial balance,<br/>Day book"]
```

### Worked out each time, never stored

**The short answer:** the ledger lines are **not saved anywhere**. Nobody "posts" them, and no job writes them in the
background. Every time someone generates statements, opens the Day book, clicks a figure, or downloads the Excel,
CapHive **works the lines out afresh** from the fund's records, using the posting rules.

**Everyday analogy: a spreadsheet formula.** A cell holding `=A1+A2` doesn't store an answer. It shows the answer
worked out from A1 and A2 at that moment. Change A1 and the cell changes too, with nobody retyping it. The ledger is
like that formula. The capital calls, payments, distributions, trades, uploads and approved journals are the cells it
reads.

**What is stored, and what is worked out:**

| Thing | Stored or worked out? | Where it lives |
|---|---|---|
| Capital calls, payments, distributions, trades, valuations | **Stored**, as they always were | Their own screens (capital calls, distributions, portfolio) |
| Uploaded account entries | **Stored**, as they always were | Account entries |
| Journal vouchers | **Stored**: a person typed them | Ledger tab → Journal vouchers. Only approved ones are read |
| Setup: system accounts, offset accounts, splits, start date | **Stored**: these are the rules | Ledger tab → Overview and Settings |
| **The ledger lines** (Bank +60.06 · Drawdown receivable −60.06 and so on) | **Worked out** each time, never stored | Shown on the Day book, the drill-down and the downloads |
| A generated statement's figures (Bank 230.71 at 30/06/2026) | **Stored** when the statements are generated: the totals per account, not the lines behind them | The statement set (and as "FS · " account entries) |
| A locked period's lines, exactly as they were at lock | **Stored** once, at lock | The **Audit support as locked** Excel |

```mermaid
flowchart LR
  subgraph ST["Stored (people and records)"]
    R["Calls, payments,<br/>distributions, trades,<br/>valuations"]
    U["Uploaded entries"]
    J["Approved journals"]
    S["Setup + splits<br/>(the rules)"]
  end
  R --> W(("Worked out<br/>now, every time"))
  U --> W
  J --> W
  S --> W
  W --> D["Day book,<br/>drill-down,<br/>downloads"]
  W -->|"Generate"| G["Statement figures<br/>stored with the set"]
  G -->|"Lock"| A["Figures frozen +<br/>audit support Excel<br/>(lines as at lock)"]
```

**Why it's built this way**
- **The ledger can never fall out of step with the records.** There's no second copy to forget to update. If the
  payment says 60.06, the ledger says 60.06.
- **Fixing a record fixes the ledger.** Correct a payment, a distribution or a trade, regenerate, and every figure
  follows. Nobody has to find and reverse an old posting.
- **Rules apply to the past as well as the future.** A split added in June applies to every matching event since the
  start date, including ones from April.
- **Switching off and on loses nothing,** because there was nothing stored to delete or rebuild (§10).

**What this means for the team, with examples from this fund**

| Situation | What happens | Example |
|---|---|---|
| A record in an **open** period is corrected | Regenerate the draft statements, and the new figures appear | Any Q1 change before Q1 was locked |
| A split or offset account is added or changed | Regenerate the draft statements; every matching event since the start date is affected | The carry split moved Distribution 1's 1.00 to Carry payable |
| A record in a **locked** period is corrected | The locked figures don't change: they were stored at lock. But the next period's opening is worked out from today's records, so it no longer matches. The **Continuity** check catches that | Refusal 21 in §16: a Q1 collection corrected from 30 to 29 after Q1 was locked made Q2's continuity fail |
| An auditor asks for the lines behind a locked figure months later | Today's drill-down is worked out from today's records, which may have changed since. The **Audit support as locked** Excel holds the lines exactly as they were | Filed for Q1 and Q2 |
| The Day book is opened | It's worked out on the spot; nothing on it can be edited | 30 transactions, 31/03/2026 to 31/10/2026 |

**In this guide**, "the ledger records" or "CapHive works out" always means *works out from the records when asked*.

### The four sources, and who does what

**In short:**

| Source | What it covers | Who does what | Examples in this fund |
|---|---|---|---|
| 1. CapHive's own records | Money events CapHive already holds: calls, collections, distributions, purchases, sales, valuations | The team records them as they always have. For the ledger, nobody types anything | Drawdown 2, Banyan's payment, the Northwind sale, Distribution 1 |
| 2. Uploaded account entries | Expenses and income CapHive has no record of: service providers' bills, bank interest | The team uploads them as before. The ledger adds the other side from the account's offset account | Audit fee 1.50 (paid), management fee 5.90 (owed) |
| 3. Journal vouchers | Anything that happened only in the bank, or a one-off adjustment | One person types (or imports) the lines; a second person approves | Opening balance, paying the manager, depositing TDS |
| 4. Splits | Detail the fixed posting rules don't give | The team sets up a rule once; it applies to every matching event | Carry kept back from a distribution → Carry payable |

**Which settings each source uses.** Mapping rules and offset accounts are used by **uploads only**. Every other
source picks its accounts another way:

| Source | Mapping rule? | Offset account? | How its accounts are picked |
|---|---|---|---|
| 1. CapHive's own records | No | No | The **posting rules**, through the 11 **system accounts** set in setup step 2. For example, a collection always moves whichever account has the Bank job (HDFC Current A/c 0123) and the one with the Drawdown receivable job |
| 2. Uploaded account entries | **Yes:** line 1 | **Yes:** line 2 | The mapping rule picks line 1's account from the row's entry type + name; the offset account of that account gives line 2 |
| 3. Journal vouchers | No | No | The person picks a statement account on every line, both sides, and the lines must balance |
| 4. Splits | No | No | The split names the account it moves money to. It only ever moves part of a source-1 line |

Each source is worked through with one real event at the end of this section, in
[The four sources, worked through](#the-four-sources-worked-through), once the concepts below are in place.

**What changes for the team:**
- **They stop uploading:** the bank balance as a statement figure, gains, and Balance Sheet figures.
- **They keep uploading:** expenses and income, and the bank statement balance, which is now used only to *check*
  CapHive's bank figure.
- **They start typing:** journal vouchers, for the few things CapHive has no record of.

### The posting rules: what CapHive works out for each event

> **Not the same as mapping rules.** The names are alike, but they do different jobs:
>
> | | Posting rule | Mapping rule |
> |---|---|---|
> | What it reads | CapHive's own records: calls, payments, distributions, trades, valuations (source 1) | Uploaded account entries (source 2) |
> | Who makes it | Built into CapHive. Every fund has the same posting rules | The fund's team, one rule per entry type + name |
> | Can the fund change it? | No. It can choose which account does each **system account** job (setup step 2) and add **splits** | Yes: add, edit, delete on the Mapping tab |
> | Which accounts it uses | System account jobs: "the Bank", "Drawdown receivable". The fund's system accounts decide the actual account (e.g. the Bank job = HDFC Current A/c 0123) | The statement account the rule names |
> | What it gives | **Both** sides of the event | **One** side (line 1). The offset account gives the other |
> | Exists without the ledger? | No | Yes |
>
> The two "Uploaded" rows in the table below aren't posting rules of their own. They show what the **mapping rule +
> offset account** pair produces for an upload, so the table covers every source in one place.

**Open in the app:** the same table for this fund, in its own account names, is on the
[Ledger Overview](https://dev.altconnects.com/fund_ledger_setting?fund_id=382#fl_events) → **Posting rules · how each event is
recorded**. That's also where splits are added.

#### System accounts: the jobs the posting rules write to

**The idea:** a posting rule doesn't know this fund's account names. It's written once for every fund, so it writes to
**jobs**: "the Bank", "Drawdown receivable", "Fee payable". There are **11 jobs**. Each fund says **once**, in setup
step 2, which of its own accounts does each job. That account is called a **system account**.

```mermaid
flowchart LR
  subgraph JOBS["The 11 jobs (the same for every fund)"]
    j1["Bank"]
    j2["Drawdown receivable"]
    j3["Investments at cost"]
    j4["Fair value adjustment"]
    j5["Contributions"]
    j6["Distributions"]
    j7["Realised gain"]
    j8["Change in unrealised gain"]
    j9["TDS payable"]
    j10["Fee payable"]
    j11["Other fees collected"]
  end
  subgraph ACC["Fund 382's accounts that do them (setup step 2)"]
    a1["HDFC Current A/c 0123"]
    a2["Drawdown receivable"]
    a3["Investments – cost"]
    a4["Fair value adjustment"]
    a5["Unit capital contributed"]
    a6["Distributions to unitholders"]
    a7["Realised gain on investments"]
    a8["Change in unrealised gain"]
    a9["TDS payable"]
    a10["Management fee payable"]
    a11["Other fees collected"]
  end
  j1 --> a1
  j2 --> a2
  j3 --> a3
  j4 --> a4
  j5 --> a5
  j6 --> a6
  j7 --> a7
  j8 --> a8
  j9 --> a9
  j10 --> a10
  j11 --> a11
```

**Which events fill each job:**

| Job | Fund 382's account | Type | Filled by |
|---|---|---|---|
| Bank | HDFC Current A/c 0123 | Asset | Collections (up), purchases (down), sales (up), distributions (down by the net paid). Also the offset account of most uploads |
| Drawdown receivable | Drawdown receivable | Asset | Calls (up on the due date), collections (down) |
| Investments at cost | Investments – cost | Asset | Purchases (up), sales (down by the cost sold) |
| Fair value adjustment | Fair value adjustment | Asset | Valuations (up or down) |
| Contributions | Unit capital contributed | Capital | Calls (up), reinvested distributions (up) |
| Distributions | Distributions to unitholders | Capital | Distributions (down by the gross) |
| Realised gain | Realised gain on investments | Income | Sales (proceeds − cost) |
| Change in unrealised gain | Change in unrealised gain | Income | Valuations, together with Fair value adjustment |
| TDS payable | TDS payable | Liability | Distributions (tax withheld) |
| Fee payable | Management fee payable | Liability | Distributions (other deductions, unless a split moves them) |
| Other fees collected | Other fees collected | Liability | Other Fees on calls |

**What else to know:**
- **Change** gives a job to a different account; **Rename** keeps the account and changes its name. Fund 382 did both in
  setup step 2: the Bank job moved to the fund's own Cash at bank, then renamed HDFC Current A/c 0123.
- **One account can be fed from several places.** Management fee payable does the Fee payable job (distributions), is
  also the offset account of Management fee (uploads), and is paid down by journals (JV #24).
- **No new jobs.** Each job exists because a CapHive record fills it. Anything else (Carry payable, Accrued expenses) is
  one of the fund's own accounts, filled by uploads, journals or splits.

> **Open in the app:** the **System accounts** card on the
> [Ledger Overview](https://dev.altconnects.com/fund_ledger_setting?fund_id=382), or
> [setup step 2](https://dev.altconnects.com/fund_ledger_setup?fund_id=382&step=system_accounts).

#### How a posting rule works: inputs, the steps, outputs

**In one sentence:** a posting rule takes **one record CapHive already holds**, applies a **fixed recipe**, and puts out
**balanced lines** in the fund's own account names, worked out fresh every time they're needed.

**Layer 1: the machine**

```mermaid
flowchart LR
  subgraph IN["Inputs"]
    R["1 A CapHive record<br/>call · payment · distribution<br/>purchase · sale · valuation<br/>(its date and amounts)"]
    GL["2 Ledger start date<br/>records before it are skipped"]
    SA["3 System accounts<br/>which of the fund's accounts<br/>does each job (setup step 2)"]
    SP["4 Splits<br/>the fund's own extra rules<br/>(Overview → Posting rules)"]
  end
  subgraph RUN["What CapHive does"]
    A["a Recipe<br/>fixed for that kind of event:<br/>lines on jobs, e.g.<br/>'Bank' up, 'Drawdown receivable' down"]
    B["b Jobs → accounts<br/>'Bank' becomes<br/>HDFC Current A/c 0123"]
    C["c Splits<br/>move part of a line<br/>to the account picked"]
  end
  subgraph OUT["Output (never stored)"]
    L["Balanced lines<br/>date · account ·<br/>up or down · amount"]
  end
  R --> A
  GL --> A
  A --> B
  SA --> B
  B --> C
  SP --> C
  C --> L
  L --> U["Used by the Day book, the drill-down<br/>and generating statements"]
```

**What goes in, and what doesn't:**

| Input | Where it comes from | What it decides |
|---|---|---|
| 1 The record | The capital call, distribution or portfolio screens, as the team already keeps them | The date and the amounts |
| 2 Ledger start date | Setup step 4 | Whether the record counts at all. Anything before 01/04/2026 is skipped: the opening balance stands in for it |
| 3 System accounts | Setup step 2, and the Overview's **System accounts** card | Which of the fund's accounts each line lands on |
| 4 Splits | The Overview's **Posting rules** card | Whether part of a line moves to another account |
| *Not used:* mapping rules, offset accounts | — | Those are for **uploads** only (source 2) |

**Which record, which fields, which date:**

| Event | Record it reads | Amounts it uses | Date of the lines |
|---|---|---|---|
| Capital call | Each investor's call (remittance) | The call amount, and any Other Fees | The call's due date |
| Collection | Each payment against a call | The amount paid | The payment date |
| Distribution | Each completed distribution payment | Gross, tax withheld, amount reinvested, net paid; the rest is "other deductions" | The payment date |
| Purchase | The portfolio investment | The amount paid | The investment date |
| Sale | The portfolio investment | The proceeds, and the cost of the shares sold | The sale date |
| Valuation | The holdings' valuations | The change in (fair value − cost still held) since the last date | Each period end the statements measure |

**Layer 2: two real events through the machine**

| Step | Banyan pays Drawdown 2 (a collection) | Distribution 1 (with the carry split) |
|---|---|---|
| **1 The record** | Payment of 60.06 by Banyan, dated 25/04/2026 | Two payments dated 05/06/2026: gross 50, tax 2, reinvested 5, net paid 42. That leaves 1 of other deductions (the carry, an Expense fee "Carry Paid in distribution") |
| **2 Start date** | 25/04/2026 is on or after 01/04/2026: counts | 05/06/2026: counts |
| **a Recipe** (lines on jobs) | 'Bank' +60.06 · 'Drawdown receivable' −60.06 | 'Distributions' −50 · 'Bank' −42 · 'TDS payable' +2 · 'Contributions' +5 · 'Fee payable' +1 |
| **b Jobs → accounts** | 'Bank' = HDFC Current A/c 0123; 'Drawdown receivable' = Drawdown receivable | 'Distributions' = Distributions to unitholders; 'Bank' = HDFC Current A/c 0123; 'Contributions' = Unit capital contributed; 'Fee payable' = Management fee payable |
| **c Splits** | None apply | The split on *Other deductions* takes the "Carry Paid in distribution" fee: Management fee payable +1 becomes **Carry payable +1** |
| **Output** | HDFC Current A/c 0123 +60.06 · Drawdown receivable −60.06 | Distributions to unitholders −50 · HDFC Current A/c 0123 −42 · TDS payable +2 · Unit capital contributed +5 · Carry payable +1 |
| **Balanced?** | Debits 60.06 = credits 60.06 | Debits 50 = credits 42 + 2 + 5 + 1 = 50 |

**Why the recipe uses jobs, not account names:** every fund names its accounts differently ("HDFC Current A/c 0123",
"Bank – Kotak 4411"…). The recipe is written once, against the jobs, and setup step 2 tells it which account does each
job for this fund. That's how the same fixed rules work for every fund.

**The full recipe list** (step a, for every kind of event):

| Event | What goes up | What goes down | Why, in plain words |
|---|---|---|---|
| **Capital call** (on the due date) | Drawdown receivable (by the call + Other Fees); Unit capital contributed (by the call); Other fees collected (by the Other Fees) | — | From the due date the investors owe the money, and their capital stake grows |
| **Collection** (on the payment date) | Bank | Drawdown receivable | The money arrived, so it's no longer owed |
| **Distribution payment** (on the payment date) | TDS payable (tax kept back); Fee payable (other deductions); Unit capital (any reinvestment) | Distributions (by the gross); Bank (by the net paid) | Investors were paid; what was kept back is now owed to someone else |
| **Purchase** | Investments – cost | Bank | Cash turned into shares |
| **Sale** | Bank (by the proceeds); Realised gain (if sold above cost) | Investments – cost (by the cost of what was sold) | Shares turned back into cash; the difference is profit |
| **Valuation** | Fair value adjustment and Change in unrealised gain, together | (or both down, if the value fell) | The holding is worth more or less on paper |
| **Uploaded expense** | The expense | Its offset account goes the other way: Bank down (paid) or a payable up (owed) | An expense is either paid or owed |
| **Uploaded income** | The income; its offset account (usually Bank) | — | Income is received into the bank |
| **Approved journal voucher** | As typed | As typed | For anything CapHive has no record of |
| **Stock conversion** | Nothing | Nothing | The new shares simply carry the cost of the old ones |
| **Dividend or interest from a portfolio company** | Nothing | Nothing | The ledger doesn't read these: enter a journal (or upload it), and the statements warn as a reminder |

**One example from this fund.** On 25/04/2026 Banyan paid 60.06 against Drawdown 2. Nobody typed anything. CapHive
raised **HDFC Current A/c 0123** by 60.06 and lowered **Drawdown receivable** by 60.06.

### Splits: how a split changes a posted line

**The idea:** the posting rules are fixed, so a fund can't edit them. What it can do is add a **split**: a rule that
takes part of **one line** a posting rule produced and moves it to an account the fund picks. It's step c in the
posting rule machine above.

**Before and after, with Distribution 1's carry:**

```mermaid
flowchart LR
  subgraph BEFORE["Without the split"]
    B1["Other deductions line<br/>Management fee payable +1.00<br/>(carry mixed in with the fee)"]
  end
  subgraph AFTER["With the split: Other deductions, fee 'Carry Paid in distribution' → Carry payable"]
    L["Other deductions line<br/>1.00"] -->|"split takes the carry fee: 1.00"| S["Carry payable +1.00"]
    L -->|"what's left: 0.00"| R["Management fee payable +0.00"]
  end
  BEFORE -.-> AFTER
```

- **It always balances.** The line gives up exactly what the split takes, on the same side, so the transaction still
  balances and the bank never changes (−42 either way).
- **It never takes more than its line has.** If it asks for more, the rest stays where it was and the statements warn
  (refusal 25 in §16).
- **It applies to every matching event since the start date,** once the draft statements are regenerated. Locked
  statements don't change.
- **Three ways to say how much moves:** a fee by name, a number field on the record, or a choice field's value. Fund
  382 uses all three, in four splits ([§14](#14-the-four-splits)).

> **Open in the app:** [Ledger Overview](https://dev.altconnects.com/fund_ledger_setting?fund_id=382#fl_events) → **Posting
> rules**: each split is listed under the line it splits, and lines that can be split have a **Split** button.

### A journal's life: draft to approved

**The idea:** a journal voucher only counts once a **second person** has approved it. Until then it's a proposal and
changes no figure.

```mermaid
stateDiagram-v2
  [*] --> Draft: New, Import from Excel, or Reverse of an approved journal
  Draft --> Waiting: Submit for approval
  Waiting --> Approved: Approve (someone else, with the Approver role)
  Waiting --> Draft: Reject (with a reason)
  Approved --> [*]: counts in the statements, never edited
```

| Move | Button | Who can do it | What happens | In fund 382 |
|---|---|---|---|---|
| Start a journal | **New journal voucher**, **Import from Excel**, or **Reverse** on an approved one | Anyone with update access to the fund | A draft. Counts nowhere | JV #33 (draft) |
| Draft → Waiting | **Submit for approval** | The preparer | Approvers tagged Fund accounting are alerted | JV #32 (waiting) |
| Waiting → Approved | **Approve** | Someone with the Approver role who did **not** prepare or edit it | Counts in the statements from its date. Never edited again | JV #24 |
| Waiting → Draft | **Reject**, with a reason | An approver | Back to draft, with the reason, for the preparer | JV #34 (rejected) |
| Undo an approved one | **Reverse** | Anyone with update access | A new draft with every line the other way round. It needs approval too | JV #28 → #29 |

**Refused on the way** (§16): approving your own journal (refusals 7, 11, 27), and approving a journal dated inside a
locked period (refusal 10).

### From lines to a statement figure

**The idea:** the four sources produce **lines**. Generating statements adds up each account's lines into the figure
printed on the statements. How they're added up depends on which statement the account is on.

```mermaid
flowchart LR
  subgraph SRC["Lines from the four sources"]
    s1["CapHive records"]
    s2["Uploads"]
    s3["Approved journals"]
    s4["Splits"]
  end
  SRC --> G["Grouped by account"]
  G --> BS["Balance Sheet account<br/>opening + this period's lines<br/>= closing, at the period end"]
  G --> PL["P&L account<br/>the period's lines added up<br/>(and year to date)"]
  PL -->|"profit = income − expenses"| CAP["Investors' capital<br/>'Profit this year' on the Balance Sheet"]
  BS --> ST["The statements"]
  CAP --> ST
```

**A Balance Sheet account: the bank in Q1**

```mermaid
flowchart LR
  O["Opening<br/>31/03/2026<br/>95.00"] -->|"+ Q1's lines<br/>−5 +60.06 +30 −80<br/>+173 −42 −0.35<br/>= +135.71"| C["Closing<br/>30/06/2026<br/>230.71"]
  C -->|"becomes Q2's opening<br/>+ Q2's lines −19.36"| C2["Closing<br/>30/09/2026<br/>211.35"]
```

**The two kinds of account:**

| Kind | Figure on the statements | Worked out as | Fund 382 example |
|---|---|---|---|
| **Balance Sheet** (asset, liability, capital) | A value **at a date** | Opening (the closing of the day before) + every line in the period | Bank: 95.00 + 135.71 = **230.71** at 30/06/2026 |
| **P&L** (income, expense) | A total **for a period**, and for the year to date | The period's lines added up | Professional fees: Q1 **1.50**; Q2 **1.80**; year to date at 30/09/2026 **3.30** |

**How the P&L reaches the Balance Sheet:**
- This year's profit is added to investors' capital as **"Profit this year"**. Q1's profit of 11.95 appears there at
  30/06/2026; at 30/09/2026 it's 18.45 (Q1's 11.95 + Q2's 6.50).
- Earlier years' profit sits in **Accumulated P&L**: 10.00, brought in by the opening balance.
- That's why the Balance Sheet balances with no separate retained-earnings entry.

**What Generate stores:** the figures only (opening, period, year to date, closing for each account), with the
statement set. The lines behind them are worked out again whenever they're looked at (see "Worked out each time, never
stored" above).

### What each check compares

**The idea:** every check compares **two figures that should agree**. Most compare something the ledger works out with
something uploaded from outside. That's why the bank balance, NAV and capital uploads are **Excluded** by their mapping
rules: they're uploaded only to be checked against, never added in.

```mermaid
flowchart LR
  subgraph LED["Worked out by the ledger"]
    LA["Total assets"]
    LL["Liabilities + capital"]
    LB["CapHive's Bank"]
    LC["Investors' capital"]
    LRF["Opening capital +<br/>this period's movements"]
    LO["This period's openings"]
  end
  subgraph OUT["Uploaded only to check against<br/>(Excluded mapping rules)"]
    UB["Bank statement balance<br/>Cash In Hand · HDFC statement balance"]
    UN["NAV<br/>NAV · NAV Post Carry"]
    UC["Each investor's closing capital<br/>Capital Account · Closing Capital"]
  end
  LC2["Closing capital"]
  LOCK["The last locked period's closings"]
  LA ---|"Balance"| LL
  LB ---|"Bank reconciliation"| UB
  LC ---|"NAV tie-out"| UN
  LC ---|"Capital tie-out"| UC
  LRF ---|"Roll-forward"| LC2
  LO ---|"Continuity"| LOCK
```

**The checks in fund 382:**

| Check | Compares | Q1 | Q2 | October | If they differ |
|---|---|---|---|---|---|
| Balance | Total assets with liabilities + capital | ✓ | ✓ | ✓ | **Failed**: Lock stays off |
| NAV tie-out | Investors' capital with the uploaded NAV | ✓ | ✓ | ✓ | Failed |
| Capital tie-out | Each investor's uploaded capital, added up, with investors' capital | ✓ | ✓ | ✓ | Failed |
| Roll-forward | Opening capital + this period's movements with closing capital | ✓ | ✓ | ✓ | Failed |
| Bank reconciliation | CapHive's bank with the latest bank statement balance | ⚠ ₹10,000 apart | ✓ | ⚠ 28.50 (no October statement yet) | **Warning**: Lock asks for a reason |
| Continuity | This period's openings with the last locked period's closings | Skipped (first period) | ✓ | ✓ | Failed |

**Warnings that aren't comparisons** (they point at something the ledger can't get right on its own):

| Warning | Means | Lock asks for a reason? | In fund 382 |
|---|---|---|---|
| No entries feed this line | An account has nothing in it | No | Dividend income and Return of capital in Q1 |
| Distribution deductions | Money kept back from a distribution with no fee or split explaining it | Yes | Refusal 23 |
| Negative distribution deductions | A payment paid more than gross after tax | Yes | Refusal 24 |
| Splits that didn't fit | A split asked for more than its line had | Yes | Refusal 25 |
| Portfolio income | Dividends or interest from portfolio companies, which the ledger doesn't read | No: a reminder only | Northwind's dividend in October |

### Time: start date, opening balance, periods and locks

**The idea:** the ledger counts from one date. Everything before it is summed up in one journal. After it, periods are
generated, checked and locked one by one, and each locked period becomes the fixed starting point of the next.

```mermaid
flowchart LR
  B["Before 01/04/2026<br/>records not counted<br/>(Drawdown 1, the Northwind buy,<br/>March's audit fee)"] --> O["31/03/2026<br/>Opening balance, JV #21<br/>stands in for all of it"]
  O --> Q1["Q1: Apr–Jun<br/>LOCKED, with a reason<br/>figures frozen,<br/>audit support filed"]
  Q1 -->|"Continuity:<br/>Q2 openings = Q1 closings ✓"| Q2["Q2: Jul–Sep<br/>LOCKED, clean"]
  Q2 -->|"Continuity ✓"| OC["October<br/>DRAFT<br/>regenerate any time"]
```

**Rules about time:**
- **The start date is the first day of a financial year** (refusal 5), and it can't change while the ledger is on
  (refusal 18).
- **Only the opening balance may be dated before it** (refusal 16).
- **A period can't straddle the start date** (refusal 19): generate up to 31/03/2026 or from 01/04/2026.
- **Continuity is skipped for the first period,** because there's no locked period before it.

**What a lock freezes, and what it doesn't:**

| | Open (draft) period | Locked period |
|---|---|---|
| Statement figures | Worked out again on each **Generate** | **Frozen** at lock |
| Lines behind a figure (drill-down, Day book) | Worked out from today's records | Still worked out from today's records. If a record changed since, they can differ from the frozen figures; **Audit support as locked** keeps the lines as they were |
| Regenerate | Allowed | Refused: *"These statements are locked."* (refusal 20) |
| Approve a journal dated in it | Allowed | Refused: unlock first (refusal 10) |
| Correct a record dated in it | Shows on the next Generate | The record changes but the frozen figures don't, so the **next** period's continuity fails (refusal 21) |
| Switch the ledger on again | — | Refused while locked periods exist after the start date (refusal 28) |

### The four sources, worked through

Each source is worked through here with one real event from this fund: what happened, who did what, what the ledger
works out from it, and why that source is the right one.

---

#### Source 1, CapHive's own records: Banyan pays Drawdown 2

> **Open in the app:** [Capital calls](https://dev.altconnects.com/capital_calls?fund_id=382) (Drawdown 2 and Banyan's payment) · the same payment in the [Day book](https://dev.altconnects.com/fund_ledger_transactions?fund_id=382)

**What happened**
- Drawdown 2 asked Banyan Family Office for 60.06 (60 of capital + 0.06 of stamp duty), due 15/04/2026.
- Banyan paid in full on 25/04/2026.

**Who did what**
- Operations marked Banyan's payment as received on the capital call, exactly as they would without the ledger.
- Nobody did anything extra for the ledger.

**What the ledger works out** (dated 25/04/2026, the payment date)

Nothing new is saved when the payment is recorded. Whenever the ledger is next read, CapHive finds Banyan's payment
and works out these two lines from it:

| Account | Debit | Credit | In words |
|---|---:|---:|---|
| HDFC Current A/c 0123 | 60.06 | | The bank goes up: the money arrived |
| Drawdown receivable | | 60.06 | What investors owe goes down: Banyan no longer owes it |

**Why this source**
- CapHive already knows the amount, the date and the investor. Asking someone to type it again would only add the
  chance of a mistake.
- Because the lines are worked out from the payment itself, the bank and the receivable can never disagree with the
  capital call. If the payment were corrected to 60.00, the lines would say 60.00 the next time the statements are
  generated.

**The other CapHive records in this fund** work the same way: Drawdown 2 itself (receivable up on the due date), the
Aurora purchase, the Northwind sale, both distributions and the valuations. Each one's lines are in §9 and §11.

---

#### Source 2, uploaded account entries: two bills, one paid and one owed

> **Open in the app:** [the uploads](https://dev.altconnects.com/account_entries?fund_id=382) · [the mapping rules (Mapping tab)](https://dev.altconnects.com/financial_statement_mappings?fund_id=382) · offset account of [Professional fees](https://dev.altconnects.com/financial_statement_accounts/104/edit) (Bank) and of [Management fee (incl. GST)](https://dev.altconnects.com/financial_statement_accounts/122/edit) (Management fee payable), in each page's **Ledger** box · all of them at once: [setup step 3](https://dev.altconnects.com/fund_ledger_setup?fund_id=382&step=offsets)

**What happened**
- **The audit fee:** the auditors billed 1.50 for Q1, and the fund paid it from HDFC.
- **The management fee:** the manager charged 5.00 + 0.90 GST for Q1. It was invoiced on 30/06/2026 but not paid until
  10/07/2026.

**The three words in use.** This example uses the words from "Three words to know first" above:
- the **account entry** is the row the team uploaded;
- the **mapping rule** decides line 1;
- the **offset account** decides line 2.

**How one upload becomes two lines**

Take the audit fee. Three steps:

1. **The team uploads one row:** "Audit Fees, 1.50".
2. **The mapping rule** says Audit Fees belong in **Professional fees**.
   - So: **Professional fees goes up 1.50.** That's line 1.
   - This is all that statements-only mode ever did.
3. **The ledger then asks: was it paid, or is it still owed?** The answer was set once, on Professional fees: *paid
   from the bank*.
   - So: **Bank goes down 1.50.** That's line 2.
   - That answer is Professional fees' **offset account**: a setting on the account, not a second mapping rule. If
     "Audit Fees" and "Legal Fees" were both mapped to Professional fees, its one offset account would give both their
     line 2.

Two lines, equal and opposite, so the books balance.

```mermaid
flowchart TB
  U["1 Upload<br/>Audit Fees 1.50"] --> R["2 Mapping rule<br/>Audit Fees go to Professional fees"]
  R --> L1["Line 1<br/>Professional fees +1.50"]
  L1 --> O["3 Paid or owed?<br/>Professional fees are paid from the bank"]
  O --> L2["Line 2<br/>Bank −1.50"]
```

**The management fee goes through the same three steps.** The only difference is the answer to step 3: the fee is
*owed* to the manager, not paid yet. So line 2 is "Management fee payable +5.90", and the bank doesn't move.

| Step | Audit fee | Management fee |
|---|---|---|
| 1 Uploaded | Audit Fees 1.50 | Management Fee 5.00 + GST on Mgmt Fee 0.90 |
| 2 Mapping rule sends it to | Professional fees | Management fee (incl. GST) |
| Line 1 | Professional fees +1.50 | Management fee +5.90 |
| 3 Paid or owed? | Paid from the bank | Owed to the manager |
| Line 2 | **Bank −1.50** | **Management fee payable +5.90** (bank unchanged) |

**This fund's mapping rules** (Mapping tab), and what each does once the ledger is on

| # | Entry type · name (as uploaded) | Goes to | Offset account of that statement account | Result with the ledger on |
|---|---|---|---|---|
| 1 | Non Deal Expense · Audit Fees | Professional fees | HDFC Current A/c 0123 | Expense up, **bank down** (paid) |
| 2 | Non Deal Expense · Bank Charges | Bank and custody charges (flip sign) | HDFC Current A/c 0123 | Expense up, **bank down** (paid) |
| 3 | Fees · Management Fee | Management fee (incl. GST) | Management fee payable | Expense up, **payable up** (owed) |
| 4 | Fees · GST on Mgmt Fee | Management fee (incl. GST) | Management fee payable | Expense up, **payable up** (owed) |
| 5 | Income · Interest | Interest income | HDFC Current A/c 0123 | Income up, **bank up** (received) |
| 6 | Cash In Hand · HDFC statement balance | **Excluded** | — | Not counted. Used only as the **bank statement balance** that the bank reconciliation compares against (fixed in setup step 6) |
| 7 | Gain · Realised Gain | **Excluded** | — | Not counted. The ledger works the gain out from each sale (fixed in setup step 6) |
| 8 | NAV · NAV Post Carry | **Excluded** | — | Not counted. Used only by the NAV tie-out check |
| 9 | Capital Account · Closing Capital | **Excluded** | — | Not counted. Used only by the capital tie-out check |

- **Rules 1–5** feed the P&L. Each has an offset account, so each gets a second side.
- **Rules 6–9** are figures uploaded only to *check* the ledger against. Counting them would double what the ledger
  already works out.

**Q1's uploads, row by row** (all dated 30/06/2026)

| Uploaded | Amount | Rule | Side 1 | Side 2 (from the offset account) | Effect on the Balance Sheet |
|---|---:|---|---|---|---|
| Non Deal Expense · Audit Fees | 1.50 | 1 | Professional fees +1.50 | HDFC Current A/c 0123 −1.50 | Bank down 1.50 |
| Non Deal Expense · Bank Charges | −0.05 | 2 | Bank and custody charges +0.05 (flip sign turns −0.05 into a cost) | HDFC Current A/c 0123 −0.05 | Bank down 0.05 |
| Fees · Management Fee | 5.00 | 3 | Management fee (incl. GST) +5.00 | Management fee payable +5.00 | Owed up 5.00 |
| Fees · GST on Mgmt Fee | 0.90 | 4 | Management fee (incl. GST) +0.90 | Management fee payable +0.90 | Owed up 0.90 |
| Income · Interest | 1.20 | 5 | Interest income +1.20 | HDFC Current A/c 0123 +1.20 | Bank up 1.20 |
| Cash In Hand · HDFC statement balance | 230.61 | 6 | — (excluded) | — | None. Compared with the ledger's bank of 230.71: the ₹10,000 warning |
| NAV · NAV Post Carry | 476.95 | 8 | — (excluded) | — | None. Compared with investors' capital: NAV tie-out ✓ |
| Capital Account · Closing Capital (one row per investor) | adds up to 476.95 | 9 | — (excluded) | — | None. Compared per investor: capital tie-out ✓ |

**What changed, before and after the ledger**

| | Statements only (ledger off) | With the ledger on |
|---|---|---|
| Audit fee 1.50 | Professional fees +1.50, and that's all | Professional fees +1.50 **and** Bank −1.50 |
| Management fee 5.90 | Management fee +5.90, and that's all | Management fee +5.90 **and** Management fee payable +5.90 |
| The bank figure | Whatever "Cash In Hand · HDFC statement balance" said | Worked out: opening + every line. The upload becomes the figure it's checked against |
| Management fee payable | Only if someone uploaded a payable figure | Worked out: the fee owed, until a journal pays it (source 3) |
| What the team uploads | Every figure, including the bank and Balance Sheet lines | The same expense and income rows as before, plus the check figures |

**Why this source**
- CapHive has no record of the fund's bills, so someone has to tell it about them. The team already uploads them for
  the P&L, so their work doesn't change.
- An upload has only one side: "audit fee 1.50" doesn't say whether it was paid or is still owed. The offset account
  answers that once, for every upload of that account.
- Without an offset account, an upload has no second side and the Balance Sheet won't balance. Refusal 26 in §16 shows
  exactly that: with the audit fee's offset account removed, the Balance check failed by ₹3,50,000.00.

---

#### Source 3, journal vouchers: paying the manager (JV #24)

> **Open in the app:** [JV #24](https://dev.altconnects.com/fund_ledger_journals/24) (with the invoice attached) · [all journal vouchers](https://dev.altconnects.com/fund_ledger_journals?fund_id=382)

**What happened**
- On 10/07/2026 the fund paid the manager the 5.90 it owed for Q1, by bank transfer from HDFC.

**Who did what**
1. FM21 User (the preparer) created journal voucher #24, dated 10/07/2026, and attached the manager's invoice.
2. She submitted it. FM7 User1, who has the Approver role, was alerted.
3. FM7 User1 approved it. An approver's job here is to check the journal against the invoice and the bank.
4. Only then did it count in the figures. While it was a draft, or waiting, it changed nothing.

**What the ledger works out** (dated 10/07/2026), once the journal is approved

| Account | Debit | Credit | In words |
|---|---:|---:|---|
| Management fee payable | 5.90 | | What the fund owes the manager goes down to zero |
| HDFC Current A/c 0123 | | 5.90 | The bank goes down: the money left |

**No mapping rule, no offset account.** A journal doesn't go through either of them:
- **No mapping rule:** a journal isn't an uploaded row with an entry type and a name. Each journal line points
  **straight at a statement account**, picked from the fund's accounts when the line is typed.
- **No offset account:** the person typing the journal writes **both sides** themselves, and CapHive refuses to save
  it unless the debits equal the credits. There's no missing side for an offset account to fill.
- **Imported from Excel, same thing:** each row's account column must be the exact name of one of the fund's
  statement accounts (capital letters don't matter), not an upload name. That's why "hdfc current a/c 0123" still
  matched in Q2-B.

```mermaid
flowchart TB
  subgraph S2["Source 2: an upload"]
    U["Row: Fees · Management Fee 5.00"] -->|"mapping rule"| L1["Line 1<br/>Management fee +5.00"]
    L1 -->|"offset account"| L2["Line 2<br/>Management fee payable +5.00"]
  end
  subgraph S3["Source 3: a journal"]
    J["JV #24, typed by FM21 User"] -->|"line 1, account picked directly"| J1["Management fee payable −5.90"]
    J -->|"line 2, account picked directly"| J2["HDFC Current A/c 0123 −5.90"]
  end
```

**Why this source**
- The payment happened only in the bank. There's no capital call, distribution or trade behind it, so CapHive has no
  record to post from, and it isn't an expense to upload either: the expense was already counted on 30/06 (source 2).
- A second person must approve because a journal moves the fund's money in the books by hand. Maker–checker means no
  single person can do that alone.

**Sources 2 and 3 work together.** The upload made the fee owed; the journal paid it:

```mermaid
flowchart LR
  A["30/06 · Source 2<br/>Fee uploaded, 5.90<br/>offset: Fee payable"] -->|"Fee payable 0 → 5.90<br/>bank unchanged"| B["30/06 Balance Sheet<br/>Management fee payable 5.90"]
  B --> C["10/07 · Source 3<br/>JV #24 typed by FM21 User,<br/>approved by FM7 User1"]
  C -->|"Fee payable 5.90 → 0<br/>bank −5.90"| D["Fee settled"]
```

**The other journals in this fund** are listed in §13: the opening balance, depositing TDS, paying carry, paying stamp
duty onward, a reversal and its correction, a dividend, and October's unfinished ones.

---

#### Source 4, splits: carry kept back from Distribution 1

> **Open in the app:** [Ledger Overview](https://dev.altconnects.com/fund_ledger_setting?fund_id=382) → **Posting rules** (the split is on the distribution's Other deductions line) · [Distributions](https://dev.altconnects.com/capital_distributions?fund_id=382)

**What happened**
- Distribution 1 paid investors 50 gross on 05/06/2026.
- The manager's carry, 1.00, was kept back from it and recorded on each payment as an Expense fee named "Carry Paid in
  distribution".

**The problem without a split**
- The fixed posting rule for a distribution puts everything kept back, other than tax, into **Management fee payable**.
- So the 1.00 of carry would land on the same line as the manager's 5.90 fee. At 30/06/2026 the Balance Sheet would show
  one figure, Management fee payable **6.90**, and nobody could tell how much was carry.

**Who did what**
- FM21 User added one split, once: on the distribution's **Other deductions** line, move the fee named "Carry Paid in
  distribution" to **Carry payable**.
- On screen: Ledger tab → **Overview** → **Posting rules** → **Split** on that line.
- From then on, every distribution since the start date is posted that way, once the statements are regenerated.

**What the ledger works out for the carry**

| | Without the split | With the split |
|---|---|---|
| Line | Management fee payable +1.00 | **Carry payable +1.00** |
| Management fee payable at 30/06/2026 | 6.90 (fee and carry mixed) | 5.90 (the fee only) |
| Carry payable at 30/06/2026 | — | 1.00 |
| Bank | −42 either way | −42 either way |

**Why this source**
- The posting rules are deliberately the same for every fund. A split lets one fund add the detail it needs without
  anyone retyping events.
- A split only moves part of a line to a different account. The total doesn't change and the bank never moves, so it
  can't unbalance anything.

**The other splits in this fund** (§14): default interest out of Other Fees into income, the exit cost out of a sale
into an expense, and return of capital out of distributions into its own capital line.

---

## 5. CapHive's ledger words

Each term is explained with why it exists, because that's what makes the setup steps in Part 3 make sense.

| Term | What it is | Why it exists | In this fund |
|---|---|---|---|
| **Ledger start date (go-live)** | The first day the ledger counts | The ledger needs a clean starting point. Everything before it is summed up in one opening balance instead of being re-recorded | 01/04/2026, the first day of FY27 |
| **Opening balance** | A journal holding the audited Balance Sheet on the day before the start date | It carries the fund's history into the ledger in one step, using figures the auditors have already signed off | JV #21, dated 31/03/2026 |
| **Account entry (AE)** | One uploaded row: entry type, name, date, amount | It's how CapHive learns about figures it has no record of, such as bills and bank interest | "Non Deal Expense · Audit Fees · 1.50" |
| **Mapping rule** | "Rows with this entry type and name go on this statement account" (or are excluded) | Uploaded names are the team's own words; the statements have a few dozen fixed lines | Non Deal Expense · Audit Fees → Professional fees |
| **System account** | One of 11 fixed jobs that CapHive fills itself: Bank, Drawdown receivable, TDS payable, Investments – cost and so on | The posting rules need to know which of the fund's accounts is "the bank", which is "the receivable", and so on | The Bank job is done by **HDFC Current A/c 0123** |
| **Your accounts** | Every other account: expenses, income, payables, extra capital lines | These are filled only by uploads, journals and splits, never by the posting rules | Professional fees, Carry payable, Return of capital |
| **Offset account** ("settles against") | For an expense or income account: the account that takes the other side of its uploads | An uploaded expense says "audit fee 1.50" but not whether it was paid or is owed. The offset account answers that once, for every upload | Professional fees → Bank (paid); Management fee → Management fee payable (owed) |
| **Posting rule** | The fixed recipe for the lines CapHive works out for one kind of event. Built in, the same for every fund. **Not a mapping rule:** a posting rule reads CapHive's own records and gives both sides; a mapping rule reads uploads and gives one side | It makes the same event always be recorded the same way, with nobody typing | Collection: Bank up, Drawdown receivable down |
| **Split** | A fund rule that moves part of a posted line to an account the fund picks | The fixed rules are deliberately simple. A split adds the detail a fund needs, such as carry separate from fees | Carry kept back → Carry payable |
| **Journal voucher (JV)** | Lines typed (or imported from Excel) for something CapHive has no record of. Must balance | Some events happen only in the bank: paying the manager, depositing TDS | JV #24, management fee paid |
| **Maker–checker** | The person who prepares or edits a journal can never approve it. A second person with the **Approver** role must | So no single person can move the fund's money in the books alone, which is a basic control auditors expect | FM21 User prepares, FM7 User1 approves |
| **Reversal** | A new journal with every line of an approved one the other way round | Approved journals are never edited, so mistakes are undone visibly and the audit trail stays complete | JV #29 reverses JV #28 |
| **Conflict** | An old mapping rule still sending uploads into an account the ledger now fills itself | Without fixing it, the same money would be counted twice | The uploaded bank balance mapped into the bank account |
| **Tax type** | A tag on income and gain accounts: Interest, Dividend, LTCG and so on | Investors in an AIF are taxed on the fund's income by type, so the statements total income by type | Interest income → Interest |
| **Flip sign** | A setting that turns an account's uploaded figures the other way round | Some source files show expenses as negative numbers | Bank charges uploaded as −0.05 become a 0.05 expense |
| **Bank statement balance** | The real bank's balance, uploaded each period | So CapHive can check its own bank figure against the real bank | "Cash In Hand · HDFC statement balance" |
| **Bank reconciliation** | CapHive's bank figure compared with the bank statement balance | A difference means a payment is missing or wrong in the books | Q1: ₹10,000 apart → warning |
| **Tie-outs (NAV, capital)** | Checks that the uploaded NAV and each investor's uploaded capital agree with the ledger | They prove the ledger agrees with the figures already reported to investors | Passed every period |
| **Continuity** | Each period's opening must equal the closing of the locked period before it | If something in a locked period changes later, this catches it before the next period is locked | Q2's openings = Q1's locked closings ✓ |
| **Locking** | Freezing a period's statements | Locked figures are what investors and auditors rely on | Q1 and Q2 are locked |
| **Audit support as locked** | An Excel filed automatically at lock: statements, checks, lock reason, trial balance, and every line behind every figure | Auditors need the detail exactly as it stood when locked, even if records change later | Filed for Q1 and Q2 |
| **Trial balance** | For every account: opening, this period's debits and credits, closing | The standard accountant's proof that the books balance | In the statements' Excel |
| **Day book** | Every transaction the ledger counts, with both sides | One place to see and download everything | 30 transactions, debits = credits = 1,017.85 |

---

# Part 2: Meet the fund

## 6. The Ledger Showcase Fund in one picture

### The cast

```mermaid
flowchart TB
  F["Ledger Showcase Fund<br/>Demo Fund · INR · year April–March<br/>total commitment 1,000"]
  F --> LP1["Banyan Family Office<br/>committed 600"]
  F --> LP2["Coastal Pension Trust<br/>committed 400"]
  F --> H1["Northwind Logistics<br/>400 shares, cost 300<br/>half sold May 2026"]
  F --> H2["Aurora Fintech CCPS<br/>80, cost 80<br/>bought May 2026"]
  F --> H3["Saffron Foods<br/>cost 30<br/>bought Oct 2026"]
  F --> P["People<br/>FM21 User prepares · FM7 User1 approves<br/>both tagged Fund accounting"]
```

- **Why two investors:** enough to show one paying in full, one paying late, and one reinvesting, while the figures
  stay small enough to follow by hand.
- **Why two people:** journals need a second person to approve them (maker–checker), so one person alone can't show
  the ledger working.
- **Why "tagged Fund accounting":** that tag is who CapHive alerts when a journal needs approval or the ledger is
  switched on or off.

### The story, period by period

```mermaid
timeline
  title The fund's life
  Before 01/04/2026 : Statements only : Drawdown 1 (40%) : Northwind bought
  Setup : Six setup steps : Opening balance approved : Ledger switched on
  Q1 FY27 Apr–Jun : Call with Other Fees : Buy and sale : Distribution with TDS, carry, reinvestment : Locked with a reason
  Q2 FY27 Jul–Sep : Late payment : Journals typed and imported : Reversal : Return of capital : Locked clean
  Oct 2026 : Dividend : New holding : Journals waiting, draft, rejected : Draft statements
```

### Which part of the ledger each period shows

| Period | Ledger features it shows |
|---|---|
| Before the ledger | Old accounts and mapping rules that later cause conflicts |
| Setup | Template, system accounts (change, rename), offset accounts, tax types, flip sign, start date, opening balance, maker–checker, conflicts, Switch on (three refusals first) |
| Q1 | Every posting rule; three of the four kinds of split; a part payment; uploads paid and owed; generating; every check; locking with a reason; audit support |
| Switch off / on | What the statements look like without the ledger, and that everything comes back |
| Q2 | Typed and imported journals; an invoice attachment; a refused import; a reversal; the fourth split; continuity; locking clean |
| October | Journals in every state; the portfolio-income warning; a bank reconciliation with no current statement; the close card mid-way |

### Where the fund stands at each period end (Balance Sheet)

**How to read this table:** each column is one Balance Sheet date. Read down a column to see the fund on that day. Read
across a row to see how one account moved. The sections that follow explain every movement.

| Account | 31/03/2026 (opening) | 30/06/2026 (Q1, locked) | 30/09/2026 (Q2, locked) | 31/10/2026 (Oct, draft) |
|---|---:|---:|---:|---:|
| HDFC Current A/c 0123 (bank) | 95.00 | 230.71 | 211.35 | 182.85 |
| Drawdown receivable | — | 10.24 | — | — |
| Investments – cost | 300.00 | 230.00 | 230.00 | 260.00 |
| Fair value adjustment | 20.00 | 15.00 | 28.00 | 28.00 |
| **Total assets (owns)** | **415.00** | **485.95** | **469.35** | **470.85** |
| Accrued expenses | 5.00 | — | — | — |
| Management fee payable | — | 5.90 | 5.90 | 5.90 |
| TDS payable | — | 2.00 | — | — |
| Other fees collected | — | 0.10 | — | — |
| Carry payable | — | 1.00 | — | — |
| **Total liabilities (owes)** | **5.00** | **9.00** | **5.90** | **5.90** |
| Unit capital contributed | 400.00 | 505.00 | 505.00 | 505.00 |
| Distributions to unitholders | — | −50.00 | −50.00 | −50.00 |
| Return of capital | — | — | −20.00 | −20.00 |
| Accumulated P&L (profit of earlier years) | 10.00 | 10.00 | 10.00 | 10.00 |
| Profit this year (P&L) | — | 11.95 | 18.45 | 19.95 |
| **Total capital (investors')** | **410.00** | **476.95** | **463.45** | **464.95** |
| **Liabilities + capital** | **415.00** | **485.95** | **469.35** | **470.85** |

- **Every column balances:** total assets = liabilities + capital.
- **No figure was uploaded as a Balance Sheet number.** Each comes from the fund's records, its uploads and its
  approved journals.
- **"Investments – cost" plus "Fair value adjustment"** is what the holdings are worth. At 30/06/2026 that's 230 + 15 =
  245: Northwind 165 + Aurora 80.

---

# Part 3: The tour

## 7. Before the ledger: the fund's statements-only past

> **Open in the app:** [Mapping tab](https://dev.altconnects.com/financial_statement_mappings?fund_id=382) (the old rules are still there: two now show as Excluded) · [Account entries](https://dev.altconnects.com/account_entries?fund_id=382)

**Context**
- Most funds that switch the ledger on have used Financial Statements without it for a while.
- So this fund was given a past. It shows what the team meets in real life: some accounts already exist, and two old
  mapping rules clash with the ledger.
- How statements are produced in this "statements only" mode is explained in
  [§4](#before-the-ledger-statements-only) and the
  [Financial Statements User Guide](../user_guides/financial_statements_user_guide.md#the-idea-in-plain-words).

**What the fund had before 01/04/2026**
- **Its own accounts:** Cash at bank, Professional fees, Interest income, Realised gain on investments.
- **Its mapping rules** (which upload goes to which account):

| Uploaded as | Mapped to | Note |
|---|---|---|
| Non Deal Expense · Audit Fees | Professional fees | Fine with the ledger |
| Income · Interest | Interest income | Fine with the ledger |
| Cash In Hand · HDFC statement balance | Cash at bank | **Clashes later:** the bank balance was uploaded straight into the bank account |
| Gain · Realised Gain | Realised gain on investments | **Clashes later:** gains were uploaded |

- **What happened in that time:**
  - Drawdown 1 called 40% of commitments (400), due 01/07/2025. All of it was paid on 10/07/2025.
  - 400 Northwind Logistics shares were bought on 01/08/2025 for 300, which is 0.75 a share.
  - Northwind was valued at 0.80 a share on 31/03/2026: 320, which is 20 above cost.
  - An audit fee of 3.00 and a bank balance of 95 were uploaded for 31/03/2026.

**What the ledger does with this history**
- Nothing directly. Records dated before the start date (01/04/2026) never count in the ledger.
- **Why:** re-recording years of history would be slow and would never match the audited figures exactly. Instead,
  the audited Balance Sheet at 31/03/2026 is entered once, as the opening balance (step 5), and stands in for all of it.

---

## 8. Setting the ledger up: the six steps

**Where:** Ledger tab → **Overview** → **Start setup**. The setup wizard asks one question per screen. Each step saves
when you click its main button, so you can stop and come back later.

```mermaid
flowchart LR
  A["1 Accounts<br/>from the template"] --> B["2 System accounts<br/>change + rename"] --> C["3 Offset accounts<br/>paid or owed"] --> D["4 Start date"] --> E["5 Opening balance<br/>sent · reminded · approved"] --> F["6 Conflicts fixed<br/>Switch on"]
  A -.->|"Switch on refused:<br/>4 things missing"| X1["✗"]
  E -.->|"refused: opening waiting,<br/>2 conflicts"| X2["✗"]
  F -.->|"refused: 2 conflicts"| X3["✗"]
```

**Why the refused attempts are in the tour:** a new user usually tries **Switch on** early. Each refusal lists exactly
what's still missing, with a **Fix** link to the step that fixes it, so the refusals double as a checklist.

---

### Step 1: Accounts, from the Indian AIF template

> **Open in the app:** [Setup step 1](https://dev.altconnects.com/fund_ledger_setup?fund_id=382&step=accounts) · the accounts it made: [Mapping tab](https://dev.altconnects.com/financial_statement_mappings?fund_id=382)

**Context**
- The ledger needs accounts for everything it will write: a receivable, payables, investment accounts and so on.
- The fund has only the four accounts from its past.

**What we did**
- Clicked **Use this template → Indian AIF**.
- Then deleted five template accounts this fund will never use: Interest / dividend receivable, TDS receivable,
  Trustee and administration fees, Stamp duty, Other expenses.

**Why**
- **Why a template:** it creates a standard Indian AIF chart of accounts in one click and assigns all 11 system jobs.
- **Why delete unused accounts:** an account nobody uses still appears on the statements as an empty line, and the
  checks warn about it every period.

**What happened**
- 21 accounts were created and **3 were skipped**: Professional fees, Interest income and Realised gain on investments
  already existed. The template never changes or duplicates an account the fund already has.
- All 11 system jobs were given an account.

**If it's refused**
- **Switch on, tried now:** *"Choose the ledger start date, Set the offset account of Interest income and
  Professional fees, Approve the opening balance first, and Resolve 2 mapping conflicts."*
- **Why the two offset accounts are missing:** the template only sets offsets on accounts it creates itself. Interest
  income and Professional fees were the fund's own, so they still need one (step 3).

---

### Step 2: System accounts, changing and renaming

> **Open in the app:** [Setup step 2](https://dev.altconnects.com/fund_ledger_setup?fund_id=382&step=system_accounts) · the **System accounts** card on the [Ledger Overview](https://dev.altconnects.com/fund_ledger_setting?fund_id=382) (Change, Rename) · the bank account itself: [HDFC Current A/c 0123](https://dev.altconnects.com/financial_statement_accounts/103/edit)

**Context**
- The template created a brand-new account called "Bank" and gave it the Bank job.
- But the fund's real bank account is its own **Cash at bank**, which already has history.

**What we did**
1. **Change:** moved the Bank job from the new "Bank" to **Cash at bank**.
2. **Rename:** renamed Cash at bank to **HDFC Current A/c 0123**.
3. **Delete** the now-spare "Bank" account. This was refused at first (see below), and done after step 3.
4. **Added two accounts by hand** (Mapping tab → **Add account**), needed later for splits:
   - **Deal and exit costs** (expense)
   - **Return of capital** (capital)

**Why**
- **Why change:** the Bank job decides which account every collection, purchase, sale and distribution moves.
  It must be the fund's real bank account.
- **Why rename:** the statements then name the actual bank account, which is what auditors and investors expect. It's
  the same account, so nothing else changes.
- **Why add the two accounts:** the template doesn't have them, and the splits in Q1 and Q2 need somewhere to move
  money to.

**If it's refused**
- **Deleting the spare "Bank":** *"Bank is where other accounts settle. Change their settles-against rule first."*
  - **Why:** the template's own expense and income accounts were set to pay from it. Deleting it would leave them with
    no other side.
  - **Fix:** step 3 points them at the real bank. Then the delete works.
- **Tried on purpose: giving the Bank job to an expense account:** *"Bank must be an asset account."* A bank account is
  something the fund owns, so it must be an asset.

---

### Step 3: Offset accounts, paid or owed

> **Open in the app:** [Setup step 3](https://dev.altconnects.com/fund_ledger_setup?fund_id=382&step=offsets) (every account at once) · or one account at a time, in its **Ledger** box: [Professional fees](https://dev.altconnects.com/financial_statement_accounts/104/edit) · [Interest income](https://dev.altconnects.com/financial_statement_accounts/105/edit) · [Management fee (incl. GST)](https://dev.altconnects.com/financial_statement_accounts/122/edit) · [Bank and custody charges](https://dev.altconnects.com/financial_statement_accounts/124/edit) · [Deal and exit costs](https://dev.altconnects.com/financial_statement_accounts/128/edit) · [Dividend income](https://dev.altconnects.com/financial_statement_accounts/121/edit) · [Realised gain on investments](https://dev.altconnects.com/financial_statement_accounts/106/edit)

**Context**
- The team uploads expenses and income as single figures, for example "audit fee 1.50".
- The ledger needs the other side of each one.

**What we did**

| Account | Offset account | What it means |
|---|---|---|
| Professional fees, Interest income, Deal and exit costs | HDFC Current A/c 0123 | Paid or received straight away |
| Bank and custody charges, Dividend income (from the template) | HDFC Current A/c 0123 | Repointed from the spare "Bank" |
| Management fee (incl. GST) (from the template) | Management fee payable | Owed to the manager until a journal pays it |

We also set, on the Mapping tab (**Edit** → **Ledger** box):
- **Tax types:**
  - Interest income → **Interest**
  - Realised gain on investments → **LTCG**
  - Already set by the template: Dividend income → **Dividend**; Change in unrealised gain → **Not taxable until
    realised**
- **Flip sign** on Bank and custody charges.

**Why**
- **Why an offset account:** it answers "paid or owed?" once, for every future upload of that account. Without one, an
  upload has only one side and the Balance Sheet won't balance (see refusal 26 in §16).
- **Why the management fee is "owed":** the manager invoices at quarter end and is paid weeks later. Until then the
  fund owes it, so it belongs in a payable, not in the bank.
- **Why tax types:** each statement then shows an **Income by tax type** panel, which is what investors' tax reporting
  needs.
- **Why flip sign:** HDFC's export shows charges as negative numbers, like −0.05. Flip sign turns them into a 0.05
  expense.

**If it's refused**
- **Tried on purpose: an expense account as an offset account:** *"Offset account must be an asset or liability
  account."* The other side of an expense must be where the money comes from (the bank) or who it's owed to (a
  payable), never another expense.

---

### Step 4: Start date

> **Open in the app:** [Setup step 4](https://dev.altconnects.com/fund_ledger_setup?fund_id=382&step=start_date) · later changes: [Ledger Settings](https://dev.altconnects.com/fund_ledger_setting/edit?fund_id=382)

**Context**
- The ledger needs a first day.

**What we did**
- **Ledger start date: 01/04/2026.**
- **Fees called with capital:** left as part of investors' capital. No call in this fund includes a fee inside the call
  amount.
- **Bank statement balance:** skipped for now. It's set in step 6 by fixing a conflict.

**Why**
- **Why the first day of a financial year:** the opening balance must be an audited Balance Sheet, and funds are
  audited at year end. A mid-year start would need an unaudited opening.

**If it's refused**
- **Tried on purpose: 01/10/2026, a mid-year date:** *"Ledger start date must be the first day of a financial year
  (e.g. 01/04/2027)."*

---

### Step 5: Opening balance (JV #21, dated 31/03/2026)

> **Open in the app:** [Setup step 5](https://dev.altconnects.com/fund_ledger_setup?fund_id=382&step=opening) · the journal itself: [JV #21](https://dev.altconnects.com/fund_ledger_journals/21)

**Context**
- The ledger counts nothing before 01/04/2026.
- So it needs one journal holding where the fund stood on 31/03/2026.

**What we did**
- FM21 User entered the audited Balance Sheet at 31/03/2026, laid out as "owns" beside "owes and capital":

| What the fund owns | | What it owes, and investors' capital | |
|---|---:|---|---:|
| HDFC Current A/c 0123 | 95.00 | Accrued expenses | 5.00 |
| Investments – cost (Northwind) | 300.00 | Unit capital contributed | 400.00 |
| Fair value adjustment (Northwind 320 − 300) | 20.00 | Accumulated P&L | 10.00 |
| **Total** | **415.00** | **Total** | **415.00** |

- She clicked **Send for approval and continue**, then **Remind approvers**. FM7 User1 was alerted twice.
- FM7 User1 approved it.

**Why**
- **Why audited figures:** the opening balance is the base everything after it builds on. Using signed-off figures
  means the ledger starts from a point nobody disputes.
- **Why it needs approval:** it's a journal like any other, and maker–checker applies to every journal.

**If it's refused**
- **Switch on, tried while the opening waited:** *"Approve the opening balance first and Resolve 2 mapping
  conflicts."*
- **FM21 User tried to approve her own opening balance:** *"You prepared this journal, so someone else must approve it."*

---

### Step 6: Conflicts, then Switch on

> **Open in the app:** [Setup step 6](https://dev.altconnects.com/fund_ledger_setup?fund_id=382&step=review) · the Switch on / off button: [Ledger Overview](https://dev.altconnects.com/fund_ledger_setting?fund_id=382)

**Context**
- Everything is set except the two old mapping rules from the fund's past.

**What we did**
1. Tried **Switch on**. It was refused: *"Resolve 2 mapping conflicts."*
2. Fixed each conflict with the button CapHive offers:

| Conflict, as CapHive explains it | Fix used | Why this fix |
|---|---|---|
| "Cash In Hand · HDFC statement balance is mapped to HDFC Current A/c 0123, which the ledger now works out. Bank would count your cash twice." | **Use as bank statement balance** | The upload is still valuable, not as the bank figure but as the real bank's balance to check CapHive's figure against |
| "Gain · Realised Gain is mapped to Realised gain on investments, which the ledger fills from portfolio sales and valuations." | **Exclude** | CapHive now works the gain out from each sale. An uploaded gain would count it twice |

3. Clicked **Switch on** again. It worked.

**Why**
- **Why conflicts block Switch on:** with the ledger on, CapHive works out the bank and the gains itself. If old uploads
  still fed the same accounts, every rupee would be counted twice.

**What happened**
- The ledger is on from 01/04/2026.
- Both Fund accounting users (FM21 User and FM7 User1) were alerted.
- A second click on Switch on changed nothing and sent no second alert.

---

## 9. Q1 FY27 (April–June 2026): every kind of event, then the first close

**Context**
- The ledger has just been switched on. The fund now lives through a busy first quarter.
- Q1 is designed so that **every posting rule fires at least once**.

### Q1 at a glance

> **Open in the app:** [Q1 statements](https://dev.altconnects.com/financial_statements/9) · [Day book](https://dev.altconnects.com/fund_ledger_transactions?fund_id=382) · [Capital calls](https://dev.altconnects.com/capital_calls?fund_id=382) · [Distributions](https://dev.altconnects.com/capital_distributions?fund_id=382) · [Portfolio](https://dev.altconnects.com/portfolio_investments?fund_id=382)

| Date | Event | What CapHive works out (both sides) | Typed by anyone? |
|---|---|---|---|
| 15/04 | **Drawdown 2** due: 10% = 100, plus Other Fees 0.30 | Drawdown receivable +100.30 · Unit capital contributed +100 · Other fees collected +0.10 · Interest income +0.20 *(split)* | No |
| 20/04 | Opening accrued expenses paid (JV #22) | Accrued expenses −5 · Bank −5 | Yes: a journal, approved by FM7 User1 |
| 25/04 | Banyan pays 60.06 | Bank +60.06 · Drawdown receivable −60.06 | No |
| 30/04 | Coastal pays 30 of its 40.24 | Bank +30 · Drawdown receivable −30 | No |
| 10/05 | **Buy** 80 Aurora Fintech CCPS for 80 | Investments – cost +80 · Bank −80 | No |
| 20/05 | **Sell** 200 Northwind for 175; the broker kept 2.00 | Bank +173 · Deal and exit costs +2 *(split)* · Investments – cost −150 · Realised gain +25 | No |
| 05/06 | **Distribution 1**: 50 gross | Distributions −50 · Bank −42 · TDS payable +2 · Carry payable +1 *(split)* · Unit capital +5 | No |
| 30/06 | Uploads: management fee 5.00 + GST 0.90 | Management fee +5.90 · Management fee payable +5.90 | Uploaded |
| 30/06 | Uploads: audit fee 1.50, bank charges −0.05, interest 1.20 | Professional fees +1.50 · Bank and custody charges +0.05 · Interest income +1.20 · Bank −1.50 −0.05 +1.20 | Uploaded |
| 30/06 | **Valuations**: Northwind 0.825 a share (165), Aurora at cost (80) | Fair value adjustment −5 · Change in unrealised gain −5 | No |

Each event is explained below.

---

### Q1-A: Drawdown 2, a call with Other Fees (and the first split)

**Context**
- The fund needs cash for a new investment (Aurora, in May), so it calls 10% of commitments.
- Coastal paid an earlier call late, so it also owes default interest.

**What we did**
- Drawdown 2, due 15/04/2026: 100 (Banyan 60, Coastal 40).
- Other Fees on top, 0.30 in all:

| Investor | Call | Stamp Duty | Default Interest | Total due |
|---|---:|---:|---:|---:|
| Banyan Family Office | 60.00 | 0.06 | — | **60.06** |
| Coastal Pension Trust | 40.00 | 0.04 | 0.20 | **40.24** |
| **Total** | **100.00** | **0.10** | **0.20** | **100.30** |

- Set up a split on the call's **Other Fees** line: by the fee named "Default Interest", to **Interest income**.

**Why**
- **Why the posting rule puts Other Fees in "Other fees collected":** most Other Fees aren't the fund's money. Stamp
  duty, for example, is collected from investors only to pay it on to the state.
- **Why the split:** default interest *is* the fund's own income. Without the split it would sit in Other fees collected
  as if it had to be paid on.

**What happened**

| Account | Moves | Why |
|---|---:|---|
| Drawdown receivable | +100.30 | From the due date, investors owe the call plus the fees |
| Unit capital contributed | +100.00 | Investors' capital stake grows by the call |
| Other fees collected | +0.10 | Stamp duty, held to pay onward (paid in Q2 by JV #27) |
| Interest income | +0.20 | Default interest, moved here by the split |

The split moved 0.20 out of Other fees collected. The total is still 0.30, so nothing unbalances.

---

### Q1-B: Paying the opening accruals (JV #22)

> **Open in the app:** [JV #22](https://dev.altconnects.com/fund_ledger_journals/22)

**Context**
- The opening balance said the fund owed 5.00 of accrued expenses at 31/03/2026: bills for the old year not yet paid.
- On 20/04/2026 the fund paid them from HDFC.

**What we did**
- FM21 User typed JV #22, dated 20/04/2026: Accrued expenses −5, Bank −5. FM7 User1 approved it.

**Why**
- **Why a journal:** CapHive has no record of this payment. It happened only in the bank, so a person must enter it.

**What happened**
- Accrued expenses went 5 → 0 and the bank went down 5.

---

### Q1-C: The investors pay, one only in part

**Context**
- Drawdown 2 is due. The receivable is 100.30.

**What happened**
- **25/04:** Banyan paid all of its 60.06. Bank +60.06, receivable −60.06.
- **30/04:** Coastal paid only 30 of its 40.24. Bank +30, receivable −30.
- **Drawdown receivable at 30/06/2026 = 100.30 − 60.06 − 30 = 10.24.** That's what the Balance Sheet shows as still
  owed by investors.

**Why it matters**
- It shows a receivable carried across a quarter end. Coastal paid the rest, 10.24, on 05/07/2026 (Q2), which took the
  receivable to zero.
- Nobody typed anything for either payment. The collections were enough.

---

### Q1-D: Buying Aurora Fintech

**Context**
- The fund has the cash from Drawdown 2.

**What happened**
- 10/05/2026: 80 Aurora Fintech CCPS bought for 80.
- Investments – cost +80, Bank −80. Cash turned into shares.

---

### Q1-E: Selling half of Northwind, with an exit cost (the second split)

**Context**
- The fund owns 400 Northwind shares, which cost 300 (0.75 each).
- It sells half.

**What we did**
- 20/05/2026: 200 shares sold for 175. The broker kept 2.00 as an exit cost, so the bank received 173.
- The exit cost was recorded on the sale in a number field (exit cost ₹2,00,000).
- Set up a split on the sale's **Received in the bank** line: by that number field, to **Deal and exit costs**.

**Why**
- **Why the split:** without it, the bank line would be 175, but only 173 actually arrived, and the bank reconciliation
  would be 2.00 out. The split shows the 2.00 as an expense instead.

**What happened**

| Account | Moves | Why |
|---|---:|---|
| Bank | +173 | What actually arrived |
| Deal and exit costs | +2 | The broker's cut, moved out of the bank line by the split |
| Investments – cost | −150 | The cost of the 200 shares sold (200 × 0.75) |
| Realised gain on investments | +25 | 175 − 150: profit locked in by selling |

- **The realised gain is worked out from the sale itself, never uploaded.** That's why the old "Realised Gain" upload
  rule was excluded in step 6.

---

### Q1-F: Distribution 1, with tax, carry and a reinvestment (the third split)

**Context**
- After the Northwind sale, the fund pays 50 back to investors on 05/06/2026.

**What we did**

| | Gross | TDS withheld | Carry kept back | Reinvested | Paid out (net) |
|---|---:|---:|---:|---:|---:|
| Banyan Family Office | 30.00 | 1.20 | 0.60 | — | 28.20 |
| Coastal Pension Trust | 20.00 | 0.80 | 0.40 | 5.00 | 13.80 |
| **Total** | **50.00** | **2.00** | **1.00** | **5.00** | **42.00** |

- The carry was recorded on each payment as an Expense fee named "Carry Paid in distribution".
- Set up a split on the distribution's **Other deductions** line: by that fee's name, to **Carry payable**.

**Why**
- **Why the split:** the posting rule puts everything kept back (other than tax) into Management fee payable. Carry
  would then be mixed with the manager's quarterly fee, and nobody could see how much carry is owed.

**What happened**
- Distributions to unitholders −50: the gross.
- Bank −42: what actually left the bank.
- TDS payable +2: owed to the government until deposited (paid in Q2 by JV #25).
- Carry payable +1: owed to the manager, moved here by the split (paid in Q2 by JV #26).
- Unit capital contributed +5: Coastal's reinvestment becomes new capital.

---

### Q1-G: The quarter-end uploads

> **Open in the app:** [Account entries](https://dev.altconnects.com/account_entries?fund_id=382) · [Mapping tab](https://dev.altconnects.com/financial_statement_mappings?fund_id=382)

**Context**
- At 30/06/2026 the team uploads the quarter's expenses and income, as they did before the ledger.

**What happened**

| Uploaded | Offset account (from step 3) | Lines worked out |
|---|---|---|
| Management fee 5.00 + GST 0.90 | Management fee payable (owed) | Management fee +5.90 · Management fee payable +5.90 |
| Audit fee 1.50 | Bank (paid) | Professional fees +1.50 · Bank −1.50 |
| Bank charges −0.05 (flip sign) | Bank (paid) | Bank and custody charges +0.05 · Bank −0.05 |
| Interest 1.20 | Bank (received) | Interest income +1.20 · Bank +1.20 |

**Why it matters**
- The team uploaded exactly what it always did. The ledger added the other sides from the offset accounts.
- The fee is owed, not paid, so the bank doesn't move. That's why Management fee payable is 5.90 at 30/06/2026.

---

### Q1-H: Valuations, and why the paper gain went *down* in a good quarter

**Context**
- At 30/06/2026 the holdings are valued: Northwind at 0.825 a share, Aurora at cost.

**What happened, step by step**

| | Shares | Cost | Value | Paper gain (value − cost) |
|---|---:|---:|---:|---:|
| **31/03/2026:** Northwind | 400 | 300 | 320 | 20 |
| **30/06/2026:** Northwind | 200 | 150 | 165 | 15 |
| **30/06/2026:** Aurora | 80 | 80 | 80 | 0 |
| **30/06/2026: total** | | **230** | **245** | **15** |

- **Change in unrealised gain = 15 − 20 = −5.** Fair value adjustment and Change in unrealised gain both moved −5.

**Why it isn't a loss**
- Half of the 20 paper gain (10) belonged to the shares that were sold. On sale it became part of the realised gain
  of 25, so it left the paper gain.
- The remaining shares rose from 0.80 to 0.825, adding 5.
- So the paper gain moved −10 + 5 = −5, while 25 was realised. Overall the quarter made money on Northwind.

---

### The bank, line by line (HDFC Current A/c 0123 in Q1)

> **Open in the app:** the same lines, worked out by CapHive: [Q1 bank drill-down](https://dev.altconnects.com/financial_statements/9/legs?account_id=103&column=balance)

**Why this table matters:** this is the heart of the ledger. The bank figure isn't uploaded. It's the opening plus every
line, and you can see each one.

| Date | What | Change | Balance |
|---|---|---:|---:|
| 31/03 | Opening balance (JV #21) | | 95.00 |
| 20/04 | Opening accruals paid (JV #22) | −5.00 | 90.00 |
| 25/04 | Banyan pays Drawdown 2 | +60.06 | 150.06 |
| 30/04 | Coastal pays part of Drawdown 2 | +30.00 | 180.06 |
| 10/05 | Aurora bought | −80.00 | 100.06 |
| 20/05 | Northwind sold (net of the exit cost) | +173.00 | 273.06 |
| 05/06 | Distribution 1 paid (net) | −42.00 | 231.06 |
| 30/06 | Audit fee −1.50, bank charges −0.05, interest +1.20 | −0.35 | **230.71** |

On a statement, clicking the bank figure lists exactly these lines (see §15).

---

### Q1's profit: 11.95

| Income | | Expenses | |
|---|---:|---|---:|
| Interest income (1.20 bank interest + 0.20 default interest) | 1.40 | Management fee (incl. GST) | 5.90 |
| Realised gain on investments | 25.00 | Professional fees | 1.50 |
| Change in unrealised gain | −5.00 | Bank and custody charges | 0.05 |
| | | Deal and exit costs | 2.00 |
| **Total** | **21.40** | **Total** | **9.45** |

- **Income by tax type** (on the statement's panel): Interest 1.40 · LTCG 25.00 · Not taxable until realised −5.00.

---

### Q1 close, step 1: Generating the statements

**Context**
- The quarter's events are all in.

**What we did**
1. The fund's allocation run for Q1 was completed. CapHive generates statements only for a period that a successful
   allocation run covers.
2. The quarter-end figures the checks compare against were uploaded:
   - the HDFC statement balance: **230.61**;
   - the NAV;
   - each investor's closing capital.
3. FM21 User generated the statements for 01/04/2026 – 30/06/2026.

**Why**
- **Why the uploaded figures:** they're the outside evidence. The checks test whether the ledger agrees with the real
  bank and with what was reported to investors.

---

### Q1 close, step 2: Reading the checks

> **Open in the app:** [Q1 statements](https://dev.altconnects.com/financial_statements/9) → **Checks** panel

| Check | Result | What it tested | What it means here |
|---|---|---|---|
| Balance | ✓ Passed | Assets = liabilities + capital | The books balance |
| NAV tie-out | ✓ Passed | Uploaded NAV = investors' capital in the ledger | The ledger agrees with the NAV reported |
| Capital tie-out | ✓ Passed | Each investor's uploaded capital adds up to the ledger's capital | Per-investor figures agree too |
| Roll-forward | ✓ Passed | Opening capital + this period's movements = closing capital | Nothing went missing in between |
| **Bank reconciliation** | ⚠ Warning | CapHive's bank against the HDFC statement | *"CapHive's Bank ₹2,30,71,000.00 vs HDFC statement balance ₹2,30,61,000.00 — difference ₹10,000.00: less cash in the bank than CapHive expects: a payment may be missing (bank charges, stamp duty)"* |
| Continuity | Skipped | Opening = last locked closing | *"Skipped — no locked statements end on 31/03/2026"*. Q1 is the first ledger period, so there's nothing to compare with |
| No entries feed this line | ⚠ Warning ×2 | Accounts with nothing in them | Dividend income and Return of capital are empty for now. They're used in Q2 and October |

**The story behind the bank warning**
- HDFC took ₹10,000 of June bank charges on 30/06/2026, but the bank's advice (its notice of the charge) hadn't
  arrived, so the team hadn't uploaded them.
- The real bank is ₹10,000 lower than the books. The warning caught it.

---

### Q1 close, step 3: Locking with a reason

> **Open in the app:** [Q1 statements](https://dev.altconnects.com/financial_statements/9) (the lock reason is shown at the top)

**Context**
- The figures are right except for a ₹10,000 charge the team knows about and will book next quarter.

**What we did**
- FM7 User1 locked Q1 with the reason: *"HDFC debited Rs 10,000 of June bank charges on 30 Jun; the advice is awaited and
  will be booked in Q2"*.

**Why**
- **Why lock anyway:** the quarter's reporting can't wait for a bank advice. A known, explained difference is
  acceptable.
- **Why a reason is required:** anyone reading the locked statements later (an auditor, a new team member) must be
  able to see why the bank didn't agree, without asking around.

**What happened**
- The reason is shown on the locked statements and printed in their PDF and Excel.
- The ₹10,000 was uploaded in Q2, and Q2's bank reconciliation passed.

**If it's refused**
- **Lock without a reason:** *"Give a reason (10–500 characters) for locking with a cash difference."*

---

### Q1 close, step 4: Audit support, filed automatically

> **Open in the app:** [Q1 audit support as locked](https://dev.altconnects.com/financial_statements/9/support) · [Q2's](https://dev.altconnects.com/financial_statements/10/support)

**What happened**
- At lock, CapHive filed "Audit support as locked — Ledger Showcase Fund — 01/04/2026 – 30/06/2026".
- It contains the statements, the checks with the lock reason, the trial balance, every line behind every figure, and
  every transaction since the start date.

**Why**
- Auditors test the locked figures months later. By then, records may have been corrected. This file is the detail
  exactly as it stood at lock, and it never changes.
- **Where:** on the locked statement page, **Audit support as locked**.

---

## 10. Switching the ledger off and on again

> **Open in the app:** [Ledger Overview](https://dev.altconnects.com/fund_ledger_setting?fund_id=382) (**Switch off** is there). Look, don't click: Q1 and Q2 are locked, so switching off now can't be undone without unlocking them

**Context**
- Teams sometimes need to see what the statements looked like before the ledger, or switch off to change the start
  date.
- This was done while Q1 was still a **draft**, between generating Q1 and locking it. The last point below explains why
  that timing matters.

**What we did**

```mermaid
flowchart LR
  A["Q1 draft<br/>ledger on<br/>Bank 230.71 · every check ✓"] -->|"Switch off"| B["Q1 regenerated<br/>uploads only<br/>Bank 0 · Balance ✗"]
  B -->|"Switch on"| C["Q1 regenerated<br/>ledger on again<br/>same figures as before"]
  C -->|"Lock"| D["Q1 locked"]
```

**What happened with the ledger off**
- Q1 showed only what the team uploads:
  - **The bank was 0.** The bank balance upload is now used only as the bank statement balance, and nothing else feeds
    the bank.
  - **Professional fees showed 4.50**, not 1.50. Without the ledger every upload counts, including the 3.00 audit fee
    dated 31/03/2026, before the start date.
  - **The Balance check failed by 9.25**, and the NAV and capital tie-outs failed.
  - **17 lines warned** "no entries feed this line".

**What happened when switched back on**
- Every figure came back, exactly as before. Setup, system accounts, splits and journals are all kept while the ledger
  is off.

**Why this matters (an important limit)**
- Switching on again only works while **nothing since the start date is locked**.
- Once Q1 and Q2 were locked, the switch-on check said: *"Unlock 01/04/2026 – 30/06/2026 and 01/07/2026 – 30/09/2026
  first."*
- **Why:** switching on would change the figures of a locked period, and locked figures must never change silently.
- **So:** don't switch off a fund with locked periods unless you mean to unlock them. See §18 for the user guide's
  wording on this.

---

## 11. Q2 FY27 (July–September 2026): clearing what Q1 left owing

**Context**
- Q1 is locked. It left several amounts owing at 30/06/2026:
  - Coastal's 10.24 receivable;
  - the 5.90 management fee;
  - 2.00 of TDS;
  - 1.00 of carry;
  - 0.10 of stamp duty.
- Q2 clears all of them, mostly with journals, and shows every way a journal can come in.

```mermaid
flowchart LR
  subgraph Q1["Owing at 30/06 (Q1, locked)"]
    R["Receivable 10.24"]
    M["Fee payable 5.90"]
    T["TDS payable 2.00"]
    C["Carry payable 1.00"]
    O["Other fees collected 0.10"]
  end
  R -->|"Coastal pays 05/07"| Z1["0"]
  M -->|"JV #24 typed, invoice attached"| Z2["0, then Q2's fee owed"]
  T -->|"JV #25 imported from Excel"| Z3["0"]
  C -->|"JV #26 imported from Excel"| Z4["0"]
  O -->|"JV #27 typed"| Z5["0"]
```

### Q2 at a glance

> **Open in the app:** [Q2 statements](https://dev.altconnects.com/financial_statements/10) · [Journal vouchers](https://dev.altconnects.com/fund_ledger_journals?fund_id=382)

| Date | Event | What it cleared or changed | How it got in |
|---|---|---|---|
| 05/07 | Coastal pays the rest of Drawdown 2, 10.24 | Drawdown receivable 10.24 → 0 | CapHive record |
| 07/07 | TDS on Distribution 1 deposited, 2.00 (JV #25) | TDS payable 2 → 0 | **Imported from Excel** |
| 10/07 | Q1's management fee paid, 5.90 (JV #24) | Management fee payable 5.90 → 0 | Typed; **invoice attached** |
| 12/07 | Carry paid to the GP, 1.00 (JV #26) | Carry payable 1 → 0 | **Imported from Excel** |
| 15/07 | Stamp duty paid onward, 0.10 (JV #27) | Other fees collected 0.10 → 0 | Typed |
| 20/07 | Legal opinion fee booked as **3.00** by mistake (JV #28) | Professional fees +3, Bank −3 | Typed, approved |
| 25/07 | **Reversal** of JV #28 (JV #29) | Professional fees −3, Bank +3 | **Reverse** button, approved |
| 25/07 | Legal fee booked correctly, 0.30 (JV #30) | Professional fees +0.30, Bank −0.30 | Typed, approved |
| 15/08 | **Distribution 2**: return of capital, 20 (Banyan 12, Coastal 8) | Return of capital −20 *(split)*, Bank −20 | CapHive record |
| 30/09 | Uploads: fee 5.00 + GST 0.90; audit fee 1.50; bank charges −0.10 (June's ₹10,000, as promised); interest 1.30 | Q2's fee owed (payable back to 5.90); the rest through the bank | Uploaded |
| 30/09 | Valuations: Northwind 0.85 a share (170), Aurora CCPS 1.10 (88) | Fair value adjustment +13 · Change in unrealised gain +13 | CapHive record |

---

### Q2-A: Paying the manager, with the invoice attached (JV #24)

> **Open in the app:** [JV #24](https://dev.altconnects.com/fund_ledger_journals/24) (the invoice is under its attachments)

**Context**
- The fund owes the manager 5.90 for Q1, sitting in Management fee payable.
- On 10/07/2026 it paid from HDFC.

**What we did**
1. FM21 User entered a new journal voucher for 5.90: Management fee payable −5.90, Bank −5.90.
   - On screen, **New journal voucher** → **Quick fill: Management fee paid** fills exactly these two accounts; you
     type the amount once.
2. She attached the manager's invoice (a PDF) on the journal's page.
3. She submitted it; FM7 User1 approved it.

**Why**
- **Why a journal:** the payment happened only in the bank. CapHive has no record of it.
- **Why attach the invoice:** the auditors' first question about any payment is "show me the invoice". Attached, it
  travels with the journal.

**What happened**
- Management fee payable −5.90, Bank −5.90. The payable went to zero.
- On 30/09 Q2's own fee was uploaded, so the payable is 5.90 again at the end of Q2. That one is paid in October.

---

### Q2-B: Importing journals from Excel (JV #25, #26, and one refused)

> **Open in the app:** [JV #25](https://dev.altconnects.com/fund_ledger_journals/25) · [JV #26](https://dev.altconnects.com/fund_ledger_journals/26) · the upload and its results: [Import uploads](https://dev.altconnects.com/import_uploads)

**Context**
- The accountant prepared three payments in a spreadsheet: TDS deposited, carry paid, and a courier bill.
- Typing many journals one by one is slow, so the ledger accepts them from Excel.

**What we did**
- Ledger tab → **Journal vouchers** → **Import from Excel**, with a file of six rows. Rows that share a **Journal Ref**
  make one journal:

| Journal Ref | Lines (rupees) | Result |
|---|---|---|
| J-TDS-Q1 | TDS payable Debit 2,00,000 · hdfc current a/c 0123 Credit 2,00,000 | ✓ Imported as JV #25. The lower-case account name still matched |
| J-CARRY-Q1 | Carry payable Debit 1,00,000 · HDFC Current A/c 0123 Credit 1,00,000 | ✓ Imported as JV #26 |
| J-COURIER | Professional fees Debit 2,000 · HDFC Current A/c 0123 Credit 1,999.70 | ✗ *"Journal J-COURIER not imported: Lines don't balance: difference ₹0.30"* |

**Why the rules work this way**
- **A journal comes in whole or not at all.** Both J-COURIER rows were refused. Half a journal would unbalance the books.
- **The good journals still come in.** One bad journal doesn't block the rest of the file.
- **Imported journals still need approval.** They arrive **Waiting for approval**, just like typed ones.

**What happened**
- The upload's result said 6 rows, 2 failed.
- FM21 User, who uploaded the file, tried to approve. She was refused: *"You prepared this journal, so someone else must
  approve it."* FM7 User1 approved both.

**If it's refused (uploading the same file again)**
- All 6 rows failed, for example: *"Journal J-TDS-Q1 not imported: This Journal Ref was already imported (journal
  #25)."*
- **Why:** uploading a file twice by accident must never pay the TDS twice in the books.

---

### Q2-C: Correcting an approved journal (JV #28 → #29 → #30)

> **Open in the app:** [JV #28](https://dev.altconnects.com/fund_ledger_journals/28) · [JV #29](https://dev.altconnects.com/fund_ledger_journals/29) · [JV #30](https://dev.altconnects.com/fund_ledger_journals/30)

**Context**
- A legal opinion fee of 0.30 (₹30,000) was typed as 3.00 by mistake, and FM7 User1 approved it as JV #28.

**What we did**
1. FM21 User opened JV #28 and clicked **Reverse**. That created JV #29: every line the other way round, dated
   25/07/2026, as a draft.
2. FM7 User1 approved JV #29. JV #28 + JV #29 now add up to zero.
3. FM21 User typed the correct 0.30 as JV #30, and FM7 User1 approved it.

**Why**
- **Why not just edit JV #28:** an approved journal is never edited. If it could be, the figures someone approved could
  change without anyone noticing.
- **Why the reversal needs approval too:** it changes the books just like any journal.
- **The result is an honest audit trail:** the mistake, its undoing and the correction are all visible.

**What happened**
- Q2's Professional fees: 1.50 audit + 3.00 − 3.00 + 0.30 = **1.80**.

---

### Q2-D: A return of capital (the fourth split)

> **Open in the app:** [Distributions](https://dev.altconnects.com/capital_distributions?fund_id=382) · the split: [Ledger Overview](https://dev.altconnects.com/fund_ledger_setting?fund_id=382) → **Posting rules**

**Context**
- On 15/08/2026 the fund paid investors 20 (Banyan 12, Coastal 8). This isn't profit. It gives back money they put
  in.
- On each payment the custom field **Distribution Type** was set to "Return of capital".

**What we did**
- Set up a split on the distribution's **Gross** line: by the choice field `distribution_type` = "Return of capital",
  to the **Return of capital** account.

**Why**
- Investors and their tax advisers treat profit paid out and capital given back very differently. The statements
  must show them apart.
- This kind of split moves the **whole** line of every payment with that value. Any other distribution stays in
  "Distributions to unitholders".

**What happened**
- The capital section now shows Distributions −50 (profit paid out in Q1) and Return of capital −20 (capital given
  back in Q2) on separate lines.

---

### Q2 close: all checks pass, locked without a reason

> **Open in the app:** [Q2 statements](https://dev.altconnects.com/financial_statements/10)

| Check | Result | Why |
|---|---|---|
| Balance, NAV, capital, roll-forward | ✓ Passed | As in Q1 |
| Bank reconciliation | ✓ Passed | The ₹10,000 of June charges was uploaded, so the 30/09 HDFC balance of 211.35 agrees |
| **Continuity** | ✓ *"Openings agree with 01/04/2026 – 30/06/2026, locked"* | Every Q2 opening equals Q1's locked closing: nothing in Q1 changed after it was locked |
| No entries feed this line | ⚠ Dividend income | It's used in October |

- **Q2's profit: 6.50.** Interest 1.30 + unrealised gain 13.00 − management fee 5.90 − professional fees 1.80 − bank
  charges 0.10.
  - The unrealised gain: Northwind 170 − 150 = 20 and Aurora 88 − 80 = 8, so 28 in all, up 13 from 15.
- **FM7 User1 locked Q2. No reason was needed:** no check warned in a way that asks for one.
- The audit support was filed.

---

## 12. October 2026: a period still open

**Context**
- October is deliberately left as a **draft**, the way a fund looks in the middle of its close.
- The Overview's **This period** card has real work on it, and every unfinished journal state is visible.

### October at a glance

> **Open in the app:** [October statements](https://dev.altconnects.com/financial_statements/11) · waiting: [JV #32](https://dev.altconnects.com/fund_ledger_journals/32) · draft: [JV #33](https://dev.altconnects.com/fund_ledger_journals/33) · rejected: [JV #34](https://dev.altconnects.com/fund_ledger_journals/34) · dividend: [JV #31](https://dev.altconnects.com/fund_ledger_journals/31)

| Date | Event | State | What it shows |
|---|---|---|---|
| 10/10 | Q2's management fee paid, 5.90 (JV #32) | **Waiting for approval** | Not in the figures yet: Management fee payable still shows 5.90 |
| 12/10 | Northwind pays a dividend of 1.50 | Recorded as a portfolio cashflow, **and** entered as JV #31 (Bank +1.50, Dividend income +1.50), approved | The ledger doesn't read portfolio cashflows; a journal is needed |
| 15/10 | Courier charges, 0.02 (JV #34) | **Rejected** by FM7 User1: *"Paid from the operating account, not HDFC 0123"*. Back to draft | Rejection needs a reason, and the journal returns to its preparer |
| 20/10 | Saffron Foods bought, 30 | CapHive record | Investments – cost 260, Bank −30 |
| 31/10 | Legal fees accrued, 0.40 (JV #33) | **Draft**, not sent yet | Drafts have no effect on any figure |

**Only approved journals count.** JV #32, #33 and #34 change nothing in October's figures until approved.

### October's checks

| Check | Result | What to do |
|---|---|---|
| Balance, NAV, capital, roll-forward | ✓ Passed | — |
| Continuity | ✓ Passed against locked Q2 | — |
| **Bank reconciliation** | ⚠ *"CapHive's Bank ₹1,82,85,000.00 vs HDFC statement balance ₹2,11,35,000.00 — difference ₹28,50,000.00: more cash in the bank than CapHive expects…"* | October's bank statement isn't uploaded yet, so CapHive compares with the latest one it has, from 30/09. The difference is October's own movements: −30 Saffron + 1.50 dividend = −28.50. Upload the 31/10 balance and regenerate |
| **Portfolio income** | ⚠ *"1 portfolio income receipt (₹1,50,000.00) — dividends or interest from portfolio companies — in this period. The ledger doesn't read them…"* | A reminder to make sure the dividend is in the ledger. JV #31 did that. This warning never makes Lock ask for a reason |

### The "This period" card, mid-close

> **Open in the app:** [Ledger Overview](https://dev.altconnects.com/fund_ledger_setting?fund_id=382) → **This period** card

```mermaid
flowchart LR
  A["1 Bank reconciliation<br/>⚠ upload Oct balance"] --> B["2 Journals approved<br/>✗ JV #32 waiting"] --> C["3 Generated ✓"] --> D["4 Checks ✓<br/>2 warnings"] --> E["5 Locked ○"]
```

| Step | State | Why | Next action |
|---|---|---|---|
| 1 Bank reconciliation | ⚠ | No October bank statement yet | Upload the 31/10 HDFC balance |
| 2 Journal vouchers approved | ✗ | JV #32 is waiting | FM7 User1 approves it |
| 3 Statements generated | ✓ | — | Regenerate after steps 1 and 2 |
| 4 Checks | ✓ | None failed; two warnings to review | Review the warnings |
| 5 Locked | ○ | Not yet | Lock once the above are done |

---

# Part 4: Reference

## 13. Every journal voucher in the fund

| JV | Date | Kind | Description | Lines | Status | How it came in |
|---|---|---|---|---|---|---|
| [#21](https://dev.altconnects.com/fund_ledger_journals/21) | 31/03/2026 | Opening balance | Audited Balance Sheet at 31/03/2026 | Bank 95, Investments 300, FV adj 20 / Accrued 5, Unit capital 400, Accumulated P&L 10 | Approved | Setup step 5 |
| [#22](https://dev.altconnects.com/fund_ledger_journals/22) | 20/04/2026 | Payment | Opening accrued expenses paid | Accrued expenses −5, Bank −5 | Approved | Typed |
| [#24](https://dev.altconnects.com/fund_ledger_journals/24) | 10/07/2026 | Payment | Management fee paid | Fee payable −5.90, Bank −5.90 | Approved | Typed; invoice attached |
| [#25](https://dev.altconnects.com/fund_ledger_journals/25) | 07/07/2026 | Payment | TDS on Distribution 1 deposited | TDS payable −2, Bank −2 | Approved | Excel (J-TDS-Q1) |
| [#26](https://dev.altconnects.com/fund_ledger_journals/26) | 12/07/2026 | Payment | Carry paid to the GP | Carry payable −1, Bank −1 | Approved | Excel (J-CARRY-Q1) |
| [#27](https://dev.altconnects.com/fund_ledger_journals/27) | 15/07/2026 | Payment | Stamp duty paid onward | Other fees collected −0.10, Bank −0.10 | Approved | Typed |
| [#28](https://dev.altconnects.com/fund_ledger_journals/28) | 20/07/2026 | Payment | Legal opinion fee paid | Professional fees +3, Bank −3 | Approved | Typed (wrong amount) |
| [#29](https://dev.altconnects.com/fund_ledger_journals/29) | 25/07/2026 | Reversal | Reversal of journal #28 | Professional fees −3, Bank +3 | Approved | Reverse button |
| [#30](https://dev.altconnects.com/fund_ledger_journals/30) | 25/07/2026 | Payment | Legal opinion fee paid (corrected) | Professional fees +0.30, Bank −0.30 | Approved | Typed |
| [#31](https://dev.altconnects.com/fund_ledger_journals/31) | 12/10/2026 | Adjustment | Dividend received from Northwind Logistics | Bank +1.50, Dividend income +1.50 | Approved | Typed |
| [#32](https://dev.altconnects.com/fund_ledger_journals/32) | 10/10/2026 | Payment | Management fee paid | Fee payable −5.90, Bank −5.90 | **Waiting for approval** | Typed |
| [#33](https://dev.altconnects.com/fund_ledger_journals/33) | 31/10/2026 | Adjustment | Legal fees accrued for October | Professional fees +0.40, Accrued +0.40 | **Draft** | Typed |
| [#34](https://dev.altconnects.com/fund_ledger_journals/34) | 15/10/2026 | Payment | Courier charges paid | Professional fees +0.02, Bank −0.02 | **Draft (rejected)** | Typed |

- **How to read the signs:** "+" means the account goes up, "−" means it goes down. Paying the fee lowers what's owed
  (Fee payable −5.90) and lowers the bank (Bank −5.90).
- **Why there's no #23:** it was a journal dated 25/06/2026, made only to test refusal 10 (approving into locked Q1)
  and then undone. Journal numbers are never reused.
- **The life of a journal** (draft, waiting, approved, rejected, reversed) is drawn in §4: [A journal's life](#a-journals-life-draft-to-approved).

---

## 14. The four splits

> **Open in the app:** [Ledger Overview](https://dev.altconnects.com/fund_ledger_setting?fund_id=382) → **Posting rules**

**Where:** Ledger tab → **Overview** → **Posting rules** → **Split** on the line to split. A split is set up once and
applies to every event of that kind since the ledger start date, once draft statements are regenerated. Locked
statements don't change.

| Line split | How much moves | To | Why this fund needed it | What it did |
|---|---|---|---|---|
| Capital call: Other Fees | **A fee, by name:** "Default Interest" | Interest income | Default interest is the fund's own income, not money to pay onward | 0.20 of Drawdown 2's Other Fees became income; stamp duty stayed in Other fees collected |
| Distribution: Other deductions | **A fee, by name:** "Carry Paid in distribution" | Carry payable | Carry must show separately from the manager's fee | Distribution 1's 1.00 carry shows as owed to the GP |
| Sale: Received in the bank | **A number field:** `exit_cost` | Deal and exit costs | The bank received less than the sale price | Northwind's 2.00 became an expense; the bank shows the 173 actually received |
| Distribution: Gross | **A choice field, by value:** `distribution_type` = "Return of capital" | Return of capital | Capital given back must show apart from profit paid out | Distribution 2's 20 shows as Return of capital |

**How a split stays balanced** is drawn in §4: [Splits: how a split changes a posted line](#splits-how-a-split-changes-a-posted-line).

---

## 15. The Day book and the downloads

> **Open in the app:** [Day book](https://dev.altconnects.com/fund_ledger_transactions?fund_id=382) · [Q1 bank drill-down](https://dev.altconnects.com/financial_statements/9/legs?account_id=103&column=balance)

| What | Where | What it shows | In this fund |
|---|---|---|---|
| **Day book** | Ledger tab → **Day book** | Every transaction the ledger counts, with both sides, debits and credits | 31/03/2026 to 31/10/2026: **30 transactions**, debits = credits = **1,017.85**, "Balanced". 10 from CapHive records, 10 uploads, 10 journals |
| **One account's ledger** | Click an account name in the Day book | Every line of that account, the account on the other side, and the running balance | **HDFC Current A/c 0123** ends on the Balance Sheet figure |
| **Download Excel** | **Download Excel** on the Day book | The same, as a file. Built in the background; you get an alert and an email with a link | Two files were filed for FM21 User: the whole Day book, and the bank's account ledger |
| **Drill-down from a figure** | Click any figure on a ledger statement | Every line behind that figure, the account on the other side, and **Both sides**, which opens that transaction in the Day book | Bank 230.71 in Q1 lists the eight lines in §9 |
| **Trial balance** | The statements' Excel, or **Trial balance (Excel)** on the This period card | Every account's opening, debits, credits and closing | In the Q1, Q2 and October Excels |
| **Audit support as locked** | The locked statement page | The Excel filed at lock | Q1 and Q2 |

**Why the Day book matters:** it's the one place where every rupee in the statements can be traced to the event that
caused it. Auditors usually ask for it first.

---

## 16. Every refusal: what CapHive said, why, and what to do

Each one was tried against the real system. Where trying it needed data changed first, the change was undone
afterwards, so the fund itself stays clean.

| # | What was tried | What CapHive said | Why it refuses | What to do |
|---|---|---|---|---|
| 1 | Switch on right after the template | "Choose the ledger start date, Set the offset account of Interest income and Professional fees, Approve the opening balance first, and Resolve 2 mapping conflicts" | The ledger can't produce correct figures until setup is complete | Work through the setup steps; each item has a **Fix** link |
| 2 | Bank job on an expense account | "Bank must be an asset account" | A bank account is something the fund owns | Pick an asset account |
| 3 | Delete the spare Bank while accounts pay from it | "Bank is where other accounts settle. Change their settles-against rule first." | Those accounts would lose their other side | Repoint their offset accounts (step 3), then delete |
| 4 | An expense account as an offset account | "Offset account must be an asset or liability account" | An expense is paid from somewhere (bank) or owed to someone (payable) | Use the Bank or a payable |
| 5 | Start date of 01/10/2026 | "Ledger start date must be the first day of a financial year (e.g. 01/04/2027)" | The opening balance must be an audited year-end Balance Sheet | Use the first day of a financial year |
| 6 | Switch on while the opening waits | "Approve the opening balance first and Resolve 2 mapping conflicts" | No approved starting point yet | Ask the approver (**Remind approvers**) |
| 7 | The preparer approves the opening | "You prepared this journal, so someone else must approve it" | Maker–checker | A second person with the Approver role approves |
| 8 | Switch on with two conflicts | "Resolve 2 mapping conflicts" | Money would be counted twice | **Use as bank statement balance** or **Exclude** |
| 9 | Lock Q1 with a bank difference and no reason | "Give a reason (10–500 characters) for locking with a cash difference." | Readers of locked figures must see why the bank differs | Write why the bank differs |
| 10 | Approve a journal dated inside locked Q1 (25/06) | "01/04/2026 – 30/06/2026 statements are locked. Unlock them first." | It would change locked figures | Date it in the open period, or unlock Q1 |
| 11 | The uploader approves an imported journal | "You prepared this journal, so someone else must approve it" | Uploading counts as preparing | Someone else approves |
| 12 | The same journal file uploaded twice | "Journal J-TDS-Q1 not imported: This Journal Ref was already imported (journal #25)" | Duplicates would double the payment | Nothing to do: nothing was duplicated |
| 13 | An imported journal that doesn't balance | "Journal J-COURIER not imported: Lines don't balance: difference ₹0.30" | Every journal must balance | Fix the row in the file and upload just that journal |
| 14 | A typed journal that doesn't balance (4.72 against 4.42) | "Lines don't balance: difference ₹30,000.00" | Every journal must balance | Check each amount's column |
| 15 | A journal with one line | "A journal needs at least two lines" | Every event has two sides | Add the other side |
| 16 | A payment dated 31/03/2026 | "Only the opening balance can be dated before the ledger start date" | The ledger doesn't count anything before the start date | Date it on or after 01/04/2026 |
| 17 | A second opening balance | "Opening key This fund already has an opening balance" | There's only one starting point | Change the existing one, or reverse and re-enter. ("Opening key" is a wording slip; see §18) |
| 18 | Change the start date while the ledger is on | "Switch the ledger off to change the ledger start date" | It would change every figure since go-live | Switch off first |
| 19 | Generate 01/01/2026 – 30/06/2026 | "This period starts before the ledger start date (01/04/2026). Generate up to 31/03/2026, or from 01/04/2026." | Half the period would be ledger figures and half not | Split the period at the start date |
| 20 | Regenerate locked Q1 | "These statements are locked." | Locked figures never change | Unlock first, if the change belongs there |
| 21 | A Q1 collection corrected 30 → 29 after Q1 was locked; Q2 regenerated | Continuity failed: "Drawdown receivable: opening ₹11,24,000.00, but 01/04/2026 – 30/06/2026 was locked with closing ₹10,24,000.00; HDFC Current A/c 0123: opening ₹2,29,71,000.00, but … locked with closing ₹2,30,71,000.00. Unlock and relock … if the change belongs there, or reverse it and book an adjustment journal in this period." | Q1's locked figures no longer match the records | Decide where the difference belongs: unlock, regenerate and relock Q1, or reverse it and adjust in Q2 |
| 22 | No bank statement balance set up | "Skipped — no bank statement balance set up" | Nothing to compare against | Pick the bank balance upload under **Settings** |
| 23 | Money kept back from a distribution with no fee or split behind it | "₹1,00,000.00 deducted from distributions in this period isn't explained by an Expense fee or a split, so it sits in Management fee payable as one amount…" | Unexplained money sits in the wrong payable | Record the deduction as a fee on the distribution, or add a split |
| 24 | A payment paid more than its gross | "1 distribution payment paid more than gross after tax: the deduction is negative, so Management fee payable goes down instead of up…" | Usually a sign error in the fees | Check the signs of the Expense fees |
| 25 | A split asking for more than its line has (₹5,00,000 on each of two payments) | "₹10,00,000.00 from splits didn't fit: a split can't move more than its line has, so the rest stayed where it was…" | A split can't unbalance a line | Check the values in the custom field |
| 26 | An expense upload whose account has no offset account | Balance failed by ₹3,50,000.00: every audit fee upload since the start date (1.50 + 1.50 + 0.50) lost its bank side | One-sided entries can't balance | Set the account's offset account |
| 27 | Approve a journal you edited | "You prepared this journal, so someone else must approve it" | Editing counts as preparing | Someone else approves |
| 28 | Switch on again after switching off, with Q1 and Q2 locked | "Unlock 01/04/2026 – 30/06/2026 and 01/07/2026 – 30/09/2026 first" | Switching on would change locked figures | Don't switch off a fund with locked periods unless you mean to unlock them |

**Which warnings make Lock ask for a reason:** a bank difference, and items 23, 24 and 25. The Portfolio income warning
never does.

---

## 17. What this fund does not show, and why

| Part of the ledger | Why it isn't in the fund | Where it's covered |
|---|---|---|
| **Stock conversion** (Aurora's CCPS into equity) | A real path (the ledger posts nothing for a conversion), but today a conversion breaks the figures of earlier locked periods. See §18. It can be switched on when building the fund | §18 |
| **Copy from another fund** (step 1) | An alternative to the template; the template path is shown instead | [User guide, setup](../user_guides/fund_ledger_user_guide.md#setting-up-a-fund-once) |
| **+ Create new** system account (step 2) | The template filled all 11 jobs, so none was missing | Same |
| **Fees collected for the manager** | One setting per fund. This fund keeps fees as investors' capital, and no call includes a fee inside the call amount | [User guide, how the figures are worked out](../user_guides/fund_ledger_user_guide.md#how-the-figures-are-worked-out) |
| **"No valuation yet" warning** | Every purchase is valued at cost on the day it's bought, so Saffron Foods never lacked a valuation. The warning appears only when a holding has no valuation at all | — |
| **"Not tagged" income** | Every income and gain account here has a tax type | — |
| **US words** | Each site uses its own words; this fund is an Indian AIF | [Terms in India and the US](../user_guides/fund_ledger_user_guide.md#terms-in-india-and-the-us) |

---

## 18. Issues found while building it

| # | Issue | What should happen | What happens | Effect | For now |
|---|---|---|---|---|---|
| 1 | **A stock conversion changes the figures of locked periods (a bug)** | Converting Aurora's 80 CCPS (cost 80) into 80 equity shares on 01/09/2026 moves the cost to the new shares from that date. Nothing before 01/09/2026 changes | CapHive then reports the CCPS on 30/06/2026 as 80 shares at a cost of **0**, a paper gain of 80 that never existed | Q1's fair value adjustment, locked at 15, recomputes as **95**. Q2's continuity fails: *"Fair value adjustment: opening ₹95,00,000.00, but 01/04/2026 – 30/06/2026 was locked with closing ₹15,00,000.00"*, so Q2 can't be locked | The conversion is left out of the fund. The fault is in the portfolio's "holding as of a date" calculation, outside the ledger, so other as-of reports of converted holdings are likely affected too |
| 2 | **The second-opening-balance message starts with "Opening key"** | "This fund already has an opening balance" | "Opening key This fund already has an opening balance" | An internal field name shows to users | Cosmetic |
| 3 | **The user guide overstates switching back on** | It should say switching on restores everything *while no period since the start date is locked* | It says switching on "restores everything" | Someone may switch off a fund with locked periods and be unable to switch on without unlocking | See §10 and refusal 28 |

---

## 19. Who did what, and who was told

| Action | Who | Who was told |
|---|---|---|
| Prepared and submitted every journal, uploaded the Excel, switched on and off, generated statements, downloaded the Day book | **FM21 User** (update access to the fund) | Approvers tagged Fund accounting (FM7 User1), on each submission; once per Excel upload |
| Approved and rejected journals; locked Q1 and Q2 | **FM7 User1** (update access + the Approver role) | FM21 User, on each approval or rejection |
| Ledger switched on or off | FM21 User | Every Fund accounting user who can see the fund (FM21 User and FM7 User1) |
| Day book Excel ready | FM21 User | FM21 User (an alert with a one-day link, and an email) |
| Splits added | FM21 User | Nobody: draft statements show them once regenerated |
| Calls and distributions | — | **No investor was told anything:** the investor-side records were created without notices |

---

## 20. Building it again

The fund in this guide was built on staging with:

```
RAILS_ENV=staging bin/rails fund_ledger:showcase_fund ENTITY_ID=157 USER_ID=379 APPROVER_ID=103 FUND_NAME="Ledger Showcase Fund" EXECUTE=1
```

Operations can build a fresh copy the same way on staging or a development machine, never production:

- **Without `EXECUTE=1`,** it only prints what it would do.
- **Each run creates a new fund** and changes nothing that already exists.
- **`USER_ID`** is the preparer and **`APPROVER_ID`** the approver. They must be different people.
- **`FUND_NAME=…`** names the fund. **`WITH_CONVERSION=1`** adds Aurora's stock conversion, once issue 1 in §18 is
  fixed.
- Every figure, check and message the run produced is saved alongside the build. That's where the numbers in this
  guide came from.

---

## 21. Frequently Asked Questions

**Why does the Balance Sheet balance when nobody uploaded a bank figure?**
Because CapHive works out the other side of every event itself, from the records. A collection raises the bank and lowers the receivable; a
distribution lowers the bank by the net paid and records the TDS owed; an uploaded audit fee lowers the bank through its
offset account. The bank at 30/06/2026, 230.71, is the opening 95 plus those lines (see "The bank, line by line" in §9).

**Are the ledger lines saved somewhere, or worked out each time?**
Worked out each time. Nothing is posted or stored: whenever statements are generated, the Day book is opened, a figure
is clicked or the Excel is downloaded, CapHive works the lines out from the records, the approved journals and the
setup. What *is* stored is the statement figures when generated, and at lock the audit support Excel with the lines
exactly as they were. See "Worked out each time, never stored" in §4.

**If the ledger works the bank out, why upload the bank statement balance at all?**
To check CapHive's figure against the real bank. That's how Q1's missing ₹10,000 of charges was caught. The upload is
no longer counted as the bank. **Use as bank statement balance** (step 6) set that up.

**What's the difference between an offset account and a split?**
An offset account gives an *uploaded* expense or income its other side (bank or payable), once for every upload of that
account. A split moves *part of a line CapHive posted* (from a call, distribution, purchase or sale) to a different
account. Offset accounts are about uploads; splits are about CapHive's own records.

**How do I get the carry kept back from a distribution to show as owed to the GP?**
Add a split on the distribution's **Other deductions** line, by the fee's name ("Carry Paid in distribution"), to
**Carry payable**. In this fund that put Distribution 1's 1.00 into Carry payable, and JV #26 paid it in July.

**What happens if the bank and the bank statement don't agree when I lock?**
Lock asks for a reason of 10–500 characters and keeps it with the frozen statements, on screen and in the PDF and Excel.
Q1 was locked with a ₹10,000 difference and the reason "HDFC debited Rs 10,000 of June bank charges…". The charges were
uploaded in Q2, where the reconciliation passed.

**How do I fix a journal that was approved with the wrong amount?**
Click **Reverse** on it. That creates a draft with every line the other way round, which needs approval too. Then enter
the right journal. JV #28 (3.00), its reversal JV #29 and the correct JV #30 (0.30) show the whole sequence.

**What happens if the same journal file is uploaded twice?**
Every journal in it is refused with "This Journal Ref was already imported (journal #…)", so nothing is created twice. In
this fund the second upload of the July file failed all 6 rows.

**What happens if one journal in an Excel file is wrong?**
Only that journal is refused, and every one of its rows says why. The other journals in the file are imported. Here
J-COURIER was ₹0.30 out, so both its rows were refused while J-TDS-Q1 and J-CARRY-Q1 came in.

**Why can't I approve a journal I imported, typed or edited?**
Anyone who prepares or edits a journal is recorded as its preparer, and a preparer can never approve it. That's
maker–checker: FM21 User prepares, FM7 User1 approves. FM7 User1 was refused too, on a journal he had edited.

**Why do draft, waiting and rejected journals not change the figures?**
Only approved journals count. Until a second person has checked it, a journal is a proposal, not a fact. JV #32
(waiting) is why October's Management fee payable still shows 5.90.

**Why does October's bank reconciliation warn by 28.50 when nothing is wrong?**
October's bank statement hasn't been uploaded yet, so CapHive compares October's bank (182.85) with the latest statement
it has, from 30/09/2026 (211.35). The difference is October's own movements: the Saffron purchase (−30) and the dividend
(+1.50). Upload the 31/10 balance and regenerate.

**Why is the Northwind dividend both a warning and a journal?**
CapHive records the dividend as a portfolio cashflow, but the ledger doesn't read portfolio cashflows. The warning
reminds the team to put it in the ledger, which JV #31 did. The warning stays as a reminder and never asks for a reason
at Lock.

**Why did the unrealised gain go down in Q1 when Northwind's price went up?**
Half of Northwind was sold, and its share of the paper gain (10) became realised gain. The remaining shares rose from
0.80 to 0.825, adding 5. So the paper gain went from 20 to 15 (−5), while the realised gain was 25. See Q1-H in §9.

**Why does the ledger ignore everything before 01/04/2026?**
The opening balance (JV #21) already sums it up, using audited figures. Counting the old records as well would count
them twice. That's also why, with the ledger off, Professional fees showed 4.50: the 3.00 audit fee from March counted
again.

**Can the ledger be switched off and on again?**
Yes, while nothing since the start date is locked. Switching off regenerates draft statements from uploads only, and
switching on brings every figure back, as §10 showed on Q1. Once periods are locked, Switch on asks you to unlock them
first.

**Why wasn't the stock conversion included?**
A conversion today makes CapHive misstate the holding's cost for dates before the conversion. That changes locked
figures and fails the next period's continuity check. It's described in §18 and can be added back once fixed.

**Where is the support the auditors need for a locked quarter?**
Open the locked statement set and click **Audit support as locked**. It's the Excel filed at the moment of locking, for
Q1 and Q2 here, and it never changes afterwards.
