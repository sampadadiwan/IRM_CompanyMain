# Fund Ledger User Guide

The fund ledger is an optional add-on to Financial Statements. When it is on, CapHive works out the other side of every transaction it already records — cash in the bank, money investors owe, fees owed to the manager, tax withheld — so a fund's Balance Sheet balances without uploading those figures by hand. Things CapHive has no record of (the opening balance, paying a bill, depositing TDS) are entered as journal vouchers (journal entries on US sites) that a second person approves.

> **Where to find it:** Sidebar → [**Funds → Funds**](/funds) → open the fund → **Financials ▾ → Statements** (or **Actions → Account Entries → Financial Statements**). With the ledger on, the tabs are **Close the period** · **Statements** · **Journal vouchers** · **Accounts**, with **⚙ Setup** at the top right; with it off, **Statements** · **Accounts** and **⚙ Setup**. **Accounts** has four pills: **Accounts**, **Mapping rules**, **How CapHive records events** and **All transactions** (the Day book). Clicking an account opens its page: **Ledger**, **How it's filled**, **Settings**. Switching the ledger on and its setup are under **⚙ Setup**. The ledger appears only when CapHive support has switched on **Fund ledger** for your firm. Viewing needs read access to the fund; changing settings, system accounts and journals needs update access; approving journals also needs the **Approver** role.

> **Concepts, with examples and screens:** [Financial statements, mapping and the fund ledger — the concepts, one at a time](/guides/fund_ledger_concepts/index.html?v=20261113) (a slide deck: why each concept is needed, how it's set up and used, what it results in, and how it links to the others).

> **For operations teams, step by step:** [The Fund Ledger, step by step](/guides/fund_ledger_ops_guide/index.html?v=20261129) (what each step is, why it exists, what you get and what goes wrong without it, with one fund's quarter worked through to a balancing, locked statement).

---

## Table of Contents

1. [What this is for](#what-this-is-for)
2. [The idea in plain words](#the-idea-in-plain-words)
3. [The screens: one tab per job](#the-screens-one-tab-per-job)
4. [Key terms](#key-terms)
5. [Terms in India and the US](#terms-in-india-and-the-us)
6. [Before you start](#before-you-start)
7. [Setting up a fund (once)](#setting-up-a-fund-once)
8. [Switching the ledger on](#switching-the-ledger-on)
9. [Journal vouchers (manual journals)](#journal-vouchers-manual-journals)
10. [How the figures are worked out](#how-the-figures-are-worked-out)
11. [Accounts: what fills each account](#accounts-what-fills-each-account)
12. [Close the period](#close-the-period)
13. [Bank reconciliation and locking](#bank-reconciliation-and-locking)
14. [Adjustments (splits): more detail than the fixed rules](#adjustments-splits-more-detail-than-the-fixed-rules)
15. [One account's ledger, the trace and income by tax type](#one-accounts-ledger-the-trace-and-income-by-tax-type)
16. [All transactions (the Day book)](#all-transactions-the-day-book)
17. [Importing journals from Excel](#importing-journals-from-excel)
18. [The Setup page and switching the ledger off](#the-setup-page-and-switching-the-ledger-off)
19. [Worked example: Alpha AIF I goes live](#worked-example-alpha-aif-i-goes-live)
20. [Who can do what](#who-can-do-what)
21. [Notifications](#notifications)
22. [Frequently Asked Questions](#frequently-asked-questions)
23. [Related Guides](#related-guides)

---

## What this is for

- Funds usually upload only one side of each transaction: the expense or the income. The Balance Sheet then can't balance, because nothing records that the money left (or reached) the bank.
- With the ledger on, every uploaded expense and income gets its other side from a one-time rule, and calls, collections, distributions, purchases, sales and valuations get both sides from fixed recipes.
- Funds that don't switch it on are not affected: their statements work exactly as before.

## The idea in plain words

Every transaction changes two things so that **assets = liabilities + capital** stays true:

| What happened | Side one | Side two |
|---|---|---|
| Investor pays ₹95L against a call | Bank +95 | Drawdown receivable −95 |
| Audit fee of ₹2L paid | Professional fees +2 | Bank −2 |
| Manager bills ₹4.72L, unpaid | Management fee +4.72 | Fee payable +4.72 |

The ledger never stores these sides: it works them out every time statements are generated, from the records as they are now. Locking a statement freezes the figures, as it always has.

Every figure comes from one of four places, and the screens show which with the same icon everywhere:

```mermaid
flowchart LR
  R["CapHive records<br/>calls, payments, distributions,<br/>trades, valuations"] --> L["Lines<br/>worked out each time"]
  U["Uploads<br/>bills, interest<br/>(mapping rule + other side)"] --> L
  J["Journal vouchers<br/>typed or imported, approved"] --> L
  A["Adjustments (splits)<br/>part of a line moved"] --> L
  L --> S["Statements, each account's ledger,<br/>All transactions"]
```

## The screens: one tab per job

The Financial Statements pages are organised by the job you are doing:

```mermaid
flowchart LR
  subgraph TABS["Tabs (ledger on)"]
    C["Close the period<br/>this period's close, step by step"]
    S["Statements<br/>generate, read, lock, download"]
    J["Journal vouchers<br/>what CapHive has no record of"]
    A["Accounts<br/>where each figure comes from"]
  end
  A --> A1["Accounts"]
  A --> A2["Mapping rules<br/>uploaded entries → accounts"]
  A --> A3["How CapHive records events<br/>(posting rules)"]
  A --> A4["All transactions<br/>(Day book)"]
  G["⚙ Setup<br/>switch on/off, setup questions,<br/>system accounts, layouts, settings, Xero"]
```

| Tab or button | What it's for | Shown when |
|---|---|---|
| **Close the period** | The close of the newest statements since the ledger start date: six steps, each saying what to do | The ledger is on |
| **Statements** | Generate a period, read the statements, lock, Excel and PDF | Always |
| **Journal vouchers** | Journals typed or imported, opening on your own work; the badge counts those waiting for approval | The ledger is on, or a journal exists (the opening balance while setting up) |
| **Accounts** | Every account with what fills it; the pills hold the mapping rules, the posting rules and every transaction | Always |
| **⚙ Setup** | Everything set up once: the ledger's status and setup questions, system accounts, Layouts, Statement settings, Ledger settings, Balance as per bank, Xero | Always (the ledger part only with the Fund ledger feature) |

Old links to the ledger's Overview and to the old setup steps open the page that now holds them.

## Key terms

| Term | Meaning |
|---|---|
| **Ledger mode** | A fund either builds statements from mapped entries only (off) or adds the ledger from a start date (on) |
| **Ledger start date** | The first day of a financial year from which the ledger counts; shown as **Books beginning from** in setup (accountants also say conversion date). Everything before it comes from the opening balance |
| **System account** | Which of the fund's own accounts does one of eleven fixed jobs: Bank, Drawdown receivable, Contributions, TDS payable and so on. CapHive fills these accounts itself. You choose which account does each job and what it is called. Not to be confused with a user's role (Approver, Company admin) |
| **Your accounts** | Every other statement account — expenses, income, payables, extra capital lines — filled only by your uploads, journal vouchers and adjustments |
| **Mapping rule** | Sends uploaded entries of an entry type (and optionally an exact name) to an account, or excludes them: **Mapping rules · uploaded entries → accounts** |
| **Other side** (offset account) | For an income or expense account: where the other side of its uploaded entries goes — the bank (paid straight away) or a payable (owed). A setting on the account, not a second mapping rule |
| **How CapHive records events** (posting rules) | The fixed recipes for what CapHive writes for each event (call, collection, distribution, trade, valuation), shown in your account names |
| **Adjustment** (split) | Your rule that moves part of one line CapHive records (for example the carry kept back from a distribution) to an account you pick. The line gives up exactly what the adjustment takes, so the transaction still balances |
| **Counted twice** (conflict) | A mapping rule that sends uploaded entries to an account the ledger now fills itself |
| **Transaction** | One event with all its lines. Its debits always equal its credits |
| **Debit / Credit** | The two sides of a transaction. A debit is an asset or expense going up, or a liability, capital or income going down; a credit is the opposite |
| **Journal voucher (JV)** | Lines typed in for something CapHive has no record of. They must balance and need a second person's approval. Each has a voucher type: **Payment**, **Receipt**, **Journal**, **Contra** (between two of the fund's bank accounts), **Opening balance** or **Reversal** |
| **Narration** | A journal voucher's description |
| **All transactions** (Day book) | Every transaction the ledger counts, with its debits and credits |
| **Bank reconciliation** | CapHive's Bank figure compared with your uploaded bank statement balance (**Balance as per bank**) |
| **Single-sided entry** | An uploaded entry whose account has no other side, so CapHive writes none |
| **Opening balance** | The journal holding the fund's Balance Sheet on the day before the ledger start date |

## Terms in India and the US

CapHive runs separate sites for India and the US. The ledger uses each market's accounting words, chosen by the site, not by your browser or your firm. Your fund's own account names are never changed.

| What it is | India site | US site |
|---|---|---|
| Page of every transaction with both sides | **Day book** | **Journal report** |
| One account's lines with a running balance | **Account ledger** | **Account transactions** |
| A manual journal | **Journal voucher** (**JV #12**) | **Journal entry** (**JE #12**) |
| A journal's description | **Narration** | **Description** |
| Voucher type for money moved between bank accounts | **Contra** | **Transfer** |
| The bank system account | **Bank** | **Cash** |
| Money investors owe on calls | **Drawdown receivable** | **Capital contributions receivable** |
| Holdings' value above cost | **Fair value adjustment** | **Unrealized appreciation on investments** |
| Profit on sales / change in paper profit | **Realised gain** / **Change in unrealised gain** | **Net realized gain** / **Net change in unrealized appreciation** |
| Tax withheld from distributions | **TDS payable** | **Withholding tax payable** |
| Bank figure against the bank statement | **Bank reconciliation** | **Cash reconciliation** |
| The Excel filed at lock | **Audit support as locked** | **Close package as locked** |
| Account groups on **Accounts** | Tally's: Bank Accounts, Current Assets, Investments, Current Liabilities, Duties & Taxes, Capital Account, Indirect Incomes, Indirect Expenses | Cash and bank, Current assets, Investments, Liabilities, Taxes payable, Equity, Revenue, Expenses |
| Balances on Accounts and in ledgers | With **Dr** / **Cr** (₹2,30,71,000 Dr) | Signed (+ / −) |
| Tax types | **STCG**, **LTCG**, Business income | **Short-term capital gain**, **Long-term capital gain**, Ordinary business income |

The setup questions' labels (**Books beginning from**, **Opening balances**, **Balance as per bank**) use the India words on both sites for now. This guide uses the India words; read the US word from the table.

## Before you start

- Financial Statements is set up for the fund (accounts, mapping, layout).
- You have the fund's audited Balance Sheet for the day before the ledger start date.
- A second person with the **Approver** role and edit access to the fund, to approve journals.
- Optional: you upload the bank statement balance each period as an account entry (for example "Cash In Hand"), so it can be compared with CapHive's bank figure.

## Setting up a fund (once)

Open **⚙ Setup** and click **Start setup** (or **Continue setup**). Setup asks four questions on one page: the open one shows in full, each other one is one line with a tick, a short summary and **Change** (or its number and **Open**). Each question saves when you click its main button, so leaving loses nothing. Once the ledger is on, **Review setup answers** on Setup opens the same page.

```mermaid
flowchart LR
  A["1 Which accounts?"] --> B["2 Your bank, and is each bill<br/>paid or owed?"] --> C["3 Books beginning from,<br/>and opening balances"] --> D["4 Anything counted twice?<br/>then Switch on"]
```

1. **Which accounts?** — **Use this template** (Indian AIF, or VC / PE US GAAP), **Copy** another fund of your firm you can edit, or keep the accounts you have. Accounts the fund already has are skipped, system accounts already set are kept, and journals are never copied.
2. **Your bank, and is each bill paid or owed?** — one save covering the account that does the **Bank** job (with **Rename**, for example "HDFC Current A/c 0123"), the other system accounts the fund needs (folded under "other accounts CapHive fills"; **Change any**), and for each income and expense account its **Other side**: paid from the bank, or owed in a payable you pick. **All paid from the bank** sets every row to the bank.
3. **Books beginning from, and opening balances** — the ledger start date (the first day of a financial year; it can't change while the ledger is on), how fees called with capital are treated, **Balance as per bank** (which uploaded entry holds the bank statement balance, optional), and the audited Balance Sheet on the day before the start date, laid out as what the fund owns beside what it owes and investors' capital, with a line that turns green when they balance. **Save draft** keeps it; **Send for approval** sends it to approvers tagged Fund accounting. While it waits, **Remind approvers** tells them again.
4. **Anything counted twice?** — each old mapping rule that would count a figure twice, as a card with **Use it as the balance as per bank** (for an uploaded bank balance) or **Stop counting it**; then what else Switch on still needs, each with **Fix**; then **Switch on**.

## Switching the ledger on

Click **Switch on** on setup question 4, or on the **⚙ Setup** page. It stays disabled until nothing is missing; the list under it names each thing left — the ledger start date, a system account, an account with no other side, the approved opening balance, something counted twice, or statements locked after the start date — each with a **Fix** link. Clicking it opens a popup saying what will happen: statements from the start date include the other side of every transaction, earlier and locked statements are not touched, and Fund accounting is told. Once on, regenerate any draft statements to see the derived figures, and the **Close the period** tab appears.

## Journal vouchers (manual journals)

The **Journal vouchers** tab lists the fund's journals. It opens on your own work: approvers on **Needs my approval** (waiting journals someone else prepared), everyone else on **My drafts** (your drafts and rejected journals). The other views are **Waiting for approval**, **Approved** and **All**, each with its count; search, type, status and upload filters open **All**. Each row shows its voucher type, the narration with each account and which way it moves, the amount, the state and its buttons.

- **New journal voucher** starts with **What happened?**, each choice with its voucher type: **Paid the manager**, **Deposited TDS**, **Paid carry**, **Paid other fees onward**, **Paid a bill** (Payment); **Received a dividend** (Receipt); **Moved money** between two of the fund's bank accounts (Contra); **A bill is owed**, **Correct a mistake**, **Something else** (Journal). A choice fills the accounts it can find in the fund's own names and the narration; type the amount. **Type the lines myself** goes straight to the lines.
- **Lines:** put each amount in **Debit** or **Credit**: a debit raises an asset or expense and lowers a liability, capital or income; a credit does the opposite. Below the lines, the effect shows each account's debit, credit and balance before → after, and a line saying whether debits equal credits. **Save draft** or **Save and send for approval**.
- **Approve** / **Reject**: only someone with the Approver role who did not create or edit the journal. Approve opens a popup saying it counts in the period's figures, can't be edited afterwards, and the preparer is told. Rejecting needs a reason and returns it to its preparer's drafts.
- **Reverse** (or **Correct a mistake**): an approved journal is never edited. Reverse creates a new draft with every line the other way round, which also needs approval.
- **Attachments**: add the invoice, challan or auditor's letter on the journal's page.
- **Import from Excel**: many journals at once — see [Importing journals from Excel](#importing-journals-from-excel).

Only approved journals count in statements. A journal dated inside a locked statement's period can't be approved until that statement is unlocked. Journals entered before voucher types existed as "Adjustment" show as Journal.

## How the figures are worked out

When statements are generated for a period on or after the ledger start date, CapHive adds to the mapped entries:

| Record | Other side |
|---|---|
| Expense or income entry | Its account's other side (Bank, or a payable) |
| Capital call (due date) | Drawdown receivable up by the call and any **Other Fees** charged with it, Contributions up by the call, **Other fees collected** up by the Other Fees |
| Collection (payment date) | Bank up, Drawdown receivable down |
| Distribution payment (completed, payment date; approving a distribution records nothing) | Distributions down by the gross amount, Bank down by the net paid, TDS payable up by the tax withheld, Contributions up by any amount reinvested, Fee payable up by any other deductions (Expense fees) |
| Purchase | Investments at cost up, Bank down |
| Sale | Bank up by the proceeds, Investments at cost down by the cost sold, Realised gain for the difference |
| Valuation | Fair value adjustment and Change in unrealised gain move together |
| Approved journal voucher | As typed |
| Stock conversion | Nothing: the converted shares carry the cost already paid for the original ones |
| Dividends or interest from portfolio companies | Nothing: upload them as account entries or enter a journal (Close the period reminds you) |
| Interest and fees on the fund's [loans](managing_loans_user_guide) | A draft journal for each receipt, and one journal at each loan period close |

**Accounts → How CapHive records events** shows the same table for your fund, in its own account names: one card per event (the distribution one is **Distribution paid**, recorded when each payment is completed), marked **Fixed**, with the fund's last real event of that kind and **See all** (its transactions). These are not mapping rules: mapping rules only place uploaded entries, and while the ledger is on a note at the top of **Accounts** says so, with a button to this page.

Entries and records dated before the ledger start date don't count; the opening balance stands in for them. A period that starts before the ledger start date and ends after it can't be generated: generate up to the day before, or from the start date.

## Accounts: what fills each account

**Accounts → Accounts** lists every account the way the statements group it, for every fund.

- **Toolbar:** the dates the figures are for, **Suggest mapping from statements**, **Preview statements**, and the checks for those dates in one line with **Show the checks**.
- **Needs you:** one line, green when nothing is left; otherwise uploaded rows with no mapping rule (open **For review**), income or expense accounts with no other side (**Set**), and rules counted twice (**Use it to check the bank** / **Stop counting it**).
- **Columns:** account (with the system job it does, for example **Bank**), type, behaviour, and with the ledger on **Filled by** (an icon per source; hover for exactly what) and **Other side** on income and expense accounts; this period and the balance (with Dr / Cr on the India site); **Ledger**, **Edit** and **Delete**.
- **Mapping rules** pill: **For review** (uploaded rows no rule takes, each with **Map** and **Exclude**; statements can't be locked while any are left), **Placed** (the rules, with where each goes, its other side and how it works) and **Excluded** (rows kept off on purpose, with what each is kept for: the bank reconciliation, the NAV check, each investor's capital check).
- **All transactions** pill: see [All transactions](#all-transactions-the-day-book).

## Close the period

**Close the period** is the ledger's home while it is on. It walks the close of the newest statements since the ledger start date (or another period picked from **Periods**), in six steps. A finished step is one line; a step that needs someone opens with **What to do**; the ⓘ beside each title says why it matters.

```mermaid
flowchart LR
  A["1 Nothing left<br/>unrecorded"] --> B["2 Journal vouchers<br/>approved"] --> C["3 Bank<br/>reconciliation"] --> D["4 Statements<br/>generated"] --> E["5 Checks<br/>agree"] --> F["6 Lock"]
```

| Step | Done when | If not |
|---|---|---|
| **1 Nothing left unrecorded** | No uploaded row is waiting for a mapping rule | Open **Mapping rules → For review**. Two reminders show here too, neither holding up Lock: a dividend or interest from a portfolio company in the period, with **New journal voucher**; and **Declared but not yet paid** — distributions approved by the period end whose payments weren't completed by then, with the amount and a link to each (they count in the period they are paid) |
| **2 Journal vouchers approved** | None waiting for approval | The waiting ones are listed with **Review**; drafts and rejected ones don't hold up the close |
| **3 Bank reconciliation** | CapHive's bank agrees with the bank statement balance | The reconciliation is laid out as balance as per books, payments and receipts not yet in the bank statement, and balance as per bank (see below) |
| **4 Statements generated** | The set's run finished | **Generate again** after uploading entries or approving journals; **Trial balance** downloads the statements Excel |
| **5 Checks agree** | No check failed | Each check is shown as what the ledger says, what it's compared with, and the difference |
| **6 Lock** | The set is locked | **Lock**, with a reason box only when a warning asks for one |

On the right, **Periods** lists every period since the ledger start date: locked ones with **Check now** (compare the locked figures with today's records), **Audit support as locked** and **Unlock**; **Generate any period** opens the Statements tab. The page works nothing out itself beyond the bank lines in step 3, so it is as fresh as the last generation.

## Bank reconciliation and locking

With **Balance as per bank** set (⚙ Setup), every statement compares CapHive's bank figure with the latest bank statement balance entry on or before the period end. **Close the period → step 3** lays it out:

| Line | What it is |
|---|---|
| Balance as per books | CapHive's bank at the period end |
| Add: payments not yet in the bank statement | Bank lines after the statement's date that took money out |
| Less: receipts not yet in the bank statement | Bank lines after the statement's date that brought money in |
| Not explained | Whatever those lines don't account for |
| Balance as per bank | The uploaded bank statement balance |

- **Agrees**: within one unit. **Differs**: upload the period's statement balance if the one used is older, or find and record the missing item, or lock with a reason. **Skipped**: no bank statement balance set up, or none uploaded.
- **Locking with a reason:** a bank difference doesn't stop you locking, but **Lock** asks why (10–500 characters). The reason is shown on the locked statement, printed with the checks in the PDF and the Excel, and kept with its frozen figures. The ledger warnings **Distribution deductions**, **Negative distribution deductions** and **Splits that didn't fit** ask for a reason the same way; **Portfolio income** is a reminder only.
- **Continuity:** every balance-sheet account's opening must equal its closing in the locked statements that end the day before. If something in a locked period is corrected after the lock, step 5 names each account with both figures and offers both ways out: unlock the earlier period, regenerate and relock it (it belongs there), or leave it locked and book the difference as a journal in this period. It is skipped for the first period, or when the previous one isn't locked.
- **Audit support as locked:** locking files an Excel of the statements as they stood — statements, checks with the lock reason, the trial balance, every figure's lines and every transaction since the ledger start date. Open it from the locked statement page or **Periods**. It never changes, even if records are corrected later.
- **Trial balance:** the statements Excel has a **Trial balance** sheet: every account's opening, this period's debits and credits, and its closing. A **Not itemised** column holds anything the transactions don't list one by one (uploaded running totals).
- **On the statement page:** for ledger funds the checks are small cards under the header: *Checks* (how many agree, any apart, warnings) with **Show checks**, *Bank* with a link to **Close the period**, and *Since locked* (whether today's records still give the locked figures); funds without the ledger keep the full Checks panel. **Lock** is on both pages.

| Warning | What it means | What to do |
|---|---|---|
| **Distribution deductions** | Money kept back from distributions that no Expense fee or adjustment explains sits in Fee payable as one amount | Set the deduction up as a fee on the distribution, or add an [adjustment](#adjustments-splits-more-detail-than-the-fixed-rules) |
| **Negative distribution deductions** | A payment paid more than gross after tax, so Fee payable went down | Check the sign of the Expense fees' account entries |
| **Splits that didn't fit** | An adjustment asked to move more than its line had; the rest stayed where it was | Check the values in the adjustment's field |
| **Portfolio income** | Dividends or interest received from portfolio companies, which the ledger doesn't read | Make sure each is uploaded or entered as a journal (**Received a dividend**) |
| **Holdings at cost** | A holding has no valuation on or before the period end, so it is carried at cost with no paper gain or loss | Add a valuation dated in the period, then generate again |

## Adjustments (splits): more detail than the fixed rules

**Accounts → How CapHive records events**. Each adjustment is listed indented under the line it changes; lines that can be adjusted have **Adjust**.

- **Lines you can adjust:** a capital call's **Other Fees**; a distribution's **Gross**, **Tax withheld** or **Other deductions (Expense fees)**; a purchase's or a sale's bank amount.
- **How much moves:** **a fee, by name** — that fee's amount on each remittance or payment (Other Fees, Tax and Expense fees only); **a number field** on the record (for example an exit cost on a sale); **every record with a chosen value** of a choice field — the whole line moves (for example Distribution Type = Return of capital).
- **It always balances:** the line gives up exactly what the adjustment takes, on the same debit or credit side, so the Bank doesn't change. An adjustment never takes more than its line has; the rest stays and the statements warn (**Splits that didn't fit**).
- **When it applies:** to every event of that kind from the ledger start date, once draft statements are regenerated. Locked statements don't change. Edit or delete it from the same card.
- **Example:** carry kept back from a distribution is an Expense fee "Carry Paid in distribution". Without an adjustment it goes to Fee payable with the manager's fees. Adjust **Other deductions** by that fee to **Carry payable**; when the carry is paid, a journal voucher (**Paid carry**) clears it.
- **Other Fees on calls** (stamp duty, setup fees, default interest) go to the **Other fees collected** system account — passed on, not income. Adjust the ones that are the fund's own income (default interest) to an income account by name.

## One account's ledger, the trace and income by tax type

- **One account's ledger:** click an account on **Accounts** (or **Ledger** on its row). Its page opens on **Ledger**: for the chosen period, an opening row, every line with **Date**, **Particulars** (the account on the other side, with what happened under it), **Type** (Collection, Purchase, Sale, Distribution, Upload, Payment…), **No.** (linked to the journal, call, distribution or record), **Debit**, **Credit** and the running **Balance**, and a closing row equal to the statement figure. Above it, subtotals by source. **How it's filled** shows the system job, the mapping rules that send rows here, the journals and adjustments, and the other side explained with the account's own upload; **Settings** is the account's form.
- **The trace:** on a ledger statement, every figure is a link. It opens the same table for that figure, with the path (Balance Sheet → group → account), subtotals by source, and **Open the account**. Changes in holding values show as one line. **Both sides** opens that one transaction in All transactions. For a locked set whose records changed since, the trace says its lines come from today's records; the lines as locked are in **Audit support as locked**.
- **Income by tax type:** set a tax type on income and gain accounts (account page → **Settings** → Ledger box): Interest, Dividend, STCG, LTCG, Business income, or Not taxable until realised. Each ledger statement shows an **Income by tax type** panel with this period's and the year-to-date totals; accounts without a type are listed as "Not tagged".
- **Excel:** the statements download adds a **Ledger** sheet and an **Income by tax type** sheet.

## All transactions (the Day book)

**Accounts → All transactions** (the Day book; **Journal report** on US sites). Available while the ledger is on. Read only: nothing on it is typed in or stored.

- **What it shows:** every transaction the ledger counts, one card each: the date, its type and number, what happened (linked to the call, distribution, trade or journal), and its lines — **debits first, credits indented** — with notes such as *gross*, *paid (net)*, *tax withheld* or *offset account*. A totals card at the end shows all the debits and credits and **Balanced**.
- **Cards:** **All transactions**, **From CapHive records**, **Uploaded entries**, **Journal vouchers**. Click one to show only that source.
- **Periods and filters:** **This quarter**, **Last quarter**, **This financial year**, **Since ledger start date**; **From** and **To**, **Source**, **Account**, **Search**. 50 transactions a page.
- **One account:** pick it under **Account** (or click an account name): the transactions that touch it in the same table as the account's ledger, with **Open the account**; **All accounts** goes back.
- **Valuations:** the change in the holdings' fair value minus cost is one transaction on the last date shown.
- **How was this worked out?** under each card opens the steps behind it: the record, its date, the fixed recipe, your accounts and adjustments. For a valuation change it lists each holding at the opening and end dates — quantity, cost, fair value, the price and valuation date used, and its paper gain (fair value − cost) — with the change per holding; the total is the transaction. A holding bought in between shows *not held* at the opening date; a partial sale says that part's paper gain moved into realised gain; a holding with no valuation yet is carried at cost (no paper gain). Each holding links to its holding page and valuations. For an uploaded entry, **View N entries** (next to *Account entries* in the record) opens **Account Entries**, searched for exactly the entries the line adds up — the same type, name and date, fund-level, not cumulative. One line can be several uploads, so it opens a search; the entry's name in the record opens the entry itself when the line is just one. The card's label (*Entry: type · name*) on the Transactions page and in an account's lines opens the same search.
- **Single-sided entry:** an uploaded entry whose account has no other side has none here; its card says **Single-sided entry** and the totals show the difference.
- **Download Excel:** builds the file of exactly what the page shows, in the background. You get "Your Excel download is being prepared…", then an alert with a link (valid for one day) and the same file by email.

## Importing journals from Excel

**Journal vouchers** → **Import from Excel**. It opens the standard upload page with a **How the journal import works** card and a **Sample upload format** link.

- **The sheet:** one row per journal line, with **Journal Ref**, **Date**, **Kind** (Payment, Receipt, Journal, Contra — **Transfer** also accepted — Adjustment or Opening balance), **Description**, **Account**, **Debit**, **Credit**. Rows with the same Journal Ref are one journal and must share its date, kind and description. Each line has its amount in Debit or in Credit, not both. Accounts are matched by name as on **Accounts**, ignoring capitals and extra spaces.
- **Checks:** every rule of the journal form applies — the lines must balance, at least two lines, nothing before the ledger start date except the opening balance (once per fund, dated the day before it, balance-sheet accounts only).
- **Whole journal or nothing:** if any row of a journal is wrong, none of its rows is imported and every one of them says why in the upload's **Results** file. The other journals in the file are still imported.
- **After the upload:** the imported journals are **Waiting for approval**, each marked **Imported**; you are their preparer, so someone else approves them. Approvers tagged Fund accounting get one email and alert for the whole file.
- **Twice:** a Journal Ref already imported for the fund is refused, so uploading the same file again can't create the journals twice.
- **Attachments:** add them on each journal's page afterwards.

## The Setup page and switching the ledger off

**⚙ Setup** holds everything set up once:

| Row | What it does |
|---|---|
| **Ledger** | The status (**On from** the start date, or **Off**), **Switch on** / **Switch off**, **Start setup** / **Continue setup** / **Review setup answers**, and while off what Switch on still needs, each with **Fix** |
| **Layouts** | How the statements print |
| **Statement settings** | The financial year, and the NAV and capital uploads the checks compare with |
| **Ledger settings** | The ledger start date and how fees called with capital are treated |
| **Balance as per bank** | Which uploaded entry holds the bank statement balance |
| **Counted twice**, **accounts with no other side** | Shown when there are any, with their buttons |
| **System accounts** | Which account does each job, with **Change**, **Rename** and **Create account** |
| **Xero** | Syncing the fund's own books, when connected |

**Switch off** opens a popup, then: draft statements regenerate from mapped entries only; locked statements keep their frozen figures; system accounts, rules, adjustments and journals are kept. Switching on again restores the ledger only while no period since the start date is locked — with locked periods, Switch on asks you to unlock them first, because it would change their figures.

## Worked example: Alpha AIF I goes live

Alpha AIF I (financial year April–March) goes live on 01/04/2026.

| Step | Who | What |
|---|---|---|
| 1 | CapHive support | Switches on Fund ledger for the firm |
| 2 | Meera | ⚙ Setup → **Start setup**; question 1: **Use this template → Indian AIF** |
| 3 | Meera | Question 2: Bank → HDFC Current A/c 0123; Professional fees paid from the bank; Management fee owed → Management fee payable |
| 4 | Meera | Question 3: books beginning from 01/04/2026; opening balances dated 31/03/2026: Bank 50, Investments – cost 400, Fair value adjustment 30, Payables 5, Unit capital 450, Accumulated P&L 25 (₹ lakh); **Send for approval** |
| 5 | Ravi | Opens **Journal vouchers** (it opens on **Needs my approval**) and approves the opening balance |
| 6 | Meera | Question 4: Cash In Hand is mapped to Bank (counted twice) → **Use it as the balance as per bank**; **Switch on** |
| 7 | Meera, Ravi | Fee paid on 10/06/2026: **Journal vouchers → New journal voucher → Paid the manager**, amount 4.72 → Management fee payable −4.72, Bank −4.72; Ravi approves |
| 8 | Meera, Ravi | 30/06/2026: **Close the period** — generate, check the bank reconciliation and the checks, Ravi locks |

## Who can do what

| Action | Read access | Update access | Update access + Approver |
|---|---|---|---|
| See Close the period, Accounts, journals, All transactions, Setup | ✓ | ✓ | ✓ |
| Change settings, system accounts, mapping rules, other sides; switch on/off | — | ✓ | ✓ |
| Create, edit, submit journals | — | ✓ | ✓ |
| Approve, reject, reverse journals | — | — | ✓ (not your own) |
| Download Excel from All transactions | ✓ | ✓ | ✓ |
| Import journals from Excel | — | ✓ (with **Enable Import Uploads** on your user) | ✓ |
| Add, change or delete adjustments | — | ✓ | ✓ |

## Notifications

| What | Who is told |
|---|---|
| A journal is waiting for approval | Approvers tagged Fund accounting with edit access to the fund, except the people who prepared it |
| A journal is approved or rejected | The people who prepared it |
| The ledger is switched on or off | Users tagged Fund accounting who can see the fund |
| Journals imported from Excel are waiting for approval | The same approvers as a single journal, once for the whole file (email and in-app alert) |
| An All transactions Excel download is ready | The person who clicked **Download Excel** (in-app alert with the link, and email) |
| An adjustment is added, changed or deleted | No one; draft statements show it once regenerated |

Investors are never notified.

## Frequently Asked Questions

### Navigation and getting there

**Where did the Ledger tab go?**
It was split by job. The period close is the **Close the period** tab, journals are the **Journal vouchers** tab, the posting rules and the Day book are pills under **Accounts** (**How CapHive records events**, **All transactions**), and switching on, setup and the ledger's settings are under **⚙ Setup**. Old links to the Ledger tab open the page that now holds them.

**Why don't I see the Close the period or Journal vouchers tab?**
Close the period shows only while the fund's ledger is on; Journal vouchers shows while the ledger is on or once a journal exists (the opening balance during setup). Both need your firm to have the Fund ledger feature, which CapHive support switches on.

**Why don't I see the ledger at all (no Setup → Ledger row)?**
Your firm doesn't have the Fund ledger feature yet; ask CapHive support. Financial Statements must also be set up for the fund.

**Where is the Mapping tab now?**
It is the **Accounts** tab, for every fund. The accounts are its first pill; the rules are the **Mapping rules** pill (uploaded entries → accounts), with **For review** (today's unmapped rows), **Placed** and **Excluded**.

**Where can I see how each CapHive event (capital call, distribution, trade) is recorded in the ledger (the posting rules)?**
**Accounts → How CapHive records events**. Each event is a card marked **Fixed**, listing the lines CapHive works out for it in your fund's own account names, the adjustments under the line they change, the fund's last real event of that kind and **See all**. The note at the top of Accounts also links there.

**Where do I see what is left to close this period?**
The **Close the period** tab: six steps for the newest statements since the ledger start date — nothing left unrecorded, journal vouchers approved, bank reconciliation, statements generated, checks agree, lock. Done steps are one line; open ones say what to do.

**Where can I see both sides of every transaction (the day book, or the transactions page)?**
**Accounts → All transactions** (**Journal report** on US sites). Every transaction the ledger counts is listed with the accounts it debits and credits, for example a distribution as Distributions to unitholders on one side and Bank plus TDS payable on the other.

**Where is one account's ledger (account transactions)?**
Click the account on **Accounts**, or **Ledger** on its row. The account page opens on **Ledger**: every line for the chosen period with the other side, type, number, debit, credit and running balance, ending on the statement figure.

**Where do I switch the ledger on or off, or change its setup?**
On **⚙ Setup** (top right of the Financial Statements pages). The **Ledger** row has **Switch on** / **Switch off** and **Start setup**, **Continue setup** or **Review setup answers**; the system accounts, ledger settings and the balance as per bank are rows on the same page.

**Where do I import manual journals (journal vouchers) from Excel?**
On the **Journal vouchers** tab, click **Import from Excel**. It opens the standard upload page with a sample file and a card explaining how the import works.

**Why don't I see Import from Excel on the journals list?**
You need update access to the fund (as for **New journal voucher**) and the **Enable Import Uploads** permission on your user, which a company admin turns on in the user's edit form.

**Where is the trial balance of a ledger fund?**
On **Close the period**, step 4 has **Trial balance**, which downloads the statements Excel; its **Trial balance** sheet lists every account's opening, this period's debits and credits, and its closing. A locked set's **Audit support as locked** file has the same sheet as it stood at the lock.

**Where is the support for locked statements (audit support or close package)?**
On a locked statement set's page, or in **Periods** on Close the period, click **Audit support as locked**. It opens the Excel filed when the set was locked: statements, checks with the lock reason, trial balance, the lines behind every figure and every transaction since the ledger start date.

**Why does the ledger say Journal entries, Cash or Journal report instead of Journal vouchers, Bank or Day book?**
You are on CapHive's US site, which uses US accounting words; the India site uses India's. The site decides, not your browser or firm. [Terms in India and the US](#terms-in-india-and-the-us) lists each pair; your fund's own account names never change.

**Is a journal voucher the same as a manual journal or a journal entry?**
Yes. Journal voucher (JV) is the India site's name and journal entry (JE) the US site's for the same thing: lines typed in for something CapHive has no record of, approved by a second person. Their numbers read JV #12 or JE #12.

**Where is the explanation of what CapHive fills itself and what is mine?**
Click **2-minute tour** at the top of **Close the period** (or the bulb on Setup's **System accounts** card). **How CapHive fills your accounts** is a slideshow following one quarter in your fund's own account names. **How it's filled** on each account's page says the same for one account.

**Where do journals made by loans show in the ledger?**
On the **Journal vouchers** tab, like any other. A receipt's is described as "Loan receipt: …" with the borrower's name, and a period close's as "Loan interest, …" with the period. Each opens to show its lines.

### Creating, updating and managing the ledger

**How do I set up the ledger step by step (the setup wizard)?**
On **⚙ Setup**, click **Start setup** (or **Continue setup**). Four questions follow on one page: which accounts, your bank and whether each bill is paid or owed, books beginning from and opening balances, and anything counted twice. Each saves when you click its main button, so you can leave and come back.

**How do I enter a management fee payment or a TDS deposit quickly?**
On **Journal vouchers**, click **New journal voucher** and choose **Paid the manager** or **Deposited TDS** under **What happened?**. It fills the payable and the bank in your fund's names and the narration; type the amount, check the effect table (before → after), then **Save draft** or **Save and send for approval**.

**How do I record a dividend received from a portfolio company?**
New journal voucher → **Received a dividend** (a Receipt): the bank goes up and the dividend income account goes up. The ledger doesn't read portfolio dividends, so Close the period's step 1 reminds you when there is one in the period.

**What is a Contra voucher (Transfer on US sites)?**
A journal for money moved between two of the fund's own bank accounts: one bank goes up and the other down. Choose **Moved money** under What happened?. CapHive's own records (collections, distributions, trades) always use the account that does the Bank job, so Contra is for a second bank account of your own.

**How do I correct an approved journal?**
Approved journals are never edited. Open it and click **Reverse** (or choose **Correct a mistake** when creating a journal), get the reversal approved, then enter the correct journal. All three stay visible as the audit trail.

**Why won't Save draft enable?**
The debits don't equal the credits yet, or there are fewer than two lines. The line under the effect table shows both totals and the difference; check that each amount is in the right column — paying a bill is a debit on the payable and a credit on the bank.

**How do I set an account's other side (offset account, settles against)?**
On the account's page, **Settings** → the Ledger box: paid from the bank, or owed in a payable. For several accounts at once use setup question 2. It is a setting on the account, so every upload into that account gets its second line from it.

**How do I add or change a mapping rule (rule for uploaded entries)?**
**Accounts → Mapping rules**: **Add mapping rule**, or **Edit** on a rule under **Placed**. For an uploaded row no rule takes yet, use **Map** or **Exclude** on it under **For review**.

**What does Use this template (start from a template) change?**
It only adds the template's accounts the fund doesn't have yet (names compared ignoring case and extra spaces), with their system accounts, other sides and tax types. Nothing you already have is changed.

**How do I rename the Bank account (or another system account's account)?**
On **⚙ Setup**, in the **System accounts** card, click **Rename** beside it (or use **Rename** in setup question 2). Change **Account name** and save. The account keeps its job; only its name on the statements changes.

**What is the difference between Change and Rename on the System accounts card?**
**Change** makes a different one of your accounts do the job, for example a new bank account. **Rename** keeps the same account and only gives it a new name.

**How do I add more accounts, such as a second bank account or GST payable?**
**Accounts → Add account**. Use them in journal vouchers, as an other side and as a mapping target. CapHive's own records always use the account doing the Bank job; move money to a second bank account with a **Contra** voucher.

**How do I import many journals at once from Excel?**
**Journal vouchers → Import from Excel**, download the **Sample upload format**, fill one row per journal line (Journal Ref, Date, Kind, Description, Account, Debit, Credit) and upload it. Rows with the same Journal Ref become one journal.

**How do I fill the Debit and Credit columns in the journal import?**
Put each line's amount in **Debit** or **Credit**, never both, as a positive number. A debit raises an asset or expense or lowers a liability, capital or income; a credit does the opposite. A journal's debits must equal its credits.

**Can I import the opening balance from Excel?**
Yes. Use Kind **Opening balance**, date it the day before the ledger start date and use balance-sheet accounts only. A fund has one opening balance, so this works only if none exists yet.

**How do I download all transactions (the day book) to Excel?**
Set the filters on **Accounts → All transactions**, then click **Download Excel**. The file holds exactly what the page shows, on every page. It is built in the background; a link arrives in an alert and by email.

**How do I see a whole transaction from a statement figure?**
Click the figure on the statement to open its trace, then click **Both sides** on a line. All transactions opens in a new browser tab showing only that transaction.

**How do I send carry kept back from a distribution to Carry payable instead of Fee payable?**
**Accounts → How CapHive records events**, on the distribution card click **Adjust** on the **Other deductions** line. Choose a fee by name, type the Expense fee's name (for example Carry Paid in distribution), choose **Carry payable** and save. Regenerate draft statements to see it.

**How do I adjust (split) distributions by a field, such as TDS in a field or Distribution Type?**
Click **Adjust** on the line the amount is part of. For a number field (TDS kept back) choose the number field and the account; for a choice field choose the field and the value (for example Return of capital) and a partners' capital account — every payment with that value then moves whole.

**How do I change or delete an adjustment (split)?**
On **Accounts → How CapHive records events**, use the pencil next to the adjustment to change it, or the bin to delete it after confirming. Deleting puts the amount back on its line once draft statements are regenerated; locked statements don't change.

**How do I close a period?**
Work down **Close the period**: give any rows waiting a mapping rule, get waiting journals approved, make the bank reconciliation agree (or know why not), **Generate again**, check that the checks agree, then **Lock** — with a reason if a warning asks for one.

**How do I unlock a locked period?**
In **Periods** on Close the period, click **Unlock** on the locked period. It uses the allocation run's unlock, which takes the locked statement sets of that run back to Draft so you can regenerate and lock again.

**Do I enter loan interest, repayments or money lent in the ledger myself?**
No. Lending makes a purchase and principal repaid makes a sale, and the ledger records both from the fund's investments. Interest, fees and tax withheld go into a draft journal that CapHive prepares when the receipt is saved: check it and send it for approval. An entry of your own would count twice.

**How do I record the fund's own bank borrowing in the ledger?**
Enter a journal voucher: the bank goes up and a loan payable account you add goes up, and the opposite when it is repaid. Drawing or repaying on the loans' **Borrowing** screen doesn't make a journal or change the fund's books.

### Why use the ledger

**Do I have to use the ledger to get financial statements?**
No. Statements work exactly as before without it. The ledger only adds the figures you would otherwise have to upload by hand.

**Why are the pages organised as Close the period, Statements, Journal vouchers and Accounts?**
Each tab is one job: closing a period, reading statements, recording what CapHive can't see, and understanding where a figure comes from. Everything set up once sits behind **⚙ Setup**, so day-to-day work never passes through settings.

**Why does the journal list open on my drafts, or on Needs my approval?**
It opens on what needs you: an approver lands on journals waiting for their approval that someone else prepared; anyone else on their own drafts and rejected journals. **Waiting for approval**, **Approved** and **All** are one click away.

**Why do balances show Dr and Cr?**
On the India site balances follow Tally: the amount with **Dr** (debit side, as an asset or expense normally is) or **Cr** (credit side, as a liability, capital or income normally is). The US site shows signed amounts instead.

**Why must the ledger start date (books beginning from) be the first day of a financial year?**
Year-to-date columns start at the financial year start, and the opening balances must be an audited year-end Balance Sheet. Going live mid-year would leave part of the year without ledger figures.

**Is a system account the same as a user's role?**
No. A system account says which of the fund's accounts CapHive uses as the Bank, the Drawdown receivable, the TDS payable and so on, so it knows where to write the other side of each transaction. A user's role (Approver, Company admin) decides what a person may do.

**Why can't I add more system accounts?**
Each of the eleven exists because CapHive's own records fill it, for example collections always go to the account doing the Bank job. A new one would never be filled. For anything else, add your own account on **Accounts**.

**Is a posting rule the same as a mapping rule?**
No. A mapping rule places uploaded entries on an account (one side), and that account's other side gives the second line. A posting rule (How CapHive records events) works out both sides of CapHive's own records — calls, payments, distributions, trades — and is the same for every fund.

**Why use All transactions instead of the trace?**
The trace shows one account's lines behind one figure. All transactions shows each transaction whole, every account it debits and credits, so you can see for example that a distribution paid the net from the bank and left the tax owed as TDS payable.

**Why use an adjustment instead of a journal voucher to move an amount?**
An adjustment applies to every event of that kind automatically, past and future, from what CapHive already records, and is never approved one by one. A journal is for one-off amounts CapHive has no record of. Use an adjustment when the same kind of amount (carry, default interest, TDS in a field) recurs.

**Why are Other Fees on calls a liability (Other fees collected) and not income?**
Most of them are passed on: stamp duty to the government, setup fees to the manager, transaction fees to the bank. Counting them as income would overstate the fund's profit. Adjust the ones that are the fund's own income, such as default interest, to an income account by name.

**Why import journals instead of typing them?**
A long opening balance or a quarter's payments from your accounting system can be uploaded in one go, with the same checks and the same approval as typed journals.

### What happens when I …

**What happens when I switch the ledger on?**
Statements from the ledger start date include both sides of every transaction once regenerated, the **Close the period** tab appears, and users tagged Fund accounting get an email and an in-app alert. Statements before the start date and locked statements are not touched.

**What happens to my journals if I switch the ledger off?**
They are kept, but don't count in statements while the ledger is off. Switching on again brings them back, as long as no period since the start date is locked.

**What happens when I approve a journal voucher?**
It counts in the figures of its date's period once statements are regenerated, appears in All transactions and the accounts' ledgers, can no longer be edited (only reversed), and its preparers are told.

**What happens when I import journals from Excel?**
Each balanced journal is saved and goes to **Waiting for approval**, with you as its preparer. Approvers tagged Fund accounting with edit access get one email and alert for the whole file. Nothing counts in statements until each journal is approved.

**What happens if one row of a journal in the import is wrong?**
That whole journal is left out and every one of its rows says why in the upload's **Results** file, for example "Lines don't balance". The other journals in the file are still imported.

**What happens if I upload the same journal file twice?**
Every journal whose Journal Ref was already imported for the fund is refused with "This Journal Ref was already imported", so nothing is created twice.

**What happens when I click Download Excel on All transactions?**
You see "Your Excel download is being prepared". The file is built in the background, so the page stays usable. When ready you get an alert with a link valid for one day, and the file by email.

**What happens when I add an adjustment (split)?**
From the ledger start date on, every event of that kind moves the adjustment's amount from its line to the account you chose, on the same side, so each transaction still balances and the Bank doesn't change. Draft statements show it once regenerated; locked statements don't change. No one is notified.

**What happens to a stock conversion in the ledger?**
Nothing is recorded: the converted shares carry the cost already paid for the original ones, so there is no second purchase and no bank movement. Their value still counts through the valuations.

**What happens when I lock ledger statements?**
The figures freeze, and CapHive files an Excel of the statements as they stood — with the trial balance and every transaction — offered as **Audit support as locked**. Investors and advisors never see it. The next period's continuity check compares its openings with this set's closings.

**What happens when I lock statements that show a bank difference or a ledger warning?**
Lock asks why, in 10 to 500 characters, and shows the warnings. The reason is shown on the locked statement, printed in its PDF and Excel and kept with its frozen figures. The Portfolio income reminder doesn't need a reason.

**What happens when I answer "Use it as the balance as per bank" or "Stop counting it"?**
Use it as the balance as per bank excludes the rule and makes its entry the bank statement balance the bank reconciliation compares with. Stop counting it excludes the rule. Either way it no longer counts twice; draft statements change when regenerated.

**What happens when I pick + Create new for a system account?**
CapHive uses your account of the right type already named with that job's label (for example TDS payable), or creates it under its Balance Sheet heading. A name taken by an account of another type is reported and nothing is created for that row.

**What happens in the ledger when a borrower pays?**
CapHive prepares a draft journal: **Bank** up by the interest and fees received, **TDS receivable** up by any tax withheld, and **Interest receivable** down. Principal isn't in it, because the sale in the fund's investments already covers it. The journal counts only once it is sent for approval and approved by someone else.

**What happens in the ledger when I close a loan period?**
One journal books the interest earned in the period: **Interest receivable** up and **Interest income** up. It is prepared when the close is submitted and approved together with the close. If the accounts don't exist yet, CapHive adds them to the fund's accounts and statements.

**What happens to the journal when I reverse a loan receipt or reopen a loan period?**
A receipt's draft journal is removed; if it was already approved, a draft reversal is prepared for you to send for approval. Reopening a loan period reverses its journal, and an approver agrees to both in one step on the **Period close** screen.

### Troubleshooting and edge cases

**Why can't I approve a journal I entered, edited or imported?**
Journals change the fund's figures, so a second person must approve them. Anyone who created, edited or uploaded a journal is its preparer and can't approve it, even with the Approver role.

**Why is Switch on greyed out?**
Something in setup is still missing. The list under it names each thing left — the ledger start date, a system account, an account with no other side, the approved opening balance, something counted twice or a statement locked after the start date — each with **Fix**.

**Why does Switch on ask me to unlock periods first?**
Switching on again would change the figures of periods locked since the ledger start date, and locked figures never change silently. Unlock them from **Periods** on Close the period (or the Statements tab) first, or leave the ledger off.

**Why is an uploaded bank balance (Cash In Hand) counted twice?**
With the ledger on, CapHive works out the bank balance itself. If the uploaded balance were still mapped to the bank account it would be counted twice. Choose **Use it as the balance as per bank**, so it is compared with CapHive's figure instead.

**Why does the Balance check name an account?**
That income or expense account has no other side, so its uploads have one line only. Set it on the account's **Settings** (or **Set** on Accounts' needs-you line), and regenerate.

**Why does Close the period say "Declared but not yet paid"?**
A distribution was approved on or before the period end, but its payments weren't completed by then. The ledger records a distribution only when each payment is completed, on its payment date — approving it moves no money — so it is in neither this period's figures nor the bank yet. Step 1 shows the total, how many payments and a link to each distribution. It is a reminder only: step 1 stays done and Lock isn't held back. Complete the payments if they were made in the period (then generate again); otherwise they count in the period they are paid.

**How do I see which holdings make up a valuation change?**
**Accounts → All transactions**, find the *Valuation change* card and click **How was this worked out?**. It lists every holding at the opening and end dates with its quantity, cost, fair value, the price and valuation date used, its paper gain and the change; the total equals the transaction's Fair value adjustment line. Each holding links to its holding page (Unrealized Gain there matches the end-date paper gain when nothing changed since) and its valuations.

**Why does the bank reconciliation show a difference?**
CapHive's bank differs from the bank statement balance. If the statement used is older than the period end, the lines after it are listed as not yet in the bank statement: upload the period's balance. Otherwise a bank charge or receipt wasn't recorded; record it and regenerate, or lock with a reason.

**Why can't I generate January to June?**
The period starts before the ledger start date and ends after it. Generate up to the day before the start date, or from it.

**Why does a trace or account ledger have a line about holding values?**
Fair value adjustment and the change in unrealised gain come from the holdings' valuations, not from single transactions, so the change shows as one line.

**Is the tax-type summary split by investor?**
Not yet. It gives fund-level totals; each investor's share still comes from the allocation run.

**Why does a transaction in All transactions say Single-sided entry?**
It is an uploaded entry whose account has no other side, so CapHive writes none. Set one on the account's **Settings**, unless its other side is another upload.

**Why does All transactions start on the day before the ledger start date?**
Nothing before the ledger start date counts; the opening balance, dated the day before it, stands in for it. An earlier From date is moved to that day.

**Why didn't my All transactions Excel download arrive?**
It is built in the background; a large fund can take a few minutes. If an error alert says "Error generating the Day book download", it failed — click again, and if it repeats contact support.

**Why does the journal import say an account isn't one of this fund's accounts?**
The name in the Account column doesn't match any account on **Accounts**. Capitals and extra spaces are ignored, but spelling isn't; copy the name from Accounts.

**Why did the journal import refuse rows with "its rows have different dates"?**
All rows with the same Journal Ref make one journal, so they must share one date, kind and description. Fix the rows, or give them different Journal Refs if they are separate journals.

**Why do the statements warn about Distribution deductions?**
Money was kept back from distributions that no Expense fee or adjustment explains, so it sits in Fee payable as one amount. Set the deduction up as a fee on the distribution, or add an adjustment on **How CapHive records events** — the warning's button opens it.

**Why do the statements warn about Negative distribution deductions?**
A payment paid more than its gross after tax, so Fee payable goes down instead of up. It usually means an Expense fee picked up account entries stored with the opposite sign. Check the distribution's fees and their entries.

**Why does the warning Splits that didn't fit appear?**
An adjustment asked to move more than its line had on some payment or trade, for example a field holding a value larger than the deductions. It took what the line had and the rest stayed where it was; the warning names it. Check the values in that field.

**Why does Close the period remind me about portfolio income when I already entered the dividend?**
The ledger doesn't read dividends or interest received from portfolio companies, so it can't tell whether you uploaded them or entered a journal. If you did, nothing is missing and Lock doesn't ask for a reason.

**Why didn't my adjustment change the statements?**
Draft statements change only when regenerated, and locked ones never change. Also check the name: a fee adjustment needs the fee's name as on the call or distribution, and a field adjustment the field's name, holding numbers.

**Why does the Continuity check fail?**
Something in the previous, locked period changed after it was locked, so this period no longer starts where that one ended; step 5 names each account with both figures. Unlock and relock the earlier period if the change belongs there, or leave it and book the difference as a journal in this period.

**Why does the trace of a locked statement say its lines come from today's records?**
Records in its period were corrected after the lock, so today's lines no longer add up to the locked figure. The lines as locked are in **Audit support as locked**; **Check now** compares the two.

**Why is the Audit support as locked button greyed out?**
The file is built in the background just after locking; it is usually ready within a minute. Refresh the page.

**Why does the trial balance have a Not itemised amount?**
Some of that account's figure comes from uploaded running-total entries, which aren't listed one by one. The Not itemised column holds that part so the row still agrees with the statements.

**Why does setup question 3 say to choose the start date first?**
The opening balances are dated the day before the ledger start date, so they wait until **Books beginning from** is chosen on the same question.

**Why is a step on Close the period not ticked although I fixed it?**
The page reads what the statements last stored, so it changes only when they are regenerated. Click **Generate again** on step 4 and open the page again.

**Why does Other fees collected show as needed in setup?**
A capital call since the ledger start date charged Other Fees, so the ledger needs an account to hold them; until it is set the Balance check fails by those fees. Set it in setup question 2 or Setup's **System accounts** card.

**Why can't I add an adjustment?**
Adding, changing and deleting adjustments needs edit access to the fund; with read access you see them but not the **Adjust** buttons.

**Is closing a loan period the same as Close the period in the ledger?**
No, they are two closes. The loans' **Period close** fixes each loan's income and value and posts the interest journal. The ledger's **Close the period** checks the whole fund and locks its statements. Close the loan period first, then generate and lock the statements, so the interest is in them.

**Why can't I approve or reverse a loan interest journal here?**
It was made by a loan period close and follows it, so the two never disagree. An approver decides on the fund's **Portfolio ▾ → Loans → Period close** screen. Journals from loan receipts are different: they are approved here like any other journal.

**Why did a loan receipt make no journal?**
It repaid principal only, which the sale already records; or the ledger was off or started after that date; or a system account it needs, such as **Bank**, isn't set. Missing journals are prepared when the loan period is sent for approval, once the accounts are set.

**Why does the loan period close say "Unlock the … statement first"?**
A locked financial statement already covers that date, and the loan interest would change it. Unlock the statement, close the loan period, then generate and lock the statement again.

**Why do my statements warn "Holdings at cost"?**
A holding, often one bought this quarter, has no valuation on or before the period end. It is carried at what it cost, so it shows no paper gain or loss. Add a valuation dated in the period and generate the statements again, or leave it if cost is right.

## Related Guides

- [Financial Statements](financial_statements_user_guide) — accounts, mapping, layout and generating statements
- [Approvals](approvals_user_guide) — the Approver role and maker–checker
- [Capital Calls](capital_calls_user_guide) — the calls and collections the ledger turns into Drawdown receivable and Bank
- [Capital Distributions](capital_distributions_user_guide) — the payments behind the Distributions, Bank and TDS payable lines
- [Managing Loans](managing_loans_user_guide) — the loan period close and the journals it makes.
