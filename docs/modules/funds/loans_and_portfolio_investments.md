# Loans and portfolio investments: which one to book

> **For:** fund operations, fund accounting and business teams. No technical knowledge needed.
> **Date:** 27 December 2026.
> **For button-by-button steps:** [Managing Loans User Guide](../../user_guides/managing_loans_user_guide.md).

## The short answer

**Book the loan. CapHive creates the portfolio investment for you. Never the other way round.**

| Question | Answer |
|---|---|
| Do I book a loan and the investment gets created? | **Yes.** The investment appears when you click **Record draw**, not when you add the loan |
| Do I book an investment and the loan gets created? | **No.** An investment never creates a loan, and can't be turned into one |
| Do I book both? | **No.** The same money would be counted twice |
| Who records interest and repayments? | You do, once, with **Record receipt** on the loan. The income and the sale are added to the investment for you |
| What about shares, funds and other non-loan holdings? | Book them as portfolio investments, as today. Nothing has changed |

```mermaid
flowchart LR
  subgraph You["What you record, on the loan"]
    A["Add loan<br/>and approve terms"] --> B["Record draw"] --> C["Record receipt"]
  end
  subgraph Cap["What CapHive adds, in the fund's investments"]
    P["Purchase"]
    I["Portfolio income"]
    S["Sale"]
  end
  A -. "adds nothing yet" .-> Cap
  B ==> P
  C == "interest and fees" ==> I
  C == "principal" ==> S
```

## Contents

1. [Key concepts](#1-key-concepts)
2. [Loan or ordinary investment: how to choose](#2-loan-or-ordinary-investment-how-to-choose)
3. [How it works, with one example](#3-how-it-works-with-one-example)
4. [Why the loan comes first](#4-why-the-loan-comes-first)
5. [What to do for each event](#5-what-to-do-for-each-event)
6. [Debt already booked as an ordinary investment](#6-debt-already-booked-as-an-ordinary-investment)
7. [Mistakes to avoid](#7-mistakes-to-avoid)
8. [Who does what](#8-who-does-what)
9. [Questions people ask](#9-questions-people-ask)

---

## 1. Key concepts

| Term | Meaning | Example |
|---|---|---|
| **Portfolio investment** | One purchase or sale made by a fund | Bought on 01/04/2026 for ₹10.00 cr |
| **Holding** | All of a fund's purchases and sales of one instrument, added up. This is the row on the Portfolio tab | Nila Foods, NCD Series A |
| **Instrument** | The thing held. Its price is shared by every fund of the firm that holds it | NCD Series A |
| **Loan** | A record beside one holding: terms, payments due, receipts, lateness and covenants | ₹10.00 cr at 14%, paid quarterly |
| **Draw** | The fund sends money to the borrower | ₹10.00 cr on 01/04/2026 |
| **Receipt** | Money arrives from the borrower | ₹35.00 lakh on 01/07/2026 |
| **Principal** | The money lent, without interest | ₹10.00 cr |
| **Period close** | Making a month's or quarter's loan figures final | January to March 2027 |

A loan doesn't replace the holding. **They are two views of the same money:**

| | The loan answers | The holding answers |
|---|---|---|
| Question | What does the borrower owe us, and when? | What did the fund pay, what is it worth, what did it return? |
| Holds | Terms, dues, days late, accrued interest, covenants, credit status | Cost, units, value, income, gain |
| Used by | Operations and credit teams | Fund value, returns (IRR, MOIC), ratios and reports |
| Who enters data | Your team | CapHive, from the loan |

₹1 crore (cr) = 100 lakh = ₹10,000,000.

---

## 2. Loan or ordinary investment: how to choose

Ask: **does the borrower have to pay the fund back on agreed dates?**

```mermaid
flowchart TD
  A["New deal"] --> B{"Must the money be repaid<br/>on agreed dates?"}
  B -- "No" --> P["Portfolio investment"]
  B -- "Yes" --> C{"Closed-ended fund with<br/>Loans switched on?"}
  C -- "No" --> P
  C -- "Yes" --> D{"Will it be converted to shares,<br/>or sold before it ends?"}
  D -- "Yes, that is the plan" --> P
  D -- "No, we expect repayment" --> L["Loan"]
```

| Deal | Book as | Why |
|---|---|---|
| Term loan, venture debt, working capital loan | **Loan** | Dues, lateness and accrued interest are needed |
| NCD or bond, held until it is repaid | **Loan** | The same |
| Loan with part of the interest added to it (PIK) | **Loan** | CapHive works out the added interest |
| Loan bought below face value, held until it is repaid | **Loan** | Enter the **Issue price** in the terms, so cost is what the fund really paid |
| Loan lent in stages | **One loan, several draws** | Each draw adds its own purchase |
| Tranches with different rates or dates | **One loan for each tranche** | A loan has one set of terms |
| Equity, preference shares, fund units | **Portfolio investment** | Nothing is owed on a date |
| Compulsorily convertible debenture (CCD), or a note meant to convert | **Portfolio investment** (our recommendation) | An ordinary holding has **Convert**. On a loan, the only route to shares is **Restructure → Swap for shares**, which marks the loan **Restructured** |
| Bond the fund expects to trade | **Portfolio investment** (our recommendation) | A loan's holding can't be sold by hand, and there is no screen for selling a loan to someone else |
| Any debt held by an open-ended (evergreen) fund | **Portfolio investment** | Loans are for closed-ended funds only |
| Warrants that come with a loan | **Portfolio investment**, on their own instrument | They are not repaid. The loan carries on separately |
| Money the **fund** borrows from a bank | **Neither.** Use **Borrowing → Add facility** | It is what the fund owes, not something it holds |

One fund can have both. A fund that lends to Nila Foods and also owns its shares has one loan and one ordinary investment, on two instruments.

---

## 3. How it works, with one example

**Alpha Credit Fund I** lends **Nila Foods** ₹10.00 cr at 14% a year, paid quarterly, from 01/04/2026.
Each quarter's interest is ₹10.00 cr × 14% ÷ 4 = **₹35.00 lakh**.

| Step | What you do | What the loan shows | What CapHive adds to the investments |
|---|---|---|---|
| 1 | **Add loan**: borrower, name, terms | Draft | The instrument "NCD Series A", if it doesn't exist. **No investment yet** |
| 2 | An approver approves the terms | Ready to lend, 12 payments planned | Nothing |
| 3 | **Record draw**: ₹10.00 cr on 01/04/2026 | Active, ₹10.00 cr owed | **Purchase**: 1,000,000 units at ₹100, cost ₹10.00 cr |
| 4 | **Record receipt** on 01/07/2026: ₹31.50 lakh cash + ₹3.50 lakh tax withheld | Payment settled | **Income**: ₹35.00 lakh |
| 5 | **Record receipt** on 01/01/2027: ₹1.35 cr, of which ₹35.00 lakh is due and ₹1.00 cr is an **early repayment** | ₹9.00 cr owed. Later payments fall to ₹31.50 lakh | **Income**: ₹35.00 lakh, and a **sale** of 100,000 units for ₹1.00 cr |
| 6 | The last principal is repaid | Closed | **Sale** of every unit left |

After step 5 both sides agree:

| | Loan | Holding |
|---|---|---|
| Still invested | ₹10.00 cr − ₹1.00 cr = **₹9.00 cr** owed | 1,000,000 − 100,000 = 900,000 units × ₹100 = **₹9.00 cr** cost |
| Gain on the repayment | – | ₹1.00 cr received − ₹1.00 cr cost = **₹0** |

**Things to know**

- One unit is ₹100 lent. In other currencies, one unit is 1 of that currency.
- A dollar loan in a rupee fund stays in dollars on the loan. The holding is converted at the rate accepted for that day. Without a rate, the draw is refused.
- Interest **earned but not yet received** is on the loan from the first day. It joins the fund's value only when the period is closed.
- Entries made by a loan show a lock. They can be viewed but not edited or deleted.

---

## 4. Why the loan comes first

| Reason | What it means |
|---|---|
| **The loan knows more** | It has a rate, dates and a schedule. A purchase has only a date, an amount and units, so CapHive couldn't work out the loan from it |
| **Terms are checked before money moves** | Money can't be recorded as lent until an approver has agreed the terms |
| **One entry, not two** | A receipt updates the dues, the income and the holding together |
| **The two can't drift apart** | If someone could type a sale on the holding, the loan could say ₹10.00 cr is owed while the fund holds ₹9.00 cr |

**What CapHive refuses, so that this order is kept**

| You try to | What happens | Do this instead |
|---|---|---|
| Add a loan on an instrument the fund already holds | Refused, with a link to the holding | See [section 6](#6-debt-already-booked-as-an-ordinary-investment) |
| Type or import a purchase on a loan's holding | Refused | **Record draw** |
| Type or import a sale on a loan's holding | Refused | **Record receipt** |
| Edit or delete an entry a loan made | Not offered | **Correct** the draw, or **Reverse** the receipt |
| Delete a loan's holding | Not offered | A loan with nothing lent can be deleted. Otherwise correct it on the loan |
| Split, combine or convert a loan's units | Refused | **Change terms** or **Restructure** |

One thing is **warned about, not refused**: typing interest as portfolio income on a loan's holding. The form shows a warning, but it can still be saved, and the interest then counts twice.

---

## 5. What to do for each event

| Event | On the loan | What changes in the holding |
|---|---|---|
| Money goes to the borrower | **Record draw** | A purchase is added |
| Interest or a fee arrives | **Record receipt** | Income is added |
| Principal is repaid | **Record receipt** | A sale is added |
| Many payments arrive at once | **Dues → Upload receipts** (up to 200 rows a file) | As above, for each row |
| The borrower is late | Nothing to type. CapHive counts the days | Nothing |
| The rate or dates change | **Actions → Change terms** | Nothing |
| The loan is worth less than is owed | **Actions → Change value** (approval needed) | The value falls. Cost doesn't change |
| Interest is no longer expected | **Actions → Mark as Default** (approval needed) | Nothing. Use **Change value** as well if needed |
| Principal is lost | **Mark as Default**, then **Write off** (approval needed) | A sale for ₹0, so the cost becomes a loss |
| Part of the loan becomes shares | **Restructure → Swap for shares** (approval needed) | Units leave the loan, and the shares appear as a new holding |
| A draw was typed wrongly | **Correct** beside the draw | The purchase is replaced |
| A receipt was typed wrongly | **Reverse**, then record it again | Its income and sale are removed |
| The month or quarter ends | **Period close** | Typed values become prices. Interest receivable joins the fund's value |
| Interest is paid out to investors | **Period close → Distribute interest** | Nothing |

---

## 6. Debt already booked as an ordinary investment

Some funds booked debt as ordinary investments before Loans existed. Switching Loans on **doesn't change those investments**, and there is **no button to convert them**.

| Choice | When | What it costs |
|---|---|---|
| **A. Leave it as it is** (recommended) | It ends soon, it works well today, or its figures are in reports already sent | No schedule, lateness or loan ratios for that one deal |
| **B. Move it to a loan** | It has years to run, and you need dues, lateness and covenants | The old holding is deleted and its history entered again |

**A sensible rule:** choose a start date. Every new deal from that day is a loan. Older deals run off as ordinary investments, unless there is a strong reason to move one.

### Don't move a deal if any of these is true

| Check | Why |
|---|---|
| A sale from the holding is part of a distribution to investors | Deleting it removes the entry behind a payment already made |
| Financial statements or investor reports already include it | Past figures could change. The fund accountant must agree first |
| Another fund of the firm holds the same instrument | Leave that fund's holding and the instrument alone. Ask CapHive support |

### Steps to move one deal

Do this with the fund accountant, and ask CapHive support to try it on a test copy first.

```mermaid
flowchart LR
  A["1. Download<br/>the old records"] --> B["2. Accountant<br/>agrees"] --> C["3. Delete the<br/>old holding"] --> D["4. Add loan,<br/>new name"] --> E["5. Approve<br/>terms"] --> F["6. Draws and receipts,<br/>original dates"] --> G["7. Set the<br/>value"] --> H["8. Compare<br/>with step 1"]
```

1. **Download** the old purchases, sales, income and valuations. This is what you compare with at the end.
2. **Get the accountant's agreement**, using the checks above.
3. **Delete the old holding.** This deletes all of its purchases, sales and income in that fund.
4. **Add the loan under a slightly different name**, such as "NCD Series A – Loan". The old instrument keeps its old prices. They were for a different unit size, for example ₹10 lakh a unit instead of ₹100, and would give the loan a wrong value.
5. **Enter the terms** with the original dates, and have them approved.
6. **Record every draw and receipt** in date order, on its original date. Past dates are accepted, unless they fall in a closed loan period.
7. **Set today's value** with **Change value**, if it isn't worth its face value.
8. **Compare with step 1.** Then compute the fund's ratios again, and ask the accountant whether allocations need to be run again.

| What to compare | Should match |
|---|---|
| Total purchases | Amount paid for all draws |
| Total income | Interest and fees received, **including** tax withheld |
| Total sales | Principal repaid |
| Cost still held | Principal owed, for a loan made at face value with no added interest |
| Value | The last agreed value |

**A common difference:** if income used to be typed net of tax, the new total is higher by the tax withheld. ₹31.50 lakh a quarter becomes ₹35.00 lakh.

---

## 7. Mistakes to avoid

| Mistake | What goes wrong | How to avoid it |
|---|---|---|
| **Changing the name to get past "The fund already holds … as an investment"** | The fund shows ₹20.00 cr invested when it lent ₹10.00 cr | Use another name only if it really is a different deal. Otherwise see [section 6](#6-debt-already-booked-as-an-ordinary-investment) |
| **Importing a loan's purchase under a slightly different name**, such as "NCD Series-A" | CapHive sees a new instrument and accepts it. The money is counted twice | Leave loans out of the portfolio investment import file |
| **Typing interest as portfolio income** | Income is counted twice | Use **Record receipt** only |
| **Adding the loan and stopping there** | The fund shows no investment, though the money has gone out | Record the draw on the day the money leaves |
| **Another fund buying the instrument a loan uses** | Both funds share one price, so one fund's purchase can change the other's value | Give each fund's deal its own instrument name |
| **Typing loan interest into Net Current Assets as well** | After a period close, it counts twice in the fund's value | Remove the typed interest once you close periods |
| **Switching Loans off to unlock an entry** | It doesn't work. The entries stay locked | Correct it on the loan |

### Monthly check for operations

| # | Check | Where |
|---|---|---|
| 1 | Every payment to a borrower in the bank has a draw | Bank statement and the loan's draws |
| 2 | Every receipt from a borrower is recorded | **Loans → Dues** |
| 3 | No borrower has a debt holding **without** an **Open loan** button, unless it is a known older deal | Portfolio tab → the holding |
| 4 | No loan interest was typed as income by hand. Entries made by a loan show a lock | The holding's **Income** tab |

Check 3 finds double bookings. CapHive can't tell that two different names are the same deal.

---

## 8. Who does what

| Task | Who | Needs |
|---|---|---|
| Decide between loan and investment | Deal team with fund operations | This page |
| Switch Loans on | CapHive support for the firm, then the fund's editor under **Features** | Closed-ended fund |
| Add the loan, record draws and receipts | Operations | Update access to the fund |
| Approve terms, value changes, write-offs and closes | Approver | **Approver** role and update access |
| Book equity and other holdings | Operations, as today | Update access to the fund |
| Agree moving an old deal | Fund accountant | – |

- The system lets an approver approve their own work. If your firm wants two people, make it your own rule.
- Investors never see the loan screens. What they see of the fund's holdings follows the fund's usual portfolio settings.
- How loan income, tax withheld and discounts are treated in the accounts still needs an auditor's review. See [Decisions for review](debt_fund_decisions_for_review.md).

---

## 9. Questions people ask

**We approved the loan. Why is there no investment?**
Approval only agrees the terms. The investment appears when you record the first draw.

**Can we record a draw before the terms are approved?**
No. Send the terms for approval before the money goes out.

**The loan is lent in three parts. Is that three investments?**
It is three purchases in one holding, and one loan.

**Does booking a loan change how returns are worked out?**
No. The loan makes ordinary purchases, income and sales, so IRR and MOIC are worked out as for any investment.

**Why is the holding's value different from what the borrower owes?**
The holding shows what the loan is **worth**, and the loan shows what is **owed**. They differ after a value change, or when the loan was bought at a discount. Unpaid interest isn't in the holding's value either.

**Can I still enter a price on the valuations screen?**
Yes, but it applies at once, without approval. **Change value** on the loan asks an approver first, so use that.

**Can I add a purchase to a loan's holding at all?**
Only a what-if (proforma) entry, which isn't counted in the fund's figures.

**The borrower gives us shares as well as repaying the loan. What do I book?**
If the shares replace part of the loan, use **Restructure → Swap for shares**. If they are extra, book an ordinary investment on their own instrument.

## Related documents

- [Debt funds: a short overview](debt_funds_overview.md): key concepts, screens and actions. Start here if you are new.
- [Managing Loans User Guide](../../user_guides/managing_loans_user_guide.md): every screen and button.
- [Portfolio Investments User Guide](../../user_guides/portfolio_investments_user_guide.md): ordinary investments.
- [Debt funds: decisions for review](debt_fund_decisions_for_review.md): what was decided, and what still needs sign-off.
- [Debt funds explained](debt_fund_gap_analysis.md#2-debt-funds-explained): background for people new to lending.
