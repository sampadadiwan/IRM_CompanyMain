# Fund Ledger — hands-on walkthrough (local dev, port 3001)

A click-by-click tour of the **Fund ledger (derived)** feature on your own machine. Every screen gets four things:

- **What it is for** — the job the screen does, in plain words.
- **What is on it** — every card, column, field and button, and what each one means.
- **Try this** — actions to perform.
- **What you should see** — the result, with the real numbers of the demo fund, so you can tell whether it worked.

> Built from the code on branch `fund-ledger-derived` (2026-11-11). Every URL comes from `config/routes/fund.rb`; every
> message quoted here is copied from the views, models and policies. The figures are the demo fund's real data in the
> dev database.

---

## Table of contents

1. [Before you start](#1-before-you-start)
2. [Key concepts — read this first](#2-key-concepts--read-this-first)
3. [The big picture: where every figure comes from](#3-the-big-picture-where-every-figure-comes-from)
4. [The demo fund's quarter in numbers](#4-the-demo-funds-quarter-in-numbers)
5. [Route map of this walkthrough](#5-route-map-of-this-walkthrough)
6. [Part A — find the feature and read the setup](#part-a--find-the-feature-and-read-the-setup)
7. [Part B — manual journals (maker and checker)](#part-b--manual-journals-maker-and-checker)
8. [Part C — statements, drill-down, Excel and lock](#part-c--statements-drill-down-excel-and-lock)
9. [Part D — switching the ledger off and on](#part-d--switching-the-ledger-off-and-on)
10. [All URLs on one page](#all-urls-on-one-page)
11. [If something doesn't match](#if-something-doesnt-match)

---

## 1. Before you start

| What | Value | Why it matters |
|---|---|---|
| App address | **http://localhost:3001** | Your local server's port. Start it with `bin/dev` (or however you normally run it on 3001). |
| Demo fund | **Fund 11 — "Fund 1"**, firm **Demo Fund** (entity 157) | Already filled by the demo seeder (`bin/rails fund_ledger:seed_demo`): chart of accounts, system accounts, rules, go-live, opening balance, a quarter of transactions and journals in every state. |
| Firm switch | `enable_fund_ledger` is **on** for Demo Fund | Without it the **Ledger** tab doesn't exist. CapHive support turns it on per firm. |
| Main login | **fm1@demofund.com** | Company admin **and** Approver — can see, edit and approve everything below. |
| Second login | **shri@testuser.com** | Has the Approver role. The demo seeder ran as this user, so shri is the **preparer of all five seeded journals** and can't approve them — fm1 can. The other way round, shri approves the journals **you** create as fm1 (a preparer can never approve their own journal). It may need access to the fund first. |
| Who is a "preparer" | Whoever **saved** the journal (created or edited it) | **Submitting** doesn't make you a preparer. So fm1 can submit *and* approve a seeded draft, but not a journal fm1 typed in. |
| Background jobs | Sidekiq running | Generating statements and allocation runs happen in the background. |

**The quarter used throughout:** Q1 FY27 = **1 Apr 2026 – 30 Jun 2026** (the fund's financial year starts in April). The
ledger's go-live is 1 Apr 2026, so this is its first quarter.

**One gap to know about now:** statements can only be *generated* after an **accounting allocation run** exists for the
quarter, and Fund 11's runs are all for 2024. Step [C2](#c2-run-the-accounting-allocation-for-the-quarter) runs one.
Until then, the **Preview** ([C1](#c1-statements-preview--see-the-figures-without-generating)) shows every figure live.

---

## 2. Key concepts — read this first

| Term | Plain meaning | Example in the demo fund |
|---|---|---|
| **Statement account** | One line of the Balance Sheet or P&L (e.g. "Bank", "Professional fees"). Has a **type**: Asset, Liability, Partners' capital, Income, Expense, Gain / Loss. | "Bank" is an Asset; "Professional fees" is an Expense. |
| **Mapping rule** | Sends uploaded **account entries** (entry type + name) to a statement account. Existed before the ledger. | Entries "Ledger Demo / Audit Fees" go to *Professional fees*. |
| **The ledger** | When switched on, CapHive also works out **the other side** of every transaction from its own records — calls, collections, distributions, trades — so the Balance Sheet balances without anyone uploading Bank, receivables or payables. | Nobody uploads "Bank"; CapHive computes ₹91,43,000 at 30 Jun. |
| **Leg** | One effect of one transaction on one account. A transaction always has two or more legs that cancel out. | A ₹95,00,000 collection = Bank **+95,00,000** and Drawdown receivable **−95,00,000**. |
| **Recipe** | The built-in rule that turns a kind of record into legs. | "Collection" recipe: bank up, drawdown receivable down. |
| **System account** | Tells the recipes *which of your accounts* is the Bank, the Drawdown receivable, the TDS payable, etc. Ten system accounts. | System account **Bank** → account "Bank". |
| **Settles against** | For each **income / expense** account: where its other side goes — the **Bank** (paid at once) or a **payable** (owed, paid later). | *Professional fees* settles against **Bank**: a ₹2,00,000 audit fee also takes ₹2,00,000 out of Bank. |
| **Go-live** | The first day the ledger works things out (first day of a financial year). Before it, figures come from the **opening balance**. | 1 Apr 2026. |
| **Opening balance** | A journal dated the **day before go-live** holding the audited Balance Sheet. Every ledger figure starts from it. | Journal #1, 31 Mar 2026. |
| **Manual journal** | A transaction CapHive has no record of: paying a bill, a TDS deposit, an auditor's adjustment. Lines must add up. | Journal #2: management fee paid to the manager, ₹4,72,000. |
| **Maker–checker** | The person who prepares (saves) a journal can never approve it; a second person with the **Approver** role must. Only **approved** journals count in statements. | shri prepared the seeded journals → fm1 approves them; fm1 prepares a new one → shri approves it. |
| **Cash check** | Compares CapHive's Bank figure with the **bank statement balance** you upload as an account entry. A difference means something is missing or doubled. | CapHive ₹91,43,000 vs bank statement ₹91,38,000 → ₹5,000 difference. |
| **Drill-down** | Click a figure on a generated statement → a popup listing every leg behind it, totalling exactly that figure. | Click Bank → collections, distribution, fees, journal… |
| **Lock** | Freezes a statement set's figures. With a cash difference, Lock asks for a written reason. Approving a journal into a locked quarter is refused. | Lock Q1 with reason "Bank charges awaited". |
| **Tax type** | For income / gain accounts: Interest, Dividend, STCG, LTCG, Business income, Not taxable until realised. Feeds the **Income by tax type** summary (AIF pass-through). | *Interest income* → Interest. |

---

## 3. The big picture: where every figure comes from

```mermaid
flowchart LR
    subgraph IN["What CapHive already has"]
        AE["Uploaded account entries<br/>(expenses, income,<br/>bank statement balance)"]
        CC["Capital calls<br/>+ collections"]
        CD["Distributions<br/>(gross / net / TDS)"]
        PI["Portfolio trades<br/>(buys / sells)"]
    end
    subgraph NEW["New with the ledger"]
        MJ["Manual journals<br/>(approved only)"]
        OB["Opening balance<br/>(journal, day before go-live)"]
    end
    subgraph RULES["Set up once per fund"]
        MR["Mapping rules<br/>entry → account"]
        SA["Settles against<br/>expense → Bank / payable"]
        RO["System accounts<br/>which account is Bank, …"]
    end
    AE --> MR --> P["Statement figures<br/>Balance Sheet · P&L · Changes in capital"]
    MR --> SA --> P
    CC --> RO
    CD --> RO
    PI --> RO
    RO --> P
    MJ --> P
    OB --> P
    P --> CH["Checks<br/>Balance · Roll-forward · Cash"]
    P --> DD["Drill-down<br/>every leg behind a figure"]
    P --> XL["Excel: Ledger sheet<br/>+ Income by tax type"]
```

- **Without the ledger** (as before): only the top path exists — uploaded entries → mapping rules → figures. Bank,
  receivables and payables had to be uploaded too, or the Balance Sheet didn't balance.
- **With the ledger**: the other paths fill those accounts automatically; you only upload what CapHive can't know (bills,
  income, the bank statement balance) and enter journals for payments CapHive has no record of.

---

## 4. The demo fund's quarter in numbers

What Fund 11 holds for Q1 FY27 (amounts in ₹; the app shows them with Indian grouping, e.g. ₹91,43,000.00):

| Date | Transaction | Where it comes from | Legs (account: change) |
|---|---|---|---|
| 31 Mar 2026 | Opening balance | Journal #1 (approved) | Bank 50,00,000 · Investments – cost 4,00,00,000 · Fair value adjustment 30,00,000 · Accrued expenses 5,00,000 · Unit capital contributed 4,50,00,000 · Accumulated P&L 25,00,000 |
| 1 Apr 2026 | Drawdown called: 1,00,00,000 | Capital call #1384 | Drawdown receivable +1,00,00,000 · Unit capital +1,00,00,000 |
| 15 Apr 2026 | 95,00,000 collected | Remittance payments | Bank +95,00,000 · Drawdown receivable −95,00,000 |
| 25 May 2026 | Distribution: gross 50,00,000, TDS 2,00,000, net paid 48,00,000 | Distribution #555 | Distributions −50,00,000 · Bank −48,00,000 · TDS payable +2,00,000 |
| 10 Jun 2026 | Management fee paid to manager | Journal #2 (approved) | Management fee payable −4,72,000 · Bank −4,72,000 |
| 30 Jun 2026 | Management fee 4,00,000 + GST 72,000 | Uploaded entries → *Management fee (incl. GST)*, settles against *Management fee payable* | Expense +4,72,000 · Management fee payable +4,72,000 |
| 30 Jun 2026 | Audit fees 2,00,000 | Uploaded entry → *Professional fees*, settles against Bank | Expense +2,00,000 · Bank −2,00,000 |
| 30 Jun 2026 | Bank charges 5,000 | Uploaded entry → *Bank and custody charges*, settles against Bank | Expense +5,000 · Bank −5,000 |
| 30 Jun 2026 | Interest 1,20,000 | Uploaded entry → *Interest income*, settles against Bank | Income +1,20,000 · Bank +1,20,000 |
| 30 Jun 2026 | Bank statement balance 91,38,000 | Uploaded entry, **excluded** from statements; used only by the cash check | — |

**Worked example — the Bank figure at 30 Jun 2026:**

```
  Opening balance (journal #1)                          50,00,000
+ Collection, 15 Apr                                   +95,00,000
− Distribution paid (net), 25 May                      −48,00,000
− Management fee paid (journal #2), 10 Jun              −4,72,000
− Audit fees (settles against Bank)                     −2,00,000
− Bank charges (settles against Bank)                      −5,000
+ Interest (settles against Bank)                       +1,20,000
                                                     ─────────────
  CapHive's Bank                                        91,43,000
  Bank statement balance (uploaded)                     91,38,000
  Cash check difference                                     5,000   ← deliberate in the demo
```

Other figures the preview shows at 30 Jun: Drawdown receivable **5,00,000** (1,00,00,000 called − 95,00,000 collected),
Unit capital contributed **5,50,00,000**, Distributions **−50,00,000**, TDS payable **2,00,000**, Management fee payable
**0** (4,72,000 owed − 4,72,000 paid). **Balance** and **Roll-forward** checks pass; NAV and Partners' capital tie-outs
are *Skipped* (not configured for this fund).

Journals **not** in these figures (they don't count until approved): #3 TDS deposited (waiting for approval, dated 8 Jul —
next quarter anyway), #4 valuation adjustment (draft), #5 legal fees "paid from the wrong account" (draft).

---

## 5. Route map of this walkthrough

```mermaid
flowchart TD
    A1["A1 Fund page<br/>/funds/11"] --> A2["A2 Statements tab"]
    A2 --> A3["A3 Ledger tab<br/>(home of the feature)"]
    A3 --> A4["A4 Ledger settings"]
    A3 --> A5["A5 System account form"]
    A3 --> A6["A6 Account form<br/>(settles against, tax type)"]
    A3 --> A7["A7 Mapping tab"]
    A3 --> B1["B1 Journals list"]
    B1 --> B2["B2 Journal page<br/>Submit · Approve · Reject · Reverse"]
    B1 --> B3["B3 New journal form"]
    A3 --> C1["C1 Statements preview<br/>(no run needed)"]
    C1 --> C2["C2 Allocation run<br/>for the quarter"]
    C2 --> C3["C3 Generate statements"]
    C3 --> C4["C4 Statement set page"]
    C4 --> C5["C5 Drill-down popup"]
    C4 --> C6["C6 Excel"]
    C4 --> C7["C7 Lock (asks a reason:<br/>₹5,000 cash difference)"]
    C7 --> D1["D1 Switch off / on"]
```

Journal states (Part B), for reference:

```mermaid
stateDiagram-v2
    [*] --> Draft: Save draft
    Draft --> Draft: Edit
    Draft --> [*]: Delete
    Draft --> Waiting: Submit for approval
    Waiting --> Approved: Approve (Approver, not a preparer)
    Waiting --> Draft: Reject (with reason)
    Approved --> Approved: never edited
    Approved --> [*]: Reverse creates a NEW draft with every line flipped
```

---

## Part A — find the feature and read the setup

### A1. Fund page — the way in

**URL:** http://localhost:3001/funds/11

- **What it is for:** the fund's home page; users reach Financial Statements from its **Actions** menu.
- **Try this:** open **Actions → Account Entries → Financial Statements** (tooltip: "Balance Sheet, P&L and schedules
  built from this fund's account entries").
- **What you should see:** the Financial Statements pages ([A2](#a2-financial-statements--statements-tab)).

### A2. Financial Statements — Statements tab

**URL:** http://localhost:3001/financial_statements?fund_id=11

- **What it is for:** generating statement sets for a period and listing the ones already made.
- **What is on it:**

| Part | What it means |
|---|---|
| **Tab bar** — Statements · Mapping · Layout · Settings · **Ledger** | The **Ledger** tab only exists because Demo Fund has `enable_fund_ledger` on. The other four tabs existed before. |
| **Generate statements** card (left) | **From** / **To** dates and a **Generate statements** button. The text says what it needs: "The period's accounting allocations must have been run." A popup explains what will run before anything happens. |
| **Statement sets** table (right) | One row per generated set: **Period**, **Status** (Generating, Ready, Failed, Locked), **Checks** (summary), **Unmapped** (entries not mapped to any line — must be 0 to lock), **Built from** (the accounting run), **Locked by**, **Open**. |

- **What you should see now:** "No statements yet. Choose a period and click **Generate statements**." That's expected — see
  [C2](#c2-run-the-accounting-allocation-for-the-quarter).

### A3. Ledger tab — the home of the feature

**URL:** http://localhost:3001/fund_ledger_setting?fund_id=11

- **What it is for:** one page showing whether the ledger is on, whether setup is complete, which account is each
  system account, and (when switching on was refused) what to fix.
- **What is on it — top to bottom:**

**① Status card**

| Item | What it means |
|---|---|
| **Ledger** badge | Green **"On from 01/04/2026"** (your locale's date format) or grey **"Off"**. The (i) tooltip: "With the ledger on, CapHive works out the other side of every transaction (bank, money owed, money due) from its own records, so the Balance Sheet balances without uploading those figures." |
| Line under it | On: "Statements from … include the other side of every transaction and approved manual journals." Off: "Statements for this fund are built from mapped account entries only, as today." |
| **Manual journals** button | Opens the journals list ([B1](#b1-manual-journals-list)). |
| **Switch off** / **Switch on** | See [Part D](#part-d--switching-the-ledger-off-and-on). Switch on is greyed out, with the reasons in its tooltip, while setup has gaps. |

**② Four number cards**

| Card | What it counts | Demo value |
|---|---|---|
| **Accounts** | Statement accounts of the fund | 22 |
| **System accounts set** | System accounts that are set, out of the ones this fund needs (red when any is missing) | 10 of 10 |
| **Journals approved** | Approved journals (they count in statements) | 2 |
| **Journals waiting** | Submitted, waiting for an approver | 1 |

**③ Conflicts card** (only when there is a problem — not shown for Fund 11)

- **Conflicts** table — **Rule** · **Sends to** · **Why it conflicts** · **Actions**: a mapping rule sends uploaded entries
  to an account the ledger now fills itself (e.g. Cash In Hand → Bank). That account would be counted twice.
  - **Use as bank statement balance** — turns that upload into the cash check's bank statement balance instead (for an
    any-name rule you type or pick the entry name).
  - **Exclude** — stops the rule feeding the statements.
- **Accounts without a settles-against rule** list — each with **Set rule**, which opens the account form
  ([A6](#a6-account-form--settles-against-and-tax-type)).

**④ Setup card — "Once per fund"** (left column). Each row has a green tick, red cross or amber clock:

| Row | What it checks | Buttons | Demo state |
|---|---|---|---|
| **Chart of accounts** | The fund has statement accounts ("22 accounts on the statements") | **Start from template** (Indian AIF — "Indian GAAP / Ind AS · unit capital · TDS payable · GST inside fees · stamp duty"; VC / PE (US GAAP) — "ASC 946 · partners' capital · organisation costs · due to general partner"), **Copy from fund** (only if the firm has another fund you can edit), **View on Mapping** | ✓ |
| **System accounts** | Every system account this fund needs is set | — (use the System accounts card) | ✓ "Every system account this fund needs is set" |
| **Settles against** | Every income and expense account has a settles-against rule | **View on Mapping** | ✓ "Every income and expense account has one" |
| **Go-live** | Go-live date set; shows drawdown fee treatment and the bank statement balance entry | **Edit** → [A4](#a4-ledger-settings-form) | ✓ "01/04/2026 · drawdown fees: part of investors' capital · bank statement balance: Ledger Demo · Bank statement balance" |
| **Opening balance** | The opening-balance journal exists and is approved | **View** (or **Enter opening balance** when none) | ✓ "Journal #1 · approved" |

**⑤ System accounts card** (right column) — **System account** · **Fund's account** · **Actions**. One row per system account; the (i) on each system account explains it:

| System account | Account type | What the recipes put on it | Demo account |
|---|---|---|---|
| Bank | Asset | Collections, payments, purchases, sales, distributions and every expense or income that settles against the bank | Bank |
| Drawdown receivable | Asset | Money investors have been asked for but haven't sent | Drawdown receivable |
| Investments at cost | Asset | What the fund paid for the holdings it still has | Investments – cost |
| FV adjustment | Asset | Fair value of the holdings minus their cost | Fair value adjustment |
| Contributions | Partners' capital | Capital called from investors (and reinvested distributions) | Unit capital contributed |
| Distributions | Partners' capital | Money paid back to investors, gross of tax withheld | Distributions to unitholders |
| Realised gain | Gain / Loss | Sale proceeds minus the cost of what was sold | Realised gain on investments |
| Change in unrealised gain | Gain / Loss | Change in fair value minus cost of the holdings | Change in unrealised gain |
| TDS payable | Liability | Tax withheld from distributions, owed to the government until deposited | TDS payable |
| Fee payable | Liability | Fees owed to the manager (and other deductions from distributions) | Management fee payable |

Buttons per row: **Change** / **Set** (→ [A5](#a5-system-account-form)) and, when not set, **Create account** (makes a new
account with the system account's name and sets it). A needed system account that isn't set shows red "Not set"; one the fund
doesn't need yet shows "Not needed yet".

**⑥ Copy from fund popup** (from the Chart of accounts row) — **Copy from** (funds of the same firm you can edit).
Copied: accounts and their types, system accounts, settles-against rules, tax types. Not copied: mapping rules, journals and
opening balance, go-live and the ledger switch.

- **Try this:** hover every (i); open **Start from template → Indian AIF** and read the popup ("Nothing you have is
  changed — accounts you already have are skipped; system accounts already set are kept"), then **cancel**.
- **What you should see:** everything green; Switch off available (the ledger is on).

### A4. Ledger settings form

**URL:** http://localhost:3001/fund_ledger_setting/edit?fund_id=11 (from **Go-live → Edit**)

- **What it is for:** the three fund-level choices the recipes need.
- **Fields:**

| Field | What it means | Demo value |
|---|---|---|
| **Go-live** | "The first day of a financial year. Statements from this date include the other side of every transaction; the opening balance journal is dated the day before." **Greyed out while the ledger is on** — "Switch the ledger off to change it." | 01/04/2026 (disabled) |
| **Fees called with capital** | How the fee part of a capital call is treated. **Part of investors' capital**: the whole called amount is a contribution. **Collected for the manager**: the fee part of each call goes to Fee payable instead. | Part of investors' capital (the demo call has no fee part anyway) |
| **Bank statement balance: entry type** + **Entry name** | "The account entry you upload each period with the real bank balance. The cash check compares it with CapHive's Bank figure. Leave blank to skip the cash check." | Ledger Demo · Bank statement balance |

- **Try this:** look, then **Cancel** — saving a change here alters the demo.
- **What you should see:** the go-live date can't be edited while the ledger is on.

### A5. System account form

**URL:** http://localhost:3001/fund_ledger_system_accounts/bank/edit?fund_id=11 (any system account: replace `bank` with e.g. `tds_payable`)

- **What it is for:** choosing which account is a system account.
- **Fields:** **Fund account used as the Bank** (the system account's name fills in) — only accounts of its type are listed (Bank: only Asset accounts).
  Help text repeats the system account's meaning. **No suitable account? Create "Bank" as a new account** makes one on the spot.
- **What you should see:** "Bank" selected. **Cancel** to leave it.

### A6. Account form — settles against and tax type

**URLs:**
- Expense: http://localhost:3001/financial_statement_accounts/38/edit?fund_id=11 — *Bank and custody charges*
- Income: http://localhost:3001/financial_statement_accounts/33/edit?fund_id=11 — *Interest income*
- An account that is a system account: http://localhost:3001/financial_statement_accounts/21/edit?fund_id=11 — *Bank*

- **What it is for:** one statement account's settings. The **Ledger** box at the bottom is new.
- **Fields:**

| Field | What it means |
|---|---|
| **Account name** | The line label printed on the statements. (CapHive saves statement lines as entries named "FS · *name*" — don't type the prefix.) |
| **Type** | Asset, Liability, Partners' capital, Income, Expense, Gain / Loss. |
| **Behaviour** | Balance (value at the date) or Movement (change over the period); blank = default for the type. |
| **Flip the sign of the entries** | Tick when the fund stores these entries the other way round (e.g. expenses uploaded as negatives). |
| **Ledger box → system account line** | Shown only when the account is a system account: "**Bank system account**: filled from CapHive's records and journals." (see account 21) |
| **Settles against (income and expense accounts)** | Where the other side of every entry mapped here goes. Lists asset and liability accounts. "Bank = these bills are paid straight away. Pick a payable if they're owed and paid later; record the payment as a manual journal." Tooltip: "Every entry mapped here gets an equal and opposite leg on this account." |
| **Tax type (income and gain accounts)** | Interest · Dividend · STCG · LTCG · Business income · Not taxable until realised. Feeds the **Income by tax type** summary. |

- **Worked example (account 38):** settles against **Bank**. The 30 Jun upload "Bank Charges 5,000" therefore makes two
  legs: *Bank and custody charges* **+5,000** and *Bank* **−5,000**. Nobody enters the Bank side.
- **Try this:** on account 38 (an expense), set **Tax type** = LTCG and save.
- **What you should see:** refused — "Tax type is only for income and gain accounts". (Then set it back to "—".)

### A7. Mapping tab

**URL:** http://localhost:3001/financial_statement_mappings?fund_id=11

- **What it is for:** which uploaded entries feed which account (existed before the ledger); it is also where you reach
  each account's **Edit** (A6).
- **What is on it:** **Unmapped entries** (entry type, name, this period, balance, **Map**); **Statement accounts**
  (account, type, behaviour, this period, balance, **Edit**, **+ Add account**); **Mapping rules** (entry type, name,
  goes to, entries, this period, **Edit**, **+ Add rule**); **How the mapping works**.
- **Demo rules:** Audit Fees → Professional fees · Bank Charges → Bank and custody charges · GST on Mgmt Fee and
  Management Fee → Management fee (incl. GST) · Interest → Interest income · **Bank statement balance → Excluded** (it
  feeds only the cash check, never a statement line).

---

## Part B — manual journals (maker and checker)

### B1. Manual journals list

**URL:** http://localhost:3001/fund_ledger_journals?fund_id=11

- **What it is for:** every journal of the fund, by status. Tooltip on the title: "Journals for transactions CapHive has
  no record of: the opening balance, paying a bill, a TDS deposit, an auditor's adjustment. Only approved journals count
  in statements."
- **What is on it:**

| Part | What it means |
|---|---|
| **New journal** / **Ledger** buttons | Create a journal ([B3](#b3-new-journal-form)) / back to the Ledger tab. |
| Four cards: **Draft**, **Waiting for approval**, **Approved**, **All journals** | Counts; click one to filter the table. Demo: 2 · 1 · 2 · 5. |
| Filter row: **Status**, **Kind** (Opening balance, Payment, Adjustment, Reversal), **Search** ("Description or #") | Narrow the table. |
| Table: **#** · **Date** · **Kind** · **Description** · **Amount** · **Status** · **View** | **Amount** = "Total of the journal's asset lines (its size)". |

- **What you should see:** #1 Opening balance (Approved), #2 Payment (Approved), #3 Payment (Waiting for approval),
  #4 Adjustment (Draft), #5 Payment (Draft).

### B2. Journal page

**URLs:** http://localhost:3001/fund_ledger_journals/1?fund_id=11 (change the number for #2–#5)

- **What it is for:** one journal — its lines, who prepared and approved it, its attachments, and the actions its status
  allows.
- **What is on it:**

| Part | What it means |
|---|---|
| **Action buttons** | Only the ones allowed right now: **Submit for approval** (draft), **Approve** / **Reject** (waiting, for an approver who didn't prepare it), **Reverse** (approved, for an approver), **Edit** and **Delete** (draft only), **All journals**. A greyed-out **Approve** shows *why* next to it, e.g. "You prepared this journal, so someone else must approve it", "Only users with the Approver role can approve journals". |
| **Rejected** banner | On a draft that was rejected: the approver's reason. |
| Header: **Date**, **Kind**, **Status** | |
| **Lines** table: **Account** · **Type** · **Amount** | Amount "in each account's natural sign, as the statements show it: an asset or liability going down is negative; an expense is positive." |
| **Attributes** card | **Prepared by** ("Created or changed this journal. None of these people can approve it."), **Approved by** + date, **Reverses** (link, on a reversal), **Fund**. |
| **Attachments** | The documents panel (invoice, challan, auditor's letter) — **10 MB per file** for journals. |

**Try these, one journal at a time:**

| # | Journal | Action | What you should see | Why |
|---|---|---|---|---|
| B2-1 | [#1](http://localhost:3001/fund_ledger_journals/1?fund_id=11) Opening balance | Read the lines and the Attributes card | Bank 50,00,000 · Investments – cost 4,00,00,000 · Fair value adjustment 30,00,000 · Accrued expenses 5,00,000 · Unit capital contributed 4,50,00,000 · Accumulated P&L 25,00,000. **Prepared by** shri · **Approved by** fm1. No Edit (approved journals are never edited). | Assets 4,80,00,000 = liabilities 5,00,000 + capital 4,75,00,000: it balances. Everything starts here. |
| B2-2 | [#3](http://localhost:3001/fund_ledger_journals/3?fund_id=11) TDS deposited (waiting) | First sign in as **shri** and open it; then as **fm1** click **Approve** → read the popup → confirm | As shri: **Approve** greyed out, "You prepared this journal, so someone else must approve it". As fm1: status **Approved**, Approved by fm1; the popup said "The journal counts in statements — From 08/07/2026; regenerate draft statements covering that date to see it". | Maker–checker on a real example. It is dated 8 Jul (Q2), so Q1 figures don't change. |
| B2-3 | [#4](http://localhost:3001/fund_ledger_journals/4?fund_id=11) Valuation adjustment (draft) | As fm1: **Submit for approval**, then **Approve** | Draft → Waiting for approval → Approved. Re-open the [preview](#c1-statements-preview--see-the-figures-without-generating): Fair value adjustment falls from 30,00,000 to **29,00,000** (and Change in unrealised gain by the same 1,00,000). | Dated 30 Jun, so it lands in Q1. Submitting doesn't make fm1 a preparer, so fm1 may approve it (shri prepared it). |
| B2-4 | [#5](http://localhost:3001/fund_ledger_journals/5?fund_id=11) Legal fees "paid from the wrong account" (draft) | As fm1: **Submit**, then **Reject** with a reason (5–500 characters), e.g. "Paid from the custody account — re-enter against it" | Goes back to **Draft** with a yellow **Rejected: …** banner. It never counted in statements. | Reject is for "this is wrong, fix it": the preparer (shri) sees the reason. |
| B2-5 | [#2](http://localhost:3001/fund_ledger_journals/2?fund_id=11) Fee paid (approved) | **Reverse** → pick a date → **Create reversal** | A **new draft** journal with every line the other way round (Management fee payable +4,72,000 · Bank +4,72,000), linked "Reverses Journal #2". #2 itself never changes. | Approved journals are never edited; you undo one with a reversal, which needs its own approval. Delete the reversal draft afterwards to keep the demo intact. |
| B2-6 | any journal → Attachments | Upload a PDF **over 10 MB** | Refused: "File can be up to 10 MB". The same file on the fund's own documents is **not** refused. | The journal sets the limit as the document's owner; other owners are unchanged. |

### B3. New journal form

**URL:** http://localhost:3001/fund_ledger_journals/new?fund_id=11

- **What it is for:** entering a transaction CapHive has no record of.
- **Fields:**

| Field | What it means |
|---|---|
| **Date** | The transaction date. Only the opening balance may be dated before go-live; it must be the day before go-live. |
| **Kind** | **Payment** (paying a bill, a TDS deposit), **Adjustment** (e.g. an auditor's correction), **Opening balance** (once per fund, balance-sheet accounts only). **Reversal** is never picked — **Reverse** creates it. |
| **Description** | Up to 250 characters, e.g. "Management fee Q1 paid to manager". |
| **Lines** — **Account** + **Amount**, **Add line**, trash icon | At least two. Accounts show their type (the Bank account is marked "· Bank"). Amounts are in **rupees**, in each account's natural sign: an asset or liability **going down is negative**, an expense is positive. |
| **Live balance line** (green / red, under the lines) | Recomputed as you type. **"Balanced: assets = liabilities + capital"**, **"Lines don't balance: difference 0.30"**, or "A journal needs at least two lines". **Save draft is disabled until it is green.** |
| **Save draft** | Saves as Draft. Attachments are added on the journal's page after saving. |

**How "balanced" is worked out:** asset and expense lines on one side; liability, capital, income and gain lines on the
other; the two sides must be equal (to under one paisa).

**Worked example — the fee payment (like journal #2):**

```
  Management fee payable   −4,72,000   liability going down  → other side: −4,72,000
  Bank                     −4,72,000   asset going down      → asset side: −4,72,000
                                                               sides equal → Balanced ✓
```

**Try these:**

| # | Action | What you should see |
|---|---|---|
| B3-1 | Date 10/06/2026, Kind Payment, Description "Test fee payment", lines *Management fee payable* −472000 and *Bank* −472000 → **Save draft** | Green "Balanced…", saved as Draft. On its page: **Submit for approval**. |
| B3-2 | Submit it, then (still fm1) look at **Approve** | Greyed out: "You prepared this journal, so someone else must approve it". Sign in as shri@testuser.com → **Approve** works. *(If you approve it, Bank drops by another 4,72,000 in Q1 — delete or reverse it afterwards.)* |
| B3-3 | New journal with lines *Management fee payable* −472000 and *Bank* −442000 | Red "Lines don't balance: difference 30,000.00" and **Save draft** stays disabled. |
| B3-4 | New journal with one line only | "A journal needs at least two lines". |
| B3-5 | Kind **Opening balance** | Refused on save: "This fund already has an opening balance" (Fund 11 has #1). |

---

## Part C — statements, drill-down, Excel and lock

### C1. Statements preview — see the figures without generating

**URL:** http://localhost:3001/financial_statement_mappings/preview?fund_id=11&period_start=2026-04-01&period_end=2026-06-30

(Without the two dates it opens on the last finished quarter — Jul–Sep 2026 — which has no demo data.)

- **What it is for:** the figures CapHive *would* produce for a period, worked out live — no allocation run, nothing saved.
- **What is on it:** each statement (Balance Sheet, Profit & Loss, Changes in Partners' Capital) and under it **Accounts on
  this statement** — **Account** · **Type** · **Entries feeding it** · **This period** · **Balance**; plus the **Checks**
  panel.
- **What you should see** (compare with [section 4](#4-the-demo-funds-quarter-in-numbers)):
  - Bank **91,43,000** — nobody uploaded it; the ledger worked it out.
  - Drawdown receivable **5,00,000**, Unit capital contributed **5,50,00,000**, Distributions **−50,00,000**, TDS payable
    **2,00,000**, Management fee payable **0**.
  - Checks: **Balance ✓**, **Roll-forward ✓**, NAV tie-out and Partners' capital tie-out *Skipped — not configured*.
- **No drill-down here** — figures become clickable only on a generated statement ([C5](#c5-drill-down-popup)).

### C2. Run the accounting allocation for the quarter

**URL:** http://localhost:3001/funds/11 → **Actions → Allocate Account Entries**

- **What it is for:** the fund's existing allocation process. Generating statements requires a completed accounting run
  covering the period.
- **Try this:** run it for **01/04/2026 – 30/06/2026**; wait until it completes (Sidekiq).
- ⚠️ It writes allocation results to your dev database, like any allocation run.

### C3. Generate statements

**URL:** http://localhost:3001/financial_statements?fund_id=11 → **Generate statements** card

- **Fields:** **From** 01/04/2026, **To** 30/06/2026 → **Generate statements** → read the popup → confirm.
- **What you should see:** a new row in **Statement sets** showing *Generating*; the page refreshes itself every few
  seconds until it is *Ready*. **Open** it. The page's address — `/financial_statements/<id>?fund_id=11` — gives the
  `<id>` for C4–C7.

### C4. Statement set page

**URL:** http://localhost:3001/financial_statements/&lt;id&gt;?fund_id=11

- **What it is for:** reviewing one generated set, then downloading or locking it.
- **What is on it:**

| Part | What it means |
|---|---|
| **Header** | Period + status badge; "Built from accounting run #…"; once locked, "Locked on … by …" and the lock reason. |
| **Regenerate** | Rebuild a draft after changing data (e.g. after approving journal #4). |
| **Lock** | Freeze the figures ([C7](#c7-lock--with-a-reason-because-of-the-5000-cash-difference)). Greyed out with the reason in its tooltip when it can't be locked: "Map or exclude N entries before locking.", "Checks must pass before locking: Balance failed.", … |
| **Excel** / **PDF** | Downloads ([C6](#c6-excel-download)). |
| Banners | *Generating…*, *The statements run failed* (with a link to the allocation runs), *N account entries aren't mapped… so Lock is disabled* (**Map them**), *Changed since locked* (lists the accounts whose current figures differ from the frozen ones). |
| Note on saved lines | The figures are also saved as account entries of type "Financial Statement", named "FS · *line*"; **View statement lines** opens them. |
| **Statement switcher** | Pills: Balance Sheet · Profit & Loss · Changes in Partners' Capital · any schedules. |
| **Statement table** | The selected statement. With the ledger on, every account figure in the **period**, **year to date** and **balance** columns is a **link** (tooltip "See every transaction behind this figure"). |
| **Income by tax type** | Below the statement: **Tax type** · **This period** · **Year to date** — income and gain accounts grouped by their tax type; untagged ones under "Not tagged". |
| **Checks** panel (right) | Each check with ✓ / ✗ / skipped and its (i) explanation; a failed check shows its **Difference** (and, for Balance, which accounts have no settles-against rule). **Warnings** below (they don't block Lock). **How checks work** opens a full explanation. "A difference under 1.00 passes." |

- **What you should see:** the same figures as the preview, plus the **Cash check**: CapHive's Bank 91,43,000 vs the
  bank statement balance 91,38,000 — a **5,000** difference.

The checks, in plain words:

| Check | Question it answers |
|---|---|
| Balance | Assets − liabilities − partners' capital = 0? (the statements add up) |
| NAV tie-out | Partners' capital = the fund's NAV entry (set on Settings)? |
| Partners' capital tie-out | Do the investors' capital accounts add up to partners' capital? |
| Roll-forward | Opening capital + this period's movements = closing capital? |
| **Cash check** (ledger) | CapHive's bank balance vs your bank statement balance entry. "A difference means a transaction is missing from CapHive or recorded twice." |
| Ledger go-live (warning) | "The period starts before the ledger's go-live, so it is shown from mapped entries only." |

### C5. Drill-down popup

**How:** on the statement page, click **Bank** in the **Balance** column (also try *Drawdown receivable*, *TDS payable*,
*Interest income*).

- **What it is for:** proving a figure — every leg behind it, totalling exactly what the statement shows.
- **What is on it:** title "What's behind this figure"; "*Account* · at 30/06/2026" (or "this period" / "year to date");
  "Every transaction behind this figure since … N lines."; table **Date** · **What happened** · **Amount**; footer
  **Total (the figure on the statement)**. Calls, distributions, trades and journals in *What happened* are **links** to
  the record. Long lists page at 200 lines (**← Previous** / **Next →**).
- **What you should see for Bank, Balance column** — lines labelled the way CapHive names each source:
  - "Journal #1 — Ledger demo — audited Balance Sheet…" **50,00,000** (the opening balance)
  - "Collections — Ledger demo drawdown" **95,00,000**
  - "Distribution — Ledger demo distribution (paid (net))" **−48,00,000**
  - "Journal #2 — Ledger demo — management fee paid to manager" **−4,72,000**
  - "Entry: Ledger Demo · Audit Fees (Professional fees, settles here)" **−2,00,000**, likewise Bank Charges **−5,000**
    and Interest **+1,20,000** — "(…, settles here)" marks a leg mirrored from an expense or income account
  - **Total (the figure on the statement) 91,43,000**
- Whatever the recipes can't itemise (valuations, running-total entries) is one extra line saying so, so the total
  always equals the figure.
- (Today's fix: the popup now queries only what feeds the clicked account — a recipe-only account like *Drawdown
  receivable* runs no account-entries query at all.)

### C6. Excel download

**URL:** http://localhost:3001/financial_statements/&lt;id&gt;.xlsx?fund_id=11 (or the **Excel** button)

- **What you should see:** sheets **Balance Sheet**, **Profit & Loss**, **Statement of Changes in Partners' Capital**,
  **Checks**, plus two ledger sheets:
  - **Ledger** — Account · Date · What happened · Amount: every leg of every account with a non-zero balance (the
    drill-down of all accounts in one sheet).
  - **Income by tax type** — the same summary as on the page.

### C7. Lock — with a reason, because of the ₹5,000 cash difference

**How:** statement page → **Lock**.

- **What it is for:** freezing the quarter. With a cash difference, CapHive won't lock silently: you must say why.
- **What you should see:** a popup "Lock these statements?" with the cash check's note, a box **"Why lock with a cash
  difference?"** (10–500 characters, "Shown on the locked statement and kept with its frozen figures."), and **Lock**.
- **Try this:** reason "Bank charges awaited from bank, ₹5,000" → **Lock**.
- **Then:** the header shows "Locked on … by fm1 · Reason: Bank charges awaited from bank, ₹5,000".
- **Then try:** create a journal dated inside Apr–Jun 2026, submit it, and approve it (as the other user) → refused with
  "… statements are locked. Unlock them first." A locked quarter can't change underneath its frozen figures.

---

## Part D — switching the ledger off and on

### D1. Switch off, then on again

**URL:** http://localhost:3001/fund_ledger_setting?fund_id=11

- **Switch off** popup — three cards: "Drafts go back to statements only — Regenerate a draft to see it built from mapped
  account entries only" · "Locked statements keep their figures — Nothing frozen changes" · "Setup and journals are kept —
  Switching back on restores the ledger as it was".
- **Switch on** popup — "Statements from … include the other side of every transaction" · "Statements before … are not
  touched" · "Fund accounting is notified — Users tagged FundAccounting get an email and an in-app alert".
- **Before switching on** CapHive runs two checks, and Switch on is greyed out (reasons in the tooltip) if either fails:
  - **Gap check** — every needed system account has an account.
  - **Conflict check** — no uploaded entry is mapped to an account the ledger now fills (it would be counted twice). Any
    conflict appears in the **Conflicts** card with **Use as bank statement balance** / **Exclude**.
- **What you should see for Fund 11:** no gaps, no conflicts → "On from 01/04/2026" again. While it's off, the Go-live
  date becomes editable on [A4](#a4-ledger-settings-form).

---

## All URLs on one page

| # | URL | Screen |
|---|---|---|
| A1 | http://localhost:3001/funds/11 | Fund page (Actions → Account Entries → Financial Statements) |
| A2 | http://localhost:3001/financial_statements?fund_id=11 | Statements tab: generate + list |
| A3 | http://localhost:3001/fund_ledger_setting?fund_id=11 | **Ledger tab** |
| A4 | http://localhost:3001/fund_ledger_setting/edit?fund_id=11 | Ledger settings |
| A5 | http://localhost:3001/fund_ledger_system_accounts/bank/edit?fund_id=11 | System account form (replace `bank`) |
| A6 | http://localhost:3001/financial_statement_accounts/38/edit?fund_id=11 | Account form (38 expense · 33 income · 21 Bank) |
| A7 | http://localhost:3001/financial_statement_mappings?fund_id=11 | Mapping tab |
| B1 | http://localhost:3001/fund_ledger_journals?fund_id=11 | Journals list |
| B2 | http://localhost:3001/fund_ledger_journals/1?fund_id=11 | Journal page (1–5) |
| B3 | http://localhost:3001/fund_ledger_journals/new?fund_id=11 | New journal |
| C1 | http://localhost:3001/financial_statement_mappings/preview?fund_id=11&period_start=2026-04-01&period_end=2026-06-30 | Statements preview, Q1 FY27 |
| C2 | http://localhost:3001/funds/11 → Actions → Allocate Account Entries | Accounting run for 01/04–30/06/2026 |
| C4 | http://localhost:3001/financial_statements/&lt;id&gt;?fund_id=11 | Statement set (id after generating) |
| C6 | http://localhost:3001/financial_statements/&lt;id&gt;.xlsx?fund_id=11 | Excel |

---

## If something doesn't match

| You see | Likely cause | What to do |
|---|---|---|
| No **Ledger** tab | Signed in to another firm, or `enable_fund_ledger` is off for Demo Fund | Sign in as fm1@demofund.com; check the firm's permissions. |
| "Not authorised" on a journal action | The user lacks update access to the fund or the Approver role | Use fm1 (both), or give the second user access. |
| **Approve** greyed out on your own journal | Maker–checker — working as designed | Approve as the other user. |
| Generate refused | No completed accounting run for the period | Do [C2](#c2-run-the-accounting-allocation-for-the-quarter) first. |
| Figures differ from section 4 | A journal from Part B was approved (e.g. #4 lowers FV adjustment by 1,00,000; B3-2 lowers Bank by 4,72,000) | Expected — reverse or delete the test journals to get back. |
| Preview empty | Opened without the dates (defaults to Jul–Sep 2026) | Use the C1 link with `period_start` / `period_end`. |

**More reading:** `docs/user_guides/fund_ledger_user_guide.md` (user guide and FAQ) ·
`openspec/changes/fund-ledger-derived/proposal.md` → *Workflow Journey* (the Alpha AIF worked example) ·
`openspec/changes/fund-ledger-derived/business-rules.md` (every H/E/X rule).
