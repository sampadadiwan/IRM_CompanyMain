# Fund Ledger — hands-on walkthrough (local dev on port 3001, or dev.altconnects.com)

A click-by-click tour of the **Fund ledger (derived)** feature on your own machine. Every screen gets four things:

- **What it is for** — the job the screen does, in plain words.
- **What is on it** — every card, column, field and button, and what each one means.
- **Try this** — actions to perform.
- **What you should see** — the result, with the real numbers of the demo fund, so you can tell whether it worked.

> Regenerated 2026-11-12 from `main` (after the Transactions page and its Excel download). Every URL comes from
> `config/routes/fund.rb`; every message quoted here is copied from the views, models and policies. The figures were
> re-read from the demo fund in the dev database on 2026-11-12.
>
> **New since the first version:** the [Transactions page](#part-e--transactions-page-both-sides-of-every-transaction)
> (every transaction with its debit and credit lines, one account's ledger, **Download Excel**), the drill-down's
> **Other side** column and **Both sides** button ([C5](#c5-drill-down-popup)), the Ledger tab's **Transactions** button
> and card ([A3](#a3-ledger-tab--the-home-of-the-feature)), **Suggest mapping from statements** moved to the Mapping tab
> ([A7](#a7-mapping-tab)), and the fund page's **Financials ▾ Statements** tab ([A1](#a1-fund-page--the-way-in)).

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
10. [Part E — Transactions page: both sides of every transaction](#part-e--transactions-page-both-sides-of-every-transaction)
11. [Part F — how each event is recorded, Other Fees and splits](#part-f--how-each-event-is-recorded-other-fees-and-splits)
12. [Part G — across periods: continuity, support as locked, trial balance, Debit / Credit](#part-g--across-periods-continuity-support-as-locked-trial-balance-debit--credit)
13. [All URLs on one page](#all-urls-on-one-page)
14. [If something doesn't match](#if-something-doesnt-match)

---

## 1. Before you start

| What | Value | Why it matters |
|---|---|---|
| App address | **http://localhost:3001** (your machine) or **https://dev.altconnects.com** (the dev server) | Every link below is given for both. Locally, start the app with `bin/dev` (or however you normally run it on 3001). The ids in the links (fund 11, journal 1, account 21…) are the local dev database's; on dev.altconnects.com they match only if it runs the same data. |
| Demo fund | **Fund 11 — "Fund 1"**, firm **Demo Fund** (entity 157) | Already filled by the demo seeder (`bin/rails fund_ledger:seed_demo`): chart of accounts, system accounts, rules, go-live, opening balance, a quarter of transactions and journals in every state. |
| Firm switch | `enable_fund_ledger` is **on** for Demo Fund | Without it the **Ledger** tab doesn't exist. CapHive support turns it on per firm. |
| Main login | **fm1@demofund.com** | Company admin **and** Approver — can see, edit and approve everything below. |
| Second login | **shri@testuser.com** | Has the Approver role. The demo seeder ran as this user, so shri is the **preparer of all five seeded journals** and can't approve them — fm1 can. The other way round, shri approves the journals **you** create as fm1 (a preparer can never approve their own journal). It may need access to the fund first. |
| Who is a "preparer" | Whoever **saved** the journal (created or edited it) | **Submitting** doesn't make you a preparer. So fm1 can submit *and* approve a seeded draft, but not a journal fm1 typed in. |
| Background jobs | Sidekiq running | Generating statements, allocation runs and the Transactions page's **Download Excel** happen in the background. Without Sidekiq the download never arrives. |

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
| **System account** | Tells the recipes *which of your accounts* is the Bank, the Drawdown receivable, the TDS payable, etc. Ten system accounts, **fixed**: you choose which of your accounts is each system account (and can rename it), but can't add system accounts — each exists because a built-in recipe writes to it. | System account **Bank** → account "HDFC Bank A123456". |
| **Your accounts** (ordinary) | Every other account: expenses, income, payables, extra assets, capital lines. Needed because the statements need a line for everything CapHive has no record of. Filled only by your uploads (mapping rule + settles against) and manual journals; you add, rename, place or delete them on the Mapping tab. | *Professional fees*, *Accrued expenses*, *Interest income*. |
| **Settles against** | For each **income / expense** account: where its other side goes — the **Bank** (paid at once) or a **payable** (owed, paid later). | *Professional fees* settles against **Bank**: a ₹2,00,000 audit fee also takes ₹2,00,000 out of Bank. |
| **Go-live** | The first day the ledger works things out (first day of a financial year). Before it, figures come from the **opening balance**. | 1 Apr 2026. |
| **Opening balance** | A journal dated the **day before go-live** holding the audited Balance Sheet. Every ledger figure starts from it. | Journal #1, 31 Mar 2026. |
| **Manual journal** | A transaction CapHive has no record of: paying a bill, a TDS deposit, an auditor's adjustment. Lines must add up. | Journal #2: management fee paid to the manager, ₹4,72,000. |
| **Maker–checker** | The person who prepares (saves) a journal can never approve it; a second person with the **Approver** role must. Only **approved** journals count in statements. | shri prepared the seeded journals → fm1 approves them; fm1 prepares a new one → shri approves it. |
| **Cash check** | Compares CapHive's Bank figure with the **bank statement balance** you upload as an account entry. A difference means something is missing or doubled. | CapHive ₹91,43,000 vs bank statement ₹91,38,000 → ₹5,000 difference. |
| **Drill-down** | Click a figure on a generated statement → a popup listing every leg behind it, totalling exactly that figure. | Click Bank → collections, distribution, fees, journal… |
| **Lock** | Freezes a statement set's figures. With a cash difference, Lock asks for a written reason. Approving a journal into a locked quarter is refused. | Lock Q1 with reason "Bank charges awaited". |
| **Transaction** | One real-world event and **all** its legs together: a collection, a distribution, a trade, one uploaded entry with its settles-against mirror, one journal. Its debits always equal its credits. | The 25 May distribution: Distributions 50,00,000 on one side; Bank 48,00,000 + TDS payable 2,00,000 on the other. |
| **Debit / Credit** | The two sides of a transaction. **Debit** = an asset or expense going up, or a liability, capital or income going down. **Credit** = the opposite. The Transactions page shows legs this way; statements and journals show the signed amount instead. | Collection: Bank **debit** 95,00,000 · Drawdown receivable **credit** 95,00,000. |
| **Other side** | For one account's leg, the accounts on the opposite side of the same transaction. | Bank's 15 Apr leg → other side *Drawdown receivable*. |
| **Day book** | The list of every transaction in date order with both sides — the **Transactions** page. | Q1 FY27: 10 transactions, debits = credits = 7,37,69,000. |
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
    P --> TX["Transactions page (day book)<br/>every transaction, both sides<br/>+ Download Excel (background)"]
```

The drill-down, the Excel **Ledger** sheet and the **Transactions** page all read the **same** list of transactions
(`FundLedgerLegs`): a figure in the popup, a row in an account's ledger and a line on the Transactions page can never
disagree.

- **Without the ledger** (as before): only the top path exists — uploaded entries → mapping rules → figures. Bank,
  receivables and payables had to be uploaded too, or the Balance Sheet didn't balance.
- **With the ledger**: the other paths fill those accounts automatically; you only upload what CapHive can't know (bills,
  income, the bank statement balance) and enter journals for payments CapHive has no record of.

For every CapHive event and the exact entries it makes — what each recipe reads, what it ignores, the gaps found in
the production data and how custom fields could add detail — see
[fund_ledger_event_mapping.md](fund_ledger_event_mapping.md).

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
    B1 --> B4["B4 Import from Excel"]
    A3 --> C1["C1 Statements preview<br/>(no run needed)"]
    C1 --> C2["C2 Allocation run<br/>for the quarter"]
    C2 --> C3["C3 Generate statements"]
    C3 --> C4["C4 Statement set page"]
    C4 --> C5["C5 Drill-down popup"]
    C4 --> C6["C6 Excel"]
    C4 --> C7["C7 Lock (asks a reason:<br/>₹5,000 cash difference)"]
    C7 --> D1["D1 Switch off / on"]
    A3 --> E1["E1 Transactions page<br/>every transaction, Dr / Cr"]
    E1 --> E2["E2 One account's ledger<br/>running balance"]
    E2 --> E3["E3 One transaction<br/>(Both sides)"]
    C5 -->|Both sides| E3
    E1 --> E4["E4 Filters"]
    E1 --> E5["E5 Download Excel<br/>(background job → alert + email)"]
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

**URL:** http://localhost:3001/funds/11 · https://dev.altconnects.com/funds/11

- **What it is for:** the fund's home page. Two ways into Financial Statements:
  - **Financials ▾ → Statements** (tab bar): the Financial Statements pages **inside** the fund page, with their own
    Statements · Mapping · Layout · Settings · Ledger tabs. Switching those tabs stays on the fund page (the address bar
    keeps `/funds/11`); anything else (opening a statement set, editing a rule) opens the full page. **Financials ▾**
    also holds **Ratios**.
  - **Actions → Account Entries → Financial Statements** (tooltip: "Balance Sheet, P&L and schedules built from this
    fund's account entries"): the full pages.
- **Try this:** **Financials ▾ → Statements**, then click **Ledger** inside it.
- **What you should see:** the tab highlights at once, a spinner shows, then the Ledger content fades in — the page
  doesn't reload or jump. The full pages are [A2](#a2-financial-statements--statements-tab) onwards.

### A2. Financial Statements — Statements tab

**URL:** http://localhost:3001/financial_statements?fund_id=11 · https://dev.altconnects.com/financial_statements?fund_id=11

- **What it is for:** generating statement sets for a period and listing the ones already made.
- **What is on it:**

| Part | What it means |
|---|---|
| **Tab bar** — Statements · Mapping · Layout · Settings · **Ledger** | The **Ledger** tab only exists because Demo Fund has `enable_fund_ledger` on. The other four tabs existed before. Clicking a tab swaps only the content below it (spinner, then fade-in); the address bar and Back button still work as for separate pages. |
| **Generate statements** card (left) | **From** / **To** dates and a **Generate statements** button. The text says what it needs: "The period's accounting allocations must have been run." A popup explains what will run before anything happens. |
| **Statement sets** table (right) | One row per generated set: **Period**, **Status** (Generating, Ready, Failed, Locked), **Checks** (summary), **Unmapped** (entries not mapped to any line — must be 0 to lock), **Built from** (the accounting run), **Locked by**, **Open**. |

- **What you should see now:** "No statements yet. Choose a period and click **Generate statements**." That's expected — see
  [C2](#c2-run-the-accounting-allocation-for-the-quarter).

### A3. Ledger tab — the home of the feature

**URL:** http://localhost:3001/fund_ledger_setting?fund_id=11 · https://dev.altconnects.com/fund_ledger_setting?fund_id=11

- **What it is for:** one page showing whether the ledger is on, whether setup is complete, which account is each
  system account, and (when switching on was refused) what to fix.
- **What is on it — top to bottom:**

**① Status card**

| Item | What it means |
|---|---|
| **Ledger** badge | Green **"On from 01/04/2026"** (your locale's date format) or grey **"Off"**. The (i) tooltip: "With the ledger on, CapHive works out the other side of every transaction (bank, money owed, money due) from its own records, so the Balance Sheet balances without uploading those figures." |
| Line under it | On: "Statements from … include the other side of every transaction and approved manual journals." Off: "Statements for this fund are built from mapped account entries only, as today." |
| **Transactions** button | Opens the Transactions page ([E1](#e1-transactions-page--every-transaction-with-both-sides)). Shown only while the ledger is on. |
| **Manual journals** button | Opens the journals list ([B1](#b1-manual-journals-list)). |
| **Switch off** / **Switch on** | See [Part D](#part-d--switching-the-ledger-off-and-on). Switch on is greyed out, with the reasons in its tooltip, while setup has gaps. |

**② Five cards** (four while the ledger is off)

| Card | What it counts | Demo value |
|---|---|---|
| **Accounts** | Statement accounts of the fund | 22 |
| **System accounts set** | System accounts that are set, out of the ones this fund **needs** (red when any is missing). Fee payable isn't needed while drawdown fees are "part of investors' capital" — it is still set, but not counted | 9 of 9 |
| **Every transaction** | Opens the Transactions page. Shows "Both sides" rather than a count: counting means working out every transaction and the holdings' values, too slow for this tab | Both sides |
| **Journals approved** | Approved journals (they count in statements) | 2 |
| **Journals waiting for approval** | Submitted, waiting for an approver | 1 |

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

Buttons per row: **Change** (⇄ — use a *different* account as this system account, → [A5](#a5-system-account-form)) / **Set**,
**Rename** (pencil — keep this account, give it a new name; opens its account form [A6](#a6-account-form--settles-against-and-tax-type)),
and, when not set, **Create account** (makes a new account with the system account's name and sets it). The **Fund's
account** column's (i): "Your own account used as this system account, with your name for it… Rename it any time: it stays
the system account."

**⑦ How CapHive fills your accounts** (bulb icon on the System accounts card's header) — a slideshow, **Previous** /
**Next** or the dots, following one fund through a quarter in your fund's own account names:

| Steps | What they show |
|---|---|
| 1 | Accounts as boxes with running totals; "What the fund owns = what it owes + what belongs to its investors" |
| 2–11 | Opening balance, a capital call, investors paying, a purchase, a sale at a profit, a distribution with tax kept back, an uploaded audit fee, a fee owed, the fee paid by a manual journal, a revaluation — each with the accounts it changes (↑/↓, amount, why), who records it (CapHive itself, your upload, or your journal), and the **Balance Sheet now** strip, **Balanced** every time |
| 12 | What CapHive fills (the ten system accounts) and what is yours |
| 13 | Your quarter step by step, and how to check (Balance check, cash check — the story's bank ends at ₹30,28,000 — drill-down, Transactions) |

**⑥ Copy from fund popup** (from the Chart of accounts row) — **Copy from** (funds of the same firm you can edit).
Copied: accounts and their types, system accounts, settles-against rules, tax types. Not copied: mapping rules, journals and
opening balance, go-live and the ledger switch.

- **Try this:** hover every (i); open **Start from template → Indian AIF** and read the popup ("Nothing you have is
  changed — accounts you already have are skipped; system accounts already set are kept"), then **cancel**.
- **What you should see:** everything green; Switch off available (the ledger is on).

### A4. Ledger settings form

**URL:** http://localhost:3001/fund_ledger_setting/edit?fund_id=11 · https://dev.altconnects.com/fund_ledger_setting/edit?fund_id=11 (from **Go-live → Edit**)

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

**URL:** http://localhost:3001/fund_ledger_system_accounts/bank/edit?fund_id=11 · https://dev.altconnects.com/fund_ledger_system_accounts/bank/edit?fund_id=11 (any system account: replace `bank` with e.g. `tds_payable`)

- **What it is for:** choosing which account is a system account.
- **Fields:** **Fund account used as the Bank** (the system account's name fills in) — only accounts of its type are listed (Bank: only Asset accounts).
  Help text repeats the system account's meaning. **No suitable account? Create "Bank" as a new account** makes one on the spot.
- **Above the field:** "Currently: **HDFC Bank A123456** · Rename it — or pick a different account below".
- **What you should see:** the current account selected. **Cancel** to leave it.

### A6. Account form — settles against and tax type

**URLs:**
- Expense: http://localhost:3001/financial_statement_accounts/38/edit?fund_id=11 · https://dev.altconnects.com/financial_statement_accounts/38/edit?fund_id=11 — *Bank and custody charges*
- Income: http://localhost:3001/financial_statement_accounts/33/edit?fund_id=11 · https://dev.altconnects.com/financial_statement_accounts/33/edit?fund_id=11 — *Interest income*
- An account that is a system account: http://localhost:3001/financial_statement_accounts/21/edit?fund_id=11 · https://dev.altconnects.com/financial_statement_accounts/21/edit?fund_id=11 — *Bank*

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

**URL:** http://localhost:3001/financial_statement_mappings?fund_id=11 · https://dev.altconnects.com/financial_statement_mappings?fund_id=11

- **What it is for:** which uploaded entries feed which account (existed before the ledger); it is also where you reach
  each account's **Edit** (A6).
- **Suggest mapping from statements** (top right, next to **Preview statements**) lives here now — it used to sit in the
  header of every Financial Statements tab. It uploads last year's statements and has the AI draft the mapping; nothing
  is saved until you approve the draft.
- **What is on it:** **Unmapped entries** (entry type, name, this period, balance, **Map**); **Statement accounts**
  (account, type, behaviour, this period, balance, **Edit**, **+ Add account**); **Mapping rules** (entry type, name,
  goes to, entries, this period, **Edit**, **+ Add rule**); **How the mapping works**.
- **Demo rules:** Audit Fees → Professional fees · Bank Charges → Bank and custody charges · GST on Mgmt Fee and
  Management Fee → Management fee (incl. GST) · Interest → Interest income · **Bank statement balance → Excluded** (it
  feeds only the cash check, never a statement line).

---

## Part B — manual journals (maker and checker)

### B1. Manual journals list

**URL:** http://localhost:3001/fund_ledger_journals?fund_id=11 · https://dev.altconnects.com/fund_ledger_journals?fund_id=11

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

**URLs:** http://localhost:3001/fund_ledger_journals/1?fund_id=11 · https://dev.altconnects.com/fund_ledger_journals/1?fund_id=11 (change the number for #2–#5)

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
| B2-1 | [#1](http://localhost:3001/fund_ledger_journals/1?fund_id=11) ([dev](https://dev.altconnects.com/fund_ledger_journals/1?fund_id=11)) Opening balance | Read the lines and the Attributes card | Bank 50,00,000 · Investments – cost 4,00,00,000 · Fair value adjustment 30,00,000 · Accrued expenses 5,00,000 · Unit capital contributed 4,50,00,000 · Accumulated P&L 25,00,000. **Prepared by** shri · **Approved by** fm1. No Edit (approved journals are never edited). | Assets 4,80,00,000 = liabilities 5,00,000 + capital 4,75,00,000: it balances. Everything starts here. |
| B2-2 | [#3](http://localhost:3001/fund_ledger_journals/3?fund_id=11) ([dev](https://dev.altconnects.com/fund_ledger_journals/3?fund_id=11)) TDS deposited (waiting) | First sign in as **shri** and open it; then as **fm1** click **Approve** → read the popup → confirm | As shri: **Approve** greyed out, "You prepared this journal, so someone else must approve it". As fm1: status **Approved**, Approved by fm1; the popup said "The journal counts in statements — From 08/07/2026; regenerate draft statements covering that date to see it". | Maker–checker on a real example. It is dated 8 Jul (Q2), so Q1 figures don't change. |
| B2-3 | [#4](http://localhost:3001/fund_ledger_journals/4?fund_id=11) ([dev](https://dev.altconnects.com/fund_ledger_journals/4?fund_id=11)) Valuation adjustment (draft) | As fm1: **Submit for approval**, then **Approve** | Draft → Waiting for approval → Approved. Re-open the [preview](#c1-statements-preview--see-the-figures-without-generating): Fair value adjustment falls from 30,00,000 to **29,00,000** (and Change in unrealised gain by the same 1,00,000). | Dated 30 Jun, so it lands in Q1. Submitting doesn't make fm1 a preparer, so fm1 may approve it (shri prepared it). |
| B2-4 | [#5](http://localhost:3001/fund_ledger_journals/5?fund_id=11) ([dev](https://dev.altconnects.com/fund_ledger_journals/5?fund_id=11)) Legal fees "paid from the wrong account" (draft) | As fm1: **Submit**, then **Reject** with a reason (5–500 characters), e.g. "Paid from the custody account — re-enter against it" | Goes back to **Draft** with a yellow **Rejected: …** banner. It never counted in statements. | Reject is for "this is wrong, fix it": the preparer (shri) sees the reason. |
| B2-5 | [#2](http://localhost:3001/fund_ledger_journals/2?fund_id=11) ([dev](https://dev.altconnects.com/fund_ledger_journals/2?fund_id=11)) Fee paid (approved) | **Reverse** → pick a date → **Create reversal** | A **new draft** journal with every line the other way round (Management fee payable +4,72,000 · Bank +4,72,000), linked "Reverses Journal #2". #2 itself never changes. | Approved journals are never edited; you undo one with a reversal, which needs its own approval. Delete the reversal draft afterwards to keep the demo intact. |
| B2-6 | any journal → Attachments | Upload a PDF **over 10 MB** | Refused: "File can be up to 10 MB". The same file on the fund's own documents is **not** refused. | The journal sets the limit as the document's owner; other owners are unchanged. |

### B3. New journal form

**URL:** http://localhost:3001/fund_ledger_journals/new?fund_id=11 · https://dev.altconnects.com/fund_ledger_journals/new?fund_id=11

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

### B4. Import journals from Excel

**How:** journals list ([B1](#b1-manual-journals-list)) → **Import from Excel** (shown to users who can create journals and
may upload files) → the standard upload page **"Upload : FundLedgerJournal"**, with a **How the journal import works**
card and a **Sample upload format** link (`/sample_uploads/fund_ledger_journals.xlsx`).

- **The sheet — one row per journal line:** **Journal Ref*** · **Date*** · **Kind*** (Payment, Adjustment, Opening
  balance) · **Description*** · **Account*** (the name as on the Mapping tab; capitals and extra spaces ignored) · **Debit**
  · **Credit** (one of the two per line).
- **How it is read:**

| Rule | What you'll see |
|---|---|
| Rows with the same Journal Ref are one journal; they must share date, kind and description | "its rows have different dates" |
| Every rule of the journal form applies (balance, at least two lines, go-live, opening balance) | "Journal J-2 not imported: Lines don't balance: difference …" |
| **Whole journal or nothing** — one wrong row keeps the whole journal out; the other journals still import | every row of the refused journal says why in the **Results** file |
| Imported journals arrive **Waiting for approval**; the uploader is their preparer | approvers tagged FundAccounting get **one** alert: "2 journals imported by … are waiting for your approval" |
| A Journal Ref already imported for the fund is refused | "This Journal Ref was already imported (journal #…)" |

- **Try this:** download the sample, change *Bank* to **HDFC Bank A123456** in its rows, upload it.
- **What you should see:** the upload page counts 6 rows; **View the imported journals** opens the list filtered to this
  upload, each journal marked **Imported · J-101** etc., status **Waiting for approval**. On a journal's page, Attributes
  shows **Imported from** (the upload) · ref. Approve them as the other user (shri), as in B2.
- **Undoing an import:** the upload's *Delete Imported Data* removes only imported journals not yet approved — an approved
  journal is final; reverse it instead.

---

## Part C — statements, drill-down, Excel and lock

### C1. Statements preview — see the figures without generating

**URL:** http://localhost:3001/financial_statement_mappings/preview?fund_id=11&period_start=2026-04-01&period_end=2026-06-30 · https://dev.altconnects.com/financial_statement_mappings/preview?fund_id=11&period_start=2026-04-01&period_end=2026-06-30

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

**URL:** http://localhost:3001/funds/11 · https://dev.altconnects.com/funds/11 → **Actions → Allocate Account Entries**

- **What it is for:** the fund's existing allocation process. Generating statements requires a completed accounting run
  covering the period.
- **Try this:** run it for **01/04/2026 – 30/06/2026**; wait until it completes (Sidekiq).
- ⚠️ It writes allocation results to your dev database, like any allocation run.

### C3. Generate statements

**URL:** http://localhost:3001/financial_statements?fund_id=11 · https://dev.altconnects.com/financial_statements?fund_id=11 → **Generate statements** card

- **Fields:** **From** 01/04/2026, **To** 30/06/2026 → **Generate statements** → read the popup → confirm.
- **What you should see:** a new row in **Statement sets** showing *Generating*; the page refreshes itself every few
  seconds until it is *Ready*. **Open** it. The page's address — `/financial_statements/<id>?fund_id=11` — gives the
  `<id>` for C4–C7.

### C4. Statement set page

**URL:** http://localhost:3001/financial_statements/&lt;id&gt;?fund_id=11 · https://dev.altconnects.com/financial_statements/&lt;id&gt;?fund_id=11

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

- **What it is for:** proving a figure — every leg behind it, totalling exactly what the statement shows — and, for each
  leg, **where the other side went**.
- **What is on it:** title "What's behind this figure"; three cards (the figure, "Lines since …", "= figure"); table
  **Date** · **What happened** · **Other side** · **Amount** · **Both sides**; footer **Total (the figure on the
  statement)**. Calls, distributions, trades and journals in *What happened* are **links** to the record. Long lists page
  at 200 lines (**← Previous** / **Next →**).
  - **Other side** (new) — the accounts on the opposite side of the same transaction (tooltip: "The accounts on the
    opposite side of the same transaction. Both sides opens the whole transaction on the Transactions page.").
  - **Both sides** (new) — opens that one transaction on the Transactions page in a new browser tab
    ([E3](#e3-one-transaction--both-sides)).
- **What you should see for Bank, Balance column** — lines labelled the way CapHive names each source:

| What happened | Other side | Amount |
|---|---|---|
| Journal #1 — Ledger demo — audited Balance Sheet… (the opening balance) | Accrued expenses, Unit capital contributed, Accumulated P&L | 50,00,000 |
| Collections — Ledger demo drawdown | Drawdown receivable | 95,00,000 |
| Distribution — Ledger demo distribution (paid (net)) | Distributions to unitholders | (48,00,000) |
| Journal #2 — Ledger demo — management fee paid to manager | Management fee payable | (4,72,000) |
| Entry: Ledger Demo · Audit Fees (Professional fees, settles here) | Professional fees | (2,00,000) |
| Entry: Ledger Demo · Bank Charges (Bank and custody charges, settles here) | Bank and custody charges | (5,000) |
| Entry: Ledger Demo · Interest (Interest income, settles here) | Interest income | 1,20,000 |
| **Total (the figure on the statement)** | | **91,43,000** |

  "(…, settles here)" marks a leg mirrored from an expense or income account. The distribution's other side is only
  *Distributions to unitholders* — TDS payable is on Bank's own side (both are credits); **Both sides** shows all three.
- Whatever the recipes can't itemise (valuations, running-total entries) is one extra line saying so, so the total
  always equals the figure.
- (Today's fix: the popup now queries only what feeds the clicked account — a recipe-only account like *Drawdown
  receivable* runs no account-entries query at all.)

### C6. Excel download

**URL:** http://localhost:3001/financial_statements/&lt;id&gt;.xlsx?fund_id=11 · https://dev.altconnects.com/financial_statements/&lt;id&gt;.xlsx?fund_id=11 (or the **Excel** button)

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

**URL:** http://localhost:3001/fund_ledger_setting?fund_id=11 · https://dev.altconnects.com/fund_ledger_setting?fund_id=11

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

## Part E — Transactions page: both sides of every transaction

The statements and the drill-down show one account at a time. This page shows each **transaction** whole — every account
it debits and every account it credits — so you can see, for example, that a distribution takes 48,00,000 out of the Bank
**and** leaves 2,00,000 owed as TDS. Read only: nothing here is typed in or stored.

```mermaid
flowchart LR
  T["Transactions page<br/>(every account)"] -->|click an account| A["One account's ledger<br/>running balance"]
  A -->|Both sides| O["One transaction"]
  D["Drill-down popup (C5)"] -->|Both sides| O
  T -->|Download Excel| J["Background job"] --> AL["Alert with a link<br/>(24 hours) + email copy"]
  A -->|Download Excel| J
```

### E1. Transactions page — every transaction with both sides

**URL (Q1 FY27):** http://localhost:3001/fund_ledger_transactions?fund_id=11&from=2026-03-31&to=2026-06-30 · https://dev.altconnects.com/fund_ledger_transactions?fund_id=11&from=2026-03-31&to=2026-06-30
(without the dates: from the day before go-live to today)

- **How to get here:** Ledger tab → **Transactions** button or the **Every transaction** card.
- **What is on it — top to bottom:**

| Part | What it means |
|---|---|
| **Download Excel** · **Manual journals** · **Ledger** buttons | Download Excel: see [E5](#e5-download-excel--built-in-the-background). |
| Blue explainer | "Every transaction has two sides: what it debits and what it credits, always for the same total…" |
| Four cards: **All transactions** · **From CapHive records** · **Uploaded entries** · **Manual journals** | Counts for the current dates, account and search (every source); click one to show only that source. *From CapHive records* = calls, collections, distributions, trades and the valuation change. |
| Filter card: **From** · **To** · **Source** · **Account** · **Search** · **Filter** | From is never earlier than the day before go-live (its (i): "…so the opening balance is the first transaction"). Source: All, CapHive records, Capital calls, Collections, Distributions, Trades, Valuations, Uploaded entries, Manual journals. Search looks in "what happened" (call, distribution, company, journal or entry name). |
| Column bar | **Date · what happened** · **Account** · **Debit** · **Credit**, each with an (i). |
| **One card per transaction** | Left: icon, date, *what happened* (a link to the call, distribution, trade or journal), a line saying where it comes from (e.g. "Mapped to Professional fees, which settles against Bank"). Right: its lines — **debits first, credits indented** — with notes like *gross*, *paid (net)*, *tax withheld*, *settles against*; then the transaction's own total "**Debits = credits**". Account names are links to [E2](#e2-one-accounts-ledger). |
| **Totals card** | "*N* transactions" + **Balanced** (or **Differ by …** in red), and the debit and credit totals of every filtered transaction, not just this page. |
| Pager | 50 transactions a page. |

- **What you should see for Q1 FY27** — 10 transactions; cards **10 · 3 · 5 · 2**:

| Date | What happened | Debit | Credit |
|---|---|---|---|
| 31/03/2026 | Journal #1 — opening balance | Bank 50,00,000 · Investments – cost 4,00,00,000 · Fair value adjustment 30,00,000 | Accrued expenses 5,00,000 · Unit capital contributed 4,50,00,000 · Accumulated P&L 25,00,000 |
| 01/04/2026 | Capital call — Ledger demo drawdown | Drawdown receivable 1,00,00,000 | Unit capital contributed 1,00,00,000 |
| 15/04/2026 | Collections — Ledger demo drawdown | Bank 95,00,000 | Drawdown receivable 95,00,000 |
| 25/05/2026 | Distribution — Ledger demo distribution | Distributions to unitholders 50,00,000 (gross) | Bank 48,00,000 (paid (net)) · TDS payable 2,00,000 (tax withheld) |
| 10/06/2026 | Journal #2 — management fee paid to manager | Management fee payable 4,72,000 | Bank 4,72,000 |
| 30/06/2026 | Entry: Ledger Demo · Audit Fees | Professional fees 2,00,000 | Bank 2,00,000 (settles against) |
| 30/06/2026 | Entry: Ledger Demo · Bank Charges | Bank and custody charges 5,000 | Bank 5,000 (settles against) |
| 30/06/2026 | Entry: Ledger Demo · GST on Mgmt Fee | Management fee (incl. GST) 72,000 | Management fee payable 72,000 (settles against) |
| 30/06/2026 | Entry: Ledger Demo · Interest | Bank 1,20,000 (settles against) | Interest income 1,20,000 |
| 30/06/2026 | Entry: Ledger Demo · Management Fee | Management fee (incl. GST) 4,00,000 | Management fee payable 4,00,000 (settles against) |
| | **Totals card** | **7,37,69,000** | **7,37,69,000** — Balanced |

  The bank statement balance entry isn't listed: its rule is **Excluded** (it feeds only the cash check). Journals #3–#5
  aren't either: only approved journals count.

- **Try this:** open it **without dates** (http://localhost:3001/fund_ledger_transactions?fund_id=11 · https://dev.altconnects.com/fund_ledger_transactions?fund_id=11).
- **What you should see:** **19** transactions to today — the ten above plus four capital calls in October (Call with
  Workflow 18,87,71,692.55; Call updates RT 1, 2 and 3, 3,77,54,338.51 each — no payments yet, so only Drawdown receivable
  / Unit capital), four purchases of AX on 01/10/2026 (Investments – cost / Bank), and **Valuation change since
  31/03/2026**: Fair value adjustment / Change in unrealised gain **7,549.50**, one line on the last date (valuations
  aren't itemised one by one). Cards **19 · 12 · 5 · 2**; totals 37,60,36,757.58 both sides.

### E2. One account's ledger

**URL:** http://localhost:3001/fund_ledger_transactions?fund_id=11&from=2026-03-31&to=2026-06-30&account_id=21 · https://dev.altconnects.com/fund_ledger_transactions?fund_id=11&from=2026-03-31&to=2026-06-30&account_id=21 (Bank)

- **How to get here:** click an account name in any card on E1, or pick it in **Account**.
- **What is on it:** four cards — **Balance before** *From* · **Debits** · **Credits** · *Account* **at** *To*; a table
  **Date** · **What happened** · **Other side** · **Debit** · **Credit** · **Balance** · **Both sides**; a totals row; an
  **All accounts** button to go back.
- **What you should see for Bank, Q1** — 7 rows; the running balance ends on the Balance Sheet figure:

| Date | What happened | Other side | Debit | Credit | Balance |
|---|---|---|---|---|---|
| 31/03/2026 | Journal #1 — opening balance | Accrued expenses, Unit capital contributed, Accumulated P&L | 50,00,000 | | 50,00,000 |
| 15/04/2026 | Collections — Ledger demo drawdown | Drawdown receivable | 95,00,000 | | 1,45,00,000 |
| 25/05/2026 | Distribution — Ledger demo distribution | Distributions to unitholders | | 48,00,000 | 97,00,000 |
| 10/06/2026 | Journal #2 — management fee paid | Management fee payable | | 4,72,000 | 92,28,000 |
| 30/06/2026 | Entry: Audit Fees | Professional fees | | 2,00,000 | 90,28,000 |
| 30/06/2026 | Entry: Bank Charges | Bank and custody charges | | 5,000 | 90,23,000 |
| 30/06/2026 | Entry: Interest | Interest income | 1,20,000 | | **91,43,000** |

- **Try this:** keep Bank and set **Source = Collections**.
- **What you should see:** one row (15/04) still showing **1,45,00,000** — the Bank balance *after that transaction*, not a
  balance of collections alone — and the closing card still **91,43,000**. A Source or Search filter only hides rows.

### E3. One transaction — Both sides

**URL:** http://localhost:3001/fund_ledger_transactions?fund_id=11&txn=distribution:555:2026-05-25&from=2026-05-25&to=2026-05-25 · https://dev.altconnects.com/fund_ledger_transactions?fund_id=11&txn=distribution:555:2026-05-25&from=2026-05-25&to=2026-05-25

- **How to get here:** **Both sides** on any E2 row, or on a drill-down line ([C5](#c5-drill-down-popup)).
- **What you should see:** a grey bar "Showing one transaction." with **Show all transactions**, and the one card:
  Distributions to unitholders **debit** 50,00,000 · Bank **credit** 48,00,000 (paid (net)) · TDS payable **credit**
  2,00,000 (tax withheld) — Debits = credits 50,00,000.

### E4. Filters — try these

| # | Do this | What you should see | Why |
|---|---|---|---|
| E4-1 | Q1 dates, **Source = Distributions** | 1 transaction; the cards still say 10 · 3 · 5 · 2 | Cards count every source, so you can see what the filter hides |
| E4-2 | Q1 dates, **Search** "fee" | 4 transactions: journal #2 (management fee paid) and the Audit Fees, GST on Mgmt Fee and Management Fee entries | Search reads "what happened", ignoring case |
| E4-3 | **From** 01/01/2025 | From becomes 31/03/2026 | Nothing counts before the opening balance |
| E4-4 | Click the **Uploaded entries** card | Only the five 30 Jun entries | A card is a one-click Source filter |

### E5. Download Excel — built in the background

**How:** **Download Excel** at the top of E1 (or of E2 for one account). It downloads **exactly what the page shows** —
the same dates, source, account, search or single transaction — **every page**, not just the 50 on screen.

- **What happens, step by step:**
  1. A green message: "Your Excel download is being prepared. You'll get a link here when it's ready, and a copy by
     email." The page stays usable — the file is built by a **background job**, so a big fund's download never holds up
     the web server for other users.
  2. The job checks your access **again** when it runs (if you lost access to the fund in between, you get an error alert
     instead of a file).
  3. When it's done: an alert "Your download is ready! **Download Transactions**" (the link works for 24 hours), and the
     same file by email. A copy is kept in the firm's **tmp** documents folder (owner tag *Generated*).
- **What the file holds:**

| Downloaded from | Sheet | Rows |
|---|---|---|
| E1 (every account) | **Transactions** | Title "Fund 1 — Transactions", the dates and currency (and filters, if any); columns **Date · What happened · Source · Account · Debit · Credit · Note**; one row per line, a blank row between transactions; a bold **Total** row: "10 transactions", 7,37,69,000 = 7,37,69,000 for Q1 |
| E2 (one account) | **Account ledger** | Title "Fund 1 — Bank ledger"; columns **Date · What happened · Source · Other side · Debit · Credit · Balance**; first row "Balance before 31/03/2026" 0; one row per transaction with its running balance; last row "Bank at 30/06/2026 (7 transactions)" **91,43,000** |

  Amounts are numbers (sum them in Excel); dates are real dates in your locale's format.
- **Try this:** E1 with Q1 dates → **Download Excel**; then E2 (Bank) → **Download Excel**.
- **If nothing arrives:** Sidekiq isn't running (see [If something doesn't match](#if-something-doesnt-match)).

---

## Part F — how each event is recorded, Other Fees and splits

> Added 2026-11-12 (business-rules.md section 7, H30–H35, E79–E85, X28). The full event-by-event mapping, the gaps it
> fixes and the production-data review: [fund_ledger_event_mapping.md](fund_ledger_event_mapping.md).

```mermaid
flowchart LR
  T[Ledger tab] --> EV[How each event is recorded<br/>events · lines in your names]
  EV --> AS[Add split under a line]
  AS --> F[Split form<br/>fee / number field / choice field → account]
  F --> EV
  EV --> P[Preview / statements<br/>figures move · warnings]
  P --> L[Lock asks a reason<br/>with a ledger warning]
```

| # | Where | Do | You should see | Why it matters |
|---|---|---|---|---|
| F1 | [Ledger tab](http://localhost:3001/fund_ledger_setting?fund_id=11#fl_events) ([dev](https://dev.altconnects.com/fund_ledger_setting?fund_id=11#fl_events)) → **How each event is recorded** | Read the card; hover the ⓘ icons | 8 events (Capital call … Manual journal) with their lines in Fund 1's own account names; **Add split** under 6 lines; *Not recorded by the ledger*: stock conversion, portfolio income, commitment changes, Display Only fees | The in-app copy of the event mapping — what CapHive writes for each event |
| F2 | Same tab → **System accounts** → **Other fees collected** | Look at the row | **Not set** (red): Fund 1 has 9 remittances since go-live with Other Fees (₹5,62,294.71) | E79 / E81: fees on top of a call are owed and collected; the ledger needs an account to hold them. Until it is set, the Balance check fails by those fees — click **Create account** to fix it |
| F3 | F1 → **Add split** under *Distribution — Other deductions* | Read the right-hand cards | Help card with the carry example in the fund's currency; **Your custom fields on these records** lists the firm's fields with their names | How a split works before you make one |
| F4 | F3 form | Choose *A fee, by name*, type a fee name, pick an account (e.g. Payables), **Save** | Back on the Ledger tab; the split listed under its line with ✎ and 🗑 | H35 |
| F5 | [Statements preview](http://localhost:3001/financial_statement_mappings/preview?fund_id=11&period_start=2026-04-01&period_end=2026-06-30) ([dev](https://dev.altconnects.com/financial_statement_mappings/preview?fund_id=11&period_start=2026-04-01&period_end=2026-06-30)) | Checks panel → **How checks work** | A *Ledger warnings* section explaining Distribution deductions, Negative distribution deductions, Splits that didn't fit, Portfolio income | Where the user learns what each warning means |
| F6 | F4's split → 🗑 | Confirm | The split is gone; the amount goes back to its line on the next regenerate | Undo is one click |

---

## Part G — across periods: continuity, support as locked, trial balance, Debit / Credit

> Added 2026-11-12 from the CFO review ([fund_ledger_cfo_review.md](fund_ledger_cfo_review.md) A1, A3, C1, C2, D1;
> business-rules.md section 8).

| # | Where | Do | You should see | Why it matters |
|---|---|---|---|---|
| G1 | [New journal](http://localhost:3001/fund_ledger_journals/new?fund_id=11) ([dev](https://dev.altconnects.com/fund_ledger_journals/new?fund_id=11)) | Pick an account; type 1000 in **Debit** on one line and **Credit** on another | Under each account: "debit → goes up · credit → goes down" (or the reverse); the line turns green "Balanced: debits 1,000.00 = credits 1,000.00"; right-hand card **Debit or credit?** | One convention on every screen (H37) |
| G2 | [A journal page](http://localhost:3001/fund_ledger_journals/1?fund_id=11) ([dev](https://dev.altconnects.com/fund_ledger_journals/1?fund_id=11)) | Read the lines | **Debit** and **Credit** columns with their totals and **Balanced** | Same as G1 |
| G3 | A generated Q1 statement set → **Excel** | Open the **Trial balance** sheet | One row per account: Opening Dr / Cr, Debits, Credits, Closing Dr / Cr, Not itemised; totals equal | The auditor's first request (H36) |
| G4 | Lock that set (with a reason if asked) | Refresh after a minute | **Ledger support as locked** button; its Excel has the Transactions sheet and the reason under Checks | The support of a locked figure never moves (E89) |
| G5 | Generate the next quarter | Read the Checks | **Continuity** passed — or failed naming each account, if anything in the locked quarter changed | The books roll from one closed period to the next (E86, E87) |

---

## All URLs on one page

| # | URL | Screen |
|---|---|---|
| A1 | http://localhost:3001/funds/11 · https://dev.altconnects.com/funds/11 | Fund page (Actions → Account Entries → Financial Statements) |
| A2 | http://localhost:3001/financial_statements?fund_id=11 · https://dev.altconnects.com/financial_statements?fund_id=11 | Statements tab: generate + list |
| A3 | http://localhost:3001/fund_ledger_setting?fund_id=11 · https://dev.altconnects.com/fund_ledger_setting?fund_id=11 | **Ledger tab** |
| A4 | http://localhost:3001/fund_ledger_setting/edit?fund_id=11 · https://dev.altconnects.com/fund_ledger_setting/edit?fund_id=11 | Ledger settings |
| A5 | http://localhost:3001/fund_ledger_system_accounts/bank/edit?fund_id=11 · https://dev.altconnects.com/fund_ledger_system_accounts/bank/edit?fund_id=11 | System account form (replace `bank`) |
| A6 | http://localhost:3001/financial_statement_accounts/38/edit?fund_id=11 · https://dev.altconnects.com/financial_statement_accounts/38/edit?fund_id=11 | Account form (38 expense · 33 income · 21 Bank) |
| A7 | http://localhost:3001/financial_statement_mappings?fund_id=11 · https://dev.altconnects.com/financial_statement_mappings?fund_id=11 | Mapping tab |
| B1 | http://localhost:3001/fund_ledger_journals?fund_id=11 · https://dev.altconnects.com/fund_ledger_journals?fund_id=11 | Journals list |
| B2 | http://localhost:3001/fund_ledger_journals/1?fund_id=11 · https://dev.altconnects.com/fund_ledger_journals/1?fund_id=11 | Journal page (1–5) |
| B3 | http://localhost:3001/fund_ledger_journals/new?fund_id=11 · https://dev.altconnects.com/fund_ledger_journals/new?fund_id=11 | New journal |
| B4 | http://localhost:3001/import_uploads/new?import_upload%5Bowner_id%5D=11&import_upload%5Bowner_type%5D=Fund&import_upload%5Bimport_type%5D=FundLedgerJournal&sample_upload=FUND_LEDGER_JOURNAL_SAMPLE · https://dev.altconnects.com/import_uploads/new?import_upload%5Bowner_id%5D=11&import_upload%5Bowner_type%5D=Fund&import_upload%5Bimport_type%5D=FundLedgerJournal&sample_upload=FUND_LEDGER_JOURNAL_SAMPLE | Import journals from Excel |
| C1 | http://localhost:3001/financial_statement_mappings/preview?fund_id=11&period_start=2026-04-01&period_end=2026-06-30 · https://dev.altconnects.com/financial_statement_mappings/preview?fund_id=11&period_start=2026-04-01&period_end=2026-06-30 | Statements preview, Q1 FY27 |
| C2 | http://localhost:3001/funds/11 · https://dev.altconnects.com/funds/11 → Actions → Allocate Account Entries | Accounting run for 01/04–30/06/2026 |
| C4 | http://localhost:3001/financial_statements/&lt;id&gt;?fund_id=11 · https://dev.altconnects.com/financial_statements/&lt;id&gt;?fund_id=11 | Statement set (id after generating) |
| C6 | http://localhost:3001/financial_statements/&lt;id&gt;.xlsx?fund_id=11 · https://dev.altconnects.com/financial_statements/&lt;id&gt;.xlsx?fund_id=11 | Excel |
| E1 | http://localhost:3001/fund_ledger_transactions?fund_id=11&from=2026-03-31&to=2026-06-30 · https://dev.altconnects.com/fund_ledger_transactions?fund_id=11&from=2026-03-31&to=2026-06-30 | **Transactions page**, Q1 FY27 (drop the dates for go-live → today) |
| E2 | http://localhost:3001/fund_ledger_transactions?fund_id=11&from=2026-03-31&to=2026-06-30&account_id=21 · https://dev.altconnects.com/fund_ledger_transactions?fund_id=11&from=2026-03-31&to=2026-06-30&account_id=21 | One account's ledger (21 Bank · 22 Drawdown receivable · 29 TDS payable · 33 Interest income) |
| E3 | http://localhost:3001/fund_ledger_transactions?fund_id=11&txn=distribution:555:2026-05-25&from=2026-05-25&to=2026-05-25 · https://dev.altconnects.com/fund_ledger_transactions?fund_id=11&txn=distribution:555:2026-05-25&from=2026-05-25&to=2026-05-25 | One transaction (the distribution) |
| E5 | E1 or E2 → **Download Excel** | Background job → alert link + email |
| F1 | http://localhost:3001/fund_ledger_setting?fund_id=11#fl_events · https://dev.altconnects.com/fund_ledger_setting?fund_id=11#fl_events | **How each event is recorded** (Ledger tab) |
| F3 | http://localhost:3001/fund_ledger_splits/new?fund_id=11&part=distribution_deductions · https://dev.altconnects.com/fund_ledger_splits/new?fund_id=11&part=distribution_deductions | New split (change `part`: call_other_fees, distribution_gross, distribution_tax, purchase_bank, sale_bank) |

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
| No **Transactions** button on the Ledger tab | The ledger is off for the fund | Switch it on ([D1](#d1-switch-off-then-on-again)); the page itself says "The ledger is off for this fund". |
| **Download Excel**: message shown but no link ever arrives | Sidekiq isn't running (the file is built by a background job, queue `low`) | Start Sidekiq; click again. An error alert ("Error generating the Transactions download: …") means the job ran and failed. |
| Transactions page shows **19**, not 10 | Opened without dates — it runs to today and includes the October calls, the AX purchases and the valuation change | Use the E1 link with `from` / `to`. |
| A card says **One side only** | An uploaded entry's account has no settles-against account, so CapHive writes no other side | Set one on the account form ([A6](#a6-account-form--settles-against-and-tax-type)) — or it's a balance-sheet entry whose other side is another upload. |

**More reading:** `openspec/changes/fund-ledger-derived/mocks/day_book.html` (the approved Transactions page mock) ·
`docs/user_guides/fund_ledger_user_guide.md` (user guide and FAQ) ·
`openspec/changes/fund-ledger-derived/proposal.md` → *Workflow Journey* (the Alpha AIF worked example) ·
`openspec/changes/fund-ledger-derived/business-rules.md` (every H/E/X rule).
