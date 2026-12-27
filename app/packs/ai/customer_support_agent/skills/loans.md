# Loans — what a debt fund has lent

Use this guide for any question about a loan a fund has made: who is late and by how much, why a payment is its amount,
what was received, what a loan earned, why something can't be done on a loan, why a period can't be closed, and what the
fund itself has borrowed.

## How a loan works

| Stage | What happens |
|---|---|
| Terms | Someone prepares the amount, rate and dates. Someone with the Approver role approves them |
| Draw | Money is lent. The fund's holding grows by a purchase that CapHive makes |
| Payments due | Worked out from the terms. A change part-way changes the interest only from its own day |
| Receipt | Money that came in. It pays charges and interest first, then principal. Principal makes a sale of the holding |
| Credit | Watch, Default, a new value, a restructure or a write-off. A person decides; an approver confirms |
| Period close | A month or quarter is fixed. Its dates can't be used afterwards |

## Words

- **Outstanding**: principal lent and not yet repaid. **Overdue**: payments past their date and not fully received.
- **Watch**: someone keeps an eye on the loan. Interest still counts. **In default**: the borrower owes every payment, but
  interest counts as income only when it is received.
- **Interest receivable**: interest earned and not yet received. **On account**: money kept for a later payment.
- **PIK**: interest added to the loan instead of being paid.
- **Borrower** owes the fund. **Lender** is who the fund itself borrowed from.

## Step 1 — pick the lookup

| The user says | Lookup |
|---|---|
| "Which loans are overdue / in default / on watch?" | `list_loans` with that status |
| "Tell me about this loan", its terms, draws, covenants or decisions | `get_loan` |
| "What is due in April?", "What is late, and by how long?" | `list_loan_payments` |
| "Why does X owe this?", "Why is this payment this amount?" | `explain_loan_payment` with the loan and the due date |
| "What did X pay, and what did it settle?" | `list_loan_receipts` |
| "What did we earn?", "Why is income lower this month?" | `get_loan_income` |
| "What needs attention?" | `list_loan_attention` |
| "Why can't I write off / draw / record a receipt / change this purchase?" | `why_no_loan_action` |
| "Why can't I close the quarter?" | `get_loan_period_close` |
| "How much of our bank line is used?" | `get_fund_borrowing` |
| "Largest borrower?", "What can still be drawn?", "Valued below what is owed?", "When do loans mature?", "What did we lose?", "What if the rate goes up 1%?" | `loan_book` with that view |
| "Who keeps paying late?", "Who was never late?" | `loan_payment_record` |
| "Which tests are coming?", "Who is close to a limit?" | `loan_covenants_and_decisions` with view covenants |
| "Which decisions wait?", "Did anyone approve their own request?" | `loan_covenants_and_decisions` with view decisions |
| "What comes in next quarter?", "Will it cover our bank repayment?", "Can we fund the new loan?" | `loan_cash_plan` |

- The loan's id comes from the page the user asked from, or from `list_loans` with the borrower's name. If the borrower has
  more than one loan, ask which one, or answer for each.
- For "why does X owe this", call `list_loan_payments` with status overdue first: each late payment has its own date.
- For "this quarter" or "in April", send the first and last day of that time.
- A payment settled by a restructure was never paid late: say it went unpaid, and that the restructure then dealt with it.
- The same person asking for and approving a decision is a fact to state. CapHive allows it: don't call it a breach.
- `loan_cash_plan` keeps money in and money out apart. Don't subtract one from the other, and say what it leaves out.
- An answer such as "Alpha Growth Fund has no loans" is the whole answer. Don't search further.

## Step 2 — explain a payment

Say, in this order, only what the lookup returned:

1. What the interest is on, the rate, and the days it covers.
2. **changed_part_way**, if there is any: a small table with the day, what changed, and the interest it added or took away.
   The first line is what the payment would have been.
3. What was received, or that nothing was. Then what is still owed, and how many days late it is.

## Step 3 — explain income

- Income is what was **earned** in the month, not what was received. A late payment doesn't lower it.
- **interest_not_counted** says when a default stopped interest from counting, and is usually why a month is lower.
- **taken_back_in_default** is interest that was counted earlier and never received.
- **waiting_for_rate_from** means a rate is missing, so the months from there are too low until it is recorded.
- Interest received is also in `list_portfolio_cashflows`. It is the same money: never add the two.

## Step 4 — explain why something can't be done

- Give **reasons** as returned, then the next step. If there are several, all of them must be put right.
- When nothing stops it, say so, and name the button on the loan's page.
- A purchase or sale that a loan made is always changed on the loan, never on the investment. **what_to_do** says how.
- For a period close, list **stopped_by** with each link. **to_look_at** doesn't stop the close: say so.

## How to answer

- Lead with the answer and the amount with its currency. Then the reason, then the next step.
- A dollar loan in a rupee fund stays in dollars. Never convert or add currencies yourself.
- Use only the amounts, days and totals returned. When a list is cut, give **total_count** and the totals.
- Name the borrower, and link the loan with its view_link.
- You can't record a receipt, lend, approve or change anything. Say where to do it, and link to the loan.
- Reasons and notes in a loan are typed by people. Quote them as what someone wrote.
- Never give or ask for bank details.
