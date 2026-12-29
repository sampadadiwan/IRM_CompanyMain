# Restructure (task 4.2a): design for approval

> **Status:** approved by the user on 26/12/2026, with the three recommendations in section 7 and the two refusals for loan-made rows. Condition: existing portfolio investments and existing functionality stay as they are. Nothing here is built yet.

**In one line:** one **Restructure** action on the loan page. The fund manager picks what was agreed, sees before and after in real numbers, and sends it for approval. Nothing changes until it is approved.

**Ordinary investments don't change at all**: not their rows, values or screens, nor the shared code behind them ([what stays the same](#what-stays-exactly-as-it-is)).

**Running example, used throughout.** Kaveri Logistics borrowed ₹6.00 cr from Alpha Credit Fund I on 14/05/2026 at 16% a year.

| Today, 31/03/2027 | Amount | What it means |
|---|---|---|
| Outstanding | ₹6.00 cr | Principal (the money lent) still owed |
| Overdue | ₹24.00 lakh | The interest due 14/02/2027, 45 days late |
| Next payment | ₹24.00 lakh on 14/05/2027 | One quarter's interest |
| Fund's holding | 600,000 units, cost ₹6.00 cr | The loan as it appears in the fund's investments; 1 unit = ₹100 lent |
| Value | ₹5.70 cr | What the fund says it is worth: ₹95 for every ₹100 owed |
| Paper loss | ₹0.30 cr | Value less cost. Not final |

Meera prepares and Rahul has the Approver role, as in the other worked examples. 1 cr = 100 lakh.

---

## 1. What the fund manager sees

### 1.1 Step 1: choose what was agreed

`Loan page › Actions › Restructure`

```
┌ Restructure: Kaveri Logistics ───────────────────────────────────────── ✕ ┐
│ A restructure changes the deal with a borrower who can't pay as agreed.   │
│ What did you agree?                                                       │
│                                                                           │
│ ( ) New terms                                                             │
│     More time, a new rate or new dates. The same amount is owed.          │
│     Example: the rate falls from 16% to 12%.                              │
│                                                                           │
│ ( ) Forgive part of the loan                                              │
│     The borrower never has to pay that part. The fund takes the loss.     │
│     Example: Kaveri owes ₹6.00 cr. You forgive ₹1.00 cr; it owes ₹5.00 cr.│
│                                                                           │
│ ( ) Add unpaid interest to the loan                                       │
│     Kaveri still owes it, but later, and pays interest on it.             │
│     Example: ₹24.00 lakh is unpaid. The loan grows to ₹6.24 cr.           │
│                                                                           │
│ ( ) Swap for shares                                                       │
│     The fund gives up part of the loan and gets shares in the borrower.   │
│     Example: ₹2.00 cr of loan becomes 20,000 shares.                      │
│                                                                           │
│ Something else?                                                           │
│   Money came in                    → Record receipt                       │
│   A draw was typed wrongly         → Correct, beside the draw             │
│   You expect to lose money, but the                                       │
│   borrower still owes it all       → Reduce value, or Write off           │
│   A charge should not be paid      → Cancel charge, beside the charge     │
│                                                                           │
│                                              [Cancel]  [Continue]         │
└───────────────────────────────────────────────────────────────────────────┘
```

**Agreed more than one thing?** The popup says: "Send one at a time. Do new terms last." See question 1.

### 1.2 New terms

Opens the existing **Change terms** popup and wizard. One line is added at the top:

> The amount owed stays ₹6.00 cr, and the ₹24.00 lakh overdue stays overdue. To change either, go back and choose Forgive or Add unpaid interest.

| Example: 12% from 14/05/2027 | Before | After |
|---|---|---|
| Outstanding, overdue, units, cost | ₹6.00 cr, ₹24.00 lakh, 600,000, ₹6.00 cr | The same |
| Payment on 14/05/2027 | ₹24.00 lakh | ₹24.00 lakh: that quarter was at 16% |
| Payment on 14/08/2027 | ₹24.00 lakh | ₹18.00 lakh |

### 1.3 Forgive part of the loan

```
┌ Forgive part of the loan: Kaveri Logistics ──────────────────────────── ✕ ┐
│ Kaveri never has to pay what you forgive. The fund takes the loss.        │
│                                                                           │
│ Agreed from ⓘ             [31/03/2027]                                    │
│ Principal to forgive ⓘ    [1,00,00,000]            of ₹6.00 cr owed       │
│ Unpaid payments to forgive ⓘ                                              │
│   [x] 14/02/2027   interest   ₹24.00 lakh   45 days late                  │
│ What the rest is worth ⓘ  [4,75,00,000]                                   │
│   Use: [Same rate as today: ₹4.75 cr]                                     │
│   (Today's ₹5.70 cr isn't offered: it is more than Kaveri would owe.)     │
│ Reason                    [Settlement agreed on 28/03/2027            ]   │
│                                                                           │
│ BEFORE AND AFTER                    Today          After approval         │
│   Outstanding                       ₹6.00 cr       ₹5.00 cr               │
│   Overdue                           ₹24.00 lakh    ₹0                     │
│   Next payment, 14/05/2027          ₹24.00 lakh    ₹22.02 lakh            │
│   Payments after that, each         ₹24.00 lakh    ₹20.00 lakh            │
│   Fund's holding                    600,000 units  500,000 units          │
│   What the holding cost             ₹6.00 cr       ₹5.00 cr               │
│   What the holding is worth         ₹5.70 cr       ₹4.75 cr               │
│   Final loss ⓘ                      ₹0             ₹1.00 cr               │
│   Paper loss ⓘ                      ₹0.30 cr       ₹0.25 cr               │
│                                                                           │
│ WHAT WILL HAPPEN                                                          │
│  ● Kaveri owes ₹1.24 cr less: ₹1.00 cr principal, ₹24.00 lakh interest    │
│  ● The fund records a final loss of ₹1.00 cr on the holding               │
│  ● The ₹24.00 lakh leaves the interest owed. It was never received, so    │
│    no cash income is taken back                                           │
│                                                                           │
│ WHAT STAYS THE SAME                                                       │
│  ● The ₹6.00 cr lent, every receipt, and every payment already paid       │
│  ● The rate (16%) and the end date                                        │
│                                                                           │
│ Nothing changes until this is approved. Rahul Rao can approve.            │
│ Still expect the money one day? Use Write off: a later payment is then    │
│ recorded as a recovery.                                                  │
│                                     [Back]  [Cancel]  [Send for approval] │
└───────────────────────────────────────────────────────────────────────────┘
```

**Why ₹22.02 lakh, not ₹20.00 lakh?** The tooltip on that row says: "Interest is on ₹6.00 cr until 31/03/2027, then on ₹5.00 cr." The sum: 24.00 − (1.00 cr × 4% × 44 ÷ 89 days = 1.98).

### 1.4 Add unpaid interest to the loan

It ends like 1.3: what stays the same, who can approve, and the buttons.

```
┌ Add unpaid interest to the loan: Kaveri Logistics ───────────────────── ✕ ┐
│ Kaveri still owes this money, but pays it at the end, with interest on it.│
│ No cash moves.                                                            │
│                                                                           │
│ Agreed from ⓘ             [31/03/2027]                                    │
│ Unpaid interest to add ⓘ                                                  │
│   [x] 14/02/2027   interest   ₹24.00 lakh   45 days late                  │
│   Interest since 14/02/2027 isn't due yet, so it isn't listed. It is part │
│   of the 14/05/2027 payment.                                              │
│ What the loan is worth ⓘ  [5,70,00,000]                                   │
│   Use: [Keep today's value: ₹5.70 cr]  [Same rate as today: ₹5.93 cr]     │
│ Reason                    [Relief for one quarter agreed              ]   │
│                                                                           │
│ BEFORE AND AFTER                    Today          After approval         │
│   Outstanding                       ₹6.00 cr       ₹6.24 cr               │
│   Overdue                           ₹24.00 lakh    ₹0                     │
│   Next payment, 14/05/2027          ₹24.00 lakh    ₹24.47 lakh            │
│   Payments after that, each         ₹24.00 lakh    ₹24.96 lakh            │
│   Fund's holding                    600,000 units  600,000 units          │
│   What the holding cost             ₹6.00 cr       ₹6.00 cr               │
│   What the holding is worth         ₹5.70 cr       ₹5.70 cr               │
│   Final loss                        ₹0             ₹0                     │
│   Paper loss                        ₹0.30 cr       ₹0.30 cr               │
│                                                                           │
│ WHAT WILL HAPPEN                                                          │
│  ● The ₹24.00 lakh stops being late and becomes part of the loan          │
│  ● From 31/03/2027 Kaveri pays 16% a year on it                           │
│  ● The holding's cost stays ₹6.00 cr: the fund paid out no new money      │
│                                                                           │
│ Only want to give more time? Use New terms.                               │
└───────────────────────────────────────────────────────────────────────────┘
```

### 1.5 Swap for shares

It ends like 1.3 too.

```
┌ Swap for shares: Kaveri Logistics ───────────────────────────────────── ✕ ┐
│ The fund gives up part of the loan and gets shares in Kaveri instead.     │
│ That part is never repaid in cash.                                        │
│                                                                           │
│ Agreed from ⓘ             [31/03/2027]                                    │
│ Principal to swap ⓘ       [2,00,00,000]            of ₹6.00 cr owed       │
│ Name of the shares ⓘ      [Kaveri Equity Shares (from loan)     ]         │
│ Number of shares          [20,000]                                        │
│ Each share is worth ⓘ     [900]          20,000 × ₹900 = ₹1.80 cr         │
│ What the rest is worth ⓘ  [3,80,00,000]                                   │
│   Use: [Same rate as today: ₹3.80 cr]                                     │
│ Reason                    [Conversion agreed by the board             ]   │
│                                                                           │
│ BEFORE AND AFTER                    Today          After approval         │
│   Outstanding                       ₹6.00 cr       ₹4.00 cr               │
│   Overdue                           ₹24.00 lakh    ₹24.00 lakh            │
│   Next payment, 14/05/2027          ₹24.00 lakh    ₹20.04 lakh            │
│   Payments after that, each         ₹24.00 lakh    ₹16.00 lakh            │
│   Loan holding: units               600,000        400,000                │
│   Loan holding: cost │ worth        ₹6.00│5.70 cr  ₹4.00│3.80 cr          │
│   Shares: number                    0              20,000                 │
│   Shares: cost │ worth              –              ₹2.00│1.80 cr          │
│   Final loss                        ₹0             ₹0                     │
│   Paper loss, both together         ₹0.30 cr       ₹0.40 cr               │
│                                                                           │
│ WHAT WILL HAPPEN                                                          │
│  ● ₹2.00 cr of the holding's cost moves from the loan to the shares       │
│  ● The shares appear as a new line in the fund's investments, dated from  │
│    when the money was lent, so the fund's returns stay right              │
│  ● No gain or loss is final until the shares are sold                     │
│                                                                           │
│ WHAT STAYS THE SAME                                                       │
│  ● The ₹24.00 lakh overdue. To swap it too, add it to the loan first      │
│  ● Any Kaveri shares the fund already holds: their number, cost and value │
│                                                                           │
│ Shares received as well as full repayment? Add them in Investments.       │
└───────────────────────────────────────────────────────────────────────────┘
```

### 1.6 While it waits: the loan page

| Who | "What's next" line | Buttons |
|---|---|---|
| Meera | "A restructure is waiting for approval: forgive ₹1.24 cr. The loan runs as before until then." | See details · Withdraw |
| Rahul | The same, with "Prepared by Meera on 31/03/2027" | Review |
| Dev, view-only | The same | See details |

It also joins **What needs attention**, with the terms waiting for approval.

### 1.7 The approver's view

```
┌ Approve this restructure? Kaveri Logistics ──────────────────────────── ✕ ┐
│ Prepared by Meera Iyer on 31/03/2027                                      │
│ Forgive part of the loan, from 31/03/2027                                 │
│ Reason: "Settlement agreed on 28/03/2027"                                 │
│                                                                           │
│ If you approve, Kaveri never has to pay ₹1.24 cr, and the fund records a  │
│ final loss of ₹1.00 cr.                                                   │
│                                                                           │
│ BEFORE AND AFTER   (the same table Meera saw, worked out again just now)  │
│ WHAT STAYS THE SAME                                                       │
│                                                                           │
│ Check before you approve                                                  │
│  ● The signed agreement says ₹1.00 cr and ₹24.00 lakh    [Loan documents] │
│  ● You agree that what is left is worth ₹4.75 cr                          │
│                                                                           │
│ An approver can undo this later, until another payment, draw or change    │
│ is recorded on the loan.                                                  │
│                                          [Cancel]  [Reject…]  [Approve]   │
└───────────────────────────────────────────────────────────────────────────┘
```

**If a payment arrived while it waited**, Approve is greyed out:

```
│ ⚠ These figures are out of date                                           │
│ ₹24.00 lakh was received on 02/04/2027, after this was sent. It paid the  │
│ 14/02/2027 interest that this request would forgive.                      │
│ Meera needs to check the figures and send it again.        [Reject…]      │
```

Meera sees the same message with **Update and send again**, which opens the popup filled in with today's figures.

### 1.8 Tooltips (ⓘ)

| Field | Tooltip |
|---|---|
| Agreed from | The day the new deal starts. Interest changes from this day, even if it is approved later. Not in the future, and not before the last payment or draw |
| Principal to forgive / to swap | Principal is the money lent, without interest. Late principal is reduced first |
| Unpaid payments to forgive | Payments already due. What was received against them stays received |
| Unpaid interest to add | Interest and charges already due. Late principal isn't listed: it is already part of the loan |
| What the rest is worth | Your estimate, used for the fund's value. The approver checks it |
| Name of the shares | The swapped shares get a line of their own, so shares of this borrower you already hold keep their cost and value |
| Each share is worth | The price of one share on that day |
| Final loss | Money the fund can't get back. Accountants call it a realised loss |
| Paper loss | Worth less than it cost, but could still recover. Accountants call it unrealised |

---

## 2. Key concepts

Outstanding, overdue, holding, unit, value and paper loss are in the first table above; the four choices are explained in the popup (1.1).

| Term | In one line | Example |
|---|---|---|
| Restructure | Changing the deal because the borrower can't pay as agreed | Kaveri gets ₹1.00 cr forgiven |
| Forgive | The borrower no longer owes it | Any later payment of it would be a gift |
| Write off | The fund stops expecting it, but the borrower still owes it | Any later payment counts as a recovery |
| Capitalising | The accountants' word for adding unpaid interest to the loan | ₹6.00 cr becomes ₹6.24 cr |
| PIK | Interest that the terms themselves add to the loan instead of cash | 4% a year added each quarter |
| Final loss | Can't be recovered. Accountants say realised; a paper loss is unrealised | ₹1.00 cr forgiven |
| Non-accrual | Interest no longer counts as income, because it may never be paid | Orion Textiles from 11/12/2026 |
| Out of date | The loan changed after the request was sent | A receipt on 02/04/2027 |

---

## 3. Worked examples

IDs are placeholders. Kaveri as above unless stated.

### Happy path

| # | Scenario | Given | When | Then |
|---|---|---|---|---|
| H-A | Popup explains | Kaveri's loan page | Meera chooses Actions › Restructure | Four choices, each with one sentence and an example, and which action to use instead |
| H-B | New terms | – | Meera chooses New terms | Change terms opens; it says the amount owed and what is overdue stay |
| H-C | Forgive | ₹1.00 cr principal and the ₹24.00 lakh; rest worth ₹4.75 cr | Rahul approves | Outstanding ₹5.00 cr, overdue nil, next ₹22.02 lakh then ₹20.00 lakh; 500,000 units, cost ₹5.00 cr, value ₹4.75 cr; final loss ₹1.00 cr; no income row |
| H-D | Add interest | The ₹24.00 lakh; value kept at ₹5.70 cr | Rahul approves | Outstanding ₹6.24 cr, overdue nil, next ₹24.47 lakh then ₹24.96 lakh; 600,000 units, cost ₹6.00 cr; no purchase and no income row |
| H-E | Swap | ₹2.00 cr for 20,000 shares at ₹900; rest worth ₹3.80 cr | Rahul approves | Outstanding ₹4.00 cr, overdue still ₹24.00 lakh, next ₹20.04 lakh then ₹16.00 lakh; 400,000 units; shares cost ₹2.00 cr, worth ₹1.80 cr |
| H-J | Shares already held | The fund holds 1,000 Kaveri Equity Shares at ₹700, bought earlier | H-E is approved | That line is unchanged: 1,000 shares, same cost, ₹700. The 20,000 are a separate line at ₹900 |
| H-F | Undo | H-C is approved; nothing recorded since | Rahul chooses Undo: "Wrong borrower" | Every figure is back as before H-C, value included; both entries stay in History |
| H-G | Withdraw | H-C is waiting | Meera withdraws it | Request closed; the loan never changed |
| H-H | Reject | H-C is waiting | Rahul rejects: "Agreement says ₹0.80 cr" | Nothing changes; Meera sees the reason and Change and send again |
| H-I | Self-approval | Meera also has the Approver role | She approves her own request | Approved; the page names her as both |

### Edge cases

| # | Scenario | Given | When | Then |
|---|---|---|---|---|
| E-A | Receipt while waiting | H-C is waiting | ₹24.00 lakh is received on 02/04/2027 | The receipt is saved. The request shows Out of date and can't be approved until sent again |
| E-B | Approved late | H-C from 31/03/2027; nothing recorded since | Rahul approves on 20/05/2027 | The unpaid 14/05/2027 payment becomes ₹22.02 lakh, 6 days late |
| E-C | Part-paid interest | ₹15.00 lakh of the ₹24.00 lakh was received | The rest is forgiven | ₹9.00 lakh forgiven; the ₹15.00 lakh stays received and stays income |
| E-D | Dollar loan, two draws | $0.6m lent at 82.00 and $0.4m at 84.00, in a rupee fund | $0.5m is forgiven | $0.5m stays. Loss at the rates when lent: ₹4.10 cr if the fund sells oldest first, ₹4.14 cr on average cost. Today's rate doesn't change the loss |
| E-N | Dollar loan into rupee shares | The loan in E-D; the fund sells oldest first | $0.5m becomes shares priced in rupees | The shares' cost is ₹4.10 cr, at the 82.00 of the draw. Their value uses the rupee price typed |
| E-E | Forgive after adding | H-D is approved: ₹6.24 cr, 600,000 units | ₹1.04 cr is forgiven | Outstanding ₹5.20 cr, 500,000 units; final loss ₹1.00 cr. The other ₹4 lakh was interest, never the fund's cash |
| E-F | Repaid after adding | H-D is approved | ₹3.12 cr of principal is received | 300,000 units leave, cost ₹3.00 cr. The extra ₹12 lakh is interest, not a gain, in the period close (as E58) |
| E-G | Non-accrual, forgive | Orion: ₹4.00 cr owed, worth ₹1.60 cr, ₹54.00 lakh overdue | ₹2.40 cr is forgiven; today's value kept | Outstanding ₹1.60 cr, 160,000 units, worth ₹1.60 cr. Paper loss of ₹2.40 cr becomes final; total loss unchanged. Still in non-accrual |
| E-H | Non-accrual, add | Orion | ₹54.00 lakh is added | Outstanding ₹4.54 cr; no income; still in non-accrual. The popup says so |
| E-I | All of it forgiven | Kaveri | ₹6.00 cr and every unpaid payment, from 14/02/2027 | Nothing is owed; no units; the loan closes as "Closed: forgiven", not "repaid" |
| E-J | All principal swapped | Kaveri | ₹6.00 cr becomes shares on 31/03/2027 | No units left. Interest up to that day stays owed, so the loan stays open until it is paid |
| E-K | Equal draws, one day | Two draws of ₹1.00 cr on one day | Both are swapped | Two purchases of shares are saved; neither is refused as a duplicate |
| E-O | Swap undone, then redone | H-E was undone | The same swap is sent with the same share name | The empty line is used again; the price from the undone swap is gone |
| E-L | Penal interest | ₹24.00 lakh late since 14/02/2027 | It is added from 31/03/2027 | Penal interest is suggested for 45 days only |
| E-M | Interest on the full amount | The terms charge interest on the full loan amount | ₹1.00 cr is forgiven | Payments stay ₹24.00 lakh. The popup says so, and to change the terms next |

### Error cases

| # | Scenario | Given | When | Then |
|---|---|---|---|---|
| X-A | No Approver role | Anita can edit the fund | She approves by direct request | Refused; nothing changes |
| X-B | Too much | ₹6.00 cr is owed | ₹7.00 cr is forgiven | "Only ₹6.00 cr of principal is owed" |
| X-C | No reason or no value | – | Meera sends it | "Say why", "Enter what the rest is worth" |
| X-D | Bad date | Last receipt 14/11/2026 | From 01/11/2026, or from tomorrow | "Choose a date from 14/11/2026 to today" |
| X-E | One at a time | New terms, or another restructure, are waiting | Meera sends one | "New terms are waiting for approval. Decide on those first" |
| X-F | Money on account | ₹2.00 lakh was received and not yet used | Meera sends any choice | "Use the ₹2.00 lakh on account first" |
| X-G | Payment list | The loan runs on an uploaded list | Principal is forgiven, interest added, or a swap sent | "Not available for a loan with a payment list. You can still forgive unpaid payments" |
| X-H | Undo too late | A receipt was saved after H-C | Rahul chooses Undo | "₹20.00 lakh was received on 14/08/2027. Reverse it first, or agree a new change" |
| X-I | Shares sold | 5,000 of the swapped shares are sold | Rahul chooses Undo | "Some of the shares have been sold. Remove that sale first" |
| X-R | Shares added to the line | More Kaveri shares were later bought on the swapped shares' line | Rahul chooses Undo | Refused: removing the swap's prices would change the value of that purchase |
| X-J | Undone elsewhere | H-E is approved | Someone reverses the conversion, or deletes the shares, in Investments | Refused, with a link to the loan |
| X-K | Correct a draw after | H-C is approved | Meera corrects the draw | "A restructure from 31/03/2027 followed this draw. Undo it first" |
| X-L | Old receipt found late | H-C forgave the February interest | A receipt dated 20/03/2027 is recorded | "The loan was restructured from 31/03/2027 without this money. Undo that first" |
| X-M | Two approvals | H-C is waiting | Rahul and another approver click together | One succeeds; the other sees "Already approved by Rahul" |
| X-N | Other firm, LP | – | They open or approve it by address | Refused; nothing shown |
| X-P | Share name taken | The fund, or another fund of the firm, uses "Kaveri Equity Shares" | Meera types that name for the swap | "Kaveri Equity Shares already exists. Give these shares their own name, so its value doesn't change" |
| X-Q | Another fund holds the loan's instrument | Alpha Growth Fund bought it as an ordinary investment | Meera sends Forgive, Add or Swap | Refused, naming the fund: a new value would change that investment too |
| X-O | No exchange rate | Dollar loan in a rupee fund, no USD rate for the date | Meera sends Forgive | Refused, naming USD, INR and the date |

---

## 4. What happens underneath

**The main idea.** Forgiving is saved like an early repayment with no cash. The app already knows how to lower the loan, rebuild payments, sell units and undo all of it for an early repayment. So the amount and cost on the draw's purchase are never edited, and it stays locked. As with any sale or conversion, only its count of units left goes down.

```mermaid
flowchart TD
    R["Request sent"] --> A{"Approved, and<br/>nothing changed since?"}
    A -- no --> N["Loan untouched"]
    A -- yes --> C{"Which choice"}
    C -- "New terms" --> T["LoanTermsAction<br/>no holding change"]
    C -- Forgive --> F["Non-cash row<br/>+ sale of units for ₹0"]
    C -- "Add interest" --> I["Non-cash row<br/>units unchanged"]
    C -- Swap --> S["Non-cash row<br/>+ StockConverter per draw"]
    F --> P["Save the new value,<br/>rebuild payments,<br/>refresh the position"]
    I --> P
    S --> P
    P --> K["After commit: compare<br/>loan and holding units"]
```

**Per choice** (Kaveri's numbers; New terms adds nothing new)

| | Forgive ₹1.00 cr + ₹24.00 lakh | Add ₹24.00 lakh | Swap ₹2.00 cr |
|---|---|---|---|
| Ticked late payments | Settled as Forgiven, not received | Settled as Added to the loan | Not touched |
| Principal | −₹1.00 cr | +₹24.00 lakh | −₹2.00 cr |
| Payments not yet due | Rebuilt from 31/03/2027 | Rebuilt | Rebuilt |
| Interest since the last due date | Stays owed; part of the next payment | Same | Same |
| Income already received | Unchanged | Unchanged | Unchanged |
| Income earned, not received | ₹24.00 lakh leaves, in a new Forgiven column | ₹24.00 lakh moves to the Added column | Unchanged |
| Units | −100,000, sold for ₹0 | Unchanged | −200,000, converted |
| Cost | −₹1.00 cr | Unchanged | ₹2.00 cr moves to the shares |
| Value | A price of ₹95.00 a unit is saved | ₹95.00, the value kept | ₹95.00 for the loan, ₹900 for a share |
| Final loss | ₹1.00 cr | None | None |
| Existing operation, called unchanged | `PortfolioInvestmentCreate` | None | `StockConverter` |

**Do the loan and the holding still agree?**

| | Owed | Units | Owed per unit | Check |
|---|---|---|---|---|
| Today | ₹6.00 cr | 600,000 | ₹100 | – |
| Forgive | ₹5.00 cr | 500,000 | ₹100 | ✓ |
| Add | ₹6.24 cr | 600,000 | ₹104 | ✓ As with PIK (interest that is added to the loan by its terms): units track money lent, and each carries more |
| Swap | ₹4.00 cr | 400,000 | ₹100 | ✓ 600,000 − 200,000 converted |
| Add, then repay all ₹6.24 cr | 0 | 0 | – | ✓ The last repayment sells every unit |

**Units to remove** = units held × principal removed ÷ principal owed, the rule receipts use today (`loan_receipt_poster.rb:292`).

**Several draws:** forgiving takes units in the fund's own order, oldest first or average cost (`attribution_service.rb:9-12`). A swap follows the same order, with one conversion per draw.

### How the swap works without touching shared code

`StockConverter` is called exactly as it is, once per draw, from loan code. Two of its habits would cause trouble, and the loan code steps around both:

| `StockConverter` today | Trouble | What the loan code does |
|---|---|---|
| Saves a cost price for the shares, dated the day the money was lent (`stock_converter.rb:83-84`) | If the fund already held those shares, it could overwrite their price that day | Always puts the swapped shares on a **new instrument** that nobody holds, so there is no other price to overwrite |
| Doesn't tell two equal same-day purchases apart (`portfolio_investment.rb:77`) | The second of two equal draws is refused | Right after each conversion, writes the draw's id on the **new** share purchase (`ref_id`, as `LoanDrawRecorder` does), before converting the next |

The rule that stops staff converting a loan's purchase sits in the screen's policy (`stock_conversion_policy.rb:15-18`), not in `StockConverter`. So it still refuses staff, and the approved swap still works.

**The cost of this choice:** if the fund already holds the same shares, they show as two lines, and each needs its own price. See question 3.

### What stays exactly as it is

| Ordinary investments | How it is protected |
|---|---|
| Purchases and sales already recorded | The loan code writes only to the loan's own holding and the new shares |
| Their value | A new price is saved only on the loan's instrument and the new share instrument. Refused if another fund holds the loan's instrument (X-Q) or the share name is in use (X-P) |
| Shares of the borrower already held | They stay on their own line, with their own price (H-J) |
| Converting, and undoing a conversion | `StockConverter` and `StockConverterReverse` aren't edited |
| Recording, importing, splitting, valuing | None of that code is edited |
| Gains, returns, statements, ledger | None of that code is edited. The loan's loss reaches them as any sale's would |
| Funds without loans | No loan rows, so none of the refusals below can apply |

### What is stored

| Where | What |
|---|---|
| `loan_credit_decisions`, already designed for 4.2, `kind: restructure` | Status, reason, who asked, who decided. New: the choice, its inputs, the figures shown, and what the loan looked like when sent |
| `loan_receipts`, new kinds `forgiven`, `added`, `swapped` | What was done, with no cash. New: `added_principal_cents`, and a link to the decision |
| `loan_dues`, new `non_cash_cents` | The part of a payment settled without money, so it never counts as received |
| `stock_conversions`, `investment_instruments` | No new columns. One new conversion per draw, and one new instrument per swap, linked from the restructure |

**Approving, step by step**

| # | Step | If it fails |
|---|---|---|
| 1 | Lock the terms version, then the loan (the order `LoanTermsAction` uses) | – |
| 2 | Check it is still waiting, and every rule again | Refused with the reason |
| 3 | Compare with what was sent: receipts, reversals, draws, terms in force, value | Out of date |
| 4 | Make the changes above, in one transaction | All undone; still waiting |
| 5 | After commit: compare units, notify | Mismatch is reported, as for receipts |

**Undoing after approval:** the conversion is reversed (`StockConverterReverse`, unchanged) and the new shares' prices are removed, or the ₹0 sale is removed. Late payments reopen from their own dates, the old value returns unless a newer one was saved, and payments are rebuilt. A second row records who and why.

### Code that has to change

**Loan code only** (`app/packs/funds/debt`)

| File | Change | Why |
|---|---|---|
| `loan_receipt.rb:7`, `loan.rb:58` | New kinds; early repayments include forgiven, swapped and (as a minus) added amounts | Payments rebuild on the right balance |
| `loan_position_refresher.rb:37`, `loan_receipt_poster.rb:230` | Add `added_principal_cents` | Outstanding is ₹6.24 cr in both places |
| `loan_receipt_poster.rb:62-67` | Take converted units off the expected figure | Otherwise every swap reports a mismatch |
| `loan_receipt_poster.rb:151`, `loan_draw_corrector.rb:48` | Refuse dates before a restructure | X-K, X-L |
| `loan_due.rb:37`, `loan_overview_figures.rb:134`, `loan_dues_controller.rb:75`, Dues and Payments screens | Received = settled less `non_cash_cents` | Forgiven money must not look collected |
| `loan_income_statement.rb:12,98,155` | A Forgiven column; Added includes added interest | The balances must still add up |
| `loan_schedule_builder.rb:102` | On "interest on the full amount" loans, an added amount earns nothing | Today it would earn for one period only |
| `loan_receipt_policy.rb:10` | No Reverse on these rows | Undo needs an approver |
| `loan_made_rows.rb:67-74`, `kept_while_lent.rb` | Count the swapped shares as made by a loan: no edit, delete or further conversion while the swap stands, and their instrument can't be deleted. Selling and splitting stay allowed | X-J |
| `loans_helper.rb:90,150-154` | "Closed: forgiven"; replace "Not available yet" | E-I, task 4.2b |
| `loan_terms_versions_controller.rb`, `loan_terms_action.rb` | Refuse new terms while a restructure waits | X-E |

**⚠ Shared files: refusals and wording for rows a loan made, nothing else**

| File | Change | An ordinary row |
|---|---|---|
| `stock_conversion_policy.rb:25` | `reverse?` also refuses when the conversion came from a loan's purchase, as `create?` already does | Answers as today |
| `aggregate_portfolio_investment_policy.rb`, `destroy?` | Also refuses for the holding of swapped shares, beside the loan check already there | Answers as today |
| `portfolio_investments/show.html.erb` | The existing loan note gets a "made by a restructure" wording | The note isn't shown |

If you want no edit at all in shared files, the swap has to wait: without the first two refusals, someone could undo the swap in Investments while the loan still says it happened. The other three choices need only the wording.

**Smaller points**

| Point | Handling |
|---|---|
| Conversions keep 2 decimals of a unit; holdings keep 8 | On a full swap the crumb left (under ₹1) is removed with a ₹0 sale |
| The Accrued interest card on the loan page moves that day: ₹12.13 lakh → ₹11.13 lakh after forgiving | `LoanAccrual` spreads the smaller next payment evenly over the quarter (`loan_accrual.rb:18`). An early repayment does the same today. The payment itself is right. Worth fixing for both before the period close, which books this figure |
| Loan ratios | Forgiven principal should count as a loss in Loss rate (R9), and never as collected in Collection efficiency (R5). To agree with the owner of `phase4-ratio-definitions.md` |
| A premium that tops the return up to a target | A forgiven amount counts as if paid, so the premium can't grow to claw it back (`loan_schedule_builder.rb:301`) |

---

## 5. Security and notifications

| Security item | How it is met | Example |
|---|---|---|
| Who can prepare | Whoever can edit the fund (`LoanPolicy#update?`) | – |
| Who can approve, reject, undo | The same, plus the Approver role. Own work allowed, both names shown | X-A, H-I |
| Other firms, LPs, advisors | Records load through the loans the user can see; none for outsiders | X-N |
| Form data | Never status, approver, or computed figures. Ticked payments must belong to this loan; shares to this borrower and firm, and not to another loan | X-N |
| Refused at the server | The same rule for the button and a direct request | X-A |
| Two people at once | Row locks; one open request per loan (`open_key`, unique) | X-M |
| Trail | Request, decision and undo are audited, with reasons | H-F |

| Notification | Sent to | How |
|---|---|---|
| Restructure waiting | Users with the Approver role who can see the fund | Email and in-app |
| Approved, rejected or undone | Who prepared it, unless they did it themselves | In-app |
| Out of date | Who prepared it, once per request | In-app |
| Borrower, investors, advisors | Nobody | – |

Only the loans' own notifier and mailer are extended. Today they take a terms version only (`loan_approval_notifier.rb:13`).

---

## 6. Decisions

| # | Problem | Decision | Why | Not chosen |
|---|---|---|---|---|
| D-A | The purchase is locked, but forgiving must reduce the holding | Sell units for ₹0 | Cost, final loss, returns and the ledger's sale entry already work from a sale (`fund_ledger_legs.rb:323`) | Editing the purchase: rewrites the past. Only lowering the value: the loan says ₹5.00 cr and the holding 600,000 units |
| D-B | Added interest raises what is owed | Leave the units and cost alone | No money left the fund. PIK already works this way | Buying units for ₹24.00 lakh: shows cash that never moved, and income never received |
| D-C | Where to record it | Non-cash rows beside receipts | Reuses the rebuild, unit sale, lock and undo | A separate table: every sum would need to read two places |
| D-D | The value after | Staff enter it, with one-click suggestions | "Same rate" would value Orion's last ₹1.60 cr at ₹0.64 cr; "keep" would value Kaveri's ₹5.00 cr at ₹5.70 cr | Setting it silently: wrong for one or the other |
| D-J | A swap must not touch shares already held | A new instrument for each swap | Prices belong to an instrument, so sharing one would reprice existing holdings | Changing `StockConverter`: ruled out. Adding to the existing line: could change its past value |
| D-K | Loans with an uploaded payment list can't be recalculated | At first, only unpaid payments can be forgiven | The rest needs a new list inside the same request | Allowing it with a wrong schedule |
| D-E | A receipt arrives while waiting | Save the receipt; block the approval | A receipt is a fact from the bank. The approver must see true figures | Blocking receipts: the books fall behind. Recalculating silently: Rahul approves something Meera never saw |
| D-F | Undo after approval | One step, by an approver, with a reason | An approver may approve their own work, so a second request adds nothing | Letting any editor undo: puts ₹1.24 cr back on a loan without approval |
| D-G | Interest earned but not yet due | Left in the next payment | Splitting a payment is hard to explain. To include it, agree the change from a payment date | A tick for part of a payment |
| D-H | Forgive or write off? | Two actions, each naming the other | One ends the borrower's debt; the other doesn't | One action with a switch: easy to pick wrongly |
| D-I | A loan in default | Stays in non-accrual. Status becomes Restructured | Interest counts again only after Return to performing (E49) | Ending non-accrual at once: income would restart before any payment |

---

## 7. Questions for you

| # | Question | Recommendation |
|---|---|---|
| 1 | A real deal often has several parts, such as "forgive ₹1.00 cr **and** drop the rate to 12%". One request with everything, or one request per part? | **One per part**, new terms last. Each popup stays clear, and each approval is one decision. The cost: Rahul approves twice |
| 2 | When unpaid interest is added to the loan, is it the fund's income now, or only when the cash arrives? Your auditor may have a view | **Healthy loan: it stays counted as earned. Loan in non-accrual: only when the cash arrives.** This affects the period close (phase 5), not this popup's figures |
| 3 | If the fund already holds shares of the borrower, may the swapped shares show as a separate line, with their own price to keep up to date? | **Yes.** It is what guarantees that existing investments don't change |

---

## Not checked

- Nothing was run: this comes from reading the code and hand arithmetic. A ₹0 sale and a swap on a loan's holding should be proved in a test before the rest is built.
- How a ₹0 sale looks on LP screens, statements and allocation runs. The loss follows the path of any sale loss, but the wording there wasn't reviewed.
- Tax on forgiven or added interest (TDS), and stamp duty on a swap.
- Kaveri's end date isn't in the shared setup; no figure here depends on it.
