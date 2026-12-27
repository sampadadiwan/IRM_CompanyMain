# KYC not verified, or no longer verified

Use this guide for "why is this KYC not verified", "it was verified and now it is not", "Verify is greyed out",
"Bank Verified is off".

## Step 1 — find the KYC

`list_investor_kycs` with `investor_name_cont` or `full_name_cont`. Trust **verified** for whether it is verified.
Older verified KYCs can still show "Not sent" as their submission status.

## Step 2 — not verified yet

| Submission status | What it means | What to do |
|---|---|---|
| Not sent | The investor was not asked through CapHive, or the fund team is filling the form | Send the KYC link, or fill the form |
| Link sent | Waiting for the investor to open the form | Send a reminder |
| Draft saved | The investor started and has not submitted | Send a reminder |
| Completed | Submitted; waiting for the fund team | Open the KYC, check it, and choose Verify |

**Verify is greyed out.** Hold the pointer over it: it says why. There are two reasons:

1. Required details are missing. The message lists them: "Complete the form first — …". They are the required
   fields on the form and the required documents. Fill them in, then verify.
2. The same person changed the bank details. Someone else on the fund team who approves KYCs must verify it; they
   have been emailed. The page says "Waiting for a second approver to verify". If nobody else approves KYCs, the
   person can verify their own change, and that is recorded.

The same rules apply to Verify in Bulk Actions on the KYC list: a KYC it could not verify is reported with the reason.

## Step 3 — it was verified and no longer is

Call `list_record_history` on the KYC (record type InvestorKyc): the submission status going from verified to completed
shows who saved that change, and when. Bank fields are left out of the history, so it cannot tell you which of these it was:

- **The bank details changed.** The KYC page then has a note under Contact & Banking: "Bank details changed on … by …".
  Changing the account number, the IFSC code or the ABA routing number, or a form field
  the firm marked as a payout detail, sets the KYC back to Completed and turns Bank Verified off. This is on purpose:
  the new account has to be checked before money goes to it. Changing only the bank's name, branch or account type
  does not.
- **Someone chose UnVerify**, on the KYC or in Bulk Actions.

Next step: check the new details with the investor, then Verify again.

A verified KYC cannot be edited: UnVerify it first. UnVerify is never blocked by missing details.

## Step 4 — Bank Verified is off

It is a separate check from verifying the KYC. It is turned off whenever a payout detail changes. The bank section of the
KYC page says where it stands: bank details changed, pending verification, or "Name needs review" when the name at the
bank matches only partly. You cannot see the bank details; never ask for them.

## Who has to chase it

`advisor_onboarding` says which advisor acts for the investor and what is still to finish. "Form not sent" is the fund's to
send, not the advisor's to chase. If the investor itself cannot sign in, `investors_without_login` says why.

## What an unverified KYC holds up

Documents are not generated for it, unless the template allows it (guide document_not_generated).

## How to answer

- Lead with the state, the date and the person, from the history. Give both possible reasons, and ask the user to look
  for the note about bank details on the KYC page. Never say the bank details changed as a fact you looked up.
- Then who has to do what next, with the KYC as a link.
- Never repeat a bank account number, IFSC code, PAN or address, even if the user gives it.
