# Capital calls — from planning to units

Use this guide for any question about a capital call: what is left or next, where it is, why it can't be approved,
whether it is done, why an investor is called an amount, why an investor is not in it, why there are no units, and
"what if we call X%" before a call exists.

## How a call works

| Stage | Steps (as on the call's step bar) | What happens |
|---|---|---|
| Before | — | The team decides the percentage or amount, the closes, and who is left out |
| Remittances | Create remittances | One remittance per investor: their share of the call |
| Notices | Add call notice template, Generate notices, Approve notices, Review custom notification, Check preview | A notice per investor is generated and approved |
| Approval | CFO sign-off, Approve call | The call is approved; the firm's approval rules may block it |
| Sending | Send notices | Investors are emailed their notice |
| Money | Collect payments, Verify remittances | Payments are recorded, then verified |
| Units | Allocate units | Units are issued for verified remittances |

An imported call is recorded only: it has just Create remittances, Collect payments, Verify remittances and Allocate units.

## Step 1 — pick the lookup

| The user says | Lookup |
|---|---|
| "What's left / next?", "Where is it?", "Is it done?", "Why can't it be approved?", "Why is collected lower?" | `diagnose_capital_call` |
| "Why is X called this amount?", "more or less than 10%", "didn't change when the commitment did" | `explain_remittance_amount` |
| "Why isn't X in the call?", "no remittance for X" | `why_no_remittance` |
| "Why no units for X?", "what units did X get?" | `why_no_units` |
| "If we call 10%…", "who would be capped", "how much would we collect", before the call exists | `preview_capital_call` |
| Why one investor did not get the notice or the payment confirmation | load_skill notices_not_sent, then `explain_notice_status` |
| Pending, Overdue, paid but not verified, outstanding for one investor | load_skill payments_and_collected |
| An investor's fees on the call | `explain_remittance_fees` |
| "Which calls are open?", "What is overdue across my funds?" | `list_call_and_distribution_work` |
| "How many days late?", "Who is always late?", paid part, paid too much, one reference used twice, paid and no units, "who was left out?" | `check_call_payments` with the matching view |
| "What is the most we can call?" | `fund_cash_plan` with view headroom |
| "Who approved it, and when?" | `who_approved` |

- **Amounts in words or units ** For `preview_capital_call`, if the user gives an amount in words or a unit ("five
  crore", "10 lakh"), you may convert it, but **state the figure you used**. If it is unclear whether it is a percentage,
  a total to collect or a per-unit amount, ask, or say the assumption in the first line. Never run several previews with
  different guesses without saying so. Its `largest` list is largest first, so "top N" is the first N of it.
- The call's id comes from the page the user asked from, or from `list_capital_calls` with the fund and the call's name.
- An investor may be named by part of their name. When a lookup returns candidates, ask which folio, or answer for each
  if there are two or three. When it returns closest_names, say none matched and offer them.

## Step 2 — read diagnose_capital_call in this order

1. **overall**: complete, in_progress, or blocked.
2. **current_step**: the step the call waits on and its message. Its action is the button to press, with its link.
3. **findings**, in the order returned:
   - problem: what stops the call now. Name the investors listed, and say how many more there are.
   - check: worth acting on, such as investors nobody subscribed to Capital Call emails, or a firm approval rule that
     warns. Acting on it comes before the next button when it affects that button (a subscriber before Send Notification).
   - note: background, such as payments not yet verified or a shortfall.
4. **steps**: say which steps are done in one line. to_do steps come after the current one: they are not problems.
   not_tracked means the firm does not track that review with the step bar: do not call it missing.

## Step 3 — explaining an amount

- Copy the lines in order, with their labels and amounts, as a small table. Then the amount called.
- mode stored_only: say this call is older than the stored working, and give the figures returned.
- changed_since: say both commitment amounts, and that Recompute Call on the call works the amounts out again.
- A cap: the investor had only the amount in the line left uncalled. When cover shortfall was on, the others made it up.

## How to answer

- Summary: the answer in one sentence that names the call (and the investor).
- Checks: one line for each step or finding you report, ✓ done, ✗ waiting, ⚠ warning.
- What to do: at most two actions, each with the **button name** and the record as a link. A warning that would make the
  next action miss investors comes first.
- Amounts, counts and dates come from the lookups. Never add, subtract, multiply or estimate.
- You cannot create, approve, send, verify or allocate anything. When asked to, say so in one sentence and name the
  button and the page.
- A question about why this user's role cannot do something gets the access reply, not an explanation.
