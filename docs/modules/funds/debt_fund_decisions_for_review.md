# Debt funds: decisions and assumptions for business review

> **For:** the business team, fund accounting, and the fund's auditor. No technical knowledge needed.
> **Date:** 26 December 2026. **Status:** for review. Nothing is live yet.
> **New to debt funds?** Read [Debt funds explained](debt_fund_gap_analysis.md#2-debt-funds-explained) first.

## Contents

- [How to review this](#how-to-review-this)
- [1. Key decisions made on 26 December 2026](#1-key-decisions-made-on-26-december-2026)
- [2. Scope: what is and isn't included](#2-scope-what-is-and-isnt-included)
- [3. What stays exactly as it is](#3-what-stays-exactly-as-it-is)
- [4. Loans, terms and money lent](#4-loans-terms-and-money-lent)
- [5. Payments and money received](#5-payments-and-money-received)
- [6. Interest earned and income](#6-interest-earned-and-income)
- [7. Locks: keeping a loan and its investment in step](#7-locks-keeping-a-loan-and-its-investment-in-step)
- [8. Loans in trouble](#8-loans-in-trouble)
- [9. Restructuring a loan](#9-restructuring-a-loan)
- [10. Loan ratios](#10-loan-ratios)
- [11. Period close and the books](#11-period-close-and-the-books)
- [12. Fund borrowing and compliance](#12-fund-borrowing-and-compliance)
- [13. Approvals, access and notifications](#13-approvals-access-and-notifications)
- [14. AI](#14-ai)
- [15. Choices made during the build](#15-choices-made-during-the-build)
- [16. What hasn't been checked](#16-what-hasnt-been-checked)
- [Sign-off](#sign-off)

---

## How to review this

1. Start with [section 1](#1-key-decisions-made-on-26-december-2026). These matter most.
2. Skim the other sections. Write **OK** or your change in the last column.
3. The auditor needs only the rows marked **Auditor**.

```mermaid
flowchart LR
    A["Phases 1 and 2<br/>loans, payments, income<br/><b>built, in testing</b>"] --> B["Phase 4<br/>trouble, restructure, ratios<br/><b>next</b>"]
    B --> C["Phase 5<br/>period close, books<br/><b>planned</b>"]
    C --> D["Phase 6<br/>fund borrowing<br/><b>planned</b>"]
    D --> E["Assistant<br/>and connected AI tools<br/><b>planned</b>"]
    E --> F["Phase 3 and AI agents<br/><b>last</b>"]
```

| Label | Meaning |
|---|---|
| **Decided** | The product owner has ruled on it |
| **Approved** | Part of a design the product owner has approved |
| **Assumed** | Our working choice. Please confirm it |
| **Recommended** | Chosen by the build team while the product owner was away, on their instruction to go ahead. Please confirm it |

**Terms used throughout**

| Term | Meaning | Example |
|---|---|---|
| Loan | One borrower's debt to one fund | Kaveri Logistics owes ₹6.00 cr at 16% a year |
| Principal | The money lent, without interest | ₹6.00 cr |
| Payment due | One payment the borrower must make | ₹24.00 lakh on 14/02/2027 |
| Receipt | Money that arrived | ₹15.00 lakh on 31/03/2027 |
| Accrued interest | Interest earned but not yet due | 45 days of the current quarter |
| Holding | The loan as it appears in the fund's investments | 600,000 units, 1 unit = ₹100 lent |
| Non-accrual | Interest stops counting as income, because it may never arrive | Orion Textiles, 90 days overdue |

1 crore (cr) = 100 lakh = ₹10,000,000. The names and amounts here are made-up examples.

---

## 1. Key decisions made on 26 December 2026

These were open questions. The product owner accepted the recommendation on each, and CapHive is being built this way. **The auditor should still confirm the marked rows**: changing them after they are built means rework.

| # | Decision | Why | Example | Confirm with | Review |
|---|---|---|---|---|---|
| Q1 | **Equal months.** The last day of a month counts in that month | A loan with equal payments should show equal monthly income | ₹35.00 lakh a quarter, due on the 1st, shows ₹11.67 lakh every month, instead of 11.67, 10.89 and 12.06. Over a loan's life the total is the same. A single year can differ by one day's interest if the amount lent changed during it: ₹9,783 on ₹82.55 lakh in our example | **Auditor** | |
| Q2 | **When a loan stops paying, interest counted but never received is taken back out of income** | Otherwise the fund reports income it may never get | Orion on 11/12/2026: ₹35.80 lakh is reversed. The borrower still owes it | **Auditor** | |
| Q3 | **A settlement counts as principal first, only for loans in default.** The unpaid interest is given up | It shows the real loss on the money lent. Ordinary receipts still pay interest before principal | Orion owes ₹4.00 cr plus ₹54.00 lakh interest and settles for ₹1.60 cr: the loss is ₹2.40 cr, not ₹2.94 cr | **Auditor** | |
| Q4 | **Money received after a write-off is income, labelled "Recovery"** | The investment is already at zero, so there is nothing left to sell | ₹10.00 lakh arrives a year later: ₹10.00 lakh of Recovery income | **Auditor** | |
| Q5 | **An approver can undo a write-off**, with a reason | Mistakes shouldn't need support to fix | The loss is removed and the payments reopen. Both entries stay in History | – | |
| Q6 | **Loan ratios are left out of investor statements, letters and the investor assistant**, as well as the Ratios page | The working names late borrowers | An investor asking the assistant for "at risk 90+" gets no figure | – | |
| Q7 | **The ordinary Valuations screen keeps working without approval**, with a note pointing to the loan | Existing functionality stays as it is | Quarter-end values are entered as today. A value cut made from the loan needs approval | – | |
| Q8 | **Distribution yield uses the average paid-in capital of the last 12 month-ends** | One capital call late in the year doesn't distort it | – | – | |

**Still to be named by the business:** the first firm to use loans, and its country. That decides which holiday calendars and benchmark rates are needed. It doesn't hold up the build.

---

## 2. Scope: what is and isn't included

| # | Decision | Status | Review |
|---|---|---|---|
| S1 | Closed-ended funds only. Loans can't be switched on for open-ended funds | Decided | |
| S2 | Loans live under the fund's **Portfolio** tab, beside Investments. The normal Portfolio screens stay | Decided | |
| S3 | A fund may hold loans and shares together. Loan ratios ignore the shares; the fund's overall return includes both | Assumed | |
| S4 | Loans are off by default. CapHive switches them on for a firm, then the firm switches them on for each fund | Assumed | |
| S5 | Several tranches are entered as one loan each and totalled by borrower | Assumed | |

**Left for later**

| Not included now | Meanwhile |
|---|---|
| Borrowers logging in | Staff record everything |
| Bank feeds | Receipts are typed or uploaded |
| Payment dates moved for bank holidays | Weekends are handled if the terms say so. For holidays, upload a payment list |
| Fund cash planning and scenarios | Stays outside CapHive |
| Cash sweeps, early repayment protection, warrants | Recorded as text, not calculated |
| Combined covenants, such as "dividends only if…" | Recorded as a yes/no promise |
| Guarantors and co-borrowers as records | Recorded as text |

---

## 3. What stays exactly as it is

**Rule set by the product owner: existing portfolio investments and existing functionality don't change.**

| Existing thing | How it is protected | Status |
|---|---|---|
| Investments already recorded | Their data isn't touched | Decided |
| Buying, selling, splitting, converting and valuing investments | The calculations aren't edited. New refusals apply only where a loan is involved | Decided |
| Funds without loans | Same screens, same figures | Decided |
| Existing emails | Not changed. Loans have their own | Decided |

---

## 4. Loans, terms and money lent

| # | Decision | Example | Status | Review |
|---|---|---|---|---|
| L1 | A loan is an extra record on top of one investment in the fund, so returns and statements keep working | Lending ₹8.00 cr also adds an ₹8.00 cr purchase | Decided | |
| L2 | A loan can be in any currency with two decimals, like the rest of the portfolio | A $1.0m loan in a rupee fund shows dollars on the loan and ₹8.30 cr in the fund, at 83.00 | Decided | |
| L3 | Terms must be approved before money can be lent, and can't be edited afterwards. A change is a new version | 14% becomes 15% from 01/07/2027; payments already due stay at 14% | Assumed | |
| L4 | The first approved schedule is kept for comparison | "Original ₹35.00 lakh, latest ₹37.50 lakh" | Assumed | |
| L5 | A payment list can be uploaded instead of calculated. The whole loan must then be lent at once | 9 irregular payments from a term sheet | Assumed | |
| L6 | You can't lend more than the approved amount, on a future date, or outside the loan's dates | "Only ₹3.00 cr is left to draw" | Assumed | |
| L7 | Lending more doesn't undo a value the fund already set | Valued at 90%, then ₹3.00 cr more is lent: the whole loan stays at 90% | Assumed | |
| L8 | Floating rates are typed in, not fed automatically. Later payments show as estimates | SOFR 4.30% + 5.50% | Assumed | |
| L9 | A rate typed wrongly can be corrected, and unpaid payments are recalculated | 43 corrected to 4.3 | Assumed | |
| L10 | A wrong draw is **corrected from the loan**, with a reason. Not allowed after a later receipt: reverse the receipt first | ₹8.00 cr corrected to ₹7.00 cr changes both the loan and the investment | Decided | |
| L11 | A second loan can't be placed on an investment the fund already holds | – | Assumed | |

---

## 5. Payments and money received

| # | Decision | Example | Status | Review |
|---|---|---|---|---|
| P1 | A receipt pays the oldest payment first; staff can change this | ₹40.00 lakh clears two payments of ₹18.00 lakh, and ₹4.00 lakh goes to the third | Assumed | |
| P2 | Within one payment, the order is charges, then interest, then principal | – | Assumed | |
| P3 | Days overdue count from the **oldest** unpaid payment. Paying a newer one doesn't reset it | Orion stays at 200 days | Assumed | |
| P4 | A payment due today isn't overdue until tomorrow | – | Assumed | |
| P5 | Grace days delay the reminder, never the due date | 5 days' grace: 3 days late, but not on the attention list yet | Assumed | |
| P6 | Tax the borrower withholds (TDS) counts as received income | ₹31.50 lakh cash + ₹3.50 lakh TDS settles ₹35.00 lakh | Assumed, **Auditor** | |
| P7 | Extra money is either kept on account or used as early repayment. Staff choose | ₹37.00 lakh against ₹35.00 lakh: ₹2.00 lakh kept | Assumed | |
| P8 | An early repayment lowers later interest | ₹10.00 cr becomes ₹9.00 cr; the coupon falls from ₹35.00 to ₹31.50 lakh | Assumed | |
| P9 | Penal interest is only **suggested**. A person decides to charge it | ₹24.00 lakh × 2% × 45 ÷ 365 = ₹5,917.81 | Assumed | |
| P10 | Other charges, such as a share of revenue, are added by hand with a reason | ₹30.00 lakh due 30/06/2027 | Decided | |
| P11 | A receipt is never edited. A mistake is reversed, which undoes its income, any sale it made and the payments it settled | Both entries stay in History | Assumed | |
| P12 | The same bank reference can't be recorded twice in an upload | "HDFC-1182 is already recorded for Nila Foods" | Assumed | |

---

## 6. Interest earned and income

| # | Decision | Example | Status | Review |
|---|---|---|---|---|
| I1 | On the Income screen, income is what was **earned**, not what was received | A quarterly payer shows income every month | Assumed, **Auditor** | |
| I2 | A receipt is not extra income | ₹5.00 lakh paid late in April isn't April income | Assumed, **Auditor** | |
| I3 | The loan's screens use earned income. The fund's existing portfolio income and returns still use money **received** | Nila's ₹35.00 lakh joins portfolio income when it is paid | Assumed, **Auditor** | |
| I4 | Interest due but unpaid still counts as earned, until the loan is moved to non-accrual | Kaveri, 45 days late | Assumed, **Auditor** | |
| I5 | The last day of a month counts in that month | See Q1 | Decided, **Auditor** | |
| I6 | Interest added to the loan by its terms (PIK) is income, though no cash arrives | ₹10.00 cr at 4% becomes ₹10.10 cr after a quarter | Assumed, **Auditor** | |

---

## 7. Locks: keeping a loan and its investment in step

**Why:** a loan and its investment show the same money. If only one is changed, the loan can say ₹8.00 cr is owed while the fund says it holds ₹7.00 cr.

| # | What is refused | What to do instead | Status | Review |
|---|---|---|---|---|
| K1 | Editing or deleting a purchase, sale or income entry that a loan made | Correct the draw, or reverse the receipt, on the loan | Decided | |
| K2 | Typing, importing or converting a purchase or sale into a loan's investment | Record draw or Record receipt on the loan | Decided | |
| K3 | Deleting a borrower or instrument while a loan uses it | A loan with nothing lent can be deleted first | Decided | |
| K4 | Splitting or combining a loan's units | Change terms on the loan | Decided | |
| K5 | Merging a borrower into another stakeholder | Merge the other stakeholder into the borrower | Decided | |

- Every refusal says why and what to do instead.
- What-if (proforma) entries are still allowed, because they aren't counted in the fund.
- K3 to K5 follow the instrument or borrower, so they apply in every fund of the firm that uses it.

---

## 8. Loans in trouble

*Next to be built.*

| # | Decision | Example | Status | Review |
|---|---|---|---|---|
| T1 | CapHive only **suggests** a status. A person decides | A loan can be 90 days late because of a bank error | Approved | |
| T2 | Default and non-accrual are suggested at 90 days overdue. Each fund can change the number | Day 89: no suggestion. Day 90: suggested | Assumed, **Auditor** | |
| T3 | Watch is suggested at 30 days overdue, after a broken covenant, or after two early warnings running | – | Assumed | |
| T4 | In non-accrual the borrower still owes everything. Only the fund's income stops | – | Assumed, **Auditor** | |
| T5 | If the borrower catches up, interest counts again from the day the return is approved. Closed periods don't change | – | Assumed, **Auditor** | |
| T6 | A result exactly at a covenant's limit is a pass | Limit 4.0x, result 4.0x | Assumed | |
| T7 | A missing or untrusted figure is never a pass | "Can't be tested" stays on the action list | Assumed | |
| T8 | A waiver needs approval and has an end date. The failed result stays on record | Waived to 30/06/2027; a new breach isn't covered | Assumed | |
| T9 | A covenant figure can be filled in from the borrower's KPI report, but counts only when a person saves it | 1.62x from the March report | Assumed | |
| T10 | Changing a loan's value first lists every fund in the firm that holds the same instrument | – | Assumed | |
| T11 | No more money can be lent to a loan in default | "This loan is in default" | Assumed | |

---

## 9. Restructuring a loan

*Design approved on 26/12/2026. [Full design, with the popups](../../../openspec/changes/debt-fund-management/phase4-restructure.md).*

**Example:** Kaveri owes ₹6.00 cr and is 45 days late on ₹24.00 lakh of interest.

| Choice | What it means | Owed afterwards | Effect on the fund |
|---|---|---|---|
| New terms | More time, a new rate or new dates | ₹6.00 cr | None now |
| Forgive ₹1.00 cr and the late interest | Never has to be paid | ₹5.00 cr | Final loss of ₹1.00 cr |
| Add the late interest to the loan | Still owed, but later, with interest on it | ₹6.24 cr | None now |
| Swap ₹2.00 cr for shares | The fund gets shares instead | ₹4.00 cr | Cost moves from the loan to the shares |

| # | Decision | Status | Review |
|---|---|---|---|
| R1 | One request for each part of a deal, with new terms last | Approved | |
| R2 | Interest added to a healthy loan stays counted as earned. In non-accrual it counts only when paid | Approved, **Auditor** | |
| R3 | Swapped shares go on their own line with their own price, so shares already held keep their cost and value | Approved | |
| R4 | Nothing changes until approved. If a receipt arrives while waiting, it is saved and approval is blocked until the figures are updated | Approved | |
| R5 | An approver can undo a restructure until another payment, draw or change is recorded | Approved | |
| R6 | **Forgive** ends the borrower's debt. **Write off** means the fund stops expecting the money, but the borrower still owes it | Approved, **Auditor** | |
| R7 | On loans with an uploaded payment list, only unpaid payments can be forgiven at first | Approved | |
| R8 | Refused if another fund in the firm holds the same instrument, because its value would change too | Approved | |

---

## 10. Loan ratios

*Design approved on 26/12/2026.*

| # | Decision | Example | Status | Review |
|---|---|---|---|---|
| N1 | Ratios have one standard CapHive definition. Firms can't edit them yet | – | Approved | |
| N2 | Running yield divides by today's **value**, not the amount lent. A loan in non-accrual adds no interest, but its value still counts | ₹2.36 cr ÷ ₹17.30 cr = 13.6%. On the amount lent it would be 11.8% | Approved | |
| N3 | An overdue loan still counts in running yield until it is in non-accrual | Leaving out overdue loans too would give 8.1% | Approved | |
| N4 | A missing figure gives "Can't be calculated" and names the loan. It is never treated as zero | "No value for Kaveri Logistics" | Approved | |
| N5 | Loan ratios are hidden from investors, because the working names late borrowers | Also hidden outside the Ratios page: see Q6 | Decided | |
| N6 | "90 days or more" includes day 90 | Today's Overview card starts at day 91 and will change | Assumed | |
| N7 | Recovery rate counts settled loans only | A new default doesn't show as 0% recovered | Approved | |

---

## 11. Period close and the books

*Planned. Please review before it is built.*

| # | Decision | Example | Status | Review |
|---|---|---|---|---|
| C1 | Each fund closes monthly or quarterly. An approver approves the close | Jan–Mar 2027 income: ₹58.88 lakh | Assumed | |
| C2 | A close needs a value for every loan | "Orion Textiles needs a value" | Assumed | |
| C3 | After a close, nothing can be dated in that period unless an approver reopens it, latest period first | – | Assumed, **Auditor** | |
| C4 | Interest earned but unpaid is included in the fund's value, once | ₹71.40 lakh | Assumed, **Auditor** | |
| C5 | A receipt lowers interest receivable. It doesn't add income again | Bank +31.50, TDS receivable +3.50, receivable −35.00 | Assumed, **Auditor** | |
| C6 | A discount is spread over the loan's life as income, not booked as a gain at the end | Bought at ₹9.80 cr, repaid at ₹10.00 cr | Assumed, **Auditor** | |
| C7 | If the fund doesn't use the ledger, the close still works, with no journal | – | Assumed | |

---

## 12. Fund borrowing and compliance

*Planned.*

| # | Decision | Status | Review |
|---|---|---|---|
| B1 | The fund's own borrowing is recorded as facilities, draws and repayments, and can't go over the limit | Assumed | |
| B2 | Compliance can test the largest borrower and the days borrowed, with the limits set for each fund | Assumed | |
| B3 | CapHive supplies the figures. **Counsel must confirm which regulatory limits apply**, in India and elsewhere | Assumed | |

---

## 13. Approvals, access and notifications

| # | Decision | Status | Review |
|---|---|---|---|
| A1 | Anyone with the Approver role can approve, **including their own work**. The page names who prepared it and who approved it | Decided | |
| A2 | Approval is needed for terms, default, value cuts, write-offs, waivers, restructures and period closes | Assumed | |
| A3 | Approval isn't needed to record a draw, a receipt, a charge or a covenant result. All are kept in History | Assumed | |
| A4 | Staff who can see the fund see its loans; staff who can edit the fund can change them | Assumed | |
| A5 | Investors, and advisors working inside a firm, never see loans | Assumed | |
| A6 | One morning email per firm to the operations and accounting teams, only when something needs attention. It can't be muted | Assumed | |
| A7 | Borrowers and investors are never emailed about loans | Assumed | |

---

## 14. AI

*Built last.*

| # | Decision | Status | Review |
|---|---|---|---|
| M1 | AI can draft a loan's terms from a description or term sheet. CapHive's own code does every calculation | Decided | |
| M2 | Staff can correct the draft in words, and a person approves the terms | Decided | |
| M3 | Every drafted term shows the sentence it came from. A term with no source is dropped | Assumed | |
| M4 | It is off until the firm agrees in writing, because term sheets go to an AI provider | Assumed | |
| M5 | The support assistant and connected AI tools will also answer questions about loans, within what each person may see | Decided | |
| M6 | The eleven agents in the product requirements document are built after everything else | Decided | |

---

## 15. Choices made during the build

These came up while building phases 4 to 6. Each is how CapHive will work once that phase is released.

**Covenants (the promises a borrower makes)**

| # | Decision | Example | Status | Review |
|---|---|---|---|---|
| V1 | The suggested fix-by date counts from the day the breach is recorded, not the test date | Tested 31/03, recorded 10/04, 30 days to fix: 10/05 | Recommended | |
| V2 | Reaching the warning level is already a warning when the promise is "at most"; when it is "at least", only going below it is | Warning at 3.5x, result 3.5x: early warning | Recommended | |
| V3 | A result can be recorded only for a planned test date. A document can be accepted early | – | Recommended | |
| V4 | A negative figure under an "at most" ratio needs a note, because it can look like a pass | Profit is negative, so debt ÷ profit is −3.0x | Recommended | |
| V5 | Stopping a covenant needs a reason. Its results stay | – | Recommended | |

**Status and approvals**

| # | Decision | Example | Status | Review |
|---|---|---|---|---|
| A8 | A suggestion that was dismissed isn't made again for the same payment or result | Default dismissed as a bank error stays dismissed | Recommended | |
| A9 | Moving a loan to Watch, and from Watch back to Performing, needs no approval | Income and value don't change | Recommended | |
| A10 | A request is emailed to everyone who can approve it. A covenant breach is emailed to the operations team | – | Recommended | |
| A11 | A default can't be dated in the future, before the first draw, or before an earlier default ended | – | Recommended | |
| A12 | Interest earned while in default stays out of income after the loan recovers, until it is paid | – | Recommended, **Auditor** | |
| A13 | Money received while in default is income up to the interest and fees it pays. Principal is never income | – | Recommended, **Auditor** | |

**Write-offs**

| # | Decision | Example | Status | Review |
|---|---|---|---|---|
| W1 | Writing off all the principal also gives up unpaid interest and closes the loan | Orion: ₹2.40 cr and its unpaid interest | Recommended, **Auditor** | |
| W2 | Writing off part gives up principal only. Payments already due stay owed | – | Recommended, **Auditor** | |
| W3 | Part of a loan can't be written off if it uses an uploaded payment list | Its later payments can't be worked out again | Recommended | |
| W4 | After a part write-off, the rest of the loan keeps its value, up to the principal still owed | Valued at ₹1.60 cr, ₹3.00 cr of ₹4.00 cr written off: value becomes ₹1.00 cr | Recommended, **Auditor** | |
| W5 | A write-off can't be undone after more money arrives, or once it is in a distribution to investors | Reverse the receipt first | Recommended | |
| W6 | On a loan in another currency, the whole loss shows as price, none as currency | – | Recommended, **Auditor** | |
| W7 | CapHive doesn't say whether the borrower still owes a written-off amount by law. It says the fund stops counting it as owed, and that later money is recorded as a recovery. To let the borrower off for good, use Restructure and Forgive | – | Recommended | **Legal** |
| W8 | The popups that ask for a write-off, a new value, a default, a waiver or a restructure say "Send for approval only asks. Nothing changes until an approver agrees". The approver's own popup says what happens on Approve | – | Recommended | |
| W9 | A ratio file can't change a loan ratio, and can't use the label "Loan ratio" on a row of its own. That row is refused with the reason; the other rows are saved | Recovery rate "n/a" uploaded with the label "Board pack" would show it to investors as 0 | Recommended | |
| W10 | The receipt screens say "Tax withheld", as the Income tab and the upload template already did. The tooltip says it is called TDS in India | – | Recommended | |
| W11 | A loan in default is counted under both Payments and Credit on the Overview, so those counts can add up to more than All. The tooltip says so | – | Recommended | |

**Restructures**

| # | Decision | Example | Status | Review |
|---|---|---|---|---|
| RS1 | Forgiven interest that had counted as income lowers income in the month it is forgiven | Kaveri earned ₹23.88 lakh in the quarter and ₹24.00 lakh is forgiven: income is −₹0.12 lakh | Recommended, **Auditor** | |
| RS2 | Forgiven principal counts as a loss in the Loss rate. Principal swapped for shares doesn't, because the fund now holds the shares | ₹1.00 cr forgiven of ₹6.00 cr lent: 16.7% | Recommended, **Auditor** | |
| RS3 | Interest added to a healthy loan stays income. On a loan in non-accrual it counts only when cash arrives | Orion's ₹54.00 lakh: no income yet | Recommended, **Auditor** | |
| RS4 | Forgiven, added or swapped amounts never count as received, and are never offered for distribution | – | Recommended | |
| RS5 | A restructured loan that was in non-accrual stays in it until someone returns it to Performing. Nothing more can be lent on it | Orion after its restructure | Recommended | |
| RS6 | If the loan changes while a request waits, the approver can't approve. Whoever asked must check the figures and send it again | A payment arrives: the request is marked out of date | Recommended | |
| RS7 | A restructure can't be undone after a later draw, receipt, credit decision or change of terms, after the shares are sold, once its sale is in a distribution, or once its period is closed | Undo the later step first | Recommended | |
| RS8 | Late principal is forgiven through the principal box, not by ticking the payment | One amount, so it is never counted twice | Recommended | |
| RS9 | If the loan was bought at a discount or had interest added, and is then swapped, nothing moves to realised gain at the swap | It is settled when the shares are sold | Recommended, **Auditor** | |

**Period close and the ledger**

| # | Decision | Example | Status | Review |
|---|---|---|---|---|
| PC1 | A discount is spread evenly from the draw to the final repayment date. What is left becomes income if the loan is repaid early. Nothing is spread during a default | ₹20 lakh over a year is ₹5 lakh a quarter | Recommended, **Auditor** | |
| PC2 | A discount or added interest becomes income only from the first period the fund closes. Anything earlier stays part of the gain | First close is Jan–Mar 2027: December's share stays a gain | Recommended, **Auditor** | |
| PC3 | Interest already owed before a fund's first close isn't posted to its ledger. The screen warns, and someone must post it | ₹12.52 lakh owed at the start | Recommended, **Auditor** | |
| PC4 | A receipt's journal leaves principal out, because the sale of the holding already records it | – | Recommended, **Auditor** | |
| PC5 | A loan in another currency is closed at the last day's rate. The difference goes to unrealised gain | – | Recommended, **Auditor** | |
| PC6 | Every loan still owed needs a value dated in the period. A purchase price counts. Values typed with the close are saved only when it is approved | Lent in February: its cost is accepted | Recommended | |
| PC7 | A close's journal is approved with the close, by the same person, who may also have prepared it. It can't be changed or reversed from the ledger | – | Recommended, **Auditor** | |
| PC8 | Every date up to the last closed day is closed, including dates before the first period | – | Recommended | |
| PC9 | "Period ends today" appears only for a fund that has closed a period before | Closing is a choice | Recommended | |
| PC10 | Closing doesn't recalculate saved ratios. The message says to compute them again | – | Recommended | |
| PC11 | Loan interest is added to the fund's ratios, not to each investor's own | – | Recommended, **Auditor** | |
| PC12 | A ledger that isn't fully set up never stops a receipt. Its journal is prepared when the close is sent | No bank account chosen yet | Recommended | |
| PC13 | A draw, an early repayment, a restructure or a new rate in the middle of an interest period changes what is earned from that day on. Days already counted never change | ₹2.00 cr repaid on 20/04/2027: the payment of 14/05 falls from ₹24.00 lakh to ₹21.84 lakh, and the quarter closed on 31/03 stays as it was | Recommended, **Auditor** | |
| PC14 | The same isn't possible for an uploaded payment list, because a list says only the amount and the date. Its interest is spread evenly over each period | – | Recommended | |
| PC15 | On the close checklist, "Every payment that came in is recorded" shows Check, not Done, while anything due is unpaid. CapHive can't know of money nobody recorded, so a person has to look. It doesn't stop the close | Kaveri's ₹42 lakh is unpaid: the step says Check, with a link to Dues | Recommended | |

**The fund's own borrowing and limits**

| # | Decision | Example | Status | Review |
|---|---|---|---|---|
| FB1 | Borrowing posts nothing to the ledger and changes no fund value, return or investor figure. Every popup says so | A ₹2.00 cr draw is still entered in the books as today | Recommended, **Auditor** | |
| FB2 | Interest paid to the lender is typed in, never calculated | ₹1,50,000 entered with the repayment | Recommended, **Auditor** | |
| FB3 | Nobody approves a draw or a repayment. Mistakes are reversed with a reason, never edited | – | Recommended | |
| FB4 | A draw is checked against what is free today, not on the draw's date | A back-dated draw can't use room taken since | Recommended | |
| FB5 | Days borrowed run from the draw to the last principal repayment. Paying interest later doesn't add days | 01/03 to 28/03 is 27 days | Recommended, **Legal** | |
| FB6 | Repaid draws still count in a days check, unless the rule says only open ones | A 40-day borrowing broke a 30-day limit even if repaid since | Recommended, **Legal** | |
| FB7 | A loan with no rating or seniority is counted as "Not stated" | Leaving it out could turn a breach into a pass | Recommended | |
| FB8 | No limit is built in. Each firm sets its own | – | Recommended, **Legal** | |
| FB9 | A fund with a facility but no loans gets no reminder email. Its reminders are on the Overview only | – | Recommended | |

**The assistant and AI clients**

| # | Decision | Example | Status | Review |
|---|---|---|---|---|
| LA1 | The assistant can look up loans but never change them: no receipts, draws or approvals | "Record this receipt" is answered with where to do it | Recommended | |
| LA2 | Investors, advisors working inside the firm, and firms without debt funds are not offered the loan lookups. A user sees only loans of funds they can open | Another firm's loan number reads the same as one that doesn't exist | Recommended | |
| LA3 | Every figure comes from the same calculation as the screens. A long list says how many rows there are and gives totals per currency, so the AI never adds up rows | "Only 25 of 60 are shown" | Recommended | |
| LA4 | A loan's due payments are not added to the fund deadlines list. The assistant uses the loan lookups instead | Fund deadlines stay as they are for every firm | Recommended | |

**Loan agents**

| # | Decision | Example | Status | Review |
|---|---|---|---|---|
| AG1 | The product document's eleven agents become four: Loan Setup, Loan Receipts, Loan Covenants and Loan Review. Code already calculates most of what the others would do | Overdue and headroom are never worked out by AI | Recommended | |
| AG2 | Agents only propose. A person opens the ordinary form, filled in, and saves it. Any approval stays as it is | Even an exact match to a bank statement isn't recorded by itself | Recommended | |
| AG3 | Every proposal shows its source. If the quote isn't in the document, the proposal is dropped | "1 left out, its source wasn't in the document" | Recommended | |
| AG4 | A covenant result is proposed only when the figure itself is in the document | Debt and EBITDA alone are listed, and a person works out the ratio | Recommended | |
| AG5 | Each agent is off until the firm switches it on. Everything works without them | – | Recommended | |
| AG6 | Bank narrations are sent to the AI only when code finds no match, and without amounts | – | Recommended, **Legal** | |
| AG7 | The weekly review's summary is left out if it holds any figure CapHive didn't give it | – | Recommended | |
| AG8 | CapHive never writes to a borrower. It drafts a reminder to copy | – | Recommended | |
| AG9 | Limits: 30 AI runs per person an hour and 200 per firm a day, shared by the four agents | – | Recommended | |
| AG10 | Later: watching news or filings for events, and downside or early-repayment scenarios | The product document asks for both | Recommended, left for later | |
| AG11 | Describe in words is for a loan's first terms only | A later change starts from the approved terms, on the ordinary form | Recommended | |
| AG12 | Used terms only fill in the form. Sending for approval stays a separate step | – | Recommended | |
| AG13 | The rate added to the loan (PIK) can change on set dates, but only on a payment date | 4% until 01/04/2028, then 5% | Recommended | **Auditor** |
| AG14 | A sentence the AI neither used nor explained must be confirmed by a person before the terms can be used | "1 sentence was not used" | Recommended | |
| AG15 | Term sheets over 40 pages, 60,000 characters or 10 MB are refused, not cut short | – | Recommended | |
| AG16 | Switching a loan agent on or off is recorded under Security Events | – | Recommended | |
| AG17 | The AI is shown how up to three of the firm's own approved loans were set up, without amounts, dates or names. It never sees another firm's | Rate type and rate, repayment type | Recommended | **Legal** |
| AG18 | A borrower is matched only when the whole name is in the bank's text. With several loans, the amount must be exactly what one of them owes | Otherwise the row says Check this | Recommended | |
| AG19 | Digits in bank narrations are hidden before the AI sees them, and the statement file is deleted once read | "NEFT ##### KAVERILOGIS" | Recommended | **Legal** |
| AG20 | The weekly review's email goes to the people who get the morning loans summary, at most once a day for each fund | FundOps and FundAccounting staff who can see the fund | Recommended | |
| AG21 | Scheduled reviews aren't counted against the AI limit | One AI call a week for each fund | Recommended | |
| AG22 | Known limit: the summary check makes sure each figure and name is real, not that they belong together. The figures are always shown under it | A summary could pair Kaveri with Orion's amount | Recommended | **Auditor** |
| AG23 | Whoever can edit a loan or fund can stop its agent's run | – | Recommended | |

**Hiding loan ratios from investors**

| # | Decision | Example | Status | Review |
|---|---|---|---|---|
| H1 | A document template that lists all of a fund's ratios skips the loan ratios. Every other ratio prints as before | Closes the last way a loan ratio could reach an investor's document | Recommended | |
| H2 | Ordinary IRR and MOIC per company stay visible to investors when a fund shares its ratios, and those rows name the borrower. This is how every fund works today; only the loan ratios are hidden | Investor's Excel shows "Kaveri Logistics, IRR −12.77%". To hide borrower names, don't share the fund's ratios | Existing behaviour, kept | |

---

## 16. What hasn't been checked

| Point | What we'll do |
|---|---|
| No auditor has reviewed the accounting choices | Rows marked **Auditor** need this before the period close is built |
| No lawyer has confirmed regulatory limits | Needed before the compliance phase |
| Tax on forgiven or added interest, and stamp duty on share swaps | Ask a tax adviser. CapHive doesn't calculate either |
| How a forgiven or written-off loss reads on investor statements | Review when it is built |
| No debt fund uses CapHive yet, so nothing has been compared with a real fund's books | Compare one real quarter with the pilot fund before relying on the figures |

## Sign-off

| Role | Name | Date | Decision (OK / OK with changes / Not OK) | Notes |
|---|---|---|---|---|
| Business | | | | |
| Fund accounting | | | | |
| Auditor | | | | |
| Legal / compliance | | | | |
