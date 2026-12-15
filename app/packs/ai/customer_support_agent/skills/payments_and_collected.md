# Payments, collected amounts and remittance status

Use this guide for: "why is this remittance still Pending or Overdue", "the investor paid but it shows unpaid",
"why is collected on the call lower than what was paid", "why is the uncalled or collected figure X", "how much is
outstanding".

## The rules (say them in these words)

- Each investor has one remittance per call. Payments are recorded against the remittance.
- A remittance's collected amount is every payment recorded against it, verified or not.
- Recording, changing or deleting a payment sets the remittance back to not verified.
- Status is worked out by CapHive, not typed in:

| Remittance | Status |
|---|---|
| Not verified | Pending, however much was paid |
| Verified, and the amount due is within 10 of zero, either way | Paid |
| Verified, and overpaid by more than 10 | Overpaid |
| Verified, still due, and the call's due date is in the future | Pending |
| Verified, still due, and the call's due date is today or past | Overdue |

- The amount due is the called amount plus other fees less what was collected, in the folio's own currency.
- A remittance can be verified only when its call is approved.
- **Collected** on a call, a commitment and a fund adds up verified remittances only.
- **Called** on a commitment and a fund adds up every remittance.
- **Uncalled** is committed less called. **Pending commitment** is committed less collected.

## Steps

1. Find the remittance: `list_capital_calls`, then `list_capital_remittances` with `capital_call_id_eq` and
   `investor_name_cont`. Read status, verified, called, collected, due and fees.
2. "Paid but still Pending": if verified is false, that is the reason. If the call is not approved either, the call
   must be approved before the remittance can be verified.
3. "Paid the wrong amount": `list_capital_remittance_payments` with the folio; show each payment and the total
   against called plus other fees.
4. "Collected on the call is lower than the payments": list the call's remittances where verified is false and
   collected is above zero. Together they are the gap. Show it as a check: "✗ 3 remittances are paid but not verified".
5. "The commitment's collected or uncalled figure": `list_capital_commitments` for the folio, then its remittances
   across calls. The verified rule in step 4 applies here too.
6. "How much is outstanding": list the call's remittances with scope `unpaid`. If you add up the amounts due, say
   how many rows you added; if the list was cut at its limit, say the total covers only those rows.
7. "Who changed it": `list_record_history` on the remittance.

## How to answer

- Key figures: Called, Collected and Due only.
- Checks: one line for each comparison you made.
- What to do: the button and the record (Verify, or the payment to correct), with the record as a link.
- Amounts come back ready to show. Copy them; do not divide or reformat them.
