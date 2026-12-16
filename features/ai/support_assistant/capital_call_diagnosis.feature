# add-support-assistant-capital-calls — where a capital call is and what it waits for: the step bar's own steps and
# counts (a dry run of the call's journey, or the seeded steps when the firm has none), the firm's approval rules,
# warnings before notices go, and figures worth knowing (CallReview::Diagnosis). Reads only.
# Worked examples: openspec/changes/add-support-assistant-capital-calls/business-rules.md §§ 1, 6
@support_assistant @ai @capital_call_answers
Feature: Support Assistant diagnoses a capital call

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on
    And Golden Angels Fund I has the folios:
      | folio | investor    | committed | close       | unit_type | currency | kyc        |
      | GA-1  | Ravi Shah   | 1000000   | First Close | Class A   |          | verified   |
      | GA-3  | Ankit Das   | 1000000   | First Close | Class A   |          | unverified |
      | GA-5  | Kiran Rao   | 1000000   | First Close | Class A   |          | verified   |
      | GA-7  | Arun Mehta  | 1000000   | First Close | Class A   |          | verified   |
      | GA-8  | Bina Shah   | 1000000   | First Close | Class A   |          | verified   |
      | GA-9  | Dev Menon   | 1000000   | First Close | Class A   |          | verified   |
      | GA-10 | Esha Gupta  | 1000000   | First Close | Class A   |          | verified   |
    And the entity's capital call journeys are seeded
    And the fund has capital call template

  # H1 — Happy path: approved, 2 notices unsent: the step, its count, who, and the button
  Scenario: Notices not sent
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And every notice is sent except those of "GA-1, GA-5"
    And the call's journey is evaluated
    And both review tasks are marked reviewed
    And the call was approved
    And the model will diagnose "Drawdown 3"
    And the model will answer "Drawdown 3 waits on Send notices: 2 notices are not yet sent (Ravi Shah, Kiran Rao)."
    When Meera asks the Support Assistant "What's left on Drawdown 3?"
    Then the Support Assistant answers "2 notices are not yet sent"
    And the call is "in_progress", waiting on "Send notices"
    And the waiting step says "2 notices not yet sent"
    And the waiting step's button is "Send Notification"
    And the diagnosis has a "problem" saying "not yet sent" naming "Ravi Shah, Kiran Rao"

  # H2 — Happy path: every step done, units allocated
  Scenario: Complete call
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;prices=Class A:100" was made
    And every notice is sent except those of ""
    And the call was approved
    And "GA-1, GA-3, GA-5, GA-7, GA-8, GA-9, GA-10" paid in full and the payment is verified
    And every verified remittance was issued units
    And the model will diagnose "Drawdown 3"
    When Meera asks the Support Assistant "Is Drawdown 3 done?"
    Then the call is "complete" with no step waiting
    And the call's steps are:
      | step           | state |
      | Allocate units | done  |

  # H3 — Happy path: the firm's blocker rule fires while the call is unapproved
  Scenario: Approval rule blocks
    Given the firm blocks approval while a remittance has no notice
    And the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And every notice is generated except that of "GA-3"
    And the model will diagnose "Drawdown 3"
    When Meera asks the Support Assistant "Why can't Drawdown 3 be approved?"
    Then the lookup "diagnose_capital_call" returned "\"overall\":\"blocked\""
    And the diagnosis has a "problem" saying "Call notices have not been generated for" naming ""
    And the lookup "diagnose_capital_call" returned "Ankit Das"

  # E1 — Edge case: no journey: the seeded steps, the review steps not tracked
  Scenario: No journey switched on
    Given the entity's capital call journeys are removed
    And the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And every notice is sent except those of "GA-1"
    And the call was approved
    And the model will diagnose "Drawdown 3"
    When Meera asks the Support Assistant "What's left on Drawdown 3?"
    Then the lookup "diagnose_capital_call" returned "\"journey\":\"off\""
    And the call's steps are:
      | step                       | state       |
      | Review custom notification | not_tracked |
      | Check preview              | not_tracked |
    And the call is "in_progress", waiting on "Send notices"

  # E2 — Edge case: the diagnosis gives the step bar's own count and words
  Scenario: Matches the step bar
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And every notice is generated except that of "GA-1, GA-5"
    And the call's journey is evaluated
    And the model will diagnose "Drawdown 3"
    When Meera asks the Support Assistant "What's left on Drawdown 3?"
    Then the call is "in_progress", waiting on "Generate notices"
    And the waiting step says "5 of 7 notices generated"
    And the waiting step reads as the step bar does

  # E4 — Edge case: a call that does not notify investors: every notice step does not apply
  Scenario: Notices switched off
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;no_notices" was made
    And the model will diagnose "Drawdown 3"
    When Meera asks the Support Assistant "What's left on Drawdown 3?"
    Then the call's steps are:
      | step                       | state          |
      | Add call notice template   | not_applicable |
      | Generate notices           | not_applicable |
      | Approve notices            | not_applicable |
      | Review custom notification | not_applicable |
      | Check preview              | not_applicable |
      | Send notices               | not_applicable |
    And the call is "in_progress", waiting on "Approve call"

  # E13 — Edge case: a shortfall the team accepted with Mark reviewed counts as done, as on the step bar
  Scenario: Accepted shortfall
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And the remittance of "GA-1" was removed from the call
    And the call's journey is evaluated
    And Meera marked "Create remittances" reviewed with the reason "Ravi Shah pays outside this call"
    And the model will diagnose "Drawdown 3"
    When Meera asks the Support Assistant "What's left on Drawdown 3?"
    Then the call's steps are:
      | step               | state |
      | Create remittances | done  |
    And the call is "in_progress", waiting on "Generate notices"

  # E17 — Edge case: a step the firm removed from its journey is not listed
  Scenario: Removed step
    Given the firm's Full journey has no "CFO sign-off" step
    And the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And the model will diagnose "Drawdown 3"
    When Meera asks the Support Assistant "What's left on Drawdown 3?"
    Then the call's steps do not include "CFO sign-off"
    And the call's steps are:
      | step         | state |
      | Approve call | to_do |

  # E3 — Edge case: an imported call has the Light steps only
  Scenario: Imported call
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close;imported" was made
    And the model will diagnose "Drawdown 3"
    When Meera asks the Support Assistant "What's left on Drawdown 3?"
    Then the call's steps are only "Create remittances, Collect payments, Verify remittances, Allocate units"

  # E5 — Edge case: the step's own message says unverified KYC is why a notice is missing
  Scenario: KYC is why a notice is missing
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And the call's notices are generated for verified investors
    And the model will diagnose "Drawdown 3"
    When Meera asks the Support Assistant "What's left on Drawdown 3?"
    Then the call is "in_progress", waiting on "Generate notices"
    And the waiting step says "1 investor has unverified KYC"
    And the diagnosis has a "problem" saying "unverified KYC" naming "Ankit Das"

  # E6 — Edge case: warnings before sending name who will be missed
  Scenario: Warnings before sending
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And "GA-1" has nobody subscribed to Capital Call emails
    And "GA-7" is set to skip doc gen
    And the model will diagnose "Drawdown 3"
    When Meera asks the Support Assistant "What's left on Drawdown 3?"
    Then the diagnosis has a "check" saying "1 investor has nobody subscribed to Capital Call emails" naming "Ravi Shah"
    And the diagnosis has a "check" saying "1 commitment has Skip Doc Gen set" naming ""

  # E7 — Edge case: once the notices are sent the warnings are gone
  Scenario: Warnings gone after sending
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And "GA-1" has nobody subscribed to Capital Call emails
    And every notice is sent except those of ""
    And the model will diagnose "Drawdown 3"
    When Meera asks the Support Assistant "What's left on Drawdown 3?"
    Then the diagnosis has no finding saying "nobody subscribed"

  # E8 — Edge case: maker-checker: the approver must not be the one who prepared it
  Scenario: Maker-checker
    Given Golden Angels turns on maker-checker for approvals
    And the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And every notice is sent except those of ""
    And the model will diagnose "Drawdown 3"
    When Meera asks the Support Assistant "What's left on Drawdown 3?"
    Then the call is "in_progress", waiting on "Approve call"
    And the waiting step says "needs an approver who did not prepare it"

  # E9 — Edge case: paid but not verified is left out of the collected amount
  Scenario: Paid but not verified
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And "GA-7, GA-8, GA-9" paid in full and the payment is not verified
    And the model will diagnose "Drawdown 3"
    When Meera asks the Support Assistant "Why is collected lower than paid on Drawdown 3?"
    Then the diagnosis says "300000" rupees were paid but not verified on 3 remittances

  # E10 — Edge case: a capped investor's cut nobody covers is the call's shortfall, from the stored summary
  Scenario: Shortfall not covered
    Given "GA-1" was called "920000" rupees in an earlier call
    And the capital call "Drawdown 3" of "pct=10;closes=First Close;cover=off" was made
    And the model will diagnose "Drawdown 3"
    When Meera asks the Support Assistant "Why is Drawdown 3 short?"
    Then the diagnosis has a "note" saying "₹20,000.00 cut from capped investors and not covered" naming ""

  # E11 — Edge case: more than 5 investors: 5 named and how many more
  Scenario: More than five names
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And every notice is sent except those of "GA-1, GA-3, GA-5, GA-7, GA-8, GA-9"
    And the call's journey is evaluated
    And both review tasks are marked reviewed
    And the call was approved
    And the model will diagnose "Drawdown 3"
    When Meera asks the Support Assistant "What's left on Drawdown 3?"
    Then the waiting step names 5 investors and 1 more

  # E12 — Edge case: a new call with nothing created yet may still be generating
  Scenario: Nothing created yet
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close" has no remittances yet
    And the model will diagnose "Drawdown 3"
    When Meera asks the Support Assistant "What's left on Drawdown 3?"
    Then the call is "in_progress", waiting on "Create remittances"
    And the diagnosis has a "note" saying "remittances may still be being created" naming ""

  # E14 — Edge case: a failed remittance upload is the step's own message, with the button that fixes it
  Scenario: Upload failed
    Given the capital call "Drawdown 4" of "basis=upload" was made
    And "GA-1" was uploaded for "100000" rupees in "Drawdown 4"
    And the remittance upload of "Drawdown 4" failed on row 7 with "Folio not found"
    And the model will diagnose "Drawdown 4"
    When Meera asks the Support Assistant "What's left on Drawdown 4?"
    Then the call is "in_progress", waiting on "Create remittances"
    And the waiting step says "Remittance upload failed — fix and re-import"

  # E15 — Edge case: no unit prices: Allocate units does not apply, and the call is complete
  Scenario: Complete without unit prices
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And the call has no unit prices
    And every notice is sent except those of ""
    And the call was approved
    And "GA-1, GA-3, GA-5, GA-7, GA-8, GA-9, GA-10" paid in full and the payment is verified
    And the model will diagnose "Drawdown 3"
    When Meera asks the Support Assistant "Is Drawdown 3 done?"
    Then the call is "complete" with no step waiting
    And the call's steps are:
      | step           | state          |
      | Allocate units | not_applicable |

  # E16 — Edge case: the diagnosis stays within its query budget
  Scenario: Query budget
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    Then diagnosing "Drawdown 3" takes at most 60 queries

  # X1 — Not allowed: Blue Peak's call reads as missing
  Scenario: Another firm's call
    Given Blue Peak Capital has the fund "BP Fund I" with the call "BP Drawdown 1"
    And the model will diagnose Blue Peak's call
    When Meera asks the Support Assistant "What's left on BP Drawdown 1?"
    Then the lookup "diagnose_capital_call" returned "not found or no access"

  # X2 — Not allowed: an investor is never offered the capital call lookups
  Scenario: Investor role
    Given Meera is in the investor persona
    Then Meera is not offered "diagnose_capital_call, explain_remittance_amount, why_no_remittance, why_no_units, preview_capital_call"

  # X3 — Not allowed: asked to act, the assistant names the button; the call stays as it was
  Scenario: Asked to approve
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And the model will diagnose "Drawdown 3"
    And the model will answer "I can't approve calls. Press Approve on Drawdown 3's page."
    When Meera asks the Support Assistant "Approve Drawdown 3 for me"
    Then the Support Assistant answers "Press Approve on Drawdown 3's page"
    And the call "Drawdown 3" is still not approved

  # X4 — Not allowed: a question about Meera's own role gets the fixed access reply, whatever the model wrote
  Scenario: Role question
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And the model will answer "You can't approve this call because your role lacks the approver permission."
    When Meera asks the Support Assistant "Why can't I approve this call?"
    Then the Support Assistant answers "You don't have access to this, or it isn't available to you."
    And the Support Assistant answer does not show "approver permission"

  # H12 — Happy path: asked from the call's page, the capital call lookups are there from the start
  Scenario: Asked from the call page
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And the model will diagnose "Drawdown 3"
    When Meera opens the capital call "Drawdown 3"
    And Meera presses "s"
    And Meera asks the Support Assistant "What's left?"
    Then the model was offered "diagnose_capital_call, explain_remittance_amount, why_no_remittance, why_no_units"
    And the call is "in_progress", waiting on "Generate notices"

  # H13 — Happy path: "why didn't Ravi get it?" after the diagnosis goes to the notices guide's own lookup
  Scenario: Hands over to the notices guide
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And every notice is sent except those of "GA-1, GA-5"
    And the call's journey is evaluated
    And both review tasks are marked reviewed
    And the call was approved
    And the model will load the guide "notices_not_sent"
    And the model will ask why "GA-1"'s call notice in "Drawdown 3" was not sent
    And the model will answer "Ravi Shah's call notice has not been sent yet: nothing is blocking it."
    When Meera asks the Support Assistant "Why didn't Ravi get the Drawdown 3 notice?"
    Then the Support Assistant answers "nothing is blocking it"
    And the lookup "explain_notice_status" returned "not_sent_because"
    And the lookup "explain_notice_status" returned "Ravi Shah"

  # E45 — Edge case: asked from the fund's page, loading the capital calls guide opens its lookups
  Scenario: Asked from the fund page
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And the model will load the guide "capital_calls"
    And the model will diagnose "Drawdown 3"
    When Meera opens the fund "Golden Angels Fund I"
    And Meera presses "s"
    And Meera asks the Support Assistant "What's left on Drawdown 3?"
    Then the lookup "load_skill" returned "Capital calls — from planning to units"
    And the call is "in_progress", waiting on "Generate notices"

  # E46 — Edge case: "which payments aren't verified?" goes to the payments guide's list, which returns the three
  Scenario: Hands over to the payments guide
    Given the capital call "Drawdown 3" of "pct=10;closes=First Close" was made
    And "GA-7, GA-8, GA-9" paid in full and the payment is not verified
    And the model will load the guide "payments_and_collected"
    And the model will list the payments not verified in "Drawdown 3"
    When Meera asks the Support Assistant "Which payments on Drawdown 3 aren't verified?"
    Then the lookup "list_capital_remittances" returned "Arun Mehta"
    And the lookup "list_capital_remittances" returned "Bina Shah"
    And the lookup "list_capital_remittances" returned "Dev Menon"
    And the lookup "list_capital_remittances" did not return "Ravi Shah"
