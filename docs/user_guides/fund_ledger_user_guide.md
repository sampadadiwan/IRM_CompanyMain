# Fund Ledger User Guide

The fund ledger is an optional add-on to Financial Statements. When it is on, CapHive works out the other side of every transaction it already records — cash in the bank, money investors owe, fees owed to the manager, tax withheld — so a fund's Balance Sheet balances without uploading those figures by hand. Things CapHive has no record of (the opening balance, paying a bill, depositing TDS) are entered as manual journals that a second person approves.

> **Where to find it:** Sidebar → [**Funds → Funds**](/funds) → open the fund → **Actions → Account Entries → Financial Statements** → **Ledger** tab. The tab appears only when CapHive support has switched on **Fund ledger** for your firm. Viewing needs read access to the fund; changing settings, system accounts and journals needs update access; approving journals also needs the **Approver** role.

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
10. [Drill-down and income by tax type](#drill-down-and-income-by-tax-type)
11. [Switching the ledger off](#switching-the-ledger-off)
12. [Worked example: Alpha AIF I goes live](#worked-example-alpha-aif-i-goes-live)
13. [Who can do what](#who-can-do-what)
14. [Notifications](#notifications)
15. [Frequently Asked Questions](#frequently-asked-questions)
16. [Related Guides](#related-guides)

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
| **System account** | Which of the fund's own accounts plays a fixed part: Bank, Drawdown receivable, Contributions, TDS payable and so on. CapHive fills these accounts itself from its records and journals. Not to be confused with a user's role (Approver, Company admin), which controls what a person may do |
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
2. **System accounts** — on the **System accounts** card, click **Set** next to each system account and pick one of the fund's accounts of the right type (Bank must be an asset account, TDS payable a liability). **Create account** makes a new account with the standard name if none fits. System accounts the fund doesn't need yet show "Not needed yet".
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

- **New journal**: pick the date, kind (Payment, Adjustment, Opening balance) and description, then the lines. Enter each amount the way the statements show the account: an asset or liability going down is negative; an expense is positive. The line under the table shows whether the lines balance; **Save draft** is disabled until they do.
- **Submit for approval**: approvers tagged Fund accounting are told.
- **Approve** / **Reject**: only someone with the Approver role who did not create or edit the journal. Rejecting needs a reason and returns it to Draft.
- **Reverse**: an approved journal is never edited. Reverse creates a new draft with every line the other way round, which also needs approval.
- **Attachments**: add the invoice, challan or auditor's letter on the journal's page.

Only approved journals count in statements. A journal dated inside a locked statement's period can't be approved until that statement is unlocked.

## How the figures are worked out

When statements are generated for a period on or after go-live, CapHive adds to the mapped entries:

| Record | Other side |
|---|---|
| Expense or income entry | Its account's settles-against account (Bank, or a payable) |
| Capital call (due date) | Drawdown receivable up, Contributions up |
| Collection (payment date) | Bank up, Drawdown receivable down |
| Distribution payment (completed, payment date) | Distributions down by the gross amount, Bank down by the net paid, TDS payable up by the tax withheld, Contributions up by any amount reinvested |
| Purchase | Investments at cost up, Bank down |
| Sale | Bank up by the proceeds, Investments at cost down by the cost sold, Realised gain for the difference |
| Valuation | Fair value adjustment and Change in unrealised gain move together |
| Approved manual journal | As typed |

Entries and records dated before go-live don't count; the opening balance stands in for them. A period that starts before go-live and ends after it can't be generated: generate up to the day before go-live, or from go-live.

## The cash check and locking

With a bank statement balance set up (Ledger tab → Go-live → Edit), every statement shows a **Cash check**: CapHive's bank figure against the latest bank statement balance entry on or before the period end.

- **Passed**: they agree to within one unit.
- **Warning**: they differ. The message says whether there is more or less cash than CapHive expects. Click the bank line to see every transaction behind it.
- **Skipped**: no bank statement balance is set up, or none was uploaded for the period.

A warning doesn't stop you locking, but **Lock** asks why (10–500 characters). The reason is shown on the locked statement and kept with its frozen figures.

## Drill-down and income by tax type

- **Drill-down:** on a ledger statement, every figure of an account is a link. Click it to see every transaction behind it — the opening balance, collections, purchases, sales, distributions, journals and entries — each linked to its record. The total is the figure on the statement. Changes in holding values (valuations) show as one line.
- **Income by tax type:** set a tax type on income and gain accounts (Mapping tab → **Edit** → Ledger box): Interest, Dividend, STCG, LTCG, Business income, or Not taxable until realised. Each ledger statement then shows an **Income by tax type** panel with this period's and the year-to-date totals; accounts without a type are listed as "Not tagged". It is a fund-level summary for pass-through reporting.
- **Excel:** the download adds a **Ledger** sheet (every transaction behind each account) and an **Income by tax type** sheet.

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

## Notifications

| What | Who is told |
|---|---|
| A journal is waiting for approval | Approvers tagged Fund accounting with edit access to the fund, except the people who prepared it |
| A journal is approved or rejected | The people who prepared it |
| The ledger is switched on or off | Users tagged Fund accounting who can see the fund |

Investors are never notified.

## Frequently Asked Questions

### Getting started

**Why don't I see the Ledger tab?**
Your firm doesn't have the Fund ledger feature yet; ask CapHive support. The tab also needs Financial Statements to be set up for the fund.

**Do I have to use the ledger to get financial statements?**
No. Statements work exactly as before without it. The ledger only adds the figures you would otherwise have to upload by hand.

**Why must go-live be the first day of a financial year?**
Year-to-date columns start at the financial year start. Going live mid-year would leave part of the year without ledger figures.

### System accounts and rules

**Is a system account the same as a user's role?**
No. A system account says which of the fund's accounts CapHive uses as the Bank, the Drawdown receivable, the TDS payable and so on, so it knows where to write the other side of each transaction. A user's role (Approver, Company admin) decides what a person may do. They were called "roles" before 2026-11-11 and were renamed so the two are never confused.

**What happens if an expense account has no settles-against rule?**
Switching on is refused and the account is listed. Once the ledger is on, an account added later without a rule makes the Balance check fail, naming the account.

**Why is Cash In Hand a conflict?**
With the ledger on, CapHive works out the bank balance itself. If uploaded cash were still mapped to Bank it would be counted twice. Use it as the bank statement balance instead, so it is compared with CapHive's figure.

### Journals

**Why can't I approve a journal I entered?**
Journals change the fund's figures, so a second person must approve them. Anyone who created or edited a journal can't approve it, even with the Approver role.

**How do I correct an approved journal?**
Click **Reverse** to create the opposite journal, get it approved, then enter the correct one. Approved journals are never edited.

**Why won't Save draft enable?**
The lines don't balance yet. The message under the lines shows the difference; check the signs — an asset or liability going down is negative.

**What does Start from template change?**
It only adds the template's accounts the fund doesn't have yet (names compared ignoring case and extra spaces), with their system accounts, settles-against rules and tax types. Nothing you already have is changed.

### Figures and checks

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

### Switching off

**What happens to my journals if I switch the ledger off?**
They are kept, but don't count in statements while the ledger is off. Switching on again brings them back.

## Related Guides

- [Financial Statements](financial_statements_user_guide)
- [Approvals](approvals_user_guide)
