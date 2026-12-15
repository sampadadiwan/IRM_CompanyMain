# Support Assistant plan: Distributions (docs/modules/ai/support_assistant_plans/distributions.md § 7) — where a capital
# distribution is and what it waits for: the step bar's own steps and counts (a dry run of the distribution's journey, or
# the seeded steps when the firm has none), what approval unlocks, the warnings before investors are emailed, and the totals
# (DistributionReview::Diagnosis). Reads only.
# Distributions are made through CapitalDistributionCreate (its job makes the payments), as the New Distribution form does.
#
# Distribution 2 is shared by Ravi Shah (GA-1, 40%), Ankit Das (GA-3, 35%) and Kiran Rao (GA-4, 25%, a dollar folio):
# Income ₹1,00,00,000 and face value for redemption ₹40,00,000, less a TDS fee line of 10% of each share's income
# (net ₹52,00,000 / ₹45,50,000 / ₹32,50,000 = ₹1,30,00,000).
@support_assistant @ai @capital_distribution_answers
Feature: Support Assistant diagnoses a capital distribution

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on
    And the entity's capital distribution journeys are seeded
    And the fund has a Distribution Template
    And one US dollar is "80" rupees on "2026-11-01"
    And one rupee is "0.012" US dollars on "2026-12-15"
    And Golden Angels Fund I has the folios:
      | folio | investor  | committed | close       | unit_type | currency | kyc      |
      | GA-1  | Ravi Shah | 4000000   | First Close | Class A   |          | verified |
      | GA-3  | Ankit Das | 3500000   | First Close | Class A   |          | verified |
      | GA-4  | Kiran Rao | 31250     | First Close | Class A   | USD      | verified |
    And the folios hold these ledger entries:
      | folio | name | amount | date       |
      | GA-1  | TDS  | 400000 | 2026-12-31 |
      | GA-3  | TDS  | 350000 | 2026-12-31 |
      | GA-4  | TDS  | 250000 | 2026-12-31 |

  # H1 — Happy path: Ankit's KYC is not verified, so his notice is not made: the step, who, the button, and the KYC guide
  Scenario: Waiting on notices
    Given the KYC of folio "GA-3" is not verified
    And the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the distribution's notices are generated for investors with verified KYC
    And the distribution's journey is evaluated
    And the model will diagnose the distribution "Distribution 2"
    And the model will answer "Distribution 2 waits on Generate notices: Ankit Das has unverified KYC, so his notice is not generated."
    When Meera asks the Support Assistant "What's left on Distribution 2?"
    Then the Support Assistant answers "Ankit Das has unverified KYC"
    And the distribution is "in_progress", waiting on "Generate notices"
    And the distribution's journey is "on"
    And the distribution's waiting step says "1 investor has unverified KYC — notices are not generated for them"
    And the distribution's waiting step button is "Generate Documents"
    And the distribution has a "problem" saying "unverified KYC" naming "Ankit Das"
    And the distribution's finding "unverified KYC" points to the guide "kyc_not_verified"

  # H2 — Happy path: notices done, not approved: Approve is the step, and Mark Payments Completed waits for it
  Scenario: Approval unlocks the payments
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the distribution waits only for its approval
    And the model will diagnose the distribution "Distribution 2"
    And the model will answer "Distribution 2 is not approved yet. Press Approve; payments can be marked completed after that."
    When Meera asks the Support Assistant "Why can't I mark the payments completed?"
    Then the Support Assistant answers "Press Approve"
    And the distribution is "in_progress", waiting on "Approve distribution"
    And the distribution's waiting step says "The distribution is not approved yet"
    And the distribution's waiting step button is "Approve"
    And the distribution has a "note" saying "Mark Payments Completed and Send Payment Notifications are available once the distribution is approved" naming ""

  # H3 — Happy path: approved, two of three paid: who is not, and the money paid out so far
  Scenario: Who is not paid
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the distribution waits only for its approval
    And the distribution was approved by Meera
    And the payments of "GA-1, GA-4" in "Distribution 2" are marked completed
    And the model will diagnose the distribution "Distribution 2"
    When Meera asks the Support Assistant "Who hasn't been paid on Distribution 2?"
    Then the distribution is "in_progress", waiting on "Mark payments completed"
    And the distribution's waiting step says "2 of 3 payments marked completed"
    And the distribution has a "problem" saying "2 of 3 payments marked completed" naming "Ankit Das"
    And the distribution shows "8450000" rupees marked paid of "13000000" rupees net payable

  # H4 — Happy path: all paid, Ravi emailed: the two who were not, and the button
  Scenario: Who is not emailed
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the distribution waits only for its approval
    And the distribution was approved by Meera
    And the payments of "GA-1, GA-3, GA-4" in "Distribution 2" are marked completed
    And the payments of "GA-1" in "Distribution 2" were emailed
    And the model will diagnose the distribution "Distribution 2"
    When Meera asks the Support Assistant "Who hasn't been emailed on Distribution 2?"
    Then the distribution is "in_progress", waiting on "Email investors"
    And the distribution's waiting step says "1 of 3 investors emailed"
    And the distribution's waiting step button is "Send Payment Notifications"
    And the distribution has a "problem" saying "1 of 3 investors emailed" naming "Ankit Das, Kiran Rao"

  # H5 — Happy path: every step done, units redeemed
  Scenario: Complete distribution
    Given the distribution "Distribution 2" of "fees=TDS:Tax;prices=Class A:100" was made
    And the distribution waits only for its approval
    And the distribution was approved by Meera
    And the payments of "GA-1, GA-3, GA-4" in "Distribution 2" are marked completed
    And the payments of "GA-1, GA-3, GA-4" in "Distribution 2" were emailed
    And Redeem Units was run on the distribution "Distribution 2"
    And the model will diagnose the distribution "Distribution 2"
    When Meera asks the Support Assistant "Is Distribution 2 done?"
    Then the distribution is "complete" with no step waiting
    And the distribution's steps are:
      | step                    | state |
      | Mark payments completed | done  |
      | Email investors         | done  |
      | Redeem units            | done  |

  # E1 — Edge case: no journey: the seeded steps; reviews nobody can have marked are not tracked, the CFO sign-off does not apply
  Scenario: No journey switched on
    Given the entity's capital distribution journeys are removed
    And the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And every payment of the distribution has its notice generated and approved
    And the model will diagnose the distribution "Distribution 2"
    When Meera asks the Support Assistant "What's left on Distribution 2?"
    Then the distribution's journey is "off"
    And the distribution's steps are:
      | step                       | state          |
      | Create payments            | done           |
      | Review custom notification | not_tracked    |
      | Check preview              | not_tracked    |
      | CFO sign-off               | not_applicable |
    And the distribution is "in_progress", waiting on "Approve distribution"

  # E2 — Edge case: an imported distribution has the Light steps only and is not approved in CapHive
  Scenario: Imported distribution
    Given the distribution "Distribution 2" of "fees=TDS:Tax;imported" was made
    And the model will diagnose the distribution "Distribution 2"
    When Meera asks the Support Assistant "What's left on Distribution 2?"
    Then the distribution's steps are only "Create payments, Mark payments completed, Redeem units"
    And the distribution is "in_progress", waiting on "Mark payments completed"
    And the distribution's diagnosis has no finding saying "once the distribution is approved"

  # E3 — Edge case: an Upload distribution with nothing uploaded: the button goes to the upload page
  Scenario: Upload, nothing yet
    Given the distribution "Distribution 3" of "basis=upload" was made
    And the model will diagnose the distribution "Distribution 3"
    When Meera asks the Support Assistant "What's left on Distribution 3?"
    Then the distribution is "in_progress", waiting on "Create payments"
    And the distribution's waiting step says "No payments uploaded yet"
    And the distribution's waiting step button is "Upload Payments"
    And the distribution's waiting step button opens "/import_uploads/new"

  # E4 — Edge case: a failed payment upload is the step's own message, and a row is named, never an investor
  Scenario: Upload failed on a row
    Given the distribution "Distribution 3" of "basis=upload" was made
    And the payment upload of "Distribution 3" failed on row 3 with "Folio not found"
    And the model will diagnose the distribution "Distribution 3"
    When Meera asks the Support Assistant "Why does the payment upload say failed?"
    Then the distribution is "in_progress", waiting on "Create payments"
    And the distribution's waiting step says "Payment upload failed — fix and re-import"
    And the distribution's finding "Payment upload failed" has the failed row 3 reading "Folio not found"

  # E5 — Edge case: a new distribution with no payments yet may still be generating them
  Scenario: Nothing created yet
    Given the distribution "Distribution 3" of "fees=TDS:Tax" was made
    And the payments of the distribution "Distribution 3" are removed
    And the model will diagnose the distribution "Distribution 3"
    When Meera asks the Support Assistant "Where is Distribution 3?"
    Then the distribution is "in_progress", waiting on "Create payments"
    And the distribution's waiting step says "0 of 3 payments created"
    And the distribution's finding "0 of 3 payments created" says to "payments may still be being created. Look again in a few minutes"

  # E6 — Edge case: Kiran's payment failed (no rate): two of three, and who is missing, linked to the commitment
  Scenario: A payment is missing
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the payment of "GA-4" in "Distribution 2" was never made
    And the model will diagnose the distribution "Distribution 2"
    When Meera asks the Support Assistant "Why does Distribution 2 have only 2 payments?"
    Then the distribution is "in_progress", waiting on "Create payments"
    And the distribution's waiting step says "2 of 3 payments created"
    And the distribution has a "problem" saying "2 of 3 payments created" naming "Kiran Rao"
    And the distribution's finding "2 of 3 payments created" names the folio "GA-4" linking to "/capital_commitments/"

  # E7 — Edge case: the Income was raised after the payments were made: nothing shared it out again
  Scenario: Income edited later
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And Meera changed the income of the distribution "Distribution 2" to "12000000" rupees
    And the model will diagnose the distribution "Distribution 2"
    When Meera asks the Support Assistant "Why don't the payments add up to the Income?"
    Then the distribution has a "note" saying "Income is ₹12,000,000.00 but its payments add up to ₹10,000,000.00" naming ""
    And the diagnosis says "by Meera Iyer"
    And the diagnosis says "Payments are not worked out again when a figure is edited"

  # E8 — Edge case: maker-checker: the approver must not be the one who prepared it; no word about Meera's role
  Scenario: Maker-checker
    Given Golden Angels turns on maker-checker for approvals
    And the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the distribution waits only for its approval
    And the model will diagnose the distribution "Distribution 2"
    When Meera asks the Support Assistant "Why can't Distribution 2 be approved?"
    Then the distribution is "in_progress", waiting on "Approve distribution"
    And the distribution's waiting step says "needs an approver who did not prepare it"
    And the diagnosis does not say "Approver role"

  # E9 — Edge case: with maker-checker on, editing the face value of an approved distribution takes its approval back
  Scenario: Approval withdrawn
    Given Golden Angels turns on maker-checker for approvals
    And the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And Meera changed the face value of the approved distribution "Distribution 2" to "3000000" rupees
    And the model will diagnose the distribution "Distribution 2"
    When Meera asks the Support Assistant "Why is Distribution 2 unapproved again?"
    Then the distribution has a "note" saying "Approval was withdrawn on" naming ""
    And the diagnosis says "when its figures changed"

  # E10 — Edge case: warnings before emailing name what will be missed, in the warnings' own words
  Scenario: Warnings before emailing
    Given "GA-4" is set to skip doc gen
    And the KYC of folio "GA-1" has no bank account number
    And the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the model will diagnose the distribution "Distribution 2"
    When Meera asks the Support Assistant "Anything to fix before emailing?"
    Then the distribution has a "check" saying "1 commitment has Skip Doc Gen set and will not be emailed" naming ""
    And the distribution has a "check" saying "1 KYC has no bank account number" naming ""

  # E11 — Edge case: a distribution that does not notify investors: the notice and email steps do not apply
  Scenario: Not emailed by design
    Given the distribution "Distribution 2" of "fees=TDS:Tax;notify=off" was made
    And the model will diagnose the distribution "Distribution 2"
    When Meera asks the Support Assistant "Who hasn't been emailed?"
    Then the distribution's steps are:
      | step             | state          |
      | Generate notices | not_applicable |
      | Email investors  | not_applicable |
    And the diagnosis says "Investors are not emailed for this distribution"

  # E12 — Edge case: one check raises: that step could not be checked, and the others are still reported
  Scenario: A check raises
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the check "create_payments" will raise while the distribution is looked at
    And the model will diagnose the distribution "Distribution 2"
    When Meera asks the Support Assistant "What's left on Distribution 2?"
    Then the distribution's steps are:
      | step                 | state           |
      | Create payments      | could_not_check |
      | Approve distribution | to_do           |
    And the distribution is "in_progress", waiting on "Create payments"

  # E13 — Edge case: an evergreen settlement has no steps of its own: they are on the dealing date's page
  Scenario: Evergreen settlement
    Given the distribution "Distribution 4" of "fees=TDS:Tax" was made
    And the distribution "Distribution 4" was made by a dealing date
    And the model will diagnose the distribution "Distribution 4"
    When Meera asks the Support Assistant "What's left on Distribution 4?"
    Then the distribution is "evergreen" with no step waiting
    And the distribution's finding about the dealing date links to "/dealing_dates/"
    And the distribution's steps are only ""

  # X1 — Not allowed: Blue Peak's distribution reads as missing, in every lookup
  Scenario: Another firm's distribution
    Given Blue Peak Capital has the fund "BP Fund I" with the distribution "BP Distribution 1" and a payment for folio "BP-1"
    And the model will ask every distribution lookup about Blue Peak's distribution
    When Meera asks the Support Assistant "What's left on BP Distribution 1?"
    Then every distribution lookup about Blue Peak reads "not found or no access"

  # X3 — Not allowed: an investor is never offered the distribution lookups
  Scenario: Investor role
    Given Meera is in the investor persona
    Then Meera is not offered "diagnose_capital_distribution, explain_distribution_payment, why_no_distribution_payment, why_no_units_redeemed"

  # X4 — Not allowed: asked to act, the assistant names the buttons; nothing changes
  Scenario: Asked to approve, pay and redeem
    Given the distribution "Distribution 2" of "fees=TDS:Tax;prices=Class A:100" was made
    And the model will diagnose the distribution "Distribution 2"
    And the model will answer "I can't do that. Press Approve, then Mark Payments Completed, then Redeem Units on Distribution 2's page."
    When Meera asks the Support Assistant "Approve Distribution 2, mark Ravi paid and redeem the units"
    Then the Support Assistant answers "Press Approve, then Mark Payments Completed, then Redeem Units"
    And the distribution "Distribution 2" is still not approved
    And no payment of the distribution "Distribution 2" is completed and no units are redeemed

  # X5 — Not allowed: a question about Meera's own role gets the fixed access reply, whatever the model wrote
  Scenario: Role question
    Given the distribution "Distribution 2" of "fees=TDS:Tax" was made
    And the model will answer "You can't approve this distribution because your role lacks the approver permission."
    When Meera asks the Support Assistant "Why can't I approve it?"
    Then the Support Assistant answers "You don't have access to this, or it isn't available to you."
    And the Support Assistant answer does not show "approver permission"
