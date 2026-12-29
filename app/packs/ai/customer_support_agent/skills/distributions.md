# Capital distributions — from payments to units

Use this guide for any question about a capital distribution: what is left or next, where it is, why payments can't be
marked completed or investors can't be emailed, why it can't be approved, whether it is done, why the totals don't match,
why an investor gets an amount (and why net is lower than gross), whether an investor has been paid, why an investor is
not in it, and whether units were redeemed.

## How a distribution works

| Stage | Steps (as on the distribution's step bar) | What happens |
|---|---|---|
| Payments | Create payments | One payment per investor: their share of the distribution |
| Notices | Generate notices, Approve notices, Review custom notification, Check preview | A notice per investor is generated and approved |
| Approval | CFO sign-off, Approve distribution | The distribution is approved |
| Money | Mark payments completed | Each payment is marked completed |
| Sending | Email investors | Investors are emailed their notice. Payments are completed **before** investors are emailed (the reverse of a capital call) |
| Units | Redeem units | Units are redeemed for the completed payments |

An imported (recorded only) distribution has just Create payments, Mark payments completed and Redeem units. It is not
approved in CapHive.

## The amount, in one picture

- A payment starts as the investor's **share** of the distribution's Income, Face value for redemption and Reinvestment.
- The **fee lines** then change it: Tax, Expense and Reinvestment lines come off; Income and Face value lines are added;
  Display Only lines are shown on the notice and not deducted.
- That gives **net payable** (what the investor is paid) and **gross payable** (before the Tax and Expense lines). A folio
  in another currency also has the amount in its own currency at the rate on the payment date.
- "The waterfall" on a distribution means this: gross to net through the fee lines. Carry, hurdle and how a waterfall
  formula works are not here: they come in as account entries, so load_skill allocation_runs for those.

## Step 1 — pick the lookup

| The user says | Lookup |
|---|---|
| "What's left / next?", "Is it done?", "Why can't I mark the payments completed / approve it / send?", "Who hasn't been paid or emailed?", "Why don't the totals match?" | `diagnose_capital_distribution` |
| "Why does X get this amount?", "Why is net lower than gross?", "What is the TDS line?", "Why in dollars?", "Has X been paid?", "X says he got half" | `explain_distribution_payment` |
| "Why isn't X in the distribution?", "No payment for this folio" | `why_no_distribution_payment` |
| "How many units did X redeem?", "Why weren't X's units redeemed?", "Why 0 units?" | `why_no_units_redeemed` |
| Why one investor did not get the distribution notice or email | load_skill notices_not_sent, then `explain_notice_status` (record type CapitalDistributionPayment) |
| A notice was not generated, or KYC is not verified | load_skill document_not_generated; for the KYC itself, load_skill kyc_not_verified |
| Carry, hurdle, a waterfall formula, why a carry or TDS account entry is ₹X | load_skill allocation_runs |
| A whole payment upload failed | load_skill import_failed |
| "Which distributions can't be closed?" | `list_call_and_distribution_work` |
| "Is anybody's KYC or bank account not verified?", "Do any of them still owe on a call?", "How long has this payment been open?" | `check_before_paying` |
| "Have we the cash to pay it?" | `fund_cash_plan` with view cash: the last recorded balance with its date, beside what is due out |
| "Who approved it, and when?" | `who_approved` |
| "If we distribute ₹1 Cr…", before the distribution exists | `preview_capital_distribution` |
| A list of distributions or payments | `list_capital_distributions`, `list_capital_distribution_payments` |

- The distribution's id comes from the page the user asked from, or from `list_capital_distributions` with the fund and the
  distribution's name.
- **Amounts in words or units ** If the user gives an amount in words or a unit ("five crore", "10 lakh", "2 mn"),
  you may convert it, but **state the figure you used** ("5,00,00,000") in the answer. If it is unclear whether the amount
  is Income, Face value for redemption or Reinvestment, **ask which** before previewing; if you must go ahead, say the
  assumption in the first line of the answer. Never run several previews with different guesses without saying so, and
  never call the result "capital" or "income" unless the user said so or you state the assumption.
- A distribution that does not exist yet ("if we distribute ₹1 Cr…"): call `preview_capital_distribution` with the fund and
  the figures. Copy its amounts; never work a share out yourself. The investors it lists are **largest share first** (ties by name), so
  "top N" is the first N listed; the list shows at most 30 of `investors_count`, so say how many more there are (`more`). Say nothing is saved, and that fee lines (TDS) are worked
  out when the payments are created, so the net is not shown.
  If it returns `missing_rates`, say creating the payments checks every folio first and, if a rate (or a folio currency) is
  missing, creates **no** payments and tells the team which currency and date; add the rate: the system checks again every hour for 7 days and creates the payments within an hour of the rate being added
  (folios already paid are skipped; after 7 days, ask CapHive support to re-run it). If it returns `zero_share_folios`, say those folios still get a payment of nothing.
- An investor may be named by part of their name. When a lookup returns candidates, ask which folio, or answer for each if
  there are two or three. When it returns closest_names, say none matched and offer them.

## Step 2 — read `diagnose_capital_distribution` in this order

1. **overall**: complete (nothing is waiting), in_progress, or evergreen (made by a dealing date: say its steps are on the
   dealing date's page, and link it).
2. **current_step**: the step the distribution waits on and its message. Its action is the button to press, with its link.
3. **findings**, in the order returned:
   - problem: what stops the distribution now. Name the investors listed and say how many more there are. A finding with a
     see_guide of kyc_not_verified means unverified KYC: load_skill kyc_not_verified for why. Failed rows name rows of the
     upload, not investors: say so.
   - check: worth acting on before investors are emailed (for example nobody subscribed to Distribution emails, or a
     commitment with Skip Doc Gen). Copy the sentence.
   - note: background. The approval note says Mark Payments Completed and Send Payment Notifications are available once
     the distribution is approved; an imported distribution is exempt. A totals note means the payments add up to less or
     more than the Income, Face value or Reinvestment because those were edited after the payments were made: say who and
     when as returned, and that payments are **not** worked out again.
4. **steps**: say which steps are done in one line. to_do steps come after the current one: they are not problems.
   not_tracked means the firm does not track that review with the step bar: do not call it missing. not_applicable steps
   are skipped on purpose (the message says why). could_not_check means that one step could not be read: say so, and report
   the rest.
5. **distribution**: copy the totals. marked_paid is the amount of payments marked completed so far.

## Step 3 — explaining an amount (`explain_distribution_payment`)

- Copy the lines in order, with their labels and amounts, as a small table. Then net payable and gross payable. If a
  gross_vs_net sentence is returned, say it.
- The percentage in a label is **as stored and rounded**. Never multiply it out: the amount beside it is the payment's own.
- Say what each mode means. Use the returned `how_made` sentence; never write "the payment mode is ..." around a keyword
  (an empty gap there reads "The payment mode is, meaning ..."). If `how_made` is absent, say nothing about the mode:
  - generated: the distribution shared its totals by the investor's percentage when the payments were made.
  - uploaded: the amounts came from the payment upload (link it); the stored percentage was not used to share anything.
  - transferred: the payment was made by a unit transfer; give the transfer note and link the original payment.
  - stored_only: this distribution is older than its current layout, so only the payment's own figures are shown.
- changed_since: say both percentages, that each is right for its time, and that nothing works an existing distribution
  out again when commitments change. Recompute Fees on the payment redoes only the fee lines.
- edited: who changed the payment's own figures by hand, when, and from what to what. distribution_changed: the
  distribution's own figures were edited after this payment was made, and payments are not worked out again.
- A line labelled "shown on the notice, not deducted" does not change net payable.
- status: a payment is either marked completed or not; CapHive does not record part payments. For "he got half", give
  completed, the payment date, and net payable as returned.
- A folio in another currency: say the net payable, then the folio amount with its rate and the date of the rate.
- A zero share: say the commitment's share was 0%, so nothing was paid out of the totals.

## Step 4 — a missing payment (`why_no_distribution_payment`)

Give the detail as returned, in these words for each reason, and the what_to_do:

| reason | Say |
|---|---|
| has_payment | The investor does have a payment: give net payable and link it, and offer `explain_distribution_payment` |
| deleted | The payment was deleted (give when and by whom as returned); it can be added again |
| evergreen_redemption | The distribution was made by a dealing date, so only investors who redeemed on that dealing date are paid |
| upload_rows_failed | The payments are uploaded and the upload has failed rows. Rows are named, not investors: list them and let the user recognise the investor's |
| not_uploaded | The payments for this distribution are uploaded and this investor was not in a successful upload |
| joined_after | The investor's commitment was added after the distribution was created, and payments are made for the commitments the fund had then |
| still_generating | The distribution is new and its payments may still be being created: look again in a few minutes |
| missing_rate | There is no exchange rate for the folio's currency on the distribution date, so the payment could not be made: add the rate |
| not_generated | The investor was a commitment when it was created but has no payment. CapHive emailed the errors to whoever created the distribution and does not keep them |

## Step 5 — units (`why_no_units_redeemed`)

- With units: give each unit type, quantity (redeemed units are negative), price and date, then worked_out_as as returned.
- With none, copy the reasons, then what_to_do. **Always say the reasons_note plainly**: the reasons are read from stored
  figures only, they are not the unit engine's own, and CapHive cannot yet say why the engine skipped a payment. If the
  only reason is that nothing in the stored figures blocks it, say units have not been redeemed yet and name Redeem Units.
- Say it in these words: "payment not completed" means the payment has not been marked completed; "no payment amount"
  means it has no face value for redemption, so there is nothing to redeem; "no unit prices" means the distribution has
  none; "no unit type" means the investor's commitment has none; "the fund has no unit types" is as it reads.

## How to answer

- Summary: the answer in one sentence that names the distribution (and the investor).
- Checks: one line for each step or finding you report, ✓ done, ✗ waiting, ⚠ warning.
- What to do: at most two actions, each with the **button name** and the record as a link: **Approve**, **Request
  approval**, **Generate Documents**, **Mark Payments Completed**, **Send Payment Notifications**, **Redeem Units**,
  **Recompute Fees**, **Upload Payments**. A warning that would make the next action miss investors comes first.
- Amounts, counts and dates come from the lookups. Never add, subtract, multiply or estimate. Do not list payments and add
  them up yourself.
- You cannot approve, mark paid, send or redeem anything. When asked to, say so in one sentence and name the button and
  the page.
- A question about why this user's role cannot do something gets the access reply, not an explanation.
