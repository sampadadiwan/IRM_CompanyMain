# Fund Ledger User Guide

The fund ledger is an optional add-on to Financial Statements. When it is on, CapHive works out the other side of every transaction it already records — cash in the bank, money investors owe, fees owed to the manager, tax withheld — so a fund's Balance Sheet balances without uploading those figures by hand. Things CapHive has no record of (the opening balance, paying a bill, depositing TDS) are entered as manual journals that a second person approves.

> **Where to find it:** Sidebar → [**Funds → Funds**](/funds) → open the fund → **Financials ▾ → Statements** (or **Actions → Account Entries → Financial Statements**) → **Ledger** tab. From there: **Transactions** (every transaction with both sides, **Download Excel**) and **Manual journals** (**New journal**, **Import from Excel**). The tab appears only when CapHive support has switched on **Fund ledger** for your firm. Viewing needs read access to the fund; changing settings, system accounts and journals needs update access; approving journals also needs the **Approver** role.

---

## Table of Contents

1. [What this is for](#what-this-is-for)
2. [The idea in plain words](#the-idea-in-plain-words)
3. [Key terms](#key-terms)
4. [Before you start](#before-you-start)
5. [Setting up a fund (once)](#setting-up-a-fund-once)
6. [Switching the ledger on](#switching-the-ledger-on)
7. [Manual journals](#manual-journals)
8. [How the figures are worked out](#how-the-figures-are-worked-out)
9. [The cash check and locking](#the-cash-check-and-locking)
10. [Splits: more detail than the fixed rules](#splits-more-detail-than-the-fixed-rules)
11. [Drill-down and income by tax type](#drill-down-and-income-by-tax-type)
12. [The Transactions page: both sides of every transaction](#the-transactions-page-both-sides-of-every-transaction)
13. [Importing journals from Excel](#importing-journals-from-excel)
14. [Switching the ledger off](#switching-the-ledger-off)
15. [Worked example: Alpha AIF I goes live](#worked-example-alpha-aif-i-goes-live)
16. [Who can do what](#who-can-do-what)
17. [Notifications](#notifications)
18. [Frequently Asked Questions](#frequently-asked-questions)
19. [Related Guides](#related-guides)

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
| **Go-live** | The first day of a financial year from which the ledger counts. Everything before it comes from the opening balance |
| **System account** | Which of the fund's own accounts plays a fixed part: Bank, Drawdown receivable, Contributions, TDS payable and so on. CapHive fills these accounts itself from its records and journals. There are eleven (Other fees collected was added for fees charged on top of calls), and the list is fixed: you choose which account is each one and what it is called. Not to be confused with a user's role (Approver, Company admin), which controls what a person may do |
| **Your accounts** | Every other statement account — expenses, income, payables, extra assets, capital lines. They hold what CapHive has no record of, and are filled only by your uploads (mapping rule + settles against), manual journals and your splits |
| **Split** | Your rule that moves part of one line CapHive records (e.g. the carry kept back from a distribution) to an account you pick (Carry payable). The line gives up exactly what the split takes, so the transaction still balances |
| **Transaction** | One event with all its lines: a collection, a distribution, a trade, one uploaded entry with its other side, one journal. Its debits always equal its credits |
| **Debit / Credit** | The two sides of a transaction. A debit is an asset or expense going up, or a liability, capital or income going down; a credit is the opposite. The Transactions page and the journal import use them; statements and the journal form show signed amounts instead |
| **Settles against** | For an income or expense account: where its other side goes — the bank (paid straight away) or a payable (paid later) |
| **Manual journal** | Lines (account and amount) typed in for something CapHive has no record of. They must balance and need a second person's approval |
| **Opening balance** | The journal holding the fund's Balance Sheet on the day before go-live |
| **Conflict** | A mapping rule that sends uploaded entries to an account the ledger now fills itself, which would count them twice |

## Before you start

- Financial Statements is set up for the fund (accounts, mapping, layout).
- You have the fund's audited Balance Sheet for the day before go-live.
- A second person with the **Approver** role and edit access to the fund, to approve journals.
- Optional: you upload the bank statement balance each period as an account entry (for example "Cash In Hand"), so it can be compared with CapHive's bank figure.

## Setting up a fund (once)

The **Setup** card on the Ledger tab lists five steps; each shows ✓ when done.

1. **Chart of accounts** — the fund's statement accounts, as on the Mapping tab. To start quickly, use **Start from template** (Indian AIF, or VC / PE US GAAP) or **Copy from fund** (another fund of your firm you can edit). Accounts the fund already has are skipped, system accounts already assigned are kept, and mapping rules and journals are never copied.
2. **System accounts** — on the **System accounts** card, click **Set** next to each system account and pick one of the fund's accounts of the right type (Bank must be an asset account, TDS payable a liability). **Create account** makes a new account with the standard name if none fits. System accounts the fund doesn't need yet show "Not needed yet". Once set, **Change** uses a different account as that system account, and **Rename** keeps the account and gives it a new name (for example "HDFC Bank A123456"). The bulb icon on the card's header opens **How CapHive fills your accounts**: a step-by-step slideshow that follows one fund through a quarter — a call, payments, a purchase, a sale, a distribution, bills, a journal, a revaluation — showing which accounts each event changes and why, with the Balance Sheet after every step, then what is fixed and what is yours.
3. **Settles against** — open each income and expense account on the Mapping tab (**Edit**) and choose, in the **Ledger** box, where its other side goes. Bank for bills paid straight away; a payable for bills paid later.
4. **Go-live** — **Edit** on the Go-live row: the first day of a financial year, how fees called with capital are treated, and which account entry is the bank statement balance.
5. **Opening balance** — **Enter opening balance**: one line per balance-sheet account from the audited Balance Sheet, dated the day before go-live. Submit it; another approver approves it.

## Switching the ledger on

Click **Switch on** on the Ledger tab. It stays disabled, with the reason in its tooltip, until every setup step is done. If something still blocks it, the page lists:

- **Conflicts** — a mapping rule feeding a balance-sheet account or the realised / unrealised gain accounts. Click **Exclude**, or for a rule feeding Bank (for example Cash In Hand) **Use as bank statement balance**, which keeps the entry for the cash comparison instead of counting it as cash.
- **Accounts without a settles-against rule** — click **Set rule**.
- **Locked statements after go-live** — unlock them first; switching on would change their figures.

Once on, regenerate any draft statements to see the derived figures. Users tagged Fund accounting get an email and an in-app alert.

## Manual journals

Open **Manual journals** from the Ledger tab.

- **New journal**: pick the date, kind (Payment, Adjustment, Opening balance) and description, then the lines. Put each line's amount in **Debit** or **Credit**: a debit raises an asset or expense and lowers a liability, partners' capital or income; a credit does the opposite. Under each account the form says which way it moves. The line under the table compares the debits with the credits; **Save draft** is disabled until they are equal. The journal's page shows the same Debit and Credit columns.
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
| Expense or income entry | Its account's settles-against account (Bank, or a payable) |
| Capital call (due date) | Drawdown receivable up by the call and any **Other Fees** charged with it, Contributions up by the call, **Other fees collected** up by the Other Fees |
| Collection (payment date) | Bank up, Drawdown receivable down |
| Distribution payment (completed, payment date) | Distributions down by the gross amount, Bank down by the net paid, TDS payable up by the tax withheld, Contributions up by any amount reinvested, Fee payable up by any other deductions (Expense fees) |
| Purchase | Investments at cost up, Bank down |
| Sale | Bank up by the proceeds, Investments at cost down by the cost sold, Realised gain for the difference |
| Valuation | Fair value adjustment and Change in unrealised gain move together |
| Approved manual journal | As typed |
| Stock conversion | Nothing: the converted shares carry the cost already paid for the original ones |
| Dividends or interest from portfolio companies | Nothing: upload them as account entries or enter a journal (the statements warn when there are any) |

The Ledger tab shows the same table for your fund, in its own account names: **How each event is recorded**.

Entries and records dated before go-live don't count; the opening balance stands in for them. A period that starts before go-live and ends after it can't be generated: generate up to the day before go-live, or from go-live.

## The cash check and locking

With a bank statement balance set up (Ledger tab → Go-live → Edit), every statement shows a **Cash check**: CapHive's bank figure against the latest bank statement balance entry on or before the period end.

- **Passed**: they agree to within one unit.
- **Warning**: they differ. The message says whether there is more or less cash than CapHive expects. Click the bank line to see every transaction behind it.
- **Skipped**: no bank statement balance is set up, or none was uploaded for the period.

A warning doesn't stop you locking, but **Lock** asks why (10–500 characters). The reason is shown on the locked statement, printed with the checks in the PDF and the Excel, and kept with its frozen figures.

- **Continuity:** every balance-sheet account's opening must equal its closing in the locked statements that end the day before. If something dated in a locked period is corrected after the lock, the next period's **Continuity** check fails, names the accounts with both figures, and Lock stays disabled until you decide where the difference belongs: unlock, regenerate and relock the earlier period, or reverse the correction and book an adjustment journal in the current one. It is skipped for the first period, or when the previous one isn't locked.
- **Ledger support as locked:** locking files an Excel of the statements as they stood — the statements, checks with the lock reason, the trial balance, every figure's ledger lines and every transaction since go-live — with the locked set. Open it with **Ledger support as locked** on the statement page. It never changes, even if records are corrected later; the drill-down of a locked set that changed since says its lines are worked out from today's records and links the file.
- **Trial balance:** the statements Excel has a **Trial balance** sheet: for every account its opening, this period's debits and credits, and its closing, with totals that balance. A **Not itemised** column holds anything the transactions don't list one by one (uploaded running totals), so each row agrees with the statements.

The statements also warn about what the ledger can't get right on its own (Checks panel → **Warnings**; each has a tooltip, and **How checks work** explains them):

| Warning | What it means | What to do |
|---|---|---|
| **Distribution deductions** | Money kept back from distributions that no Expense fee or split explains sits in Fee payable as one amount | Set the deduction up as a fee on the distribution, or add a [split](#splits-more-detail-than-the-fixed-rules) |
| **Negative distribution deductions** | A payment paid more than gross after tax, so Fee payable went down | Check the sign of the Expense fees' account entries |
| **Splits that didn't fit** | A split asked to move more than its line had; the rest stayed where it was | Check the values in the split's field |
| **Portfolio income** | Dividends or interest received from portfolio companies, which the ledger doesn't read | Make sure each is uploaded as an account entry or entered as a journal |

Lock asks for a reason with any of the first three, exactly as for a cash difference; **Portfolio income** is a reminder only.

## Splits: more detail than the fixed rules

Ledger tab → **How each event is recorded**. Every event CapHive records is listed with its lines in your account names. Under the lines you can split, **Add split** moves part of that line to an account you pick.

- **Lines you can split:** a capital call's **Other Fees**; a distribution's **Gross**, **Tax withheld** or **Other deductions (Expense fees)**; a purchase's or a sale's bank amount.
- **How much moves:** **A fee, by name** — that fee's amount on each remittance or payment (Other Fees, Tax and Expense fees only); **A number custom field** — the field's value on each record (e.g. an exit cost on a sale); **A choice custom field, by value** — the whole line of every record with that value (e.g. Distribution Type = Return of capital).
- **It always balances:** the line gives up exactly what the split takes, on the same debit or credit side, so the Bank doesn't change. A split never takes more than its line has; the rest stays and the statements warn (**Splits that didn't fit**).
- **When it applies:** to every event of that kind from go-live, once draft statements are regenerated. Locked statements don't change. Edit or delete a split from the same card.
- **Example:** carry kept back from a distribution is an Expense fee "Carry Paid in distribution". Without a split it goes to Fee payable with the manager's fees. Split **Other deductions** by that fee to **Carry payable**: Carry payable shows what is owed to the GP; when it is paid, a manual journal clears it.
- **Other Fees on calls** (stamp duty, setup fees, default interest) go to the **Other fees collected** system account — passed on, not income. Split the ones that are the fund's own income (default interest) to an income account by name.

## Drill-down and income by tax type

- **Drill-down:** on a ledger statement, every figure of an account is a link. Click it to see every transaction behind it — the opening balance, collections, purchases, sales, distributions, journals and entries — each linked to its record. The total is the figure on the statement. Changes in holding values (valuations) show as one line. The **Other side** column names the accounts on the opposite side of each line's transaction, and **Both sides** opens that whole transaction on the [Transactions page](#the-transactions-page-both-sides-of-every-transaction) in a new browser tab.
- **Income by tax type:** set a tax type on income and gain accounts (Mapping tab → **Edit** → Ledger box): Interest, Dividend, STCG, LTCG, Business income, or Not taxable until realised. Each ledger statement then shows an **Income by tax type** panel with this period's and the year-to-date totals; accounts without a type are listed as "Not tagged". It is a fund-level summary for pass-through reporting.
- **Excel:** the download adds a **Ledger** sheet (every transaction behind each account) and an **Income by tax type** sheet.

## The Transactions page: both sides of every transaction

Ledger tab → **Transactions** (or the **Every transaction** card). Shown while the ledger is on. Read only: nothing on it is typed in or stored.

- **What it shows:** every transaction the ledger counts, one card each: the date, what happened (linked to the capital call, distribution, trade or journal), a line saying where it comes from, and its lines — **debits first, credits indented** — with notes such as *gross*, *paid (net)*, *tax withheld* or *settles against*, and the transaction's own total "Debits = credits". A totals card at the end shows all the debits and credits and **Balanced**.
- **Cards:** **All transactions**, **From CapHive records** (calls, collections, distributions, trades, the valuation change), **Uploaded entries**, **Manual journals**. Click one to show only that source.
- **Filters:** **From** and **To** (From never earlier than the day before go-live, so the opening balance comes first; To defaults to today), **Source**, **Account**, **Search** (in what happened). 50 transactions a page.
- **One account's ledger:** click an account name, or pick it in **Account**. Each row is a transaction that touches it, with its **Other side**, **Debit**, **Credit** and running **Balance**, ending on the Balance Sheet figure. A Source or Search filter only hides rows; each row still shows the true balance after it. **Both sides** opens that one transaction; **All accounts** goes back.
- **Valuations:** the change in the holdings' fair value minus cost is one transaction on the last date shown (Fair value adjustment against Change in unrealised gain), because valuations aren't itemised one by one.
- **One side only:** an uploaded entry whose account has no settles-against account has no other side here; its card says **One side only** and the totals show the difference.
- **Download Excel:** builds the file of exactly what the page shows — the same filters, every page — in the background. You get "Your Excel download is being prepared…", then an alert with a link (valid for one day) and the same file by email. From one account's ledger the file is that account's ledger with its running balance.

## Importing journals from Excel

Ledger tab → **Manual journals** → **Import from Excel**. It opens the standard upload page with a **How the journal import works** card and a **Sample upload format** link.

- **The sheet:** one row per journal line, with **Journal Ref**, **Date**, **Kind** (Payment, Adjustment or Opening balance), **Description**, **Account**, **Debit**, **Credit**. Rows with the same Journal Ref are one journal and must share its date, kind and description. Each line has its amount in Debit or in Credit, not both. Accounts are matched by name as on the Mapping tab, ignoring capitals and extra spaces.
- **Checks:** every rule of the journal form applies — the lines must balance, at least two lines, nothing before go-live except the opening balance (once per fund, dated the day before go-live, balance-sheet accounts only).
- **Whole journal or nothing:** if any row of a journal is wrong, none of its rows is imported and every one of them says why in the upload's **Results** file. The other journals in the file are still imported.
- **After the upload:** the upload page counts the rows and failures; **View the imported journals** opens the journals list showing only that upload, each marked **Imported**. The imported journals are **Waiting for approval**; you are their preparer, so someone else approves them. Approvers tagged Fund accounting get one email and alert for the whole file.
- **Twice:** a Journal Ref already imported for the fund is refused, so uploading the same file again can't create the journals twice.
- **Attachments:** add them on each journal's page afterwards.

## Switching the ledger off

**Switch off** on the Ledger tab. Draft statements regenerate from mapped entries only; locked statements keep their frozen figures; system accounts, rules and journals are kept, so switching on again restores everything.

## Worked example: Alpha AIF I goes live

Alpha AIF I (financial year April–March) goes live on 01/04/2026.

| Step | Who | What |
|---|---|---|
| 1 | CapHive support | Switches on Fund ledger for the firm |
| 2 | Meera | Sets Bank → HDFC Current A/c 0123 and the other system accounts |
| 3 | Meera | Professional fees settles against Bank; Management fee against Management fee payable |
| 4 | Meera | Go-live 01/04/2026; opening balance dated 31/03/2026: Bank 50, Investments – cost 400, Fair value adjustment 30, Payables 5, Unit capital 450, Accumulated P&L 25 (₹ lakh) |
| 5 | Ravi | Approves the opening balance |
| 6 | Meera | Switch on — refused: Cash In Hand is mapped to Bank. **Use as bank statement balance**, then Switch on again |
| 7 | Meera, Ravi | Fee paid on 10/06/2026: journal Management fee payable −4.72, Bank −4.72; Ravi approves |

## Who can do what

| Action | Read access | Update access | Update access + Approver |
|---|---|---|---|
| See the Ledger tab and journals | ✓ | ✓ | ✓ |
| Change settings, system accounts, rules; switch on/off | — | ✓ | ✓ |
| Create, edit, submit journals | — | ✓ | ✓ |
| Approve, reject, reverse journals | — | — | ✓ (not your own) |
| See the Transactions page; Download Excel | ✓ | ✓ | ✓ |
| Import journals from Excel | — | ✓ (with **Enable Import Uploads** on your user) | ✓ |
| Add, change or delete splits | — | ✓ | ✓ |

## Notifications

| What | Who is told |
|---|---|
| A journal is waiting for approval | Approvers tagged Fund accounting with edit access to the fund, except the people who prepared it |
| A journal is approved or rejected | The people who prepared it |
| The ledger is switched on or off | Users tagged Fund accounting who can see the fund |
| Journals imported from Excel are waiting for approval | The same approvers as a single journal, once for the whole file (email and in-app alert) |
| A Transactions Excel download is ready | The person who clicked **Download Excel** (in-app alert with the link, and email) |
| A split is added, changed or deleted | No one; draft statements show it once regenerated |

Investors are never notified.

## Frequently Asked Questions

### Navigation and getting there

**Why don't I see the Ledger tab?**
Your firm doesn't have the Fund ledger feature yet; ask CapHive support. The tab also needs Financial Statements to be set up for the fund.

**Where can I see both sides of every transaction (the day book)?**
Open the fund's Financial Statements, go to the **Ledger** tab and click **Transactions**. Every transaction the ledger counts is listed with the accounts it debits and credits, for example a distribution as Distributions to unitholders on one side and Bank plus TDS payable on the other.

**Why don't I see the Transactions button on the Ledger tab?**
It shows only while the ledger is on, because with it off there are no ledger transactions to list. Switch the ledger on first; the page itself says "The ledger is off for this fund" if opened then.

**Where do I import manual journals from Excel?**
On the **Manual journals** list (Ledger tab → **Manual journals**), click **Import from Excel**. It opens the standard upload page with a sample file and a card explaining how the import works.

**Why don't I see Import from Excel on the journals list?**
You need update access to the fund (as for **New journal**) and the **Enable Import Uploads** permission on your user, which a company admin turns on in the user's edit form.

**Where is the explanation of what CapHive fills itself and what is mine?**
On the Ledger tab, click the bulb icon in the **System accounts** card's header. **How CapHive fills your accounts** is a 13-step slideshow following one quarter, in your fund's own account names, showing what each event changes and why, and the Balance Sheet after each step.

**Where can I see how each CapHive event (capital call, distribution, trade) is recorded in the ledger?**
Open the fund's Financial Statements, go to the **Ledger** tab and scroll to **How each event is recorded**. Each event is listed with the lines CapHive records for it, in your fund's own account names, the splits you have set up, and the events the ledger doesn't record (such as stock conversions).

**Where do Other Fees charged on a capital call (stamp duty, setup fees) go in the ledger?**
To the **Other fees collected** system account: the investor owes them with the call from its due date, and paying them clears what is owed. Set which of your accounts is Other fees collected under **System accounts** on the **Ledger** tab; it is needed only when a call since go-live charged Other Fees.

**Where is the trial balance of a ledger fund?**
Download the statements as Excel from the statement set's page: the **Trial balance** sheet lists every account with its opening, this period's debits and credits, and its closing. A locked set's **Ledger support as locked** file has the same sheet as it stood at the lock.

**Where is the support for locked statements?**
On a locked statement set's page, click **Ledger support as locked**. It opens the Excel filed when the set was locked: statements, checks with the lock reason, trial balance, the ledger lines behind every figure and every transaction since go-live.

### Creating, updating and managing the ledger

**How do I correct an approved journal?**
Click **Reverse** to create the opposite journal, get it approved, then enter the correct one. Approved journals are never edited.

**Why won't Save draft enable?**
The debits don't equal the credits yet, or there are fewer than two lines. The message under the lines shows both totals and the difference; check that each amount is in the right column — paying a bill is a debit on the payable and a credit on the bank.

**What does Start from template change?**
It only adds the template's accounts the fund doesn't have yet (names compared ignoring case and extra spaces), with their system accounts, settles-against rules and tax types. Nothing you already have is changed.

**How do I rename the Bank account (or another system account's account)?**
On the Ledger tab's **System accounts** card, click **Rename** beside it. That opens the account's form; change **Account name** and save. The account stays the Bank; only its name on the statements changes.

**What is the difference between Change and Rename on the System accounts card?**
**Change** makes a different one of your accounts the system account, for example a new bank account. **Rename** keeps the same account and only gives it a new name.

**How do I add more accounts, such as a second bank account or GST payable?**
Add them as your own accounts on the Mapping tab with **Add account**. Use them in manual journals, as a settles-against account and as a mapping target. CapHive's own records (collections, distributions, trades) always use the one Bank system account.

**How do I import many journals at once from Excel?**
Click **Import from Excel** on the journals list, download the **Sample upload format**, fill one row per journal line (Journal Ref, Date, Kind, Description, Account, Debit, Credit) and upload it. Rows with the same Journal Ref become one journal.

**How do I fill the Debit and Credit columns in the journal import?**
Put each line's amount in **Debit** or **Credit**, never both, as a positive number. A debit raises an asset or expense or lowers a liability, capital or income; a credit does the opposite. A journal's debits must equal its credits.

**Can I import the opening balance from Excel?**
Yes. Use Kind **Opening balance**, date it the day before go-live and use balance-sheet accounts only. A fund has one opening balance, so this works only if none exists yet.

**How do I see one account's transactions with a running balance?**
On the Transactions page, click the account's name or choose it under **Account**. Each row shows the other side, the debit or credit and the balance after it; the last balance is the Balance Sheet figure.

**How do I download the transactions to Excel?**
Set the filters on the Transactions page, then click **Download Excel**. The file holds exactly what the page shows, on every page. It is built in the background; a link arrives in an alert and by email.

**How do I see a whole transaction from a statement figure?**
Click the figure on the statement to open what's behind it, then click **Both sides** on a line. The Transactions page opens in a new browser tab showing only that transaction.

**How do I send carry kept back from a distribution to Carry payable instead of Fee payable?**
On the **Ledger** tab, under **How each event is recorded**, click **Add split** below the distribution's **Other deductions** line. Choose **A fee, by name**, type the Expense fee's name (for example Carry Paid in distribution), choose **Carry payable** and save. Regenerate draft statements to see it.

**How do I split a distribution by a custom field, such as TDS recorded in a field?**
Click **Add split** below the line the amount is part of (for TDS kept back, **Other deductions**), choose **A number custom field**, type the field's name as listed on the form's right-hand card, choose the account (TDS payable) and save. The field must hold numbers; a value bigger than the line is capped and the statements warn.

**How do I split distributions by a choice field such as Distribution Type?**
Click **Add split** below the distribution's **Gross** line, choose **A choice custom field, by value**, type the field's name and the value (for example Return of capital), and choose a partners' capital account. Every payment with that value moves whole to that account; the others stay in Distributions.

**How do I change or delete a split?**
On the **Ledger** tab, under **How each event is recorded**, use the pencil next to the split to change it, or the bin to delete it after confirming. Deleting puts the amount back on the line it came from once draft statements are regenerated; locked statements don't change.

### Why use the ledger

**Do I have to use the ledger to get financial statements?**
No. Statements work exactly as before without it. The ledger only adds the figures you would otherwise have to upload by hand.

**Why must go-live be the first day of a financial year?**
Year-to-date columns start at the financial year start. Going live mid-year would leave part of the year without ledger figures.

**Is a system account the same as a user's role?**
No. A system account says which of the fund's accounts CapHive uses as the Bank, the Drawdown receivable, the TDS payable and so on, so it knows where to write the other side of each transaction. A user's role (Approver, Company admin) decides what a person may do. They were called "roles" before 2026-11-11 and were renamed so the two are never confused.

**Why can't I add more system accounts?**
Each of the eleven exists because CapHive's own records fill it, for example collections always go to the Bank system account. A new one would never be filled. For anything else, add your own account on the Mapping tab.

**Why do I need my own accounts as well as the system accounts?**
The statements need a line for everything CapHive has no record of — audit and legal fees, interest, dividends, bills still owed, last year's profit. Your uploads and manual journals fill them.

**Why use the Transactions page instead of the drill-down?**
The drill-down shows one account's lines behind one figure. The Transactions page shows each transaction whole, every account it debits and credits, so you can see for example that a distribution paid the net from the bank and left the tax owed as TDS payable.

**Why import journals instead of typing them?**
A long opening balance or a quarter's payments from your accounting system can be uploaded in one go, with the same checks and the same approval as typed journals.

**Why use a split instead of a manual journal to move an amount?**
A split applies to every event of that kind automatically, past and future, from what CapHive already records, and is never approved one by one. A journal is for one-off amounts CapHive has no record of. Use a split when the same kind of amount (carry, default interest, TDS in a field) recurs.

**Why are Other Fees on calls a liability (Other fees collected) and not income?**
Most of them are passed on: stamp duty to the government, setup and management fees to the manager, transaction fees to the bank. Counting them as income would overstate the fund's profit. Split the ones that are the fund's own income, such as default interest, to an income account by name.

### What happens when I …

**What happens if an expense account has no settles-against rule?**
Switching on is refused and the account is listed. Once the ledger is on, an account added later without a rule makes the Balance check fail, naming the account.

**What happens to my journals if I switch the ledger off?**
They are kept, but don't count in statements while the ledger is off. Switching on again brings them back.

**What happens when I import journals from Excel?**
Each balanced journal is saved and goes to **Waiting for approval**, with you as its preparer. Approvers tagged Fund accounting with edit access get one email and alert for the whole file. Nothing counts in statements until each journal is approved.

**What happens if one row of a journal in the import is wrong?**
That whole journal is left out and every one of its rows says why in the upload's **Results** file, for example "Lines don't balance". The other journals in the file are still imported.

**What happens if I upload the same journal file twice?**
Every journal whose Journal Ref was already imported for the fund is refused with "This Journal Ref was already imported", so nothing is created twice.

**What happens when I click Download Excel on the Transactions page?**
You see "Your Excel download is being prepared". The file is built in the background, so the page stays usable. When ready you get an alert with a link valid for one day, and the file by email.

**What happens to the Transactions page when I approve a journal?**
The journal appears on the Transactions page from its date, with all its lines. Draft and waiting journals never appear there, as they don't count in statements.

**What happens when I add a split?**
From go-live on, every event of that kind moves the split's amount from its line to the account you chose, on the same debit or credit side, so each transaction still balances and the Bank doesn't change. Draft statements show it once regenerated, and so do the Transactions page and drill-downs; locked statements don't change. No one is notified.

**What happens to a stock conversion in the ledger?**
Nothing is recorded: the converted shares carry the cost already paid for the original ones, so there is no second purchase and no bank movement. Their value still counts through the valuations.

**What happens when I lock statements that show a ledger warning?**
Lock opens a popup listing each warning (Distribution deductions, Negative distribution deductions, Splits that didn't fit) and asks why, in 10 to 500 characters, as for a cash difference. The reason is shown on the locked statement and kept with its frozen figures. The Portfolio income reminder doesn't need a reason.

**What happens when I lock ledger statements?**
Besides freezing the figures, CapHive files an Excel of the statements as they stood — with the trial balance and every transaction — in a private folder, and the statement page offers it as **Ledger support as locked**. Investors and advisors never see it. The next period's **Continuity** check compares its openings with this set's closings.

### Troubleshooting and edge cases

**Why can't I approve a journal I entered?**
Journals change the fund's figures, so a second person must approve them. Anyone who created or edited a journal can't approve it, even with the Approver role.

**Why can't I approve journals I imported from Excel?**
Uploading makes you their preparer, exactly as typing them would. Someone else with the Approver role and edit access to the fund must approve them.

**Why is Cash In Hand a conflict?**
With the ledger on, CapHive works out the bank balance itself. If uploaded cash were still mapped to Bank it would be counted twice. Use it as the bank statement balance instead, so it is compared with CapHive's figure.

**Why does the Balance check name an account?**
That income or expense account has no settles-against rule, so its other side is missing. Edit the account on the Mapping tab, choose where it settles, and regenerate.

**Why is the cash check a warning?**
CapHive's bank balance differs from your bank statement balance. Usually a bank charge or stamp duty wasn't uploaded, or a payment was recorded twice. Upload or fix it and regenerate, or lock with a reason.

**Why can't I generate January to June?**
The period starts before the ledger's go-live and ends after it. Generate up to the day before go-live, or from go-live.

**Why does a drill-down have a line about holding values?**
Fair value adjustment and the change in unrealised gain come from the holdings' valuations, not from single transactions, so the change since go-live shows as one line.

**Is the tax-type summary split by investor?**
Not yet. It gives fund-level totals; each investor's share still comes from the allocation run.

**Why does a transaction on the Transactions page say One side only?**
It is an uploaded entry whose account has no settles-against account, so CapHive writes no other side. Set one on the account's form on the Mapping tab, unless its other side is another upload.

**Why does the Transactions page start on the day before go-live?**
Nothing before go-live counts; the opening balance, dated the day before go-live, stands in for it. An earlier From date is moved to that day.

**Why is the valuation change a single line on the Transactions page?**
The ledger works out the holdings' fair value minus cost as one change between two dates, not valuation by valuation, so it shows as one transaction on the last date shown.

**Why didn't my Transactions Excel download arrive?**
It is built in the background; a large fund can take a few minutes. If an error alert says "Error generating the Transactions download", it failed — click again, and if it repeats contact support.

**Why does the journal import say an account isn't one of this fund's accounts?**
The name in the Account column doesn't match any account on the fund's Mapping tab. Capitals and extra spaces are ignored, but spelling isn't; copy the name from the Mapping tab.

**Why did the journal import refuse rows with "its rows have different dates"?**
All rows with the same Journal Ref make one journal, so they must share one date, kind and description. Fix the rows, or give them different Journal Refs if they are separate journals.

**Why do the statements warn about Distribution deductions?**
Money was kept back from distributions that no Expense fee or split explains, so it sits in Fee payable as one amount. This happens when the net payable was uploaded without a breakdown, or tax was kept in a custom field. Set the deduction up as a fee on the distribution, or add a split from the **Ledger** tab.

**Why do the statements warn about Negative distribution deductions?**
A payment paid more than its gross after tax, so Fee payable goes down instead of up. It usually means an Expense fee picked up account entries stored with the opposite sign. Check the distribution's fees and their entries; splits don't apply to such a payment.

**Why does the warning Splits that didn't fit appear?**
A split asked to move more than its line had on some payment or trade, for example a custom field holding a value larger than the deductions. The split took what the line had and the rest stayed where it was; the warning names the split. Check the values in that field.

**Why do the statements warn about Portfolio income when I already uploaded the dividends?**
The warning is a reminder: the ledger doesn't read dividends or interest received from portfolio companies, so it can't tell whether you uploaded them as account entries or entered a journal. If you did, nothing is missing and Lock doesn't ask for a reason.

**Why didn't my split change the statements?**
Draft statements change only when regenerated, and locked ones never change. Also check the name: a fee split needs the fee's name as on the call or distribution, and a field split the field's name (not its label), holding numbers. Splits apply only to events on or after go-live.

**Why does Other fees collected show as needed on the Ledger tab?**
A capital call since go-live charged Other Fees, so the ledger needs an account to hold them; until it is set the Balance check fails by those fees. Click **Set** to choose an account or **Create account** to make one.

**Why can't I add a split?**
Adding, changing and deleting splits needs edit access to the fund; with read access you see the splits but not the **Add split** button.

**Why does the Continuity check fail?**
Something dated in the previous, locked period changed after it was locked, so this period no longer starts where that one ended; the note names each account with both figures. Unlock, regenerate and relock the earlier period if the change belongs there, or reverse it and book an adjustment journal in this period.

**Why does the drill-down of a locked statement say its lines are worked out from today's records?**
Records in its period were corrected after the lock, so today's lines no longer add up to the locked figure and one line makes up the difference. The lines as locked are in **Ledger support as locked** on the statement page.

**Why is the Ledger support as locked button greyed out?**
The file is built in the background just after locking; it is usually ready within a minute. Refresh the page.

**Why does the trial balance have a Not itemised amount?**
Some of that account's figure comes from uploaded running-total entries, which aren't listed one by one. The Not itemised column holds that part so the row still agrees with the statements.

## Related Guides

- [Financial Statements](financial_statements_user_guide) — accounts, mapping, layout and generating statements
- [Approvals](approvals_user_guide) — the Approver role and maker–checker
- [Capital Calls](capital_calls_user_guide) — the calls and collections the ledger turns into Drawdown receivable and Bank
- [Capital Distributions](capital_distributions_user_guide) — the payments behind the Distributions, Bank and TDS payable lines
