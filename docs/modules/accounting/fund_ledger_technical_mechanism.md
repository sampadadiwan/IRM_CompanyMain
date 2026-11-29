# Fund Ledger: how a CapHive event becomes ledger lines

This note answers one question: **when a fund records an event in CapHive (say a distribution), how does it end up
in the fund's ledger?**

It is written in three layers. Read the first one, and go on only if you need more.

| Layer | For | Time | What you get |
|---|---|---|---|
| [Layer 1: the idea](#layer-1-the-idea) | everyone | 2 minutes | The whole mechanism in one picture and one example. No code. |
| [Layer 2: the pieces](#layer-2-the-pieces) | product, accountants, engineers | 10 minutes | The five parts, and what happens at each moment of a quarter. No code. |
| [Layer 3: the detail](#layer-3-the-detail) | engineers | reference | Every concept, code path, SQL query and edge case. |

All three layers use **one example**: the fund *Alpha AIF I* in its first quarter (1 Apr – 30 Jun 2026), with
amounts in ₹ lakh (L). It is the same fund and the same figures as the deck in `docs/presentations/fund_ledger/`.

---

## Layer 1: the idea

### In three sentences

1. CapHive **already holds every event**: the call, the payments, the distribution, the trades.
2. The ledger is **not a second copy** of those events. It is a set of fixed rules that **read the events when
   someone looks** and work out the debits and credits right then.
3. So **nothing happens when an event is saved**: no trigger, no background job. The ledger is simply always up to
   date, because it is recalculated each time.

### The picture

```mermaid
flowchart LR
    A["Events CapHive already holds<br/>(call, payment, distribution, trade…)"] -->|"read when someone looks"| B["Ledger rules<br/>(one fixed rule per kind of event)"]
    B --> C["Debits and credits<br/>on screen and in reports"]
```

Nothing sits between the events and the screens. There is no ledger table being filled in the background.

### The one example

On **25 May** Alpha AIF I pays out a distribution: **50 L** due to investors, **2 L** of tax held back, so **48 L**
leaves the bank.

| Step | What happens |
|---|---|
| 1. The fund records the payout in CapHive | CapHive saves the payout, as it always has: "gross 50, tax 2, paid 48". **Nothing else.** |
| 2. Someone opens the ledger, a statement or a report | The distribution rule reads that payout and works out three lines: **Bank −48**, **TDS payable +2** (tax owed to the government), **Distributions −50** (investors' share paid back) |
| 3. Someone corrects the tax to 3 the next day | Only the payout changes. The next time anyone looks, the lines are Bank −47, TDS payable +3, Distributions −50. No resync is needed. |

### An everyday comparison

It works like a **spreadsheet formula**. A cell with `=SUM(B2:B9)` is never "posted to". It shows the right
total whenever you look, because it is worked out from the cells it reads. The ledger is formulas over CapHive's
records.

### The only two moments something is saved

- **Generate statements:** the quarter's totals per account are saved, so the statement shows the numbers it was
  checked against.
- **Lock:** those totals are frozen, so a signed statement never changes. If a record changes later, CapHive shows
  **"Changed since locked"** instead of changing the signed numbers.

> **So, to the original question:** a distribution is not converted by a callback, hook or Sidekiq job. It is read
> by a fixed rule whenever ledger figures are needed. Sidekiq is used only at *Generate* and *Lock*, to save totals
> and files.

---

## Layer 2: the pieces

### The five parts

```mermaid
flowchart TD
    subgraph IN["What goes in"]
        R["① CapHive events<br/>calls, payments, distributions,<br/>trades, valuations"]
        X["③ Things events can't say<br/>uploaded bills (audit fee…)<br/>manual journals"]
    end
    S["④ Starting point<br/>go-live date + opening balances"]
    RULES["② Fixed rules + the fund's account choices<br/>'Bank is our HDFC account'"]
    L["The ledger<br/>(worked out, never saved)"]
    OUT["Screens: preview, Transactions page,<br/>click-through on any figure"]
    SAVE["⑤ Saving points<br/>Generate saves totals · Lock freezes them"]

    R --> RULES
    X --> RULES
    S --> RULES
    RULES --> L
    L --> OUT
    L --> SAVE
```

#### ① CapHive events: what the ledger reads

The ledger reads the records CapHive already keeps. It never adds anything to them, and never asks anyone to type an
event twice.

#### ② Fixed rules, one per kind of event

Each kind of event has one rule saying which accounts it changes. Each rule always changes both sides by the same
amount, so the books stay balanced.

| Event in Alpha AIF I's quarter | The rule writes |
|---|---|
| 1 Apr: call of 100 | Owed by investors +100 · Investors' capital +100 |
| 15 Apr: investors pay 95 | Bank +95 · Owed by investors −95 |
| 2 May: buy shares for 120 | Investments +120 · Bank −120 |
| 20 May: sell shares that cost 40 for 60 | Bank +60 · Investments −40 · Gain +20 |
| 25 May: payout 50, tax 2, paid 48 | Distributions −50 · Bank −48 · Tax owed +2 |
| 30 Jun: holdings worth 5 more | Value above cost +5 · Unrealised gain +5 |

The rules use the fund's **own accounts**. When it switches the ledger on, the fund tells CapHive once which of its
accounts is the bank, which holds tax owed, and so on. For Alpha, "Bank" is *HDFC Current A/c 0123*.

#### ③ Things the events can't say

Two inputs cover what CapHive's events don't record:

- **Uploaded bills and incomes**, such as the 30 Jun audit fee of 2. The fund sets two things once per account:
  - which account the bill goes to (*Audit fees*);
  - where its other side goes: paid from Bank, or still owed. This is called **settles against**.

  The audit fee then gives **Audit fees +2 · Bank −2**.
- **Manual journals** for anything else, such as paying the manager's 4.72 fee (*Fee payable −4.72 · Bank −4.72*).
  One person enters a journal and a different person approves it. **Only approved journals count.**

#### ④ The starting point

- The ledger starts on a **go-live date**, here 1 Apr 2026.
- The balances on the day before go-live are entered once, as the **opening journal**, from the audited Balance
  Sheet: Bank 50, Investments 400, value above cost 30, bills owed 5, investors' capital 450, past profit 25.
- Events dated before go-live are **never read**. Their effect is already inside those audited balances.

#### ⑤ The saving points

| Action | What is saved | Why |
|---|---|---|
| **Generate** statements | Each account's totals for the period (e.g. Bank 30.23 on 30 Jun) | The statement, its PDF and its checks all use the same numbers |
| **Lock** | A frozen copy of those totals, plus an Excel of every line behind them | A signed statement must never change |

**Never saved anywhere:** the individual lines, such as "Bank −48 on 25 May". These are always worked out fresh.

### A quarter, moment by moment

| When | What the user does | What CapHive does | Saved? |
|---|---|---|---|
| 25 May | Records the payout | Saves the payout record, as always | The payout only |
| Any day | Opens the Transactions page or a preview | Reads all events up to that day and works out the lines | Nothing |
| Any day | Clicks the Bank figure on a statement | Lists every line behind it: +50 opening, +95, −120, +60, −48, −4.72, −2, −0.05 = **30.23** | Nothing |
| 2 Jul | Presses **Generate** for Q1 | A background job works out every account's totals and saves them | Q1 totals |
| 5 Jul | Presses **Lock** | Freezes the totals; a background job files the Excel of lines | Frozen copy + Excel |
| August | Uploads a forgotten 28 Jun courier bill of ₹10,000 | Saves the bill, as always | The bill only |
| Next time Q1 is opened | — | Works out Q1 again from today's records, compares with the frozen copy, and finds Bank 30.13 against the locked 30.23 | Nothing. It shows **"Changed since locked"** |

```mermaid
flowchart LR
    E["Event recorded"] -->|"nothing runs"| W["Wait until<br/>someone looks"]
    W --> V["Viewing: lines worked out<br/>on the spot, nothing saved"]
    W --> G["Generate: totals<br/>worked out and saved"]
    G --> K["Lock: totals frozen"]
    K --> D["Later edit: worked out again,<br/>compared, 'Changed since locked'"]
```

### Where the background jobs fit

There are only three, and none is triggered by saving an event:

1. **Generate:** works out and saves the statement totals, then saves the checks.
2. **Lock:** builds the Excel of lines as they stood when signed.
3. **Download Excel** on the Transactions page: builds a big file without making the user wait.

### Why it is built this way

- **It can't go stale.** A saved copy of the ledger would have to be updated on every edit, delete and import of
  every kind of event. Missing even one would quietly break the books. A worked-out ledger is always current.
- **Nothing in CapHive's existing records or screens had to change.**
- **Lock still protects signed numbers.** It is the only point where a saved copy is needed.
- **The cost:** the rules run again each time someone looks. Each kind of event is one database query, summed in
  the database.

### The allocation engine and the ledger

A common way to put it is: "entries the allocation engine creates (management fees, set-up fees, carry), along
with capital calls and distributions, are pushed to the GL as journal entries." **That is wrong on four counts.**

1. **Nothing is pushed, and no journals are created.** The ledger is worked out when someone looks (see Layer 1).
   Journals exist only for what CapHive's records can't say, and people enter and approve them.
2. **Calls and distributions never go through account entries.** Each has its own fixed rule that reads the call or
   payout record directly (see ② above).
3. **The engine's per-investor entries don't reach the ledger at all.** The engine splits fund amounts across
   investors: each investor's share of the management fee, set-up fee or carry. The ledger is the fund's own books, so it
   reads only **fund-level** entries. If it also read the investors' shares, every fee would be counted twice.
4. **Fund-level fees arrive through mapping, not journals.** The fund's 4.72 management fee bill is an uploaded
   fund-level entry. A mapping rule sends it to *Management fee*, and *settles against* supplies the other side
   (see ③). The one journal in the story, #7, records only the **payment**, because nothing else records it.

The data actually flows the **other way**. The *Allocate GL Account* rule lets an allocation run read approved GL
journals (an audit fee, a professional charge) and split them across investors. Concept 1.19 in Layer 3 has the
detail.

**Next:** Layer 3 has the same story at code level: the classes, the SQL, the background jobs step by step, and every
edge case.

---

## Layer 3: the detail

This layer is for engineers. Every section uses the same Alpha AIF I example unless it says otherwise. Section 5
follows a separate example, in rupees.

- **Code:** `app/packs/funds/financial_statements/services/ledger/` and `financial_statement_calculator.rb`.
- **Design:** `openspec/changes/fund-ledger-derived/`. Its `business-rules.md` holds the worked examples named H…,
  E… and X…
- **Accounting meaning of each rule, and the gaps where a fixed rule gets it wrong:**
  [fund_ledger_event_mapping.md](fund_ledger_event_mapping.md).

**Contents of Layer 3**

- [1. Key concepts](#1-key-concepts)
  - [1.1 Source record vs ledger line](#11-source-record-vs-ledger-line)
  - [1.2 Derived ledger (and the posted alternative)](#12-derived-ledger-and-the-posted-alternative)
  - [1.3 System account](#13-system-account)
  - [1.4 Natural sign, and how debit and credit are decided](#14-natural-sign-and-how-debit-and-credit-are-decided)
  - [1.5 Line, leg and transaction](#15-line-leg-and-transaction)
  - [1.6 Recipe](#16-recipe)
  - [1.7 Go-live, the go-live eve and the opening journal](#17-go-live-the-go-live-eve-and-the-opening-journal)
  - [1.8 Cut-offs and the five figures](#18-cut-offs-and-the-five-figures)
  - [1.9 Balance accounts and movement accounts](#19-balance-accounts-and-movement-accounts)
  - [1.10 The ledger context](#110-the-ledger-context)
  - [1.11 Mapping rule (for uploaded entries)](#111-mapping-rule-for-uploaded-entries)
  - [1.12 Settles against](#112-settles-against)
  - [1.13 Manual journal and maker–checker](#113-manual-journal-and-makerchecker)
  - [1.14 Fee treatment of drawdown fees](#114-fee-treatment-of-drawdown-fees)
  - [1.15 Split](#115-split)
  - [1.16 Statements run and the `FS ·` rows](#116-statements-run-and-the-fs--rows)
  - [1.17 Lock and the frozen copy](#117-lock-and-the-frozen-copy)
  - [1.18 Drift ("Changed since locked")](#118-drift-changed-since-locked)
  - [1.19 Allocation-engine entries and the ledger](#119-allocation-engine-entries-and-the-ledger)
- [2. The short answer, as a table](#2-the-short-answer-as-a-table)
- [3. The big picture: the write path and the read path](#3-the-big-picture-the-write-path-and-the-read-path)
- [4. Code map](#4-code-map)
- [5. A distribution, end to end (worked example)](#5-a-distribution-end-to-end-worked-example)
- [6. The callers, one sequence diagram each](#6-the-callers-one-sequence-diagram-each)
- [7. What happens when a record changes](#7-what-happens-when-a-record-changes)
- [8. Inside the calculator: the order of steps](#8-inside-the-calculator-the-order-of-steps)
- [9. Every recipe at a glance (technical)](#9-every-recipe-at-a-glance-technical)
- [10. Edge cases, with examples](#10-edge-cases-with-examples)
- [11. Performance and large-table hygiene](#11-performance-and-large-table-hygiene)
- [12. Why derived and not posted](#12-why-derived-and-not-posted)
- [13. FAQ](#13-faq)
- [14. Reference: files](#14-reference-files)

---

### 1. Key concepts

Each concept below has four parts:

- **What it is**
- **Why it exists**
- **A worked example with real figures**
- **Where it lives in the code**

#### The running example: Alpha AIF I's first quarter

All the examples in this section follow the fund used in the deck (`docs/presentations/fund_ledger/`). Amounts are in
₹ lakh (L). Section 5 follows a second, separate example in rupees.

- **Go-live:** 1 Apr 2026. **Financial year:** 1 Apr – 31 Mar. **First statement:** Q1, 1 Apr – 30 Jun 2026.
- **Audited Balance Sheet on 31 Mar 2026:**
  - Owns 480: Bank 50, Investments at cost 400, value above cost 30.
  - Owes 5: Payables 5.
  - Belongs to investors 475: Unit capital 450, Accumulated P&L 25.

| Date | Event | Where CapHive keeps it |
|---|---|---|
| 1 Apr | Capital call of 100 | `capital_remittances` (one row per investor) |
| 15 Apr | Investors pay 95 of it | `capital_remittance_payments` |
| 2 May | Buys shares for 120 | `portfolio_investments` (quantity > 0) |
| 20 May | Sells shares that cost 40 for 60 | `portfolio_investments` (quantity < 0) |
| 25 May | Distribution: 50 gross, 2 tax withheld, 48 paid | `capital_distribution_payments` |
| 10 Jun | Manager's fee of 4.72 billed (uploaded entry) and paid (manual journal #7) | `account_entries` + `fund_ledger_journals` |
| 30 Jun | Audit fee of 2 (uploaded entry) | `account_entries` |
| 30 Jun | Holdings' value rises by 5 | `valuations` |
| 30 Jun | Bank charge of 0.05, found at close (uploaded entry) | `account_entries` |

#### How the concepts fit together

```mermaid
flowchart TD
    SR["Source records<br/>(calls, payments, distributions, trades,<br/>valuations, uploaded entries)"]
    MJ["Manual journals<br/>(maker-checker; approved only)"]
    CTX["Context<br/>is the ledger on for this period?<br/>go-live, system accounts, rules"]
    RCP["Recipes<br/>fixed rule per kind of record"]
    MAP["Mapping rules + settles against<br/>(for uploaded entries)"]
    SPL["Splits<br/>move part of a line elsewhere"]
    TXN["Transactions<br/>each = lines on accounts,<br/>in natural sign, debits = credits"]
    CUT["Cut-offs<br/>end, opening, ytd_opening"]
    FIG["Five figures per account<br/>balance, opening, ytd_opening,<br/>period, ytd"]
    RUN["Statements run<br/>stores FS rows"]
    LOCK["Lock<br/>frozen copy"]
    DRIFT["Drift<br/>Changed since locked"]

    SR --> RCP
    SR --> MAP
    MJ --> TXN
    CTX --> RCP
    RCP --> TXN
    MAP --> TXN
    SPL --> TXN
    TXN --> CUT --> FIG
    FIG --> RUN --> LOCK
    LOCK -->|"today's figures differ"| DRIFT
```

---

#### 1.1 Source record vs ledger line

- **What it is:**
  - A **source record** is a row CapHive already keeps for its own reasons: a remittance, a payment, a distribution
    payment, a portfolio investment, an uploaded account entry.
  - A **ledger line** is that record's effect on one account, such as "Bank +95".
- **Why it matters:** the ledger never asks anyone to type the same event twice. The record *is* the event, and the
  lines are worked out from it.
- **Worked example:** the 15 Apr payment.

  ```
  SOURCE RECORD   capital_remittance_payments
                    amount_cents = 95 L, payment_date = 15 Apr 2026, call = "1 Apr call"

  LEDGER LINES    Bank                 +95   (cash arrived)
                  Drawdown receivable  −95   (investors owe 95 less)
  ```

- **In the code:** the source tables are untouched. The lines exist only as Ruby structs (`FundLedgerLegs::Line`)
  or as sums in a hash (`FundLedgerLegDeriver#balances`).

#### 1.2 Derived ledger (and the posted alternative)

- **What it is:** the ledger lines are **computed from the source records every time** a figure is needed. They are
  never saved.
- **Why:** a saved copy has to be kept in step with every edit, delete and import on half a dozen tables. A computed
  one can't fall behind. (Section 12 gives the full reasoning.)
- **Worked example:** on 20 Apr someone notices the 15 Apr payment was really 90, not 95, and corrects it.

| Step | Derived ledger (what CapHive does) | Posted ledger (not chosen) |
|---|---|---|
| Before the fix | Bank shows +95 from the payment | A stored row says Bank +95 |
| Payment edited 95 → 90 | Only the payment row changes | The stored row still says 95, so it is now **wrong** |
| Next time anyone looks | Bank +90, Drawdown receivable 10 still owed. **Right at once.** | Stays wrong until someone reposts or books an adjustment |

- **In the code:** `FundLedgerLegDeriver` and `FundLedgerLegs` are plain service objects. There is no ledger table,
  callback or job for source records.

#### 1.3 System account

- **What it is:** one of 11 fixed slots the recipes write to. Each fund decides which of its *own* statement
  accounts fills each slot. The recipe code only ever asks for the slot (the *kind*), never an account name.
- **Why:** funds name their accounts differently, so a recipe can't look for an account called "Bank". It asks for
  `"bank"` and gets whatever account the fund chose.
- **The 11 kinds** (`FundLedgerSystemAccount::KINDS`), each with the account type it must have:

| Kind | Type | What it holds | Alpha AIF I's account |
|---|---|---|---|
| `bank` | asset | Cash in the fund's bank | HDFC Current A/c 0123 |
| `drawdown_receivable` | asset | Called but not yet paid by investors | Drawdown receivable |
| `investments_cost` | asset | What the fund paid for holdings it still has | Investments – cost |
| `fv_adjustment` | asset | Fair value minus cost of those holdings | Fair value adjustment |
| `contributions` | capital | Capital called (and reinvested distributions) | Unit capital contributed |
| `distributions` | capital | Money paid back to investors, gross of tax | Distributions to unitholders |
| `realised_gain` | gain_loss | Sale proceeds minus cost sold | Realised gain |
| `unrealised_gain` | gain_loss | Change in fair value minus cost | Change in unrealised gain |
| `tds_payable` | liability | Tax withheld, owed to the government | TDS payable |
| `fee_payable` | liability | Fees owed to the manager, and other distribution deductions | Management fee payable |
| `other_fees` | liability | Fees charged on top of calls, held until paid onward | Other fees collected |

- **Worked example:** for the 15 Apr payment the Collections recipe calls `add("bank", paid)`.
  `context.system_account_id("bank")` returns the id of *HDFC Current A/c 0123* (say 912), so +95 lands on account
  912.
- **What switch-on checks:** every kind a recipe needs must be filled before the ledger can be switched on. If a kind
  is somehow unset, `add` skips it, and only a zero amount could be lost that way.
- **In the code:** `fund_ledger_system_accounts` (`kind → financial_statement_account_id`),
  `FundLedgerContext#system_account_id`.

#### 1.4 Natural sign, and how debit and credit are decided

- **What it is:** every amount is kept with the sign that **increases its own account**. So + means "more of this
  account", whatever the account's type. Debit or credit is worked out only when shown, from the account's type.
- **Why:** each recipe can be written as plain additions ("Bank −48, TDS payable +2") without thinking about debits
  and credits. And one rule turns any line into a debit or a credit.
- **The rule** (`FundLedgerLegs.debit?`):

| Account type | Goes up with a | So a **+** line is a | And a **−** line is a |
|---|---|---|---|
| asset, expense | debit | debit | credit |
| liability, capital, income, gain_loss | credit | credit | debit |

- **Worked example:** the 25 May distribution (50 gross, 2 tax, 48 paid).

| Line (natural sign) | Account type | Debit / credit | Plain English |
|---|---|---|---|
| Distributions −50 | capital | **Debit 50** | Investors' share goes down by what they were given |
| Bank −48 | asset | **Credit 48** | Cash out |
| TDS payable +2 | liability | **Credit 2** | Tax now owed to the government |
| | | Debits 50 = Credits 48 + 2 ✓ | |

- **A second example, an expense:** the 30 Jun audit fee of 2. Audit fees (expense) **+2** is a **debit**, and Bank
  **−2** is a **credit**.
- **`flip_sign`:** some funds upload expenses as negative numbers. An account with `flip_sign` turns the uploaded sum
  around once, on the way in, so everything after that is in natural sign. For example, an uploaded −2 becomes +2.
- **In the code:** `FundLedgerLegs::DEBIT_TYPES = %w[asset expense]`, and `FinancialStatementAccount#flip_sign`.

#### 1.5 Line, leg and transaction

- **What they are:**
  - A **transaction** (`Txn`) is everything one event does. It has a `key`, a date, a label and two or more
    **lines**.
  - A **line** is one account's amount in that transaction.
  - A **leg** is the same line seen from one account's side, as the drill-down lists it.
- **Why both views:** the Transactions page shows events (rows of debits and credits). The drill-down on a
  statement figure shows one account and every leg that built its figure.
- **Worked example: one transaction.** The 25 May distribution.

  ```
  Txn key:  distribution:<D1 id>:2026-05-25
  lines:    Distributions −50   "gross"
            Bank          −48   "paid (net)"
            TDS payable    +2   "tax withheld"
  ```

- **Worked example: one account's legs.** Clicking Bank's 30 Jun balance lists every leg from the go-live eve:

| Date | Leg (from which transaction) | Amount |
|---|---|---|
| 31 Mar | Opening journal | +50 |
| 15 Apr | Collections — 1 Apr call | +95 |
| 2 May | Purchase | −120 |
| 20 May | Sale | +60 |
| 25 May | Distribution D1 (paid, net) | −48 |
| 10 Jun | Journal #7, fee paid | −4.72 |
| 30 Jun | Entry: Audit fee (settles here) | −2 |
| 30 Jun | Entry: Bank charge (settles here) | −0.05 |
| | **Total = the Bank figure on the Balance Sheet** | **30.23** |

- **What "Both sides" adds:** the button next to a leg shows the transaction's other lines. For the −48 leg, that is
  Distributions and TDS payable.
- **In the code:** `FundLedgerLegs::Txn`, `Line`, `Leg`, and `#legs` / `#other_sides`.

#### 1.6 Recipe

- **What it is:** a fixed rule for one kind of source record. It says which columns to sum, which date to use, and
  which system account each sum goes to with which sign. There are six, run in this order: calls, collections,
  distributions, trades, holdings, journals. Splits are applied after them.
- **Why fixed:** the record already says what happened, so no setup is needed per fund beyond choosing the system
  accounts. Every recipe adds equal debits and credits, so it **balances by construction**.
- **Worked example: every recipe on the Q1 events.**

| Recipe | Event | Lines |
|---|---|---|
| Calls | 1 Apr call 100 | Drawdown receivable +100 · Contributions +100 |
| Collections | 15 Apr paid 95 | Bank +95 · Drawdown receivable −95 |
| Trades (buy) | 2 May buy 120 | Investments at cost +120 · Bank −120 |
| Trades (sale) | 20 May sale, cost 40, proceeds 60 | Bank +60 · Investments at cost −40 · Realised gain +20 |
| Distributions | 25 May, 50 / 2 / 48 | Distributions −50 · Bank −48 · TDS payable +2 |
| Holdings | value up 5 by 30 Jun | FV adjustment +5 · Change in unrealised gain +5 |
| Journals | opening journal, journal #7 | as typed (see 1.7 and 1.13) |

- **Check, using the sale:**
  - Debits: Bank +60.
  - Credits: Investments −40 (an asset going down) and Realised gain +20 (a gain going up), which total 60. ✓
- **Realised gain is worked out, never read:** it is proceeds minus cost sold, so it can't disagree with the other
  two lines.
- **In the code:** the private methods `calls`, `collections`, `distributions`, `trades`, `holdings` and `journals`
  in `FundLedgerLegDeriver`, and the matching `*_transactions` in `FundLedgerLegs`.

#### 1.7 Go-live, the go-live eve and the opening journal

- **What they are:**
  - **Go-live** is the first day the ledger counts.
  - The **eve** is the day before it.
  - The **opening journal** is a manual journal dated on the eve. It holds the audited balances on that day.
- **Why:** CapHive's older records are often incomplete (calls without payments, trades without cost). Rather than
  derive years of history, the ledger starts from audited figures and derives only what happens after. That is
  design rule D4: every ledger figure = value at the date − value at the eve, plus the opening journal.
- **Worked example:**

```mermaid
timeline
    title Alpha AIF I
    15 Mar 2026 : Distribution D0 paid (before go-live) : NOT counted by any recipe
    31 Mar 2026 (eve) : Opening journal : Bank +50, Investments +400, FV +30, Payables +5, Unit capital +450, Accumulated P&L +25
    1 Apr 2026 (go-live) : Recipes start counting
    25 May 2026 : Distribution D1 paid : counted
```

- **The D0 payout of 15 Mar** is already inside the audited Bank 50 and the investors' capital. Counting it again
  would double it, so the recipes' date filter (`payment_date: go_live..`) leaves it out.
- **The opening journal balances:** debits (assets) 50 + 400 + 30 = 480, and credits 5 + 450 + 25 = 480. ✓
- **The same rule for uploaded entries:** an uploaded "Audit fee" entry dated 15 Mar is left out. A running-total
  entry is measured as its value now minus its value on the eve. For example, a "Bank interest received" running total
  of 3.0 on 31 Mar and 3.4 on 30 Jun counts as **0.4**.
- **In the code:** `FundLedgerSetting#go_live_eve`, `FundLedgerContext#base_date`,
  `FinancialStatementCalculator#pair_figures` (`before_go_live`, `cum_eve`), and `FundLedgerJournal` kind
  `"opening"` (one per fund).

#### 1.8 Cut-offs and the five figures

- **What it is:**
  - A **cut-off** is a date at which the ledger is summed up to and including that day.
  - A statement needs three:
    - `end`: the period's last day
    - `opening`: the day before the period starts
    - `ytd_opening`: the day before the financial year starts
  - From those three, every account gets **five figures**: `balance`, `opening`, `ytd_opening`, `period` and `ytd`.
- **Why three dates and not one:** the Balance Sheet needs closing *and* opening balances. The P&L needs this
  period *and* the year to date. One SQL pass with three conditional sums gives all of them.
- **Worked example A: Bank in the Q1 statement** (1 Apr – 30 Jun). The year starts 1 Apr, so `opening` and
  `ytd_opening` are both 31 Mar.

| Cut-off | Date | Bank summed to that date |
|---|---|---|
| end | 30 Jun | 50 + 95 − 120 + 60 − 48 − 4.72 − 2 − 0.05 = **30.23** |
| opening | 31 Mar | 50 (the opening journal only) |
| ytd_opening | 31 Mar | 50 |

```
balance     = end                  = 30.23
opening     = opening              = 50
ytd_opening = ytd_opening          = 50
period      = end − opening        = −19.77
ytd         = end − ytd_opening    = −19.77
```

- **Worked example B: Bank in Q2** (1 Jul – 30 Sep). Say Q2's only bank movement is a 10 L purchase.

| Cut-off | Date | Bank |
|---|---|---|
| end | 30 Sep | 20.23 |
| opening | 30 Jun | 30.23 |
| ytd_opening | 31 Mar | 50 |

  This gives period = −10 (Q2 alone) and ytd = −29.77 (Q1 and Q2). Now the two differ.

- **In the code:** `FinancialStatementCalculator#ledger_figures` builds `cut_offs`.
  `FundLedgerLegDeriver#conditional_sum` writes the
  `COALESCE(SUM(CASE WHEN date <= cut_off THEN amount ELSE 0 END), 0)`.

#### 1.9 Balance accounts and movement accounts

- **What it is:** every statement account has a `behaviour`.
  - A **balance** account (Bank, Payables, Unit capital) is read as "how much is there on the date". Its main figure
    is `balance`.
  - A **movement** account (Audit fees, Realised gain) is read as "how much happened in the period". Its main figure
    is `period`.
- **Why:** it decides which figure the Balance Sheet or P&L prints, which figure drift reports first, and how the
  stored `FS ·` rows are named (1.16).
- **Worked example:**
  - Bank (balance) prints **30.23** on the 30 Jun Balance Sheet.
  - Audit fees (movement) prints **2** on the Q1 P&L. In Q2, if nothing new is billed, it prints 0 for the period
    but still shows 2 for the year to date.
- **In the code:** `FinancialStatementAccount::BEHAVIOURS = %w[balance movement]`.

#### 1.10 The ledger context

- **What it is:** a small object holding one fund's ledger setup for **one statement period**: the setting (go-live,
  fee treatment), the system accounts and the settles-against rules. It may also be `nil`, meaning "the ledger
  doesn't count here".
- **Why:** this single gate means a fund without the ledger runs exactly the old statements-only code, with no
  ledger query at all.
- **Worked examples:**

| Situation | `FundLedgerContext.for(...)` returns | What the statement does |
|---|---|---|
| Alpha AIF I, Q1 (1 Apr – 30 Jun), ledger on | a context | Recipes run |
| Same fund, FY 2025-26 (ends 31 Mar, before go-live) | `nil` | Statements only, as before the ledger (E16) |
| Period 1 Mar – 31 May (straddles go-live) | raises `SpansGoLive` | Generate refuses; the preview shows statements-only figures with a warning (X8) |
| Ledger switched off, or the entity lost the permission | `nil` | Statements only (E15, E2) |

- **In the code:** `FundLedgerContext.for`, `FundLedgerSetting#active?`.

#### 1.11 Mapping rule (for uploaded entries)

- **What it is:** a rule that says which statement account an uploaded `account_entries` row feeds, matched by
  entry type and, optionally, name. An exact name beats an "any name" rule.
- **Why:** many costs and incomes reach CapHive only as uploaded entries (an audit fee, a bank charge). The recipes
  don't cover them; mapping does.
- **Worked example:**

| Uploaded entry | Matching rule | Feeds |
|---|---|---|
| type `Expense`, name `Audit fee`, 2, 30 Jun | `Expense` + `Audit fee` (exact) | Audit fees (expense) |
| type `Expense`, name `Bank charges`, 0.05, 30 Jun | `Expense` + any name | Bank and custody charges (expense) |
| type `Expense`, name `Courier`, 0.10, 28 Jun (uploaded in August) | `Expense` + any name | Bank and custody charges (expense) |
| type `Memo`, name `Investor count`, 48 | rule marked *excluded* | nothing (left out on purpose) |

- **In the code:** `FinancialStatementMappingRule`, `FinancialStatementCalculator#pair_figures` / `#map_pairs`, and
  `FundLedgerLegs#entry_transactions`.

#### 1.12 Settles against

- **What it is:** a mapped entry gives only **one** line (Audit fees +2). Settles against names the account that
  takes the **other** line, so the entry becomes a full, balanced transaction.
- **Why:** an uploaded "Audit fee 2" says nothing about whether it was paid from the bank or is still owed. The fund
  states that once, per account.
- **The rule** (`FundLedgerMirror`):
  1. Work out the effect on investors' capital: income adds to it (+figure), an expense takes from it (−figure).
  2. If the target is an **asset**, it moves *with* that effect. If the target is a **liability**, it moves
     *against* it.
- **Worked example 1: Audit fees settle against Bank.**

  ```
  Uploaded: Audit fees +2 (expense)       capital effect = −2
  Bank is an asset → Bank += −2           Bank −2
  Transaction: Audit fees +2 (debit) · Bank −2 (credit) ✓
  ```

- **Worked example 2: Management fee settles against Fee payable,** with the payment booked as journal #7.

  ```
  10 Jun  Uploaded fee bill: Management fee +4.72 (expense)   capital effect = −4.72
          Fee payable is a liability → Fee payable −= −4.72  → Fee payable +4.72  (owed to the manager)
  10 Jun  Journal #7 (approved): Fee payable −4.72 · Bank −4.72                    (paid)
  Net on 30 Jun: Fee payable 0 · Bank −4.72 · Management fee 4.72 on the P&L
  ```

- **What happens without a rule:** an income or expense account with no settles-against rule and a non-zero balance
  is listed in the Balance check note (X17). Its other side is missing, so the Balance Sheet would not balance.
- **In the code:** `FundLedgerAccountSetting#settles_against_account_id`, `FundLedgerMirror.apply` (statements), and
  the "settles against" line in `FundLedgerLegs#entry_transactions` (Transactions page).

#### 1.13 Manual journal and maker–checker

- **What it is:** a journal typed or imported by a person, for what no record or entry covers (the opening balance,
  a payment, an adjustment, a reversal). It moves through **Draft → Waiting for approval → Approved**. One user makes
  it (the maker) and a *different* user approves it (the checker).
- **Why:** a journal can put any amount on any account, so it needs a second pair of eyes. Only **approved**
  journals count.
- **Worked example: journal #7.**

| Moment | Journal #7 status | Bank on 30 Jun |
|---|---|---|
| Meera (the maker) enters Fee payable −4.72 · Bank −4.72 | Draft | 34.95 (the journal doesn't count) |
| Meera submits | Waiting for approval | 34.95 (still not counted) |
| Ravi (the checker) approves | Approved | **30.23** |

  The 34.95 is 30.23 + 4.72.

- **In the code:** `FundLedgerJournal::STATUSES` and `KINDS` (`opening`, `payment`, `adjustment`, `reversal`), and
  `FundLedgerLegDeriver#journals` (`status: "approved"`).

#### 1.14 Fee treatment of drawdown fees

- **What it is:** a per-fund setting saying whether the fee part of a capital call is **part of investors' capital**
  (`capital`) or **collected for the manager** (`manager`).
- **Why:** the same call amount means different things. In one fund the fee is investors' capital; in another it is
  owed onward to the manager.
- **Worked example:** a call of 100 that includes a capital fee of 2.

| Fee treatment | Lines |
|---|---|
| `capital` | Drawdown receivable +100 · Contributions +100 |
| `manager` | Drawdown receivable +100 · Contributions +98 · Fee payable +2 |

- **In the code:** `FundLedgerSetting::FEE_TREATMENTS`, `FundLedgerLegDeriver#calls`.

#### 1.15 Split

- **What it is:** a rule that moves **part of one recipe line** to an account the fund picks. The amount comes from a
  fee's name, a number custom field, or a choice field's value. The line it comes from shrinks by exactly the same
  amount.
- **Why:** a recipe line can lump different things together. The Distributions recipe puts *every* deduction in Fee
  payable, including carry owed to the GP.
- **Worked example:** a distribution of 10 L gross, tax 0.3 L, net 9.15 L. Its deductions are an Expense fee
  "Carry Paid in distribution" of 0.5 L and "Fund admin charge" of 0.05 L. The fund adds a split: *distribution
  deductions, fee "Carry Paid in distribution" → Carry payable*.

| Line | Without the split | With the split |
|---|---|---|
| Distributions | −10 | −10 |
| Bank | −9.15 | −9.15 |
| TDS payable | +0.3 | +0.3 |
| Fee payable | +0.55 | **+0.05** |
| Carry payable | — | **+0.5** |

  The transaction still balances, because the split only moves 0.5 from one credit line to another.

- **Where the amount comes from:** the fee audit CapHive already writes when it computes the distribution
  (`ae_audit`). No new fee table is needed.
- **In the code:** `FundLedgerSplit::PARTS`, `FundLedgerSplitter#carves`. The statements and the Transactions page
  use the same carves.

#### 1.16 Statements run and the `FS ·` rows

- **What it is:** Generate starts an allocation run on Sidekiq. It computes every account's figures, including all
  of the above, and stores them as `account_entries` rows of type `Financial Statement`, with names starting
  `FS · `. A draft statement page reads these rows.
- **Why:** the statement page, PDF and Excel must show the same numbers the checks ran on, without recomputing the
  ledger on every view.
- **Worked example:** the rows written for Q1, dated 30 Jun.

| Account (behaviour) | Rows written | Values |
|---|---|---|
| Bank (balance) | `FS · Bank` · `FS · Opening Bank` · `FS · YTD Opening Bank` | 30.23 · 50 · 50 |
| Audit fees (movement) | `FS · Audit fees` · `FS · YTD Audit fees` · `FS · Since Inception Audit fees` | 2 · 2 · 2 |

  The other two figures of each account are worked out from these three.

- **What these rows are not:** they are the *figures*, not the ledger lines. There is no row for "the 25 May
  distribution".
- **In the code:** `GenerateFinancialStatementLines#entry_specs`, `FinancialStatement#figures_from_entries`.

#### 1.17 Lock and the frozen copy

- **What it is:** locking a ready statement set copies its figures, rendered statements, mapping, checks and lock
  reason into `frozen_data`. From then on, the set always shows and downloads that copy.
- **Why:** a signed statement must never change because someone edits a record later.
- **Worked example:** Ravi locks Q1 on 5 Jul. `frozen_data["figures"]` holds Bank `{ balance: 30.23, opening: 50,
  … }`. A background job also files the **Ledger support as locked** Excel, with every line behind every figure as it
  stood on 5 Jul.
- **In the code:** `FinancialStatementLock.call`, `FundLedgerLockSupportJob`.

#### 1.18 Drift ("Changed since locked")

- **What it is:** for a locked set, CapHive recomputes the figures from today's records and compares them with the
  frozen copy. A difference of **at least one currency unit** (`TOLERANCE_CENTS = 100`, i.e. ₹1) on any figure is
  drift.
- **Why:** someone may edit or add a record dated inside a closed period. The lock keeps the signed numbers safe, and
  drift tells people the books underneath have moved.
- **Worked example** (deck slide 39): Q1 is locked on 5 Jul. In August a June courier bill of ₹10,000 turns up.
  Meera uploads it dated 28 Jun. It maps to Bank and custody charges, which settles against Bank.

| | Locked (5 Jul) | Today | Drift? |
|---|---|---|---|
| Bank and custody charges (period) | 0.05 L | 0.15 L | **Yes**, +₹10,000 |
| Bank (balance) | 30.23 L | 30.13 L | **Yes**, −₹10,000 |
| A ₹0.40 rounding edit elsewhere | — | — | No (below ₹1) |

  The result:
  - Q1 shows **Changed since locked**.
  - Q2's **Continuity** check fails, because Q2's opening Bank (30.13) ≠ Q1's locked closing (30.23).
  - The fix is either to unlock, regenerate and relock Q1, or to reverse the bill there and book it in Q2 with a
    journal.
- **In the code:** `FinancialStatement#drift`, `#drifted_cached?` (10-minute cache for the list),
  `FinancialStatementCalculator.continuity_check`.

#### 1.19 Allocation-engine entries and the ledger

- **What it is:** the rule for which `account_entries` rows the ledger reads. The allocation engine writes mostly
  **folio-level** rows (`capital_commitment_id` set): one per investor commitment for management fees, set-up fees,
  carry and so on. The ledger reads only **fund-level** rows (`capital_commitment_id IS NULL`), and only through a
  mapping rule (1.11) plus settles against (1.12).
- **Why:** the GL is the fund's own books. The folio rows are a sub-ledger that splits fund-level amounts across
  investors. Reading both would count every fee twice: once as the fund's expense, and again as the sum of the
  investors' shares.
- **What it is not:**
  - **Not a push.** No callback, hook or job turns engine output into ledger lines or journals. Lines are derived on
    read (1.2). Only Generate and Lock save anything (1.16, 1.17).
  - **Not a journal.** `fund_ledger_journals` holds only journals that people type or import, with maker-checker
    (1.13). No code creates journals from engine output or from fund events.
  - **Not the route for calls and distributions.** Those have their own recipes (`calls`, `collections`,
    `distributions`), which read `capital_calls`, `capital_remittance_payments` and
    `capital_distribution_payments` directly (1.6). They never pass through `account_entries`.
- **Worked example: Alpha AIF I's 10 Jun management fee.**

| Row | `capital_commitment_id` | Read by the ledger? | Result |
|---|---|---|---|
| Uploaded fee bill: Expense · Management fee · 4.72 | NULL (fund level) | **Yes**, via mapping + settles against Fee payable | Management fee +4.72 · Fee payable +4.72 |
| Engine output: each investor's share of the 4.72 | set (folio) | **No** (E3) | — (shows on investor statements, not in the GL) |
| Engine `Financial Statement` lines from a statements run | NULL | **No** (E17) | — (those are the outputs, 1.16) |
| Journal #7 (approved): Fee payable −4.72 · Bank −4.72 | — | **Yes**, as a journal | records the payment |

- **The edge case:** a formula that writes a **fund-level** row (for example `GeneratePortfolioNumbersForFund`,
  which passes `capital_commitment: nil`) feeds the ledger **if** a mapping rule matches its type and name. Even
  then it is read on demand like any uploaded entry, never posted as a journal.
- **The flow the other way:** the `AllocateLedgerAccount` / `AllocateLedgerAccountIndividual` rule types pull
  approved GL journal lines for the run period **into** an allocation run, so a journal-only cost can be split
  across investors. Copying journal lines into `account_entries` was rejected: the copies would go stale on reversal
  and be counted twice. See `docs/modules/allocation/gl_journal_allocation_plan.md`.
- **In the code:** `FundLedgerLegs#entries` (`fund_ledger_legs.rb`: `capital_commitment_id: nil,
  cumulative: [false, nil]`), `FinancialStatementCalculator#scope` (E3 folio rows dropped, E17 `FS_ENTRY_TYPE`
  excluded), `AccountEntryAllocation::AllocateLedgerAccounts`.

---

### 2. The short answer, as a table

| Question | Answer | Where to look |
|---|---|---|
| Is there an `after_save` / `after_commit` on the distribution payment that posts to the ledger? | **No.** None of `CapitalDistributionPayment`'s callbacks mention the ledger, and the ledger code adds none. | `app/packs/funds/capital_distribution_payments/models/capital_distribution_payment.rb` |
| Is a Sidekiq job enqueued when a distribution is saved or completed? | **No.** | — |
| Is there a ledger / journal-lines table holding the distribution's lines? | **No.** `fund_ledger_journal_lines` holds only *manual* journals that people type in. | `fund_ledger_journal_line.rb` |
| So when does the distribution become lines? | **Whenever a reader asks.** The calculator, the Transactions page, the drill-down and the Excel all call the recipes, which read `capital_distribution_payments` with SQL. | `fund_ledger_leg_deriver.rb#distributions`, `fund_ledger_legs.rb#distributions_transactions` |
| Are allocation-engine entries (management fee, set-up fee, carry) pushed to the GL as journals? | **No.** Nothing is pushed. Per-investor (folio) entries are never read by the ledger. Fund-level entries are read through mapping rules, on demand. | 1.19 |
| Is anything ever stored? | **Yes, three things, all downstream of the recipes.** (1) Generate stores per-account *statement figures* (`FS ·` rows). (2) The refresh job stores the *checks*. (3) Lock stores the *frozen copy*, and a job stores the *Excel as locked*. | Section 6 |

---

### 3. The big picture: the write path and the read path

The two paths never touch. Users write source records exactly as before. The ledger only *reads* them.

```mermaid
flowchart LR
    subgraph WRITE["Write path (unchanged by the ledger)"]
        U["Fund user / import / API"] --> CDP[("capital_distribution_payments")]
        U --> CR[("capital_remittances<br/>+ payments")]
        U --> PI[("portfolio_investments<br/>valuations")]
        U --> AE[("account_entries<br/>(uploaded)")]
        U --> MJ[("fund_ledger_journals<br/>(manual, maker-checker)")]
    end

    subgraph READ["Read path (on demand)"]
        CTX["FundLedgerContext<br/>is the ledger on? which accounts?"]
        DER["FundLedgerLegDeriver<br/>balances at cut-offs"]
        LEGS["FundLedgerLegs<br/>one Txn per event"]
        MIR["FundLedgerMirror<br/>settles-against"]
        SPL["FundLedgerSplitter<br/>splits"]
    end

    CDP -. "SQL SUM, on demand" .-> DER
    CDP -. "SQL GROUP BY, on demand" .-> LEGS
    CR -.-> DER
    PI -.-> DER
    MJ -.-> DER
    AE -.-> MIR
    CTX --> DER
    CTX --> LEGS
    SPL --> DER
    SPL --> LEGS

    DER --> CALC["FinancialStatementCalculator"]
    MIR --> CALC
    CALC --> PREV["Preview / Generate run<br/>/ drift check"]
    LEGS --> TXP["Transactions page<br/>Drill-down popup<br/>Excel Ledger sheet"]
```

- **Dotted arrows are reads, not events.** Nothing flows when a row changes. The read happens when someone opens a
  page or a job runs.
- **Two readers, one set of rules:**
  - `FundLedgerLegDeriver` produces *totals per account* at cut-off dates. The statements use these.
  - `FundLedgerLegs` produces *one transaction per event*. The Transactions page, the drill-down and the Excel use
    these.
  - Both apply the same recipe with the same filters, and both take their splits from the same `FundLedgerSplitter`
    list, so their figures agree.

---

### 4. Code map

| File | Role | Called by |
|---|---|---|
| `services/ledger/fund_ledger_context.rb` | Decides whether the ledger counts for a period. It returns `nil` when the ledger is off, the permission is off, there is no go-live date, or the period ends before go-live, and raises `SpansGoLive` when a period straddles go-live. It also loads the system accounts and settles-against rules (two small queries). | Calculator, drill-down controller, Transactions page |
| `services/ledger/fund_ledger_leg_deriver.rb` | **The recipes, as totals.** `balances(context, cut_offs:)` returns `{ account_id => { cut_off_key => cents } }`, one grouped query per recipe. | `FinancialStatementCalculator#ledger_figures` |
| `services/ledger/fund_ledger_legs.rb` | **The recipes, per transaction.** It returns `Txn`s with `Line`s, adds the uploaded-entry transactions and the journals, and applies the splits. | Drill-down (`FinancialStatementsController#legs`), `FundLedgerDayBook`, `FinancialStatementXlsx` |
| `services/ledger/fund_ledger_mirror.rb` | Settles-against: gives each income or expense figure its other side. Pure, with no queries. | Calculator |
| `services/ledger/fund_ledger_splitter.rb` | Works out each split's "carves", the amounts it moves, from the fee audit JSON CapHive already keeps. | Deriver and Legs |
| `services/financial_statement_calculator.rb` | Builds the figures: uploaded entries → mapping → mirror → recipes → checks. | Preview, Generate run, refresh job, drift, presenter |
| `allocation_engine/account_entry_allocation/generate_financial_statement_lines.rb` | Inside the Sidekiq allocation run: calls the calculator and writes the `FS ·` rows. | `AccountEntryAllocationJob` (via `RunFormulas`) |
| `jobs/financial_statement_refresh_job.rb` | After the run: stores the checks (cash, Continuity, warnings). | `RunFormulas#refresh_financial_statements` |
| `services/financial_statement_lock.rb` | Lock: saves the frozen copy and enqueues the support Excel job. | `FinancialStatementsController#lock` |
| `jobs/fund_ledger_lock_support_job.rb` | Builds the "Ledger support as locked" Excel once. | Lock |
| `models/financial_statement.rb#drift` | Compares a fresh calculation with the frozen copy. | Statement page, statements list (cached) |

---

### 5. A distribution, end to end (worked example)

#### 5.1 The setup

- **Fund:** Alpha AIF I. **Go-live:** 1 Apr 2026, so the eve is 31 Mar 2026. **Financial year:** starts 1 Apr.
- **Statement being built:** Q2, 1 Jul – 30 Sep 2026.
- **Distribution payments in `capital_distribution_payments`**, summed per distribution and date:

| # | Distribution | `payment_date` | `completed` | `gross_payable` | `net_payable` | `tax_with_fees` | `reinvestment_with_fees` |
|---|---|---|---|---|---|---|---|
| P1 | D1 — Q1 income | 20 May 2026 | true | 10,00,000 | 9,15,000 | 30,000 | 0 |
| P2 | D2 — August exit | 10 Aug 2026 | true | 4,00,000 | 3,60,000 | 40,000 | 0 |
| P3 | D2 — August exit | 10 Aug 2026 | **false** | 1,00,000 | 90,000 | 10,000 | 0 |
| P4 | D0 — legacy payout | 15 Mar 2026 | true | 2,00,000 | 2,00,000 | 0 | 0 |

#### 5.2 Step 1: is the ledger on for this period?

`FundLedgerContext.for(fund, start_date: 1 Jul, end_date: 30 Sep)`:

1. It loads `FundLedgerSetting`. `active?` is true: the ledger is enabled, a go-live date is set, and the entity
   permission is on.
2. The period ends on or after go-live, so it doesn't return `nil`.
3. The period doesn't start before go-live, so it doesn't raise `SpansGoLive`.
4. It returns a context. Its `system_accounts` maps `{ "distributions" => 905, "bank" => 912, "tds_payable" => 921,
   "fee_payable" => 922, … }`.

#### 5.3 Step 2: the cut-offs

The calculator asks for three cut-offs (`FinancialStatementCalculator#ledger_figures`):

```ruby
cut_offs = { "end" => 30 Sep 2026, "opening" => 30 Jun 2026, "ytd_opening" => 31 Mar 2026 }
FundLedgerLegDeriver.balances(context, cut_offs:)
```

#### 5.4 Step 3: one SQL query for the whole Distributions recipe

`FundLedgerLegDeriver#distributions` builds this with Arel. No SQL is built by string interpolation, and the dates
are bound. It is **4 columns × 3 cut-offs = 12 conditional sums in a single row**, read with `pick`:

```sql
SELECT
  COALESCE(SUM(CASE WHEN p.payment_date <= '2026-09-30' THEN p.gross_payable_cents ELSE 0 END), 0),  -- gross @ end
  COALESCE(SUM(CASE WHEN p.payment_date <= '2026-06-30' THEN p.gross_payable_cents ELSE 0 END), 0),  -- gross @ opening
  COALESCE(SUM(CASE WHEN p.payment_date <= '2026-03-31' THEN p.gross_payable_cents ELSE 0 END), 0),  -- gross @ ytd_opening
  -- … the same three for net_payable_cents, tax_with_fees_cents, reinvestment_with_fees_cents
FROM capital_distribution_payments p
INNER JOIN capital_distributions d ON d.id = p.capital_distribution_id
WHERE p.fund_id = 383
  AND p.completed = TRUE                                   -- P3 is out: not paid yet
  AND p.payment_date BETWEEN '2026-04-01' AND '2026-09-30' -- P4 is out: before go-live
  AND d.deleted_at IS NULL                                 -- a deleted distribution never counts
```

How each payment is treated:

- **P1:** counted. It is ≤ all three cut-offs except the last (31 Mar), so it counts at "end" and "opening" only.
- **P2:** counted at "end" only.
- **P3:** excluded, because it is not completed.
- **P4:** excluded, because it is dated before go-live. The opening journal on 31 Mar already carries its effect.

The result:

| Column | @ end (30 Sep) | @ opening (30 Jun) | @ ytd_opening (31 Mar) |
|---|---|---|---|
| gross | 14,00,000 | 10,00,000 | 0 |
| net | 12,75,000 | 9,15,000 | 0 |
| tax | 70,000 | 30,000 | 0 |
| reinvested | 0 | 0 | 0 |

#### 5.5 Step 4: the recipe turns sums into account balances

```ruby
add("distributions", gross, -1)   # Distributions  −gross
add("bank",          net,   -1)   # Bank           −net
add("tds_payable",   tax)         # TDS payable    +tax
add("contributions", reinvested)  # Contributions  +reinvested
add("fee_payable",   gross − net − tax − reinvested)  # Fee payable +rest (via combine)
```

| System account | end | opening | ytd_opening |
|---|---|---|---|
| Distributions (905) | −14,00,000 | −10,00,000 | 0 |
| Bank (912) | −12,75,000 | −9,15,000 | 0 |
| TDS payable (921) | +70,000 | +30,000 | 0 |
| Fee payable (922) | +55,000 | +55,000 | 0 |

- **Fee payable +55,000** comes from P1 alone: 10,00,000 − 9,15,000 − 30,000 − 0. P2's rest is 0.
- **Does it balance?** Assets moved by −12,75,000. Liabilities + capital moved by 70,000 + 55,000 − 14,00,000 =
  −12,75,000. Yes. Every recipe balances by construction, at every cut-off.

The other recipes (calls, collections, trades, holdings, journals, splits) add to the same `@balances` hash in turn.
Bank therefore ends up with the collections and trades as well. Only the distribution part is shown here.

#### 5.6 Step 5: the calculator turns balances into the five statement figures

`ledger_figures` adds each account's three balances onto its figures:

```
balance     += b["end"]                       Distributions: −14,00,000
opening     += b["opening"]                                  −10,00,000
ytd_opening += b["ytd_opening"]                                       0
period      += b["end"] − b["opening"]                        −4,00,000   (only D2, paid in Q2)
ytd         += b["end"] − b["ytd_opening"]                   −14,00,000   (D1 + D2, since 1 Apr)
```

So one query gives a statement's opening, movement, year-to-date and closing figures for every account the recipe
touches.

#### 5.7 The same distribution on the Transactions page

`FundLedgerLegs#distributions_transactions` runs the same filters, but **grouped** by distribution and payment date:

```sql
SELECT d.id, d.title, p.payment_date,
       SUM(p.gross_payable_cents), SUM(p.net_payable_cents), SUM(p.tax_with_fees_cents), SUM(p.reinvestment_with_fees_cents)
FROM capital_distribution_payments p INNER JOIN capital_distributions d ON d.id = p.capital_distribution_id
WHERE p.fund_id = 383 AND p.completed = TRUE AND p.payment_date BETWEEN '2026-07-01' AND '2026-09-30' AND d.deleted_at IS NULL
GROUP BY d.id, d.title, p.payment_date
```

For Q2 this gives one row, P2, which becomes one `Txn`:

```
Txn key:   distribution:<D2 id>:2026-08-10
label:     Distribution — D2 — August exit
lines:     Distributions  −4,00,000   note "gross"          → DEBIT  (capital going down)
           Bank           −3,60,000   note "paid (net)"     → CREDIT (asset going down)
           TDS payable      +40,000   note "tax withheld"   → CREDIT (liability going up)
           (Fee payable 0 and Contributions 0 → no line: a part that is zero has no line)
Debits 4,00,000 = Credits 4,00,000
```

- **How debit or credit is decided:** by `FundLedgerLegs.debit?(account_type, cents)`. Asset and expense accounts go
  up with a debit; the rest go up with a credit.
- **Why a whole distribution is one transaction:** many investors are paid on the same date. They collapse into one
  line per distribution and date, so a fund with 500 investors shows one transaction, not 500.

---

### 6. The callers, one sequence diagram each

The recipes always run inside an ordinary method call. What differs is *who* makes the call: a web request, or a
Sidekiq job.

#### 6.1 Preview: inside the web request, nothing stored

The Mapping and Statement layout tabs show a live preview (`FinancialStatementPreview`, built in
`financial_statement_mappings_controller.rb` and `financial_statement_definitions_controller.rb`).

```mermaid
sequenceDiagram
    actor U as Fund accountant
    participant C as Controller (web request)
    participant P as FinancialStatementPreview
    participant K as FinancialStatementCalculator
    participant X as FundLedgerContext
    participant D as FundLedgerLegDeriver
    participant DB as MySQL

    U->>C: open the Mapping or Statement layout tab (preview for Q2)
    C->>P: new(fund, period)
    P->>K: call(fund, start, end)
    K->>DB: grouped SUMs over account_entries (uploaded entries)
    K->>X: for(fund, start, end)
    X->>DB: setting + system accounts (2 small queries)
    K->>D: balances(context, cut_offs)
    D->>DB: one SUM(CASE…) query per recipe
    D-->>K: account_id to balances at cut-offs
    K-->>P: figures + checks
    P-->>U: rendered statements (nothing written)
```

#### 6.2 Generate: a Sidekiq run stores the *figures*, not the lines

```mermaid
sequenceDiagram
    actor U as Fund accountant
    participant C as FinancialStatementsController create
    participant G as FinancialStatementGenerate
    participant Q as Sidekiq
    participant J as AccountEntryAllocationJob
    participant L as GenerateFinancialStatementLines
    participant K as FinancialStatementCalculator
    participant R as FinancialStatementRefreshJob
    participant DB as MySQL

    U->>C: Generate Q2
    C->>G: call
    G->>DB: create AllocationRun + FinancialStatement (status draft)
    G->>Q: AccountEntryAllocationJob.perform_later (tag "Financial Statements")
    Q->>J: perform
    J->>L: run the Financial Statements formula
    L->>K: call(fund, start, end) on the live DB
    K->>DB: recipes run here (same SQL as section 5)
    K-->>L: figures per account
    L->>DB: bulk insert "FS · account" rows into account_entries
    J->>Q: FinancialStatementRefreshJob.perform_later(run id)
    Q->>R: perform
    R->>K: call again (for unmapped + warnings)
    R->>DB: store checks, refreshed_at (state becomes ready)
```

- **What is stored:**
  - three `FS ·` rows per account, e.g. `FS · Distributions`, `FS · YTD Distributions`,
    `FS · Since Inception Distributions` for a movement account;
  - the checks.
- **What is not stored:** the distribution's lines.
- **A detail that matters:** the statement page of a *draft* reads these stored rows
  (`FinancialStatement#figures_from_entries`). So after a source edit, a draft keeps its old figures until someone
  presses Regenerate (section 7).

#### 6.3 Drill-down popup: per-transaction lines, inside the web request

```mermaid
sequenceDiagram
    actor U as Auditor
    participant C as FinancialStatementsController legs
    participant S as FinancialStatement
    participant L as FundLedgerLegs
    participant DB as MySQL

    U->>C: click the Bank balance figure
    C->>S: figures (stored FS rows, or frozen copy if locked)
    C->>L: new(context, account Bank, from go-live eve, to end, figure)
    L->>DB: only the recipes that write to Bank (calls skipped, see RECIPE_KINDS)
    L->>DB: only entry types whose rules feed Bank (E59)
    L-->>C: legs + one "Running-total entries and other changes" line if anything is unexplained
    C-->>U: popup: every line behind the figure, with its other side
```

- **The figure** comes from the statement set. **The legs** come from today's records.
- If the legs don't add up to the figure, the difference shows as one extra line labelled *Running-total entries and
  other changes*, or *valuations* for the fair-value accounts. So the popup always totals to the figure on the page.

#### 6.4 Transactions page and its Excel download

- **The page** (`FundLedgerTransactionsController#index`, in the web request): `FundLedgerDayBook` calls
  `FundLedgerLegs.new(context, account: nil, …).transactions`. That reads every source once, unfiltered, and lays each
  `Txn` out as debits and credits.
- **Download Excel** (`#download`): enqueues `FundLedgerDayBookDownloadJob` on Sidekiq, because a big fund's file
  takes a while. The job builds the same `Txn`s (`FundLedgerDayBookDownload`) and notifies the user in the app when
  the file is ready, or with the error if it fails.

#### 6.5 Lock: the frozen copy and the support Excel

```mermaid
sequenceDiagram
    actor U as CFO
    participant C as FinancialStatementsController lock
    participant F as FinancialStatementLock
    participant Q as Sidekiq
    participant J as FundLedgerLockSupportJob
    participant DB as MySQL

    U->>C: Lock Q2 (with reason if any warning)
    C->>F: call(statement, user, reason)
    F->>DB: frozen_data = figures + rendered statements + mapping + checks
    F->>DB: status locked, locked_at, locked_by, and the statements run locked
    F->>Q: FundLedgerLockSupportJob.perform_later
    Q->>J: perform
    J->>DB: build FinancialStatementXlsx(support: true) from today's records, file it in "Ledger support"
```

- **Why the support job exists:** the frozen copy keeps the *figures*, but the drill-down and the Excel Ledger sheet
  are always worked out from today's records. The support Excel fixes the *lines* as they stood when the set was
  signed.

#### 6.6 Drift: "Changed since locked"

- On the statement page, `FinancialStatement#drift` calls `FinancialStatementCalculator.call(...)`. That runs the
  recipes against today's data, then compares every figure with `frozen_data["figures"]`. A difference of one unit or
  more is drift.
- The statements list uses `drifted_cached?`, which keeps the answer for 10 minutes per locked set.

---

### 7. What happens when a record changes

#### 7.1 Worked example: TDS on P2 corrected from 40,000 to 50,000

The fund accountant edits the payment, so net drops to 3,50,000. What each screen shows afterwards:

| Where | Q2 is **draft / ready** | Q2 is **locked** |
|---|---|---|
| Saving the payment | Only `capital_distribution_payments` changes. No ledger code runs and no job is queued. | Same. |
| Preview | New figures straight away: TDS payable +80,000, Bank −12,65,000. | Same, for any period that is not locked. |
| Transactions page | New lines straight away: TDS payable +50,000, Bank −3,50,000. | Same. These are today's records. |
| Statement page figures | **The old figures stay** (stored `FS ·` rows) until **Regenerate**. | The frozen figures stay. |
| Drill-down on TDS payable | Legs total 80,000 but the stored figure is 70,000, so one extra line of −10,000 reconciles them. | The same reconciling line, plus a note that these lines are today's and the support Excel is the signed one. |
| Badge | None. There is no "changed since generated" indicator for drafts. | **Changed since locked** (TDS payable: locked 70,000, now 80,000). |
| Next period's Continuity check | — | Q3's opening, from today's data, ≠ Q2's locked closing → **Continuity fails**. Fix A: unlock, regenerate and relock Q2. Fix B: reverse it and book an adjustment journal in Q3. |

#### 7.2 The statement set's states

```mermaid
stateDiagram-v2
    [*] --> Generating: Generate (Sidekiq run queued)
    Generating --> Failed: run error
    Generating --> Ready: run Success + RefreshJob stored checks
    Ready --> Generating: Regenerate (picks up source edits)
    Ready --> Locked: Lock (frozen copy + support job)
    Locked --> LockedDrifted: a source record dated in the period changes
    LockedDrifted --> Locked: the change is reversed
    Locked --> Ready: Unlock (then Regenerate)
    LockedDrifted --> Ready: Unlock (then Regenerate)
```

`LockedDrifted` is not a stored status. It is `locked?` plus `drift.any?`, worked out on read.

---

### 8. Inside the calculator: the order of steps

`FinancialStatementCalculator#call` for a fund with the ledger on:

```mermaid
flowchart TD
    A["1. pair_figures<br/>uploaded account_entries, grouped by (entry_type, name),<br/>measured from the go-live eve (D4)"] --> B["2. map pairs to statement accounts<br/>(mapping rules, flip_sign)"]
    B --> C["3. FundLedgerMirror.apply<br/>settles-against: each income / expense figure<br/>gets its other side (e.g. Audit fee → Bank)"]
    C --> D["4. FundLedgerLegDeriver.balances<br/>calls · collections · distributions · trades ·<br/>holdings · journals · splits"]
    D --> E["5. add balances as the five figures<br/>balance, opening, ytd_opening, period, ytd"]
    E --> F["6. checks<br/>Balance Sheet balances · cash check ·<br/>Continuity · FundLedgerWarnings"]
```

- **When the ledger is off**, `FundLedgerContext.for` returns `nil`, so steps 3–5 and the ledger checks are skipped.
  The fund gets exactly the statements-only path it had before the ledger existed (E15).
- **Step 1** is where pre-go-live entries drop out. For periodic entries, the balance is since-inception minus
  before-go-live. For running totals, it is the latest value minus the value on the eve.
- **Step 4** runs the recipes in a fixed order. Each one is wrapped in `recipe(name)`, so a failure reads
  `Fund ledger (Distributions): …` and names the recipe that broke.

---

### 9. Every recipe at a glance (technical)

| Recipe | Table(s) and joins | Filter (besides `fund_id`) | Dated by | Sums | Lines (natural sign) |
|---|---|---|---|---|---|
| Calls | `capital_remittances` ⋈ `capital_calls` | call not deleted, `due_date` in go-live..end | `capital_calls.due_date` | `call_amount`, `capital_fee`, `other_fee` | Drawdown receivable +call +other · Contributions +call (or +(call − fee) and Fee payable +fee when the fee goes to the manager) · Other fees collected +other |
| Collections | `capital_remittance_payments` ⋈ remittance ⋈ call | remittance and call not deleted | `payment_date` | `amount` | Bank +paid · Drawdown receivable −paid |
| Distributions | `capital_distribution_payments` ⋈ `capital_distributions` | `completed = true`, distribution not deleted | `payment_date` | `gross_payable`, `net_payable`, `tax_with_fees`, `reinvestment_with_fees` | Distributions −gross · Bank −net · TDS payable +tax · Contributions +reinvested · Fee payable +rest |
| Trades | `portfolio_investments` | `conversion_date IS NULL` (a stock conversion is not a buy); quantity > 0 = buy, < 0 = sale | `investment_date` | `amount`, `cost_of_sold` | Buy: Investments at cost +amount · Bank −amount. Sale: Bank +proceeds · Investments at cost −cost sold · Realised gain +(proceeds − cost) |
| Holdings | `aggregate_portfolio_investments` → `as_of(date)` per holding | holdings with a buy by the date | each cut-off | Σ(fair value − remaining cost) | FV adjustment and Change in unrealised gain both move by the change since the eve |
| Journals | `fund_ledger_journal_lines` ⋈ `fund_ledger_journals` | `status = "approved"`, `journal_date` in eve..end | `journal_date` | `amount`, grouped by account | As typed (the opening journal included) |
| Splits | `fund_ledger_splits` + the fee audit JSON on remittances and distribution payments | — | the transaction's date | the split's share | The split line shrinks; the split's account takes exactly that amount |

- **Only approved journals count.** A journal waiting for its checker (maker–checker) adds nothing until it is
  approved.
- **Holdings is the one recipe that isn't a single SQL sum.** It calls `as_of(date)` per holding. That is why it is
  cached (section 11).

---

### 10. Edge cases, with examples

| Case | What the code does | Example |
|---|---|---|
| Payment not completed | Excluded (`completed: true` filter) | P3 above: announced, not paid, no line |
| Payment completed later, dated in a locked period | Counts on its `payment_date`, so a locked set drifts | Marked completed in October with `payment_date` 25 Sep → Q2 shows Changed since locked |
| Distribution deleted | Excluded (`capital_distributions.deleted_at IS NULL`) | Its payments vanish from every figure on the next read |
| Payment dated before go-live | Excluded (`payment_date: go_live..`) | P4: the opening journal on 31 Mar carries it |
| Payment dated after the period end | Not in this statement (the range ends at the last cut-off) | Paid 5 Oct → appears in Q3 |
| Period straddles go-live | `SpansGoLive`: Generate refuses; preview shows statements-only figures with a warning | 1 Mar – 31 May with go-live 1 Apr |
| Ledger off, or permission off | Context `nil`: no ledger query at all | The statements match the pre-ledger behaviour |
| System account not set | `add` skips it. The switch-on check requires every system account a recipe needs, so only zero amounts can be skipped. | — |
| Rest (gross − net − tax − reinvested) is negative | Still goes to Fee payable. A *Negative distribution deductions* warning is raised, and no split applies to it (E83). | — |
| A split on a distribution part | `FundLedgerSplitter` carves the amount from the fee audit (`ae_audit`) out of the line. The statements and the Transactions page use the same carve list. | 50,000 "Carry Paid" moves from Fee payable to Carry payable |

---

### 11. Performance and large-table hygiene

The recipes read some of the biggest tables (`capital_remittances`, `capital_distribution_payments`,
`account_entries`), so they follow the CLAUDE.md rules.

- **They sum in SQL and never load rows.** `pick` / `pluck` return one row per recipe for the deriver, or one row
  per event per date for the Legs. No ActiveRecord objects are built for payments.
- **One query per recipe, whatever the number of cut-offs.** The `CASE WHEN date <= cut_off` trick puts all three
  cut-offs in one pass.
- **The Legs read only what one account needs.** A single-account drill-down runs only the recipes in
  `RECIPE_KINDS` that write to it, and only the entry types whose rules feed it (E59). For example, Drawdown
  receivable never queries `account_entries` at all.
- **The Legs share their queries for Excel.** `FinancialStatementXlsx` passes one `shared:` hash to every account's
  `FundLedgerLegs`, so each source query runs once for the whole workbook, not once per account.
- **Holdings are cached.** `Rails.cache` holds them for 1 hour, keyed by fund, date and a data version made from the
  max `updated_at` of `portfolio_investments` and `valuations`. Any trade or valuation edit changes the key.
- **Drift on the list is cached for 10 minutes** per locked set.

**The cost of this design:** each read pays for its recipe queries again. For a statement that is about 7 grouped
queries, plus the per-holding valuation step (cached).

---

### 12. Why derived and not posted

| | |
|---|---|
| **Problem** | Statements need both sides of every event. The bank side of a distribution, for example, was missing. Where should those lines come from? |
| **Decision (D1, 2026-11-11)** | **Derived:** compute the lines from the source records whenever they are needed, and store nothing until lock. |
| **Why** | **No second copy of the truth:** a stored ledger has to be kept in step with every edit, delete, import and backfill on half a dozen existing tables. Missing even one path silently breaks the books. A derived ledger can never be stale. |
| | **No changes to existing models:** nothing is added to calls, distributions or trades, and their saves and imports behave exactly as before. |
| | **Clean go-live and switch-off:** switching on writes nothing except the opening journal; switching off deletes nothing. |
| | **The lock already freezes the figures at period end**, which is the only point where a stored copy is needed. The support Excel freezes the lines. |
| **Not chosen** | **A posted ledger:** an event poster run on save (callbacks or a Sidekiq job per record) or on Generate writes journal lines. Every later correction then needs a resync, or an adjustment journal once approved. See [minimal_fund_ledger.md](minimal_fund_ledger.md) §2.8 *Posted ledger*. |
| | **Callbacks on the source models:** they would touch AccountEntry and the capital models, and still miss bulk paths (`update_all`, imports, `insert_all`). |
| **Where** | `openspec/changes/fund-ledger-derived/design.md` (D1, D4, D12, D13). The code is section 4. |

---

### 13. FAQ

**Is there any callback, observer or `after_commit` that reacts to a distribution for the ledger?**
No. Nothing in the ledger code subscribes to record changes, and `CapitalDistributionPayment` has no ledger-related
callback. The ledger learns about a change the next time it reads the table.

**Then why do I see Sidekiq jobs with "Financial Statements" in them?**
That is the statements run: `AccountEntryAllocationJob` running the formula tagged `Financial Statements`. It calls
the calculator, and so the recipes, then stores per-account figures as `FS ·` rows. `FinancialStatementRefreshJob`
then stores the checks. Both happen only when someone presses Generate or Regenerate.

**If nothing is stored, how is a locked quarter protected from later edits?**
Lock copies the figures and rendered statements into `frozen_data`, and `FundLedgerLockSupportJob` saves the Excel
with every ledger line as it stood. Later edits can't change those. They show up as *Changed since locked*, and as a
failed Continuity check on the next period.

**I edited a distribution, but my draft statement still shows the old number. Why?**
A draft's page reads the `FS ·` rows its last run wrote. Press **Regenerate** to rebuild them. The preview and the
Transactions page already show the new figures, because they compute them on the spot.

**Does a distribution with 500 investors make 500 ledger lines?**
No. The Legs group by distribution and payment date, so it becomes one transaction with up to five lines. The
deriver sums everything into one row per recipe.

**What if two payments of the same distribution are on different dates?**
They become two transactions, with keys `distribution:<id>:<date1>` and `…:<date2>`. Each counts from its own date.

**Can the statements and the Transactions page disagree?**
Not for the same data. Both use the same recipe filters and the same split list. If a figure is from an older run (a
draft before Regenerate, or a frozen lock), the drill-down shows the gap as one reconciling line instead of hiding it.

**How expensive is the drill-down on Bank for a big fund?**
It runs only the recipes that touch Bank (collections, distributions, trades), plus the entry types that settle
against Bank, each as one grouped query. Calls and journals not touching Bank are skipped.

**Why is the date of a distribution its `payment_date` and not the distribution's own date?**
The ledger records cash as it moves. A declared but unpaid distribution is not yet a liability in this design
([fund_ledger_cfo_review.md](fund_ledger_cfo_review.md) B2 is the open question).

---

### 14. Reference: files

- `app/packs/funds/financial_statements/services/ledger/fund_ledger_context.rb`
- `app/packs/funds/financial_statements/services/ledger/fund_ledger_leg_deriver.rb` (`#distributions`, `#sums`,
  `#conditional_sum`)
- `app/packs/funds/financial_statements/services/ledger/fund_ledger_legs.rb` (`#distributions_transactions`,
  `DISTRIBUTION_LINES`, `RECIPE_KINDS`)
- `app/packs/funds/financial_statements/services/ledger/fund_ledger_mirror.rb`
- `app/packs/funds/financial_statements/services/ledger/fund_ledger_splitter.rb`
- `app/packs/funds/financial_statements/services/ledger/fund_ledger_day_book.rb`
- `app/packs/funds/financial_statements/services/financial_statement_calculator.rb` (`#ledger_figures`,
  `#pair_figures`)
- `app/packs/funds/financial_statements/services/financial_statement_generate.rb`
- `app/packs/allocation_engine/account_entry_allocation/generate_financial_statement_lines.rb`
- `app/packs/allocation_engine/account_entry_allocation/run_formulas.rb` (`#refresh_financial_statements`)
- `app/packs/funds/financial_statements/jobs/financial_statement_refresh_job.rb`
- `app/packs/funds/financial_statements/services/financial_statement_lock.rb`
- `app/packs/funds/financial_statements/jobs/fund_ledger_lock_support_job.rb`
- `app/packs/funds/financial_statements/models/financial_statement.rb` (`#figures`, `#figures_from_entries`,
  `#drift`)
- `app/packs/funds/financial_statements/controllers/financial_statements_controller.rb` (`#legs`)
- Related docs: [fund_ledger_event_mapping.md](fund_ledger_event_mapping.md) (accounting per event, gaps),
  [fund_ledger_local_walkthrough.md](fund_ledger_local_walkthrough.md) (hands-on),
  [minimal_fund_ledger.md](minimal_fund_ledger.md) (concepts, derived vs posted),
  [fund_ledger_cfo_review.md](fund_ledger_cfo_review.md) (review items A1–D2).
