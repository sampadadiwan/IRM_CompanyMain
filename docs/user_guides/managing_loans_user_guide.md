# Managing Loans User Guide

Loans is for closed-ended funds that lend money (debt, credit or private credit funds). For each loan it keeps the agreed terms, works out every payment the borrower owes, shows who has paid and who is late, counts the interest earned, and keeps the fund's investments in step without typing anything twice.

> **Where to find it:** Sidebar → [**Funds → Funds**](/funds) → open the fund → **Portfolio ▾ → Loans**. The screens are pills at the top: **Overview**, **Loan book**, **Dues**, **Credit**, **Period close**, and **Borrowing** once the fund has a credit line. **Loans** appears only when CapHive support has switched on debt funds for your firm and **Loans** is on in the fund's **Features**. Viewing needs read access to the fund; recording and changing needs update access; approving also needs the **Approver** role.

---

## Table of Contents

1. [What this is for](#what-this-is-for)
2. [The idea in plain words](#the-idea-in-plain-words)
3. [Key terms](#key-terms)
4. [The example used in this guide](#the-example-used-in-this-guide)
5. [Turning loans on](#turning-loans-on)
6. [The screens](#the-screens)
7. [Adding a loan and getting its terms approved](#adding-a-loan-and-getting-its-terms-approved)
8. [Describing a loan in words](#describing-a-loan-in-words)
9. [Changing the terms later](#changing-the-terms-later)
10. [Lending the money: draws](#lending-the-money-draws)
11. [Receiving money: receipts](#receiving-money-receipts)
12. [Charges](#charges)
13. [Floating rates](#floating-rates)
14. [The Income tab](#the-income-tab)
15. [Covenants and waivers](#covenants-and-waivers)
16. [When a loan is in trouble](#when-a-loan-is-in-trouble)
17. [Restructuring a loan](#restructuring-a-loan)
18. [Period close](#period-close)
19. [Loan report and Distribute interest](#loan-report-and-distribute-interest)
20. [The fund's own borrowing](#the-funds-own-borrowing)
21. [Loan ratios](#loan-ratios)
22. [Loans in compliance limits](#loans-in-compliance-limits)
23. [Loan agents](#loan-agents)
24. [Purchases, sales and income made by a loan](#purchases-sales-and-income-made-by-a-loan)
25. [Refused actions, and what to do instead](#refused-actions-and-what-to-do-instead)
26. [Who can do what](#who-can-do-what)
27. [Notifications](#notifications)
28. [Frequently Asked Questions](#frequently-asked-questions)
29. [Related Guides](#related-guides)

---

## What this is for

| Without it | With it |
|---|---|
| Payment dates and interest live in a spreadsheet | Every payment is worked out from the approved terms |
| Late borrowers are noticed when someone checks | A list of what needs attention, and a morning summary email |
| Interest is typed again as portfolio income | A receipt makes the income, and the sale when principal is repaid |
| Interest that may never arrive still counts as income | A loan in default counts interest only when it is received |

It is for closed-ended funds only. A fund can hold loans and shares together.

## The idea in plain words

```mermaid
flowchart LR
  T["Terms<br/>drafted, then approved"] --> S["Payments due<br/>worked out for you"]
  S --> D["Record draw<br/>the fund lends"]
  D --> R["Record receipt<br/>the borrower pays"]
  R --> C["Loan repaid<br/>and closed"]
  R -. "late" .-> K["Watch or Default"]
  K --> W["Return to performing,<br/>Restructure or Write off"]
  D --> H["Fund's investments<br/>purchase, income and sale<br/>added for you"]
  R --> H
```

- **A person decides; CapHive calculates and suggests.** A late payment never changes a loan's status by itself.
- **The loan makes its own investment entries.** That is why those entries are locked: fix them on the loan and both change together.
- **Nothing is erased.** Reversed receipts, undone decisions and replaced terms stay on record. The exceptions are a loan with nothing lent and a credit line never used, which can be removed.

New to loans? Click **Key concepts** beside the title on **Overview**. Three short slides show how the pieces fit, a loan from start to finish, and what happens when a borrower stops paying. Rest the mouse on an **ⓘ**, or tap it, for the detail.

## Key terms

| Term | Meaning | Example |
|---|---|---|
| **Borrower** | The portfolio company that owes the money | Kaveri Logistics |
| **Principal** | The money lent, without interest | ₹6.00 cr |
| **Draw** | The fund sending money to the borrower. A loan can be lent in several draws | ₹6.00 cr |
| **Due** (payment due, instalment, coupon) | One payment the borrower must make | ₹24.00 lakh on 14/02/2027 |
| **Receipt** | Money that arrived from the borrower | ₹15.00 lakh on 31/03/2027 |
| **Tax withheld** (TDS in India) | Tax the borrower kept back and paid to the government for the fund. It counts as paid | ₹3.50 lakh of a ₹35.00 lakh payment |
| **On account** | Money received beyond what was due, kept for a later payment | ₹2.00 lakh |
| **Accrued interest** | Interest earned so far that is not yet due | 45 days of the current quarter |
| **Interest receivable** | Interest earned and not yet received, due or not | ₹36.40 lakh |
| **PIK** (payment in kind) | Interest added to the loan instead of being paid | Another 2% a year added |
| **Benchmark** (floating or variable rate) | A published rate that a loan's rate follows | SOFR plus 5.5% |
| **Covenant** | A promise in the loan agreement that is tested on set dates | Net debt at most 4.0x earnings |
| **Waiver** | Accepting a broken promise until a date | Waived to 30/06/2027 |
| **Default** (non-accrual) | Interest stops counting as income until it is received | Orion Textiles |
| **Write-off** | Giving up principal that can't be recovered | ₹2.40 cr |
| **Recovery** | Money that still arrives after a write-off | ₹10.00 lakh a year later |
| **Restructure** | Changing the deal with a borrower who can't pay as agreed | Forgive part of the loan |
| **Facility** | A credit line the fund itself borrows on | ₹5.00 cr from a bank |

₹1 crore (cr) = 100 lakh = ₹10,000,000. Dates in this guide are day/month/year; your screens follow your own language setting.

## The example used in this guide

**Alpha Credit Fund I**, as it stands on 31/03/2027. Meera can edit the fund, Rahul has the **Approver** role, and Anita does the accounts.

| Borrower | Lent | Rate | Each quarter | State |
|---|---|---|---|---|
| Nila Foods | ₹10.00 cr | 14% a year | ₹35.00 lakh | Pays on time |
| Kaveri Logistics | ₹6.00 cr | 16% a year | ₹24.00 lakh | The 14/02/2027 payment is 45 days late |
| Orion Textiles | ₹4.00 cr | 18% a year | ₹18.00 lakh | Unpaid since 12/09/2026, in default from 11/12/2026, valued at ₹1.60 cr |

How a quarter's payment is worked out: ₹6.00 cr × 16% ÷ 4 = **₹24.00 lakh**.

## Turning loans on

| Step | Who | What |
|---|---|---|
| 1 | CapHive support | Switches on debt funds for your firm |
| 2 | Someone with update access to the fund | Edits the fund, goes to **Features**, switches on **Loans** and saves |
| 3 | Your administrator | Gives a colleague the **Approver** role and edit access to the fund, so terms can be approved |
| 4 | Your administrator | Tags the staff who should get the morning summary **FundOps** or **FundAccounting** |

- The switch reads: "Record the loans this fund makes, with their terms, payments and approvals. Adds Loans under Portfolio."
- An open-ended (evergreen) fund doesn't offer it: "Loans are for closed-ended funds".
- A feeder fund shows the loans of the master fund it invests through. They can only be looked at there, and changed on the master fund.
- Switching **Loans** off hides the screens. The loans and what they made in the fund's investments stay, and those entries stay locked. Switch it back on to change them.

## The screens

| Pill | What it answers | Main buttons |
|---|---|---|
| **Overview** | What needs me today? | **Add loan**, **Add facility** (until the first one exists) |
| **Loan book** | What did we lend, and on what terms? Views: **Current**, **Waiting for approval**, **Closed** | **Add loan**, **Benchmark rates**, **Download** |
| **Dues** | Who has to pay, and when? Views: **Overdue**, **This quarter**, **Next 30 days**, **Paid**, **All** | **Upload receipts**, **Download**, **Record receipt** on a row |
| **Credit** | Which loans are in trouble, and what waits for a decision? Views: **Watchlist**, **Covenants** | **Loan settings** |
| **Period close** | What did we earn, and is the period final? | **Distribute interest**, **Loan report** |
| **Borrowing** | What has the fund itself borrowed? | **Add facility** |

**Overview** has six cards (**Outstanding**, **Overdue**, **Received this quarter**, **Running yield**, **At risk 90+**, **Accrued interest**), a list called **What needs attention**, and charts of money expected and received by month, principal by days late, and the largest borrower.

What needs attention, most urgent first:

| Order | What | Example |
|---|---|---|
| 1 | Loans in default | Orion Textiles, 200 days overdue |
| 2 | Late payments, once past the days of grace in the terms | Kaveri Logistics, 45 days overdue |
| 3 | Broken covenants, and money the fund itself must repay within 7 days | Kaveri's net debt is 4.3x |
| 4 | Suggestions from CapHive | Default suggested |
| 5 | Approvals | New loan terms |
| 6 | Missing benchmark rates and missing covenant results | SOFR rate missing |
| 7 | Early covenant warnings, and a period ready to close | Period ended |
| 8 | Payments due within 7 days | Nila Foods, due tomorrow |

**A loan's own page** opens from any of these lists. It has the cards **Outstanding**, **Left to lend**, **Overdue**, **Next due**, **Accrued interest** and **Value**, a **What's next** line that says what to do, and the tabs **Payments**, **Terms**, **Income**, **Credit** and **Activity ▾** (**Notes**, **Tasks**, **Calendar**, **Documents**, **History**).

## Adding a loan and getting its terms approved

Click **Add loan** on **Overview** or **Loan book**. There are four steps:

| Step | What you do |
|---|---|
| **Borrower** | Choose the borrower, name the loan, choose the currency |
| **Terms** | Say what was agreed. The **In plain words** panel repeats it back as sentences: check it against the agreement |
| **Check schedule** | Read every payment CapHive worked out, and the yearly return if all is paid. Click **Looks right** |
| **Submit** | See who can approve, then send it |

**The main terms**

| Field | Nila Foods |
|---|---|
| **Loan amount** | ₹10.00 cr |
| **First lent on** / **Matures on** | 01/04/2026 / 01/04/2029 |
| **Rate type** | **Fixed** (or **Changes with a benchmark**) |
| **Rate a year (%)** | 14 |
| **Interest is paid** | Every quarter |
| **Principal is repaid** | **All at maturity** (or **Equal parts, with each interest payment**, or **On dates I choose**) |

Result: 12 payments of ₹35.00 lakh and ₹10.00 cr of principal on 01/04/2029, ₹14.20 cr in all.

- **Less common terms** holds the interest method, PIK, issue price, fees, a payment pause, penal rate, days of grace, the weekend rule, seniority, security, rating and rate changes on set dates.
- Terms under **Also agreed (recorded, not calculated)**, such as early repayment options, are kept but not worked out. The loan then shows **Partly modelled**.
- **Upload a payment list** is for a loan whose payments can't be described by terms. The file has the columns **Due on**, **Interest**, **Principal** and **Fees**. If anything is wrong, nothing is saved and each problem is listed. Such a loan has limits: it must be lent in one go, and extra money can't be used as an early repayment.
- **Save draft** keeps the terms without sending them.

**Approval**

```mermaid
flowchart LR
  A["Draft"] -->|"sent for approval"| B["Waiting for approval"]
  B -->|"Approve"| C["Ready to lend"]
  B -->|"Reject, with a reason"| A
  B -->|"Withdraw"| A
  C -->|"first Record draw"| D["Active"]
  D -->|"all repaid, written off,<br/>forgiven or swapped"| E["Closed"]
```

- **Approve** and **Reject** are on the loan's page. The reason for rejecting is shown to the preparer.
- Anyone with the **Approver** role who can edit the fund can approve, including the person who prepared the terms.
- Approved terms can't be edited. The first approved schedule is kept as the **Original**, so you can always compare.

## Describing a loan in words

Instead of filling in the **Terms** step field by field, you can describe the loan or upload its term sheet, and an AI agent called **Loan Setup** fills in the terms for you to check. It is offered only for a new loan, and only when the agent is switched on for your firm.

1. In **Add loan**, on the **Terms** step, click **Describe in words**.
2. Write what was agreed, or choose a term sheet (PDF or Word), and click **Draft terms**.
3. Read what CapHive made of it, and settle what is open.
4. Click **Use these terms**. They go into the form, and you carry on with **Next** as usual.

| On the page | What it tells you |
|---|---|
| **What you wrote** | Each sentence, marked **Used** or **Not modelled**. A sentence that changes the payments but can't be calculated marks the loan **Partly modelled** |
| **Check these** | Questions the text leaves open, and what was assumed. Answer or **Confirm** each one |
| **Terms so far** | Every term and the sentence it came from. For a PDF, the page and the words too. The pencil lets you type a term yourself |
| **What these terms pay** | The first payments and the last, worked out by CapHive and not by the AI |
| **Tell CapHive what to fix** | A correction in your own words, or a real payment to match |
| **Proposed change** | What a correction would change, before and after. Nothing changes until you click **Accept** |
| **History** | Every step, who took it, and whether it was undone |

**Example.** Meera writes: "₹10 cr NCD issued 1 Apr 2026 for 3 years. 12% a year paid quarterly, plus 4% PIK. Six-month interest moratorium. Cash rate steps up to 13% from 1 Apr 2028. Principal is repaid at maturity. Holder may nominate one director."

| Step | What happens |
|---|---|
| The draft | The terms are filled in. The last sentence is **Not modelled: no effect on the payments**. Three questions are open |
| She answers that moratorium interest is **Waived**, that interest is charged on **What is still owed**, and that payments are **Equal instalments** | The first payment, on 01/01/2027, is ₹30.60 lakh |
| The borrower's own list says ₹30.00 lakh. She chooses **First payment**, types 3000000 and clicks **Match** | CapHive proposes charging interest on **The full loan amount**: before ₹30.60 lakh, after ₹30.00 lakh |
| She clicks **Accept**, then **Use these terms** | The form is filled in. Nothing is sent for approval yet |

- A term you typed yourself is locked. A later correction asks "You set this to 13.5%. Change it?" before touching it.
- If two people have the page open, a change from the older page is refused: "These terms changed since you opened them".
- The text you give is sent to your firm's AI provider, with up to three of your firm's own loans as examples, without their names, amounts or dates.

## Changing the terms later

Use **Actions → Change terms** for more time, a new rate or new payment dates. Click **Start the new terms**, change them, choose the date they apply from, and send them for approval.

| Changes | Doesn't change |
|---|---|
| Unpaid payments after that date | Paid payments, and payments due earlier |
| The **Latest** column on **Payments** | The **Original** column |
| | The amount lent, the amount owed and the fund's holding |

Example: Nila Foods moves to 15% from 01/07/2027. The payment on 01/07/2027 stays ₹35.00 lakh; the one on 01/10/2027 becomes ₹37.50 lakh.

To reduce or increase what is owed, use [Restructure](#restructuring-a-loan) instead.

## Lending the money: draws

- Click **Record draw** on the loan's page when the money leaves the fund. Enter **Lent on** and **Amount**, then **Save draw**.
- It adds a purchase to the fund's investments. In a rupee loan one unit is ₹100 lent; in other currencies it is one unit of the currency.
- **Correct** beside a draw changes its date or amount, or removes it. A reason is needed, and the purchase follows.

**Record draw** isn't offered when nothing is left to lend, the loan is closed or in default, or its interest has stopped counting.

## Receiving money: receipts

Click **Record receipt** on the loan's page, on a row of **Dues**, or on **Overview**.

| Field | What to enter |
|---|---|
| **Received on** | The day the money reached the bank. Days late are counted to this date |
| **Bank reference** | Optional. The same reference can't be recorded twice on a loan |
| **Cash received** | What reached the bank |
| **Tax withheld** | Tax the borrower kept back |

**What it pays for:** the oldest unpaid payment first; within a payment, fees, then interest, then principal. To pick yourself, open **Choose which payments this settles**. You see the split before saving.

| Example | Result |
|---|---|
| Nila pays ₹31.50 lakh cash and withholds ₹3.50 lakh | ₹35.00 lakh is settled. Income is ₹35.00 lakh |
| Kaveri pays ₹15.00 lakh of ₹24.00 lakh | ₹9.00 lakh stays overdue, still counted from 14/02/2027 |
| Nila pays ₹37.00 lakh when ₹35.00 lakh is due, **Keep on account** | ₹2.00 lakh waits for the next payment |
| Nila pays ₹1.35 cr when ₹35.00 lakh is due, **Early repayment** | ₹9.00 cr is still owed, and later payments fall to ₹31.50 lakh |

- **Money on account:** click **Use money on account**, enter **Used on** and **Amount to use**, then **Use this money**.
- **Many receipts at once:** **Upload receipts** on **Dues** (also under the loan's **Actions**). Download the template and fill in one row per receipt: Borrower, Loan, Received on, Cash, Tax withheld, Bank reference, Excess. **Upload and check** shows what each row pays for; nothing is saved until **Save all**. Either every row is saved or none. Up to 200 rows a file. The check lasts two hours.
- **A wrong receipt** can't be edited. Click **Reverse** beside it, give a reason, and record it again. The payments it settled are unpaid again, its income and any sale are removed, and both entries stay on record.

A loan closes by itself when all principal is repaid, nothing else is owed and nothing is on account.

## Charges

A charge is something extra the borrower owes: **Penal interest**, **Revenue share** or **Other fee**. Use **Actions → Add a charge**.

- If the terms have a penal rate, CapHive suggests the amount and shows the working. For Kaveri on 31/03/2027: ₹24.00 lakh × 2% × 45 days ÷ 365 = **₹5,917.81**.
- CapHive never charges penal interest by itself.
- **Cancel charge** is beside the charge while it is unpaid. It needs a reason.

## Floating rates

A loan set to **Changes with a benchmark** needs the published rate for each period.

- Open **Benchmark rates** from **Loan book** or a loan's **Actions**. The benchmarks are SOFR, MIBOR, T-bill 91 day and Repo rate.
- Rates are shared by all your firm's funds, so each is entered once.
- Entering a date that already has a rate corrects it, and unpaid payments are worked out again.

| Shown on a payment | Meaning |
|---|---|
| **Waiting for rate** | The period has begun and its rate isn't recorded. Click **Record rate** |
| **Rate not set yet** | The period hasn't begun |
| **Estimate** | Worked out with the latest rate recorded. It is fixed when the period starts |

## The Income tab

It shows how the loan's interest moved, month by month. Interest counts as it is earned, not when it is paid.

> Opening + interest earned − received = **Interest receivable**

Kaveri, January to March 2027: ₹12.52 lakh + ₹23.88 lakh − ₹0 = **₹36.40 lakh**. PIK, fees, recoveries, and amounts added to the loan, forgiven or reversed have their own columns when the loan has them.

Choose **From**, **To** and **Show amounts in** (full amounts, lakhs, crores or million), then **Show**.

## Covenants and waivers

Add promises from the loan's **Credit** tab with **Add covenant**. No approval is needed.

| Kind of promise | Example | How it is recorded |
|---|---|---|
| **A figure to stay within** | Kaveri: net debt at most 4.0x | **Record result**: type the figure |
| **A document to send by a date** | Audited accounts by 29/06/2027 | **Accept document** |
| **A promise to confirm** | No new borrowing | **Record result**: kept or not |

- **Results:** **Pass**, **Early warning**, **Breach**, **Result missing** or **Can't be tested**. A figure exactly at the limit passes. A missing result is never treated as a pass.
- If the firm uses KPIs and you name one on the covenant, the approved figure for the test date is filled in. It counts only when you save.

| What happened | What to do |
|---|---|
| A figure was typed wrong, or the audited one is different | **Correct**, beside the result |
| The figure is right, but you accept this breach until a date | **Ask for a waiver**. An approver decides |
| The agreement's limit changes from a date | **Edit covenant**, then add the new limit |
| The covenant no longer applies | **Stop testing**. Its results are kept |

A waiver covers one result only. If Kaveri's breach is waived to 30/06/2027 and the next result is 4.2x, that is a new breach.

## When a loan is in trouble

| What happened | What to use | Approval? |
|---|---|---|
| The borrower is late or slipping, but should still pay | **Move to Watch**. Nothing about the money changes | No |
| You no longer expect interest to be paid | **Mark as Default** | Yes |
| The loan is worth less than what is owed | **Change value**. The borrower still owes everything | Yes |
| Principal is lost for good | **Mark as Default** first, then **Write off** | Yes |
| You agree the borrower never has to pay part of it | [Restructure](#restructuring-a-loan) | Yes |
| Everything overdue is paid | **Return to performing** | From Default yes; from Watch no |

These are under **Actions** on the loan's page. One that can't be used is greyed out with a lock: rest the mouse on it to see why.

**CapHive suggests; you decide**

| Suggestion | When |
|---|---|
| Watch | A payment is 30 days late, a covenant is broken, or there are two early warnings in a row |
| Default | The oldest unpaid payment reaches the days set in **Loan settings** (90 to begin with) |
| Return to performing | Nothing is overdue any more on a loan in default |

Take a suggestion up, or **Dismiss** it with a reason. It disappears by itself when its cause goes, for example when the late payment arrives.

When a covenant is broken, click **Open covenants** on the loan's row of the **Watchlist**. It opens the loan's **Credit** tab, where you can ask for a waiver or correct the result.

**What Default does, using Orion on 11/12/2026**

- ₹35.80 lakh of interest that was counted but never received leaves income (₹18.00 lakh overdue and ₹17.80 lakh accrued).
- Orion still owes all of it, and days late go on counting.
- No more can be lent on the loan. Interest counts only when money arrives.
- The loan's value doesn't change: use **Change value** if you expect less back.

**Change value** sets one price for the loan. If another of your funds holds the same loan, its value changes too, and the popup lists the funds.

**A settlement, then a write-off.** Orion agrees to pay ₹1.60 cr to end its ₹4.00 cr loan:

1. **Record receipt** for ₹1.60 cr and choose **Part of a settlement**. All of it reduces principal.
2. **Write off** the other ₹2.40 cr. The unpaid interest is given up and the loan closes.
3. If money still comes later, click **Record recovery**. All of it is income.

Writing off part of the principal keeps the loan open. An approver can undo a write-off until more money arrives: on the loan's **Credit** tab, under **Past decisions**, click **Review**, then **Undo write-off**.

## Restructuring a loan

Use **Actions → Restructure** when a borrower can't pay as agreed and you change the deal.

| Choice | What it does |
|---|---|
| **New terms** | More time, a new rate or new dates. The same amount is owed. It opens the same form as **Change terms** |
| **Forgive part of the loan** | The borrower never has to pay that part. The fund takes the loss |
| **Add unpaid interest to the loan** | The borrower still owes it, but later, and pays interest on it |
| **Swap for shares** | The fund gives up part of the loan and gets shares in the borrower. The shares become a new line in the fund's investments |

1. Choose one and click **Continue**. Agreed more than one thing? Send one at a time, and do new terms last.
2. Enter the date it was agreed from, the amounts, what the rest is worth and a reason. The before-and-after figures show at once.
3. Click **Send for approval**. Nothing changes until it is approved.

- If a receipt, draw, new terms or a new value arrives while it waits, the request shows "These figures are out of date". Open it and click **Update and send again**.
- If it is rejected, use **Change and send again** under **Past decisions**.
- After approval the loan shows **Restructured**. If the loan was in default, its interest starts counting again only after **Return to performing**.
- An approver can click **Undo restructure** (**Credit** tab → **Past decisions** → **Review**) until another payment, draw or change is recorded.

## Period close

Closing makes a month's or quarter's loan figures final. Choose **Every month** or **Every quarter** in **Loan settings** on the **Credit** screen.

The first time, choose the **First period to close**. Then follow the checklist:

| Step | What to do |
|---|---|
| **1. Every payment that came in is recorded** | Click **Open Dues** and compare with the bank |
| **2. Loans are valued** | Click **Enter values**. A loan needs a value dated in this period; an older one doesn't count |
| **3. Check the figures and send them for approval** | Fix anything listed, then **Submit for approval** |
| **4. An approver closes the period** | **Approve** or **Send back**. The person who prepared it can **Take back** |

**What approval does**

- Dates up to the end of the period are locked for receipts, charges, draws, terms and credit decisions.
- The values typed for the close become the loans' prices.
- Interest receivable joins the fund's value. Compute the fund's ratios again to see it.
- If the fund's ledger is running, one journal for interest is posted and approved with the close.

Example, January to March 2027: income is ₹35.00 lakh (Nila) + ₹23.88 lakh (Kaveri) + nothing (Orion, in default) = **₹58.88 lakh**. Interest receivable goes from ₹47.52 lakh to 47.52 + 58.88 − 35.00 = **₹71.40 lakh**.

**Reopening:** on the latest closed period click **Reopen**, give a reason and click **Ask to reopen**. An approver clicks **Approve reopening**, or **Keep closed**. Its old figures stay under **Past closes**. Only the latest close can be reopened, so go back one at a time.

## Loan report and Distribute interest

- **Loan report** (on **Period close**) downloads an Excel file with three sheets: each loan, each period, and what needs explaining, such as late payments and loans in default. Whole months are used.
- **Distribute interest** starts a new distribution filled in with the cash interest received and not yet distributed. Nila has paid three times: ₹94.50 lakh cash and ₹10.50 lakh TDS, so the distribution starts at **₹94.50 lakh**. The tax isn't in it, because the fund never received it.
- If you lower the income below the interest received, that interest is still offered the next time.

## The fund's own borrowing

This is money the **fund** borrows, such as a bank credit line. It is not for loans the fund makes, and it doesn't change the fund's books or value.

| What happened | What to do |
|---|---|
| The fund arranged a credit line | **Add facility**: lender, currency, limit |
| The lender sent the fund money | **Record draw** |
| The fund paid the lender back, or paid interest | **Record repayment** |
| Interest was paid after the draw was repaid | **Add interest** |
| A draw or repayment was typed wrongly | **Reverse** it with a reason, then record it again |
| The lender changed the limit, the rate or the last day to draw | **Change facility** |

Example: the fund has a ₹5.00 cr limit and draws ₹2.00 cr on 01/03/2027, repayable by 30/03/2027. **Available** is ₹3.00 cr. It is repaid on 28/03/2027, so it was used for 27 days. With a **Repay by** date, the repayment shows under **What needs attention** from seven days before.

CapHive doesn't work out the lender's interest: enter it when it is paid.

## Loan ratios

They are worked out with the fund's other ratios: on the fund's **Ratios** tab, click **Compute Ratios**. They carry the label **Loan ratio**.

| Ratio | The question it answers |
|---|---|
| **Average coupon** | What interest rate do our loans charge, on average? |
| **Running yield** | What are we really earning on today's value of the loans? |
| **PIK share** | How much of our interest is added to loans instead of paid in cash? |
| **Collection efficiency** | Of what borrowers had to pay this quarter, how much came in? |
| **At risk 30+ days**, **At risk 90+ days** | How much of what we lent is with borrowers that late? |
| **Non-accrual share** | How much of what we lent has stopped earning interest in our books? |
| **Loss rate** | Of everything we ever lent, how much have we lost? |
| **Recovery rate** | When a loan defaulted, how much of it did we get back? |
| **Average life** | How long until our principal comes back, on average? |
| **Largest borrower** | How much of what we lent is with one borrower? |
| **Average spread** | How much do floating-rate loans pay above their benchmark? |
| **Distribution yield** | What income did investors receive in the last 12 months, for what they paid in? |

- Open a ratio to see **How it's worked out** and **The loans behind it**. Running yield on 31/03/2027 is ₹2.36 cr ÷ ₹17.30 cr = **13.6%**: Orion's interest isn't counted, because it is in default, but its value is.
- **Can't be calculated** means a figure is missing; the page names the loan and the fix. **n/a** means there is nothing to divide by.
- **Investors, advisors and relationship managers don't see loan ratios.** They are also left out of investor statements, letters and other generated documents, because the working names borrowers who are late.

## Loans in compliance limits

If your firm uses [Compliance Monitoring](compliance_monitoring_user_guide), a limit in your own pack can read the fund's loans and its own borrowing:

| Rule | Example |
|---|---|
| At most 25% to one borrower | Nila is ₹10.00 cr of ₹20.00 cr = 50%: Breach |
| No borrowing for more than 30 days | A draw still owed on day 31: Breach |

They can be used only in limit checks. Anything else is refused: "Loans can only be used in a limit check".

## Loan agents

Three AI agents save typing on loans. Each one only **proposes**: you check it and save it on the ordinary screen. (The fourth, **Loan Setup**, is in [Describing a loan in words](#describing-a-loan-in-words).)

| Agent | What it reads | What it gives you | Where |
|---|---|---|---|
| **Loan Receipts** | A bank statement you choose (.xlsx or .csv) | Money coming in, matched to the payments borrowers owe | **Dues → Read bank statement** |
| **Loan Covenants** | One document already on the loan | Covenants from an agreement, or results from the borrower's accounts, each with its page and words | The loan → **Credit → Read a document** |
| **Loan Review** | The fund's own loan figures | A weekly report: who is late, money coming in and going out, income, covenants, loans about to end | The link **Review of …** on **Overview** |

```mermaid
flowchart LR
  A["You choose a statement<br/>or a document"] --> B["The agent proposes"]
  B --> C["You check each one"]
  C --> D["You save it on<br/>the ordinary screen"]
```

Every result page starts with **What the agent did**: what came out, each step it took, whether AI was used and what it was shown, and **What to do now**.

**Read a bank statement**

1. Open **Dues** and click **Read bank statement**.
2. Choose the file from your bank and click **Read statement**. Up to 2 MB and 1,000 rows.
3. Look at the **Match** column:

| Match | What it means |
|---|---|
| **Matched** | The money pays what is due in full |
| **Part payment** | It pays some of it. The rest stays unpaid |
| **More than is due** | The extra is kept on account |
| **Check this** | You decide. Record it from the loan's page |
| **Already recorded** | A receipt for this money is on a loan already |
| **Not a loan** | Listed at the bottom, closed. No borrower fits the text |

4. Tick the rows that are right and click **Check these receipts**. You see how each one is split.
5. Click **Save all**. Only now are the receipts recorded.

For example, a row "NEFT KAVERI LOGISTICS PVT LTD" of ₹24,00,000 is matched to Kaveri's payment due 14/02/2027.

**Read a document**

1. Put the document on the loan first: **Activity → Documents**.
2. Open **Credit** and click **Read a document**. Choose the document and what it is.
3. Compare each proposal with the words beside it, then click **Use**. The ordinary **Add covenant** or **Record result** form opens, filled in.
4. Correct anything that is wrong, and save.

CapHive leaves out a proposal when its words aren't in the document, and tells you how many it left out. It never works a figure out: when a certificate gives only debt and earnings, it lists the two and you work out the ratio.

**The weekly review**

When it is switched on, the review runs every Monday at 07:00 India time, unless your company admin changes the schedule. People tagged **FundOps** or **FundAccounting** get one email for each fund, only when there is something to report. Beside each late borrower is a reminder you can copy into your own email.

## Purchases, sales and income made by a loan

A lock marks an entry a loan made. It can't be edited or deleted in the fund's investments, because the loan and the holding would then disagree.

| Entry | Made by | To change it |
|---|---|---|
| Purchase | A draw | Open the loan, **Correct** beside the draw |
| Sale | A receipt that repaid principal | Open the loan, **Reverse** beside the receipt |
| Income | A receipt | Open the loan, **Reverse** beside the receipt |
| Sale for nothing | A write-off | **Credit** tab → **Past decisions** → **Review** → **Undo write-off** |
| Sale, or the new shares | A restructure | **Credit** tab → **Past decisions** → **Review** → **Undo restructure** |

You can still add what-if (proforma) entries by hand, enter values on the ordinary valuations screen (they apply at once, without approval), and add other portfolio income that isn't interest or fees.

## Refused actions, and what to do instead

| Message | Why | Do this |
|---|---|---|
| "The fund already holds … as an investment" | One holding can't be both typed and made by a loan | **Open the holding** to check. If it is the same deal, don't add the loan: the money would be counted twice. Use another name only for a different deal |
| "Another fund already uses the name … for this borrower" | Two funds' loans would share one price | Give the loan a different name |
| "Approve the terms before lending" | Nothing is agreed yet | Have the terms approved |
| "Only … is left to draw" | It is more than the loan amount | Lend less, or change the terms to a larger loan |
| "This loan is in default, so no more can be lent on it" | Interest isn't being paid | **Return to performing** first |
| "… is already recorded for …" | That bank reference is on the loan | Check whether the receipt is there already |
| "… falls in a closed period" | The figures of that period are final | Use the next open date, or ask an approver to reopen the period |
| "Money this receipt put on account has been used since" | Undoing it would leave money used twice | Reverse the later receipt first |
| "A repayment was recorded on …, after this draw. Reverse it first" | The repayment was worked out on that draw | Reverse the receipt, correct the draw, record the receipt again |
| "Only a loan in default can be written off. Mark it as Default first" | Interest must stop counting before principal is given up | **Mark as Default**, then **Write off** |
| "Use the … on account first" | The borrower's money is still waiting | **Use money on account**, then restructure |
| "Not available for a loan with a payment list. You can still forgive unpaid payments" | Payments from a list can't be worked out again | Forgive unpaid payments, or change the terms |
| "… needs a value" (on **Period close**) | No value is dated in the period | **Enter values** |
| "Unlock the … statement first" | A locked financial statement covers the period | Unlock it, close the period, generate it again |
| "This investment is a loan, so a sale can't be recorded here" | The loan makes its own sales | **Record receipt** on the loan |
| "… has a loan, so it can't be merged into another stakeholder" | The holding would move but the loan wouldn't | Merge the other stakeholder into the borrower instead |

## Who can do what

| Action | Needs |
|---|---|
| See loans | Read access to the fund. Never investors, and never an advisor working inside your firm |
| Switch a loan agent on or off, and run the loan review now | Company admin, in **Company menu → Agents** |
| Read a bank statement or a document, and use what is proposed | Update access to the fund |
| Open a loan agent's report | Read access to the fund. Never investors or advisors |
| Add loans; record draws, receipts, charges, covenants, rates and borrowing; move to Watch; dismiss a suggestion; prepare a close | Update access to the fund |
| Approve terms, credit decisions, waivers, restructures and closes | Update access and the **Approver** role. You may approve your own request |
| Undo a write-off or a restructure | Update access and the **Approver** role |
| Take back a request | The person who made it |
| Delete a loan | Update access, and nothing lent on it |

A fund snapshot can't be changed.

## Notifications

| When | Who is told | How |
|---|---|---|
| Terms are sent for approval | The fund's approvers | Email and in-app |
| Terms are approved or sent back | The people who prepared them | In-app |
| A credit decision, waiver or restructure is asked for | The fund's approvers | Email and in-app |
| It is approved or rejected, a restructure is undone or its figures go out of date | The person who asked | In-app |
| A covenant is breached | Staff tagged **FundOps** | Email and in-app |
| A close is submitted, or reopening is asked for | The fund's approvers | Email and in-app |
| The close or reopening is decided | The person who asked | In-app |
| Every morning, about 07:00, only if something needs attention | Staff tagged **FundOps** or **FundAccounting** | One email for the day |
| The weekly loan review, only if there is something to report | Staff tagged **FundOps** or **FundAccounting** | One email for each fund, and in-app |

**Borrowers and investors are never told anything** by these screens. Send reminders to borrowers yourself.

---

## Frequently Asked Questions

### Navigation and getting there

**Where do I find a fund's loans?**
Open the fund from [**Funds → Funds**](/funds) and choose **Portfolio ▾ → Loans**. It opens on **Overview**, and the pills at the top lead to **Loan book**, **Dues**, **Credit** and **Period close**.

**Is there a quick introduction to loans for someone new?**
Yes. Open the fund's loans **Overview** and click **Key concepts** beside the title. It shows three slides of diagrams, and each idea has an **ⓘ** with more detail. It opens only when you click it, and anyone who can see the loans can use it.

**Why don't I see Loans under Portfolio?**
Four things can hide it: CapHive support hasn't switched on debt funds for your firm, **Loans** is off in the fund's **Features**, the fund is open-ended, or you are signed in as an investor or as an advisor. Ask someone who can edit the fund to check **Features** first.

**How do I turn on loans for a debt fund (private credit fund)?**
Ask CapHive support to switch on debt funds for your firm. Then edit the fund, go to **Features**, switch on **Loans** and save. Each fund is switched on separately, and nothing changes in a fund until you do.

**Why is the Record receipt or Add loan button missing?**
Recording needs update access to the fund, and the buttons are hidden if you can only read it. **Record receipt** also needs money to have been lent on the loan. On a feeder fund the loans belong to the master fund, so open the master fund to change them.

**Where is the Borrowing screen (the fund's credit line)?**
**Borrowing** appears among the pills only after the first credit line is added. Click **Add facility** on the loans **Overview** to add it.

**Where do I see which borrowers are late?**
Open **Dues**, which has an **Overdue** view, or look at **What needs attention** on **Overview**. **Loan book** also shows days late for each loan, counted from its oldest unpaid payment.

**Where do I see who changed a loan?**
Open the loan and choose **Activity ▾ → History**. It lists changes to the loan, its draws, receipts, charges and credit decisions. Earlier versions of the terms are on the **Terms** tab.

**What do the figures on the loans Overview mean?**
**Outstanding** is the principal borrowers still owe, and **Overdue** is what they should have paid by now. **Received this quarter** is the share of this quarter's payments that has come in, tax withheld included. **At risk 90+** is the share of principal lent to borrowers 90 or more days late, and it counts the whole loan, not just the late payment. Rest the mouse on a card's ⓘ to read how it is worked out.

**What is on each tab of a loan's page?**
**Payments** has what is due, the receipts and the draws. **Terms** has every term and each approved version. **Income** shows what the loan earned month by month. **Credit** has decisions, covenants and waivers. **Activity ▾** has notes, tasks, the calendar, documents and history.

**What do the loan statuses mean (Draft, Ready to lend, Active, Closed)?**
**Draft**: the terms aren't sent yet. **Waiting for approval**: an approver must decide. **Ready to lend**: the terms are approved, but no money has gone out. **Active**: money has been lent. **Closed**: nothing is owed any more. A loan in trouble shows **Watch**, **In default** or **Restructured** instead of **Active**.

**Where do I find closed loans, or loans waiting for approval?**
Open **Loan book** and choose the view **Closed** or **Waiting for approval**. It opens on **Current**. The search box finds a loan by its borrower or name within the view.

**Where are the loan settings?**
Open **Credit** among the loan pills and click **Loan settings**. There you set after how many days late CapHive suggests Default, and whether periods close every month or every quarter. They apply to the one fund.

**Where do I see payments due in the next few weeks?**
Open **Dues** and choose **Next 30 days**. For other dates, set **Due from** and **Due to** and click **Apply**; **Clear** takes the filter off. The cards **Due**, **Received** and **Unpaid** add up the rows shown by the filter.

### Creating, updating and managing loans

**How do I add a loan?**
Click **Add loan** on **Overview** or **Loan book**. Choose the borrower, name and currency, enter the terms, check the payments CapHive worked out and click **Looks right**, then send it for approval. An approver must approve the terms before money can be lent.

**How do I add a loan from a term sheet, or by describing it?**
In **Add loan**, on the **Terms** step, click **Describe in words**. Write what was agreed or choose a PDF or Word term sheet, and click **Draft terms**. Answer the questions, check each term, then click **Use these terms** to fill in the form.

**How do I correct a term the AI got wrong?**
Click the pencil beside the term and type the right value, or write the correction under **Tell CapHive what to fix**. A correction in words shows before and after first, and changes nothing until you click **Accept**. **Undo** takes back the last step.

**How do I approve or reject loan terms?**
Open the loan from the email or from **Loan book → Waiting for approval** and click **Approve** or **Reject**. You need the **Approver** role and update access to the fund. A rejection needs a reason, which the preparer sees.

**Can I approve a loan I prepared myself?**
Yes, if you have the **Approver** role and update access to the fund. The same is true of credit decisions and period closes. If your firm wants two people involved, agree that as your own rule.

**How do I change the terms of a loan, such as the interest rate or end date?**
On the loan's page choose **Actions → Change terms**, click **Start the new terms**, enter the changes and the date they apply from, and send them for approval. Until they are approved the loan runs on the old terms. Payments already paid never change.

**How do I record money lent to a borrower (a disbursement or draw)?**
Click **Record draw** on the loan's page, enter **Lent on** and **Amount**, and click **Save draw**. The purchase in the fund's investments is added for you, so don't enter it there too.

**How do I correct a draw with the wrong date or amount?**
Click **Correct** beside the draw, change the date or amount, give a reason and save. You can also remove it there. If a repayment was recorded after the draw, reverse that receipt first.

**How do I record a repayment or interest payment from a borrower?**
Click **Record receipt** on the loan's page or on its row in **Dues**. Enter the date, the cash received and any tax withheld, check what it pays for, and click **Save receipt**.

**How do I record interest paid net of tax withheld (TDS)?**
Enter what reached the bank as **Cash received** and the tax as **Tax withheld**. Both count as paid, so ₹31.50 lakh cash and ₹3.50 lakh tax settle a ₹35.00 lakh payment in full, and income is ₹35.00 lakh.

**How do I record many loan receipts in bulk?**
Click **Upload receipts** on **Dues**, download the template, fill in one row for each receipt and upload it. Check what each row pays for, then click **Save all**. If any row has a problem, nothing is saved.

**How do I edit or delete a receipt?**
A receipt can't be edited or deleted. Click **Reverse** beside it, give a reason, and record it again correctly. Both entries stay on record, so anyone checking later can see what happened.

**How do I use money that is on account?**
On the loan's page click **Use money on account**, enter the date and the amount to use, check which payments it settles and click **Use this money**. No new cash is recorded, because the money arrived earlier.

**How do I charge penal interest or a late fee?**
Choose **Actions → Add a charge** on the loan. For penal interest CapHive suggests an amount from the penal rate in the terms, with its working, and you can change it. CapHive never adds a charge by itself.

**How do I record a SOFR, MIBOR or other benchmark rate?**
Open **Benchmark rates** from **Loan book** or a loan's **Actions**, and enter the benchmark, date and rate. It is shared by all your firm's funds. Entering a date that already has a rate corrects it.

**How do I add a covenant and record its result?**
On the loan's **Credit** tab click **Add covenant** and say what was promised and when it is tested. On the test date click **Record result**, or **Accept document** for a document. Covenants need no approval.

**How do I waive a covenant breach?**
Click **Ask for a waiver** beside the breach, choose the date it lasts until and give a reason. An approver decides. The result stays on record as a breach, shown as waived.

**How do I write off a loan (bad debt)?**
Mark the loan as **Default** first and have it approved. Then choose **Actions → Write off**, enter the principal to write off, the date and why it can't be recovered, and send it for approval. Writing off everything closes the loan.

**How do I record a settlement for less than is owed?**
With the loan in default, click **Record receipt** and choose **Part of a settlement**, so all of the money reduces principal. Then use **Write off** for what is left. If you only want to forgive part of a loan with no payment, use **Restructure** instead.

**How do I change what a loan is worth (its valuation or fair value)?**
Choose **Actions → Change value** on the loan, enter the new value, the date and a reason, and send it for approval. For a period close, use **Enter values** on **Period close**. The ordinary valuations screen also works, and applies at once.

**How do I delete a loan?**
Choose **Actions → Delete loan** on its page. It is offered only while nothing has been lent. Once money has been lent the loan is a record of what happened, so correct its draws or receipts instead.

**How do I close a month or quarter for the loans?**
Open **Period close** and follow the checklist: check the payments, enter a value for each loan, click **Submit for approval**, and have an approver click **Approve**. Choose monthly or quarterly closing in **Loan settings** on **Credit**.

**How do I distribute loan interest to investors?**
Click **Distribute interest** on **Period close**. It opens a new distribution filled in with the cash interest received and not yet distributed. Check it and carry on as with any [distribution](capital_distributions_user_guide).

**How do I turn on the loan agents?**
CapHive support first allows them for your firm. Then a company admin opens **Company menu → Agents**, clicks **Setup All Agents**, opens **Loan Receipts**, **Loan Covenants** or **Loan Review**, clicks **Edit** and switches on **Enabled**. For the weekly review, also switch on its schedule on the **Schedule** tab.

**How do I record receipts from a bank statement?**
Open the fund's **Loans → Dues** and click **Read bank statement**. Choose the file, tick the rows that are right, click **Check these receipts**, then **Save all**. Nothing is recorded before **Save all**.

**How do I get covenants out of a loan agreement?**
Put the agreement on the loan under **Activity → Documents**. Then open **Credit → Read a document**, choose it and pick **Loan agreement or term sheet**. Click **Use** on a proposal, check it, and save.

**How do I download the loan book, or the list of payments due, to Excel?**
Click **Download** on **Loan book** or on **Dues**. The loan book file has each loan's borrower, status, rate, amounts, value, next due date and end date. The dues file has every payment in the view and filter you chose, on all pages.

**How do I upload a repayment schedule from the borrower (a payment list)?**
On the **Terms** step click **Upload a payment list**, then **Download template**. Fill in **Due on**, **Interest**, **Principal** and **Fees** for each payment, and click **Upload and check**. The principal must add up to the loan amount. The file must be .xlsx, up to 2 MB and 600 rows.

**How do I take back loan terms I sent for approval?**
Open the loan and click **Withdraw** while the terms are still waiting. Only the person who prepared them can. You can then change them and send them again.

**How do I cancel a penal interest charge or a fee on a loan?**
Click **Cancel charge** beside it on the loan's **Payments** tab and give a reason. It works while the charge is unpaid; if money was received against it, reverse that receipt first. For penal interest, the days it covered can then be charged again.

**How do I put a loan on Watch, mark it as Default or bring it back to performing?**
Use the loan's **Actions** menu: **Move to Watch**, **Mark as Default** or **Return to performing**. Watch needs no approval. Default, and coming back from Default, need an approver. If CapHive suggested it, you can also decide from the **Watchlist** on **Credit**.

**How do I restructure a loan?**
Choose **Actions → Restructure** and pick one: **New terms**, **Forgive part of the loan**, **Add unpaid interest to the loan** or **Swap for shares**. Enter the date, the amounts and a reason, check the before-and-after figures and click **Send for approval**. Nothing changes until an approver agrees.

**How do I change a covenant's limit?**
Click **Edit covenant** beside it on the loan's **Credit** tab. Before its first result you can change everything. After that, the first limit and the dates can't change: click **Add a new limit** under **Limits that change later** and enter the limit and the date it starts. Results already recorded keep the limit they were tested against.

**How do I stop testing a covenant?**
On the loan's **Credit** tab click **Stop testing** beside the covenant and say why. Its results are kept, and it no longer appears in **What needs attention**. If the borrower still has to keep some promise, add a new covenant for it.

**How do I warn myself before a covenant is broken?**
Fill in **Warn from** when you add the covenant, for example 3.5x when the most allowed is 4.0x. A result past that level but within the limit shows as an early warning. Two early warnings in a row make CapHive suggest Watch.

**How do I record the fund's own borrowing from a bank credit line?**
Click **Add facility** and enter the lender, the currency and the limit. When the bank sends money, click **Record draw** on **Borrowing**. When the fund pays it back or pays interest, click **Record repayment** beside that draw. CapHive doesn't work out the bank's interest, so type it when it is paid.

**How do I correct or remove a credit line, a draw or a repayment?**
A wrong draw or repayment is reversed with a reason and recorded again; reverse the repayments before the draw. Use **Change facility** for the limit, the rate or the last day to draw. **Remove facility** is offered there only if nothing was ever drawn.

**How do I download a loan report for a month or quarter?**
On **Period close** click **Loan report**, choose the months and whether to show them by month or by quarter, and download it. The Excel file lists each loan, each period, and exceptions such as late payments and loans in default. Amounts are in the fund's currency.

### Why use loans

**Why use Loans instead of adding the loan as an ordinary portfolio investment?**
An ordinary investment shows what was paid and what it is worth. A loan also knows what is due, when, and whether it was paid, and it adds the income and sales by itself. You get days late, accrued interest, covenants and loan ratios without a separate spreadsheet.

**Why does Describe in words ask questions instead of filling everything in?**
Because a guess would change every payment. A term is filled in only when a sentence says it. What is missing becomes a question, and what was taken for granted must be confirmed, so nothing reaches the form that nobody agreed.

**Why do loan terms need approval?**
Every payment, late day and rupee of income is worked out from the terms, so one wrong rate would be wrong everywhere. A second look catches it before any money is lent.

**Why can't I edit a purchase, sale or income made by a loan?**
Because the loan and the holding would then disagree: one would say money is owed and the other would not. Change it on the loan with **Correct** beside the draw or **Reverse** beside the receipt, and both are put right together.

**Why does interest stop counting when a loan is in default?**
Interest that may never arrive shouldn't be reported as income. In default (accountants say non-accrual) it counts only when the money is received. The borrower still owes all of it.

**Why can't investors see loan ratios?**
Their working names borrowers who are late or in default, which is private to the fund. They are hidden from investors, advisors and relationship managers, and left out of statements, letters and other generated documents.

**Why close a period?**
So that figures you have reported can't change afterwards. Closing locks the dates, fixes each loan's income and value, and adds the interest receivable to the fund's value. Without it that interest isn't in the fund's value at all.

**Why does CapHive only suggest Watch or Default?**
Being late has many causes, and default changes the fund's reported income. So the days late are counted for you, and a person decides. Default also needs an approver.

**What does the AI see when I use a loan agent?**
For a bank statement, only the bank's texts where no borrower's name was found, with numbers hidden, and your borrowers' names. Never an amount. For a document, its text. For the review, the figures on it. It goes to the AI provider your firm has chosen.

**Can a loan agent record a receipt or change a loan by itself?**
No. It fills in the ordinary form or check, and a person saves. It also never decides whether a covenant is kept: CapHive compares the saved figure with the limit.

**Why are some items in a loan's Actions menu greyed out with a lock?**
They can't be used right now, and resting the mouse on one says why. For example, credit decisions need money to have been lent, **Write off** needs the loan to be in default, and most are closed while another request is waiting for approval.

**Why does the loan's Income tab differ from Portfolio Income?**
The **Income** tab counts interest as it is earned, day by day, whether or not it is paid. **Portfolio Income** on the holding counts it only when money arrives. The table of how the balances moved on the **Income** tab links the two.

### What happens when I …

**What happens when I click Use these terms?**
The terms go into the form of the **Terms** step and replace what was there. Nothing is sent for approval: you check the payments, then submit as usual. An uploaded term sheet is already saved with the loan's documents.

**What happens to a sentence that CapHive can't calculate?**
It stays on the page, quoted and marked **Not modelled**. If it changes what the borrower pays, such as a share of insurance proceeds, the loan shows **Partly modelled** in **Loan book** and on its own page, so nobody relies on the payments alone.

**What happens when I approve new loan terms?**
Every payment is scheduled, the first schedule is kept as the original, and the loan becomes ready to lend. The preparer gets an in-app message. No money moves until you record a draw.

**What happens when I record a receipt?**
It settles the oldest payments first, unless you choose others. Interest and fees become portfolio income, and principal repaid makes a sale in the fund's investments. If the fund's ledger is on, a draft journal is prepared too. The borrower isn't told.

**What happens when a borrower pays more than is due?**
You choose. **Keep on account** saves it for a later payment. **Early repayment** reduces the loan now, and later payments are worked out again on the smaller amount.

**What happens when I reverse a receipt?**
The payments it settled are unpaid again from their original dates, its income is removed, and any principal goes back on the loan and the holding. The receipt stays on record as reversed, with your reason.

**What happens when I move a loan to Watch?**
It joins the **Watchlist** straight away, with no approval. Interest goes on counting and payments don't change. You can use **Return to performing** at any time.

**What happens when I mark a loan as Default?**
After approval, interest counted but never received leaves the fund's income, and new interest counts only when it arrives. No more can be lent on the loan. The borrower still owes everything, and the loan's value doesn't change.

**What happens when a loan returns to performing?**
From **Watch** only the label changes, straight away, even if a payment is late. From **Default** nothing may be overdue and an approver must agree. Interest then counts as income again from that day. Earlier months keep their figures, and interest earned during the default counts when the borrower pays it.

**What happens when I write off a loan, and can I undo it?**
The fund records a loss on that principal, and a full write-off closes the loan and gives up the unpaid interest. An approver can undo it until more money arrives: open the loan's **Credit** tab, find it under **Past decisions**, click **Review**, then **Undo write-off**.

**What happens when a borrower pays after a write-off?**
Click **Record recovery** on the closed loan. All of it is income, labelled Recovery. The loan stays closed, and the loss already recorded doesn't change.

**What happens when I forgive part of a loan?**
After approval the borrower never has to pay that part, and the fund records a final loss on it. Later payments are worked out on the smaller loan. If nothing else is owed, the loan closes.

**What happens when I swap a loan for shares (debt to equity)?**
After approval that part of the loan is no longer owed in cash, and the shares appear as a new line in the fund's investments. Shares you already held in the borrower keep their own cost and value.

**What happens when I approve a period close?**
Dates up to the end of the period are locked, the typed values become the loans' prices, and interest receivable joins the fund's value. If the ledger is running, one journal is posted. Compute the fund's ratios again to see the new value.

**What happens when I reopen a closed period?**
An approver must agree. The dates are unlocked, a journal posted by the close is reversed, and the interest leaves the fund's value until you close again. The old figures stay under **Past closes**.

**What happens when a covenant result is missed?**
The morning after the test date it is listed as **Result missing** and shows under **What needs attention**. It never counts as a pass. You can still record it later with **Record result**.

**What happens when I switch Loans off for a fund?**
The loan screens disappear and the morning summary stops for that fund. The loans, and the purchases, sales and income they made, all stay. Those entries can't be changed until you switch **Loans** back on.

**Does the borrower or an investor get an email from Loans?**
No. Only your own staff are told: approvers, the people who asked for a decision, and staff tagged **FundOps** or **FundAccounting**. Remind late borrowers yourself.

**What happens when I record a draw?**
The amount is added to what the borrower owes, the payments are worked out, and a purchase appears in the fund's investments. The first draw makes the loan **Active**. Nobody is emailed.

**What happens when I correct or remove a draw?**
The purchase in the fund's investments changes or goes with it, and unpaid payments are worked out again. Your reason is kept under **Activity ▾ → History**. A closed loan's draws can't be corrected.

**What happens when I delete a loan?**
The loan goes, and the borrower stays a stakeholder. The agreed terms are kept, so adding a loan to the same borrower with the same name uses them again. This is possible only while nothing has been lent.

**What happens when changed loan terms are approved?**
Unpaid payments after the start date are worked out again. Paid payments, and those due earlier, stay as they are. The **Original** column keeps the first schedule, so you can see how much changed, and the old version stays on the **Terms** tab.

**What happens when I record or correct a benchmark rate?**
Payments waiting for that rate are worked out, and unpaid ones that used it are worked out again, in every fund of your firm. Paid ones don't change. A rate dated in a closed period is refused.

**What happens when I change a loan's value?**
After approval, the new value sets one price for the loan, from the date you gave. Every fund of your firm holding it is revalued, and the popup lists them. What the borrower owes, the payments and the income stay the same.

**What happens when the fund draws on or repays its credit line?**
Only the **Borrowing** screen and compliance limits change. The fund's books, value and ratios don't, so enter the borrowing in the fund's accounts separately. A draw with a repay-by date shows under **What needs attention** from seven days before.

**What happens if I delete a distribution made with Distribute interest?**
The interest is offered again the next time you click **Distribute interest**. The receipts themselves don't change.

### Troubleshooting and edge cases

**Why don't I see Describe in words?**
It is offered only on a new loan's **Terms** step, before the terms are sent for approval, to someone who can edit the fund. The **Loan Setup** agent must also be on. Ask your company admin to open **Company menu → Agents**, open **Loan Setup**, click **Edit** and switch on **Enabled**. If it isn't listed, **Setup All Agents** adds it. You can always type the terms.

**Why does it say No reading of these terms gives my figure?**
No reasonable reading of the text gives exactly that payment, so nothing was changed. Check the amount, typed in full (3000000, not 30 lakh), and which payment it is. If both are right, a term is probably different from what the text says: correct it yourself.

**Why couldn't my term sheet be read?**
A scanned copy is a picture, with no text in it. Paste the text instead, or type the terms. A file must be a PDF or Word (.docx) file, up to 10 MB and 40 pages.

**Why don't I see Read bank statement or Read a document?**
The agent is off for your firm, or you can't edit this fund. Ask your company admin to switch on **Loan Receipts** or **Loan Covenants** under **Company menu → Agents**. You can always type a receipt, a covenant or a result yourself.

**Why does a bank statement row say Check this?**
The bank's text names two borrowers, names none, or the payment isn't clear, for example when a borrower has two loans. The row says why. Record it from the right loan with **Record receipt**.

**Why couldn't my loan document be read?**
A scanned copy is a picture, with no text in it. The AI may also not have answered: try again later, or enter the figures yourself. PDF, Word (.docx) and text files can be read.

**Why does the loan review have no summary?**
The AI didn't answer, or it wrote a number or a name that isn't in the figures, so CapHive left its words out. The figures on the page are complete without it.

**Why didn't I get the loan review email?**
It is sent only by the weekly run, only when something is late, due or ending, and only to staff tagged **FundOps** or **FundAccounting** who can see the fund. The agent and its schedule must both be on.

**Why does it say I've reached the limit?**
Each person can ask the AI for loans 30 times an hour, and a firm 200 times a day. Wait, or type the terms: nothing you have done is lost.

**Why does a payment say Waiting for rate?**
The loan's rate follows a benchmark, and the rate for the start of that period isn't recorded. Click **Record rate** on the loan, or add it in **Benchmark rates**. The payment is then worked out by itself.

**Why is my late loan not under What needs attention?**
Its terms allow some days of grace, and it is still within them. It already counts in the **Overdue** card and on **Dues**, and it joins the list once the grace days have passed.

**Why does it say the date falls in a closed period?**
That month or quarter was closed, so its figures are final. Use the first open date given in the message, or ask an approver to reopen the period from **Period close**.

**Why can't I write off a loan?**
Only a loan in default can be written off, so mark it as **Default** first. Money still on account must be used first too. A loan with a payment list can only be written off in full; use **Change value** to lower part of it.

**Why is Restructure greyed out or refused?**
The reason is shown beside it. Usually new terms are waiting for approval, money is on account, another fund holds the same loan, or the loan uses a payment list. Deal with that first, then try again.

**Why does my restructure request say These figures are out of date?**
Something changed after it was sent, such as a new receipt, draw or value. It can't be approved on old figures. The person who asked opens it, checks the new figures and clicks **Update and send again**.

**Why can't I approve the period close?**
Step 3 of the checklist lists what is missing, each with a link: often a loan without a value dated in the period, a missing benchmark rate, or a decision still waiting. It must also be submitted first, and you need the **Approver** role.

**Why was my receipts file refused?**
The message names each row and the problem, such as an unknown borrower, a date it can't read or a bank reference already recorded. Nothing was saved, so fix the rows and upload the whole file again. It must be an .xlsx file of up to 200 rows.

**Why does a loan ratio say Can't be calculated?**
A figure it needs is missing, usually a loan's value or an exchange rate. Open the ratio to see which loan and how to fix it, then click **Compute Ratios** again. The other ratios are still worked out.

**Why are some loans left out of the totals?**
They are in another currency and there is no exchange rate to the fund's currency. A note on the screen names the currency. Add the rate, and they are included.

**Why isn't the loan interest in the fund's value (NAV) yet?**
Interest receivable joins the fund's value only when its period is closed. Close the period, then compute the fund's ratios again. If you typed loan interest as a net current assets entry before, take it out, or it counts twice.

**Can one loan have several tranches?**
A loan can be lent in several draws on the same terms. If tranches have different rates or dates, add one loan for each. The largest borrower figure adds together all loans to the same borrower.

**Can open-ended (evergreen) funds use Loans?**
No. Loans are for closed-ended funds, and the switch isn't offered on an open-ended fund.

**Why can't I record a draw?**
The message says which rule stopped it: the date is before the loan starts, on or after its end, in the future or in a closed period, or the amount is more than is left to lend. A loan with a payment list must be lent in one go, for the full amount.

**Why can't I find the borrower when I add a loan?**
The borrower must be a stakeholder of your firm with the category **Portfolio Company**. Add it under [**Stakeholders → View Stakeholders**](/investors), then come back to **Add loan**.

**Why is the currency I need missing when I add a loan?**
Only currencies your firm has an exchange rate for are offered, because the loan must also be shown in the fund's currency. Add a rate under Company menu → [**Exchange Rates**](/exchange_rates), then open **Add loan** again.

**Why does it say Nobody can approve these terms yet?**
Nobody has both the **Approver** role and update access to this fund. Ask your company admin to give someone both, then send the terms.

**Why did CapHive's suggestion on a loan disappear?**
Its cause has gone: the late payment arrived, the covenant is back in line or was waived, or the loan was closed. CapHive takes the suggestion back by itself and nothing else changes.

**Why does CapHive suggest Default after 90 days, and can I change it?**
90 days from the oldest unpaid payment is the starting setting, and days of grace don't delay it. To change it, open **Credit → Loan settings** and enter another number of days, from 1 to 365.

**Why does a payment say Estimate?**
Its rate isn't fixed yet, so CapHive used the latest benchmark rate recorded. The amount becomes final when that period starts and its rate is known.

**Why is no penal interest suggested on a late loan?**
Either the loan's terms have no penal rate, or its late days are already charged; the popup says which. A day is never suggested twice. You can still type an amount yourself.

**Why can't I return a loan in default to performing?**
Something is still overdue: the message shows how much. Record what the borrower paid, then try again. It is also refused if today falls in a closed period, and it needs an approver. A loan on **Watch** has none of these limits.

**Why can't I undo a restructure or a write-off?**
You need the **Approver** role, and nothing may have happened since. A write-off can't be undone once more money has arrived. A restructure can't be undone after another payment, draw or change on the loan, or once the shares it brought were sold.

**Why can't I see Distribute interest?**
No cash interest is waiting to be paid out, or you can only read the fund. Interest already in a distribution, and tax the borrower withheld, aren't offered.

**Why was a draw on the fund's credit line refused?**
It is more than is available, dated in the future, or after the last day to draw. Record a repayment first, or use **Change facility** if the lender raised the limit or gave more time.

**Why can't I delete or merge a stakeholder who has a loan?**
The loan would lose its borrower, and repayments couldn't find the holding. To combine two records, merge the other stakeholder into the borrower. To remove the borrower, delete its loan first, which is possible only while nothing has been lent.

**Why didn't I get the morning loans email?**
It goes only to staff tagged **FundOps** or **FundAccounting** who can see the fund, and only on days when something needs attention. Ask your company admin to add the tag to your user.

## Related Guides

- [Portfolio Investments](portfolio_investments_user_guide) — the holding each loan makes, and how investments work in general.
- [Fund Ratios](fund_ratios_user_guide) — computing ratios, where the loan ratios appear.
- [Valuations](valuations_user_guide) — entering prices on the ordinary screen.
- [Capital Distributions](capital_distributions_user_guide) — paying the interest out to investors.
- [Fund Ledger](fund_ledger_user_guide) — the journals made by receipts and period closes.
- [Compliance Monitoring](compliance_monitoring_user_guide) — limits that read loans and borrowing.
- [Users and Roles](user_role_management_user_guide) — giving someone the Approver role.
