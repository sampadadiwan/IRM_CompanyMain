# Fund Ledger User Guide

The fund ledger is an optional add-on to Financial Statements. When it is on, CapHive works out the other side of every transaction it already records — cash in the bank, money investors owe, fees owed to the manager, tax withheld — so a fund's Balance Sheet balances without uploading those figures by hand. Things CapHive has no record of (the opening balance, paying a bill, depositing TDS) are entered as journal vouchers (journal entries on US sites) that a second person approves.

> **Where to find it:** Sidebar → [**Funds → Funds**](/funds) → open the fund → **Financials ▾ → Statements** (or **Actions → Account Entries → Financial Statements**) → **Ledger** tab. The row of buttons under the tab bar switches between the ledger's pages: **Overview** (switch on/off, this period's close, posting rules, and **Start setup** / **Continue setup**, which opens the six-step setup wizard), **Day book** (every transaction with both sides, **Download Excel** — **Journal report** on US sites), **Journal vouchers** (**New journal voucher**, **Import from Excel** — **Journal entries** on US sites) and **Settings**. The tab appears only when CapHive support has switched on **Fund ledger** for your firm. Viewing needs read access to the fund; changing settings, system accounts and journals needs update access; approving journals also needs the **Approver** role.

> **Concepts, with examples and screens:** [Financial statements, mapping and the fund ledger — the concepts, one at a time](/guides/fund_ledger_concepts/index.html?v=20261113) (a slide deck: why each concept is needed, how it's set up and used, what it results in, and how it links to the others).

> **For operations teams, step by step:** [The Fund Ledger, step by step](/guides/fund_ledger_ops_guide/index.html?v=20261129) (what each step is, why it exists, what you get and what goes wrong without it, with one fund's quarter worked through to a balancing, locked statement).

---

## Table of Contents

1. [What this is for](#what-this-is-for)
2. [The idea in plain words](#the-idea-in-plain-words)
3. [Key terms](#key-terms)
4. [Terms in India and the US](#terms-in-india-and-the-us)
5. [Before you start](#before-you-start)
6. [Setting up a fund (once)](#setting-up-a-fund-once)
7. [Switching the ledger on](#switching-the-ledger-on)
8. [Journal vouchers (manual journals)](#journal-vouchers-manual-journals)
9. [How the figures are worked out](#how-the-figures-are-worked-out)
10. [Bank reconciliation and locking](#bank-reconciliation-and-locking)
11. [The Overview and closing a period](#the-overview-and-closing-a-period)
12. [Splits: more detail than the fixed rules](#splits-more-detail-than-the-fixed-rules)
13. [Drill-down and income by tax type](#drill-down-and-income-by-tax-type)
14. [The Day book: both sides of every transaction](#the-day-book-both-sides-of-every-transaction)
15. [Importing journals from Excel](#importing-journals-from-excel)
16. [Switching the ledger off](#switching-the-ledger-off)
17. [Worked example: Alpha AIF I goes live](#worked-example-alpha-aif-i-goes-live)
18. [Who can do what](#who-can-do-what)
19. [Notifications](#notifications)
20. [Frequently Asked Questions](#frequently-asked-questions)
21. [Related Guides](#related-guides)

---

## What this is for

- Funds usually upload only one side of each transaction: the expense or the income. The Balance Sheet then can't balance, because nothing records that the money left (or reached) the bank.
- With the ledger on, every uploaded expense and income gets its other side from a one-time rule, and calls, collections, distributions, purchases, sales and valuations get both sides from fixed recipes.
- Funds that don't switch it on are not affected at all: their statements work exactly as before.

## The idea in plain words

Every transaction changes two things so that **assets = liabilities + capital** stays true:

| What happened | Side one | Side two |
|---|---|---|
| Investor pays ₹95L against a call | Bank +95 | Drawdown receivable −95 |
| Audit fee of ₹2L paid | Professional fees +2 | Bank −2 |
| Manager bills ₹4.72L, unpaid | Management fee +4.72 | Fee payable +4.72 |

The ledger never stores these sides: it works them out every time statements are generated, from the records as they are now. Locking a statement freezes the figures, as it always has.

## Key terms

| Term | Meaning |
|---|---|
| **Ledger mode** | A fund either builds statements from mapped entries only (off) or adds the ledger from a go-live date (on) |
| **Ledger start date** | The first day of a financial year from which the ledger counts (called go-live before 2026-11-13; accountants also say conversion date). Everything before it comes from the opening balance |
| **System account** | Which of the fund's own accounts plays a fixed part: Bank, Drawdown receivable, Contributions, TDS payable and so on. CapHive fills these accounts itself from its records and journals. There are eleven (Other fees collected was added for fees charged on top of calls), and the list is fixed: you choose which account is each one and what it is called. Not to be confused with a user's role (Approver, Company admin), which controls what a person may do |
| **Your accounts** | Every other statement account — expenses, income, payables, extra assets, capital lines. They hold what CapHive has no record of, and are filled only by your uploads (mapping rule + offset account), journal vouchers and your splits |
| **Split** | Your rule that moves part of one line CapHive records (e.g. the carry kept back from a distribution) to an account you pick (Carry payable). The line gives up exactly what the split takes, so the transaction still balances |
| **Transaction** | One event with all its lines: a collection, a distribution, a trade, one uploaded entry with its other side, one journal. Its debits always equal its credits |
| **Debit / Credit** | The two sides of a transaction. A debit is an asset or expense going up, or a liability, capital or income going down; a credit is the opposite. The Day book, the journal form and the journal import use them; statements and the journal form show signed amounts instead |
| **Offset account** | For an income or expense account: where the other side of its uploaded entries goes — the bank (paid straight away) or a payable (paid later). Called "settles against" before 2026-11-13 |
| **Journal voucher (JV)** | Lines (account and amount) typed in for something CapHive has no record of — a manual journal. They must balance and need a second person's approval. **Journal entry (JE)** on US sites |
| **Posting rules** | The fixed table of what CapHive writes for each event (call, collection, distribution, trade, valuation, upload, journal), shown on the Overview in your account names |
| **Day book** | Every transaction the ledger counts, with its debits and credits. **Journal report** on US sites |
| **Bank reconciliation** | CapHive's Bank figure compared with your uploaded bank statement balance on each statement (was "cash check"). **Cash reconciliation** on US sites |
| **Single-sided entry** | An uploaded entry whose account has no offset account, so CapHive writes no other side (was "One side only") |
| **Opening balance** | The journal holding the fund's Balance Sheet on the day before go-live |
| **Conflict** | A mapping rule that sends uploaded entries to an account the ledger now fills itself, which would count them twice |

## Terms in India and the US

CapHive runs separate sites for India and the US. The ledger uses each market's accounting words, chosen by the site, not by your browser or your firm. Your fund's own account names are never changed: they are yours, and the two starter templates already use each market's names.

| What it is | India site | US site |
|---|---|---|
| Page of every transaction with both sides | **Day book** | **Journal report** |
| One account's lines with a running balance | **Account ledger** | **Account transactions** |
| A manual journal | **Journal voucher** (**JV #12**) | **Journal entry** (**JE #12**) |
| The bank system account | **Bank** | **Cash** |
| Money investors owe on calls | **Drawdown receivable** | **Capital contributions receivable** |
| Holdings' value above cost | **Fair value adjustment** | **Unrealized appreciation on investments** |
| Profit on sales / change in paper profit | **Realised gain** / **Change in unrealised gain** | **Net realized gain** / **Net change in unrealized appreciation** |
| Tax withheld from distributions | **TDS payable** | **Withholding tax payable** |
| Bank figure against the bank statement | **Bank reconciliation** | **Cash reconciliation** |
| The Excel filed at lock | **Audit support as locked** | **Close package as locked** |
| Tax types | **STCG**, **LTCG**, Business income | **Short-term capital gain**, **Long-term capital gain**, Ordinary business income |

Both sites use the same **Ledger start date**, **Offset account**, **Posting rules** and **Single-sided entry**. This guide uses the India words; read the US word from the table.

## Before you start

- Financial Statements is set up for the fund (accounts, mapping, layout).
- You have the fund's audited Balance Sheet for the day before the ledger start date.
- A second person with the **Approver** role and edit access to the fund, to approve journals.
- Optional: you upload the bank statement balance each period as an account entry (for example "Cash In Hand"), so it can be compared with CapHive's bank figure.

## Setting up a fund (once)

Setup is a six-step wizard, one question per screen. Open it with **Start setup** (or **Continue setup — step N of 6**) at the top of the ledger's **Overview**; once the ledger is on, **Setup** beside **Switch off** opens its last step, where every answer has a **Change** link. Each step saves when you click its main button, so **Save and exit** loses nothing. **Start setup** opens step 1; **Continue setup** opens the step you stopped at. Every step has a help box with one worked example, and **Back**. New to the ledger? Click **2-minute tour** in the blue box on the Overview first.

```mermaid
flowchart LR
  A["1 Accounts"] --> B["2 System accounts"] --> C["3 Offset accounts"] --> D["4 Start date & bank"] --> E["5 Opening balance"] --> F["6 Review & switch on"]
```

1. **Accounts** — the fund's statement accounts. **Use this template** (Indian AIF, or VC / PE US GAAP), **Copy** another fund of your firm you can edit, or **Continue with these accounts**. Accounts the fund already has are skipped, system accounts already set are kept, and journals are never copied.
2. **System accounts** — one row per system account this fund needs, each with a suggested account and a badge: **same name**, **similar name**, or **only one — check**. Change any that's wrong, or pick **+ Create new**, which uses your account of exactly that name if you have one and otherwise creates it. The ones the fund doesn't need yet are listed folded, with why. Later, the Overview's **System accounts** card still has **Change** (a different account) and **Rename** (same account, new name, e.g. "HDFC Bank A123456").
3. **Offset accounts** — for each income and expense account, **Paid from the bank** or **Owed** (then pick the payable). **All paid from the bank** sets every row to the Bank. A row with neither picked is left as it is; change one later on the Mapping tab (**Edit** → **Ledger** box).
4. **Start date & bank** — the ledger start date, picked from the fund's financial years (it can't change while the ledger is on); how fees called with capital are treated; and which uploaded entry is the bank statement balance (or **skip for now**). Settings under the tab bar changes them later.
5. **Opening balance** — the audited Balance Sheet on the day before the start date, laid out as one: what the fund owns beside what it owes and investors' capital, with a line that turns green when they balance. **Send for approval and continue** sends it to approvers tagged Fund accounting; **Save draft** keeps it. Once sent it is shown read only with a link to the voucher.
6. **Review & switch on** — your answers with **Change** links, anything still missing with a **Fix** link, and **Switch on the ledger**. While the opening balance waits for approval, Switch on stays off and **Remind approvers** tells them again.

## Switching the ledger on

Click **Switch on the ledger** on the wizard's last step, or **Switch on** on the Overview. Both stay disabled until every setup step is done; the Overview's **Before you can switch on** and the wizard's review list each thing left with a **Fix** link to the wizard step that fixes it. The page also lists:

- **Conflicts** — a mapping rule feeding a balance-sheet account or the realised / unrealised gain accounts. Click **Exclude**, or for a rule feeding Bank (for example Cash In Hand) **Use as bank statement balance**, which keeps the entry for the cash comparison instead of counting it as cash.
- **Accounts without an offset account** — click **Set**.
- **Locked statements after the ledger start date** — unlock them first; switching on would change their figures.

Once on, regenerate any draft statements to see the derived figures. Users tagged Fund accounting get an email and an in-app alert.

## Journal vouchers (manual journals)

Click **Journal vouchers** under the Ledger tab bar. A number on the button counts the vouchers waiting for approval.

- **New journal voucher**: pick the date, kind (Payment, Adjustment, Opening balance) and description, then the lines. For a common payment click a **Quick fill** button first — **Management fee paid**, **TDS deposited**, **Other fees paid onward**, **Bill paid from the bank** (shown when the fund has the system accounts they use): it fills the two accounts and the description, and the amount you type in the first **Debit** is copied to the second line's **Credit**. Put each line's amount in **Debit** or **Credit**: a debit raises an asset or expense and lowers a liability, partners' capital or income; a credit does the opposite. Under each account the form says which way it moves. The line under the table compares the debits with the credits; **Save draft** is disabled until they are equal. Below it, **What this does** says each account's move in words, for example "Fee payable goes down 4,72,000.00 · Bank goes down 4,72,000.00". The journal's page shows the same Debit and Credit columns.
- **Submit for approval**: approvers tagged Fund accounting are told.
- **Approve** / **Reject**: only someone with the Approver role who did not create or edit the journal. Rejecting needs a reason and returns it to Draft.
- **Reverse**: an approved journal is never edited. Reverse creates a new draft with every line the other way round, which also needs approval.
- **Attachments**: add the invoice, challan or auditor's letter on the journal's page.
- **Import from Excel**: many journals at once from a spreadsheet — see [Importing journals from Excel](#importing-journals-from-excel).

Only approved journals count in statements. A journal dated inside a locked statement's period can't be approved until that statement is unlocked.

## How the figures are worked out

When statements are generated for a period on or after go-live, CapHive adds to the mapped entries:

| Record | Other side |
|---|---|
| Expense or income entry | Its account's offset account (Bank, or a payable) |
| Capital call (due date) | Drawdown receivable up by the call and any **Other Fees** charged with it, Contributions up by the call, **Other fees collected** up by the Other Fees |
| Collection (payment date) | Bank up, Drawdown receivable down |
| Distribution payment (completed, payment date) | Distributions down by the gross amount, Bank down by the net paid, TDS payable up by the tax withheld, Contributions up by any amount reinvested, Fee payable up by any other deductions (Expense fees) |
| Purchase | Investments at cost up, Bank down |
| Sale | Bank up by the proceeds, Investments at cost down by the cost sold, Realised gain for the difference |
| Valuation | Fair value adjustment and Change in unrealised gain move together |
| Approved journal voucher | As typed |
| Stock conversion | Nothing: the converted shares carry the cost already paid for the original ones |
| Dividends or interest from portfolio companies | Nothing: upload them as account entries or enter a journal (the statements warn when there are any) |

The Overview shows the same table for your fund, in its own account names: **Posting rules · how each event is recorded**. Posting rules aren't mapping rules: mapping rules only place uploaded entries, so while the ledger is on a note at the top of the Mapping tab says so, with a **Posting rules** button that opens this table.

Entries and records dated before the ledger start date don't count; the opening balance stands in for them. A period that starts before the ledger start date and ends after it can't be generated: generate up to the day before, or from the start date.

## Bank reconciliation and locking

With a bank statement balance set up (Ledger tab → **Settings**), every statement shows a **Bank reconciliation** check (called the cash check before 2026-11-13): CapHive's bank figure against the latest bank statement balance entry on or before the period end.

- **Passed**: they agree to within one unit.
- **Warning**: they differ. The message says whether there is more or less cash than CapHive expects. Click the bank line to see every transaction behind it.
- **Skipped**: no bank statement balance is set up, or none was uploaded for the period.

A warning doesn't stop you locking, but **Lock** asks why (10–500 characters). The reason is shown on the locked statement, printed with the checks in the PDF and the Excel, and kept with its frozen figures.

- **Continuity:** every balance-sheet account's opening must equal its closing in the locked statements that end the day before. If something dated in a locked period is corrected after the lock, the next period's **Continuity** check fails, names the accounts with both figures, and Lock stays disabled until you decide where the difference belongs: unlock, regenerate and relock the earlier period, or reverse the correction and book an adjustment journal in the current one. It is skipped for the first period, or when the previous one isn't locked.
- **Audit support as locked:** locking files an Excel of the statements as they stood — the statements, checks with the lock reason, the trial balance, every figure's ledger lines and every transaction since go-live — with the locked set. Open it with **Audit support as locked** on the statement page. It never changes, even if records are corrected later; the drill-down of a locked set that changed since says its lines are worked out from today's records and links the file.
- **Trial balance:** the statements Excel has a **Trial balance** sheet: for every account its opening, this period's debits and credits, and its closing, with totals that balance. A **Not itemised** column holds anything the transactions don't list one by one (uploaded running totals), so each row agrees with the statements.

The statements also warn about what the ledger can't get right on its own (Checks panel → **Warnings**; each has a tooltip, and **How checks work** explains them). **Distribution deductions** and **Splits that didn't fit** carry a **Posting rules** button that opens the Overview's posting rules, where splits are added; **Portfolio income** carries a **New journal voucher** button:

| Warning | What it means | What to do |
|---|---|---|
| **Distribution deductions** | Money kept back from distributions that no Expense fee or split explains sits in Fee payable as one amount | Set the deduction up as a fee on the distribution, or add a [split](#splits-more-detail-than-the-fixed-rules) |
| **Negative distribution deductions** | A payment paid more than gross after tax, so Fee payable went down | Check the sign of the Expense fees' account entries |
| **Splits that didn't fit** | A split asked to move more than its line had; the rest stayed where it was | Check the values in the split's field |
| **Portfolio income** | Dividends or interest received from portfolio companies, which the ledger doesn't read | Make sure each is uploaded as an account entry or entered as a journal |

Lock asks for a reason with any of the first three, exactly as for a bank reconciliation difference; **Portfolio income** is a reminder only.

## The Overview and closing a period

The **Overview** (first button under the Ledger tab bar) is where the ledger starts. While the ledger is off it leads with **Start setup** / **Continue setup** (the setup wizard) and what Switch on still needs. Once it is on, a **This period** card walks the close of the newest statements since the ledger start date, ticking each step from what the statements last stored:

```mermaid
flowchart LR
  A["1 Bank reconciliation<br/>bank balance uploaded and agrees"] --> B["2 Journal vouchers approved<br/>none waiting"]
  B --> C["3 Statements generated"]
  C --> D["4 Checks<br/>none failed; warnings reviewed"]
  D --> E["5 Locked<br/>figures frozen, audit support filed"]
```

| Step | Ticked when | If not |
|---|---|---|
| **Bank reconciliation** | The statements' bank figure agrees with the uploaded bank statement balance | Not set up → **Set up** opens Settings; differs → the note says by how much; skipped → upload the period's bank balance |
| **Journal vouchers approved** | None waiting for approval | **View** opens the waiting ones (or the drafts) |
| **Statements generated** | The newest set's run finished | Create or regenerate on the Statements tab — regenerate after uploading entries or approving vouchers |
| **Checks** | No check failed | Failed checks keep Lock off; warnings make Lock ask why |
| **Locked** | The set is locked | Lock it on the statement page |

The card's **Open statements** opens that set; **Trial balance (Excel)** downloads its statements Excel, which has the **Trial balance** sheet. The card works nothing out itself, so it is only as fresh as the last regeneration.

## Splits: more detail than the fixed rules

Ledger tab → Overview → **Posting rules**. Every event CapHive records is listed with its lines in your account names. On a line you can split, **Split** moves part of that line to an account you pick.

- **Lines you can split:** a capital call's **Other Fees**; a distribution's **Gross**, **Tax withheld** or **Other deductions (Expense fees)**; a purchase's or a sale's bank amount.
- **How much moves:** **A fee, by name** — that fee's amount on each remittance or payment (Other Fees, Tax and Expense fees only); **A number custom field** — the field's value on each record (e.g. an exit cost on a sale); **A choice custom field, by value** — the whole line of every record with that value (e.g. Distribution Type = Return of capital).
- **It always balances:** the line gives up exactly what the split takes, on the same debit or credit side, so the Bank doesn't change. A split never takes more than its line has; the rest stays and the statements warn (**Splits that didn't fit**).
- **When it applies:** to every event of that kind from the ledger start date, once draft statements are regenerated. Locked statements don't change. Edit or delete a split from the same card.
- **Example:** carry kept back from a distribution is an Expense fee "Carry Paid in distribution". Without a split it goes to Fee payable with the manager's fees. Split **Other deductions** by that fee to **Carry payable**: Carry payable shows what is owed to the GP; when it is paid, a journal voucher clears it.
- **Other Fees on calls** (stamp duty, setup fees, default interest) go to the **Other fees collected** system account — passed on, not income. Split the ones that are the fund's own income (default interest) to an income account by name.

## Drill-down and income by tax type

- **Drill-down:** on a ledger statement, every figure of an account is a link. Click it to see every transaction behind it — the opening balance, collections, purchases, sales, distributions, journals and entries — each linked to its record. The total is the figure on the statement. Changes in holding values (valuations) show as one line. The **Other side** column names the accounts on the opposite side of each line's transaction, and **Both sides** opens that whole transaction in the [Day book](#the-day-book-both-sides-of-every-transaction) in a new browser tab.
- **Income by tax type:** set a tax type on income and gain accounts (Mapping tab → **Edit** → Ledger box): Interest, Dividend, STCG, LTCG, Business income, or Not taxable until realised. Each ledger statement then shows an **Income by tax type** panel with this period's and the year-to-date totals; accounts without a type are listed as "Not tagged". It is a fund-level summary for pass-through reporting.
- **Excel:** the download adds a **Ledger** sheet (every transaction behind each account) and an **Income by tax type** sheet.

## The Day book: both sides of every transaction

Ledger tab → **Day book** (**Journal report** on US sites; this page was called Transactions before 2026-11-13). Available while the ledger is on; with it off the button is greyed out. Read only: nothing on it is typed in or stored.

- **What it shows:** every transaction the ledger counts, one card each: the date, what happened (linked to the capital call, distribution, trade or journal), a line saying where it comes from, and its lines — **debits first, credits indented** — with notes such as *gross*, *paid (net)*, *tax withheld* or *offset account*, and the transaction's own total "Debits = credits". A totals card at the end shows all the debits and credits and **Balanced**.
- **Cards:** **All transactions**, **From CapHive records** (calls, collections, distributions, trades, the valuation change), **Uploaded entries**, **Journal vouchers**. Click one to show only that source.
- **Periods:** one click sets From and To to **This quarter**, **Last quarter**, **This financial year** or **Since ledger start date**, in the fund's own financial year; the one in use is highlighted.
- **Filters:** **From** and **To** (From never earlier than the day before the ledger start date, so the opening balance comes first; To defaults to today), **Source**, **Account**, **Search** (in what happened). 50 transactions a page.
- **One account's ledger (account ledger):** click an account name, or pick it in **Account**. Each row is a transaction that touches it, with its **Other side**, **Debit**, **Credit** and running **Balance**, ending on the Balance Sheet figure. A Source or Search filter only hides rows; each row still shows the true balance after it. **Both sides** opens that one transaction; **All accounts** goes back.
- **Valuations:** the change in the holdings' fair value minus cost is one transaction on the last date shown (Fair value adjustment against Change in unrealised gain), because valuations aren't itemised one by one.
- **Single-sided entry:** an uploaded entry whose account has no offset account has no other side here; its card says **Single-sided entry** and the totals show the difference.
- **Download Excel:** builds the file of exactly what the page shows — the same filters, every page — in the background. You get "Your Excel download is being prepared…", then an alert with a link (valid for one day) and the same file by email. From one account's ledger the file is that account's ledger with its running balance.

## Importing journals from Excel

Ledger tab → **Journal vouchers** → **Import from Excel**. It opens the standard upload page with a **How the journal import works** card and a **Sample upload format** link.

- **The sheet:** one row per journal line, with **Journal Ref**, **Date**, **Kind** (Payment, Adjustment or Opening balance), **Description**, **Account**, **Debit**, **Credit**. Rows with the same Journal Ref are one journal and must share its date, kind and description. Each line has its amount in Debit or in Credit, not both. Accounts are matched by name as on the Mapping tab, ignoring capitals and extra spaces.
- **Checks:** every rule of the journal form applies — the lines must balance, at least two lines, nothing before the ledger start date except the opening balance (once per fund, dated the day before it, balance-sheet accounts only).
- **Whole journal or nothing:** if any row of a journal is wrong, none of its rows is imported and every one of them says why in the upload's **Results** file. The other journals in the file are still imported.
- **After the upload:** the upload page counts the rows and failures; **View the imported journals** opens the vouchers list showing only that upload, each marked **Imported**. The imported journals are **Waiting for approval**; you are their preparer, so someone else approves them. Approvers tagged Fund accounting get one email and alert for the whole file.
- **Twice:** a Journal Ref already imported for the fund is refused, so uploading the same file again can't create the journals twice.
- **Attachments:** add them on each journal's page afterwards.

## Switching the ledger off

**Switch off** on the Overview. Draft statements regenerate from mapped entries only; locked statements keep their frozen figures; system accounts, rules and journals are kept, so switching on again restores everything.

## Worked example: Alpha AIF I goes live

Alpha AIF I (financial year April–March) goes live on 01/04/2026.

| Step | Who | What |
|---|---|---|
| 1 | CapHive support | Switches on Fund ledger for the firm |
| 2 | Meera | Sets Bank → HDFC Current A/c 0123 and the other system accounts |
| 3 | Meera | Setup wizard step 3: Professional fees **Paid from the bank**; Management fee **Owed** → Management fee payable |
| 4 | Meera | Ledger start date 01/04/2026; opening balance dated 31/03/2026: Bank 50, Investments – cost 400, Fair value adjustment 30, Payables 5, Unit capital 450, Accumulated P&L 25 (₹ lakh) |
| 5 | Ravi | Approves the opening balance |
| 6 | Meera | Switch on — refused: Cash In Hand is mapped to Bank. **Use as bank statement balance**, then Switch on again |
| 7 | Meera, Ravi | Fee paid on 10/06/2026: **New journal voucher** → **Quick fill: Management fee paid**, amount 4.72 → Management fee payable −4.72, Bank −4.72; Ravi approves |

## Who can do what

| Action | Read access | Update access | Update access + Approver |
|---|---|---|---|
| See the Ledger tab and journals | ✓ | ✓ | ✓ |
| Change settings, system accounts, rules; switch on/off | — | ✓ | ✓ |
| Create, edit, submit journals | — | ✓ | ✓ |
| Approve, reject, reverse journals | — | — | ✓ (not your own) |
| See the Day book; Download Excel | ✓ | ✓ | ✓ |
| Import journals from Excel | — | ✓ (with **Enable Import Uploads** on your user) | ✓ |
| Add, change or delete splits | — | ✓ | ✓ |

## Notifications

| What | Who is told |
|---|---|
| A journal is waiting for approval | Approvers tagged Fund accounting with edit access to the fund, except the people who prepared it |
| A journal is approved or rejected | The people who prepared it |
| The ledger is switched on or off | Users tagged Fund accounting who can see the fund |
| Journals imported from Excel are waiting for approval | The same approvers as a single journal, once for the whole file (email and in-app alert) |
| A Day book Excel download is ready | The person who clicked **Download Excel** (in-app alert with the link, and email) |
| A split is added, changed or deleted | No one; draft statements show it once regenerated |

Investors are never notified.

## Frequently Asked Questions

### Navigation and getting there

**Why don't I see the Ledger tab?**
Your firm doesn't have the Fund ledger feature yet; ask CapHive support. The tab also needs Financial Statements to be set up for the fund.

**Where can I see both sides of every transaction (the day book, or the transactions page)?**
Open the fund's Financial Statements, go to the **Ledger** tab and click **Day book** in the row of buttons under the tab bar (**Journal report** on US sites). Every transaction the ledger counts is listed with the accounts it debits and credits, for example a distribution as Distributions to unitholders on one side and Bank plus TDS payable on the other.

**Why is the Day book button greyed out (where did the Transactions button go)?**
The Day book (called Transactions before 2026-11-13) lists the ledger's transactions, and there are none while the ledger is off, so its button is greyed out with a tooltip. Switch the ledger on from the Overview first.

**Where do I import manual journals (journal vouchers) from Excel?**
On the **Journal vouchers** list (Ledger tab → **Journal vouchers**; **Journal entries** on US sites), click **Import from Excel**. It opens the standard upload page with a sample file and a card explaining how the import works.

**Why don't I see Import from Excel on the journals list?**
You need update access to the fund (as for **New journal**) and the **Enable Import Uploads** permission on your user, which a company admin turns on in the user's edit form.

**Where is the explanation of what CapHive fills itself and what is mine?**
On the Ledger tab's Overview, click **2-minute tour** in the blue box at the top (or the bulb icon in the **System accounts** card's header). **How CapHive fills your accounts** is a 13-step slideshow following one quarter, in your fund's own account names, showing what each event changes and why, and the Balance Sheet after each step.

**Where can I see how each CapHive event (capital call, distribution, trade) is recorded in the ledger (the posting rules)?**
Open the fund's Financial Statements, go to the **Ledger** tab's **Overview** and scroll to **Posting rules · how each event is recorded**. Each event is listed with the lines CapHive records for it, in your fund's own account names, the splits you have set up, and the events the ledger doesn't record (such as stock conversions).

**Where do Other Fees charged on a capital call (stamp duty, setup fees) go in the ledger?**
To the **Other fees collected** system account: the investor owes them with the call from its due date, and paying them clears what is owed. Set which of your accounts is Other fees collected under **System accounts** on the **Ledger** tab; it is needed only when a call since go-live charged Other Fees.

**Where is the trial balance of a ledger fund?**
Download the statements as Excel from the statement set's page, or click **Trial balance (Excel)** on the Overview's **This period** card: the **Trial balance** sheet lists every account with its opening, this period's debits and credits, and its closing. A locked set's **Audit support as locked** file has the same sheet as it stood at the lock.

**Where is the support for locked statements (audit support or close package)?**
On a locked statement set's page, click **Audit support as locked**. It opens the Excel filed when the set was locked: statements, checks with the lock reason, trial balance, the ledger lines behind every figure and every transaction since go-live.

**What are the buttons under the Ledger tab (Overview, Day book, Journal vouchers, Settings)?**
They switch between the ledger's pages. **Overview** has setup, Switch on/off, the period close and the posting rules; **Day book** lists every transaction with both sides; **Journal vouchers** lists the journals typed in or imported, with a count of those waiting for approval; **Settings** holds the ledger start date, fee treatment and bank statement balance (update access only).

**Why does the ledger say Journal entries, Cash or Journal report instead of Journal vouchers, Bank or Day book?**
You are on CapHive's US site, which uses US accounting words; the India site uses India's. The site decides, not your browser or firm. The table in [Terms in India and the US](#terms-in-india-and-the-us) lists each pair; your fund's own account names never change.

**Is a journal voucher the same as a manual journal or a journal entry?**
Yes. Journal voucher (JV) is the India site's name and journal entry (JE) the US site's for the same thing: lines typed in for something CapHive has no record of, approved by a second person. Their numbers read JV #12 or JE #12.

**Where do I see what is left to close this period?**
On the Ledger tab's **Overview**, the **This period** card (shown while the ledger is on) lists five steps for the newest statements since the ledger start date: bank reconciliation, journal vouchers approved, statements generated, checks and locked, each ticked or saying what to do.

### Creating, updating and managing the ledger

**How do I correct an approved journal?**
Click **Reverse** to create the opposite journal, get it approved, then enter the correct one. Approved journals are never edited.

**Why won't Save draft enable?**
The debits don't equal the credits yet, or there are fewer than two lines. The message under the lines shows both totals and the difference; check that each amount is in the right column — paying a bill is a debit on the payable and a credit on the bank.

**What does Use this template (start from a template) change?**
It only adds the template's accounts the fund doesn't have yet (names compared ignoring case and extra spaces), with their system accounts, offset accounts and tax types. Nothing you already have is changed.

**How do I rename the Bank account (or another system account's account)?**
On the Ledger tab's **System accounts** card, click **Rename** beside it. That opens the account's form; change **Account name** and save. The account stays the Bank; only its name on the statements changes.

**What is the difference between Change and Rename on the System accounts card?**
**Change** makes a different one of your accounts the system account, for example a new bank account. **Rename** keeps the same account and only gives it a new name.

**How do I add more accounts, such as a second bank account or GST payable?**
Add them as your own accounts on the Mapping tab with **Add account**. Use them in journal vouchers, as an offset account and as a mapping target. CapHive's own records (collections, distributions, trades) always use the one Bank system account.

**How do I import many journals at once from Excel?**
Click **Import from Excel** on the journals list, download the **Sample upload format**, fill one row per journal line (Journal Ref, Date, Kind, Description, Account, Debit, Credit) and upload it. Rows with the same Journal Ref become one journal.

**How do I fill the Debit and Credit columns in the journal import?**
Put each line's amount in **Debit** or **Credit**, never both, as a positive number. A debit raises an asset or expense or lowers a liability, capital or income; a credit does the opposite. A journal's debits must equal its credits.

**Can I import the opening balance from Excel?**
Yes. Use Kind **Opening balance**, date it the day before the ledger start date and use balance-sheet accounts only. A fund has one opening balance, so this works only if none exists yet.

**How do I see one account's transactions with a running balance (account ledger)?**
In the Day book, click the account's name or choose it under **Account**. Each row shows the other side, the debit or credit and the balance after it; the last balance is the Balance Sheet figure.

**How do I download the day book (transactions) to Excel?**
Set the filters in the Day book, then click **Download Excel**. The file holds exactly what the page shows, on every page. It is built in the background; a link arrives in an alert and by email.

**How do I see a whole transaction from a statement figure?**
Click the figure on the statement to open what's behind it, then click **Both sides** on a line. The Day book opens in a new browser tab showing only that transaction.

**How do I send carry kept back from a distribution to Carry payable instead of Fee payable?**
On the **Ledger** tab's Overview, under **Posting rules**, click **Split** on the distribution's **Other deductions** line. Choose **A fee, by name**, type the Expense fee's name (for example Carry Paid in distribution), choose **Carry payable** and save. Regenerate draft statements to see it.

**How do I split a distribution by a custom field, such as TDS recorded in a field?**
Click **Split** on the line the amount is part of (for TDS kept back, **Other deductions**), choose **A number custom field**, type the field's name as listed on the form's right-hand card, choose the account (TDS payable) and save. The field must hold numbers; a value bigger than the line is capped and the statements warn.

**How do I split distributions by a choice field such as Distribution Type?**
Click **Split** on the distribution's **Gross** line, choose **A choice custom field, by value**, type the field's name and the value (for example Return of capital), and choose a partners' capital account. Every payment with that value moves whole to that account; the others stay in Distributions.

**How do I change or delete a split?**
On the **Ledger** tab's Overview, under **Posting rules**, use the pencil next to the split to change it, or the bin to delete it after confirming. Deleting puts the amount back on the line it came from once draft statements are regenerated; locked statements don't change.

**How do I set up the ledger step by step (the setup wizard)?**
On the Ledger tab's **Overview**, click **Start setup** (or **Continue setup**). Six short screens follow: Accounts, System accounts, Offset accounts, Start date & bank, Opening balance, Review & switch on. Each saves when you click its main button, so you can leave and come back where you stopped.

**How do I create a missing system account?**
In the setup wizard's step 2, pick **+ Create new** in that system account's row and click **Save and continue**. If the fund already has an account of exactly that name and the right type it is used; otherwise a new one is created under its Balance Sheet heading. Rename it later with **Rename** on the Overview.

**How do I set the offset account (settles against) for many accounts at once?**
Open the setup wizard's step 3 (**Continue setup** on the Overview, or click the third dot in the wizard's progress bar). Each income or expense account has **Paid from the bank** or **Owed** with a payable; click **Save and continue**, or **All paid from the bank** to set every row to the Bank. A row with neither picked is left as it is.

**How do I enter a management fee payment or a TDS deposit quickly?**
Click **New journal voucher**, then a **Quick fill** button such as **Management fee paid** or **TDS deposited**. It fills the payable on the first line, the Bank on the second and the description; type the amount in the first **Debit** and it is copied to the second line's **Credit**. Check **What this does** under the lines, then **Save draft**.

**How do I show this quarter's transactions in the Day book?**
Click **This quarter** in the **Period** row above the filters; **Last quarter**, **This financial year** and **Since ledger start date** work the same way. Quarters follow the fund's own financial year, so for an April year this quarter in November is October to today.

### Why use the ledger

**Do I have to use the ledger to get financial statements?**
No. Statements work exactly as before without it. The ledger only adds the figures you would otherwise have to upload by hand.

**Why must the ledger start date (go-live) be the first day of a financial year?**
Year-to-date columns start at the financial year start. Going live mid-year would leave part of the year without ledger figures.

**Is a system account the same as a user's role?**
No. A system account says which of the fund's accounts CapHive uses as the Bank, the Drawdown receivable, the TDS payable and so on, so it knows where to write the other side of each transaction. A user's role (Approver, Company admin) decides what a person may do. They were called "roles" before 2026-11-11 and were renamed so the two are never confused.

**Why can't I add more system accounts?**
Each of the eleven exists because CapHive's own records fill it, for example collections always go to the Bank system account. A new one would never be filled. For anything else, add your own account on the Mapping tab.

**Why do I need my own accounts as well as the system accounts?**
The statements need a line for everything CapHive has no record of — audit and legal fees, interest, dividends, bills still owed, last year's profit. Your uploads and journal vouchers fill them.

**Why use the Day book instead of the drill-down?**
The drill-down shows one account's lines behind one figure. The Day book shows each transaction whole, every account it debits and credits, so you can see for example that a distribution paid the net from the bank and left the tax owed as TDS payable.

**Why import journals instead of typing them?**
A long opening balance or a quarter's payments from your accounting system can be uploaded in one go, with the same checks and the same approval as typed journals.

**Why use a split instead of a journal voucher to move an amount?**
A split applies to every event of that kind automatically, past and future, from what CapHive already records, and is never approved one by one. A journal is for one-off amounts CapHive has no record of. Use a split when the same kind of amount (carry, default interest, TDS in a field) recurs.

**Why are Other Fees on calls a liability (Other fees collected) and not income?**
Most of them are passed on: stamp duty to the government, setup and management fees to the manager, transaction fees to the bank. Counting them as income would overstate the fund's profit. Split the ones that are the fund's own income, such as default interest, to an income account by name.

### What happens when I …

**What happens if an expense account has no offset account (settles against)?**
Switching on is refused and the account is listed. Once the ledger is on, an account added later without a rule makes the Balance check fail, naming the account.

**What happens to my journals if I switch the ledger off?**
They are kept, but don't count in statements while the ledger is off. Switching on again brings them back.

**What happens when I import journals from Excel?**
Each balanced journal is saved and goes to **Waiting for approval**, with you as its preparer. Approvers tagged Fund accounting with edit access get one email and alert for the whole file. Nothing counts in statements until each journal is approved.

**What happens if one row of a journal in the import is wrong?**
That whole journal is left out and every one of its rows says why in the upload's **Results** file, for example "Lines don't balance". The other journals in the file are still imported.

**What happens if I upload the same journal file twice?**
Every journal whose Journal Ref was already imported for the fund is refused with "This Journal Ref was already imported", so nothing is created twice.

**What happens when I click Download Excel in the Day book?**
You see "Your Excel download is being prepared". The file is built in the background, so the page stays usable. When ready you get an alert with a link valid for one day, and the file by email.

**What happens to the Day book when I approve a journal voucher?**
The journal appears in the Day book from its date, with all its lines. Draft and waiting journals never appear there, as they don't count in statements.

**What happens when I add a split?**
From the ledger start date on, every event of that kind moves the split's amount from its line to the account you chose, on the same debit or credit side, so each transaction still balances and the Bank doesn't change. Draft statements show it once regenerated, and so do the Day book and drill-downs; locked statements don't change. No one is notified.

**What happens to a stock conversion in the ledger?**
Nothing is recorded: the converted shares carry the cost already paid for the original ones, so there is no second purchase and no bank movement. Their value still counts through the valuations.

**What happens when I lock statements that show a ledger warning?**
Lock opens a popup listing each warning (Distribution deductions, Negative distribution deductions, Splits that didn't fit) and asks why, in 10 to 500 characters, as for a bank reconciliation difference. The reason is shown on the locked statement and kept with its frozen figures. The Portfolio income reminder doesn't need a reason.

**What happens when I lock ledger statements?**
Besides freezing the figures, CapHive files an Excel of the statements as they stood — with the trial balance and every transaction — in a private folder, and the statement page offers it as **Audit support as locked**. Investors and advisors never see it. The next period's **Continuity** check compares its openings with this set's closings.

**What happens when I pick + Create new for a system account?**
CapHive uses your account of the right type already named with that system account's label (for example TDS payable), or creates it under its Balance Sheet heading. A name taken by an account of another type is reported and nothing is created for that row; the other rows are still saved. Draft statements change when regenerated; no one is notified.

**What happens when I save offset accounts in the setup wizard?**
Each chosen account's uploaded entries get their other side on the account you picked, from the next regeneration of draft statements. All the rows are saved together: if one can't be saved, none is, and the message says why. Locked statements don't change and no one is notified.

### Troubleshooting and edge cases

**Why can't I approve a journal I entered?**
Journals change the fund's figures, so a second person must approve them. Anyone who created or edited a journal can't approve it, even with the Approver role.

**Why can't I approve journals I imported from Excel?**
Uploading makes you their preparer, exactly as typing them would. Someone else with the Approver role and edit access to the fund must approve them.

**Why is Cash In Hand a conflict?**
With the ledger on, CapHive works out the bank balance itself. If uploaded cash were still mapped to Bank it would be counted twice. Use it as the bank statement balance instead, so it is compared with CapHive's figure.

**Why does the Balance check name an account?**
That income or expense account has no offset account, so its other side is missing. Set it in the setup wizard's step 3 or edit the account on the Mapping tab, choose where it settles, and regenerate.

**Why is the bank reconciliation (cash check) a warning?**
CapHive's bank balance differs from your bank statement balance. Usually a bank charge or stamp duty wasn't uploaded, or a payment was recorded twice. Upload or fix it and regenerate, or lock with a reason.

**Why can't I generate January to June?**
The period starts before the ledger start date and ends after it. Generate up to the day before the start date, or from it.

**Why does a drill-down have a line about holding values?**
Fair value adjustment and the change in unrealised gain come from the holdings' valuations, not from single transactions, so the change since the ledger start date shows as one line.

**Is the tax-type summary split by investor?**
Not yet. It gives fund-level totals; each investor's share still comes from the allocation run.

**Why does a transaction in the Day book say Single-sided entry (One side only)?**
It is an uploaded entry whose account has no offset account, so CapHive writes no other side. Set one on the account's form on the Mapping tab, unless its other side is another upload.

**Why does the Day book start on the day before the ledger start date?**
Nothing before the ledger start date counts; the opening balance, dated the day before it, stands in for it. An earlier From date is moved to that day.

**Why is the valuation change a single line in the Day book?**
The ledger works out the holdings' fair value minus cost as one change between two dates, not valuation by valuation, so it shows as one transaction on the last date shown.

**Why didn't my Day book (Transactions) Excel download arrive?**
It is built in the background; a large fund can take a few minutes. If an error alert says "Error generating the Day book download", it failed — click again, and if it repeats contact support.

**Why does the journal import say an account isn't one of this fund's accounts?**
The name in the Account column doesn't match any account on the fund's Mapping tab. Capitals and extra spaces are ignored, but spelling isn't; copy the name from the Mapping tab.

**Why did the journal import refuse rows with "its rows have different dates"?**
All rows with the same Journal Ref make one journal, so they must share one date, kind and description. Fix the rows, or give them different Journal Refs if they are separate journals.

**Why do the statements warn about Distribution deductions?**
Money was kept back from distributions that no Expense fee or split explains, so it sits in Fee payable as one amount. This happens when the net payable was uploaded without a breakdown, or tax was kept in a custom field. Set the deduction up as a fee on the distribution, or add a split: the warning's **Posting rules** button opens the place to add it.

**Why do the statements warn about Negative distribution deductions?**
A payment paid more than its gross after tax, so Fee payable goes down instead of up. It usually means an Expense fee picked up account entries stored with the opposite sign. Check the distribution's fees and their entries; splits don't apply to such a payment.

**Why does the warning Splits that didn't fit appear?**
A split asked to move more than its line had on some payment or trade, for example a custom field holding a value larger than the deductions. The split took what the line had and the rest stayed where it was; the warning names the split. Check the values in that field.

**Why do the statements warn about Portfolio income when I already uploaded the dividends?**
The warning is a reminder: the ledger doesn't read dividends or interest received from portfolio companies, so it can't tell whether you uploaded them as account entries or entered a journal. If you did, nothing is missing and Lock doesn't ask for a reason.

**Why didn't my split change the statements?**
Draft statements change only when regenerated, and locked ones never change. Also check the name: a fee split needs the fee's name as on the call or distribution, and a field split the field's name (not its label), holding numbers. Splits apply only to events on or after the ledger start date.

**Why does Other fees collected show as needed on the Ledger tab?**
A capital call since the ledger start date charged Other Fees, so the ledger needs an account to hold them; until it is set the Balance check fails by those fees. Click **Set** to choose an account or **Create account** to make one.

**Why can't I add a split?**
Adding, changing and deleting splits needs edit access to the fund; with read access you see the splits but not the **Split** buttons.

**Why does the Continuity check fail?**
Something dated in the previous, locked period changed after it was locked, so this period no longer starts where that one ended; the note names each account with both figures. Unlock, regenerate and relock the earlier period if the change belongs there, or reverse it and book an adjustment journal in this period.

**Why does the drill-down of a locked statement say its lines are worked out from today's records?**
Records in its period were corrected after the lock, so today's lines no longer add up to the locked figure and one line makes up the difference. The lines as locked are in **Audit support as locked** on the statement page.

**Why is the Audit support as locked button greyed out?**
The file is built in the background just after locking; it is usually ready within a minute. Refresh the page.

**Why does the trial balance have a Not itemised amount?**
Some of that account's figure comes from uploaded running-total entries, which aren't listed one by one. The Not itemised column holds that part so the row still agrees with the statements.

**Why is Switch on greyed out?**
Something in setup is still missing. Under the button, **Before you can switch on** lists each thing left — the ledger start date, a system account, an offset account, the approved opening balance, a conflict or a locked statement — each with a **Fix** link to the setup wizard step (or page) that fixes it.

**Why does the opening balance step say to choose the start date first?**
The opening balance is dated the day before the ledger start date, so it waits until that date is set. Choose it in the setup wizard's step 4, then come back to step 5.

**Why is Switch on the ledger greyed out on the wizard's last step?**
Something is still missing, usually the opening balance waiting for approval. The step lists each thing left with a **Fix** link; for the opening balance click **Remind approvers**, and come back when it is approved — the Overview's **Continue setup** brings you to this step.

**Why don't I see the Quick fill buttons on the journal form?**
They show only on a new Payment or Adjustment voucher, not on the opening balance or when editing, and each one only when the fund has the system accounts it uses (for example **TDS deposited** needs TDS payable and Bank).

**Why is a step on the This period card not ticked although I fixed it?**
The card reads what the statements last stored, so it changes only when the statements are regenerated. Regenerate the draft on the Statements tab and open the Overview again.

## Related Guides

- [Financial Statements](financial_statements_user_guide) — accounts, mapping, layout and generating statements
- [Approvals](approvals_user_guide) — the Approver role and maker–checker
- [Capital Calls](capital_calls_user_guide) — the calls and collections the ledger turns into Drawdown receivable and Bank
- [Capital Distributions](capital_distributions_user_guide) — the payments behind the Distributions, Bank and TDS payable lines
