# add-jarvis-outbox — Phase 1: drafting investor reminders into the Outbox (card ②). Nothing here is sent: a draft is a row.
# Worked examples: openspec/changes/add-jarvis-outbox/business-rules.md § 1 (H201–H206, E201–E222, X201–X207).
# No model is called, no email is sent (ActionMailer :test delivery).
@outbox @ai @rack_test
Feature: Drafting investor reminders into the Outbox

  Background:
    Given Demo Capital has the outbox on
    And "Meera Iyer" is a company admin of "Demo Capital"
    And Demo Capital's Call 4 with 7 unpaid remittances

  # H201 — Seven capital call reminders
  Scenario: Seven capital call reminders
    When Meera drafts capital call reminders for Call 4
    Then 7 drafts are pending in one batch
    And every draft is for an outstanding amount, a due date and recipients
    And no email was sent

  # H202 — Paid remittances skipped, and not reported as skipped
  Scenario: Paid remittances are not reminder candidates
    Given Call 4 also has 2 paid remittances
    When Meera drafts capital call reminders for Call 4
    Then the draft result says drafted 7 skipped 0
    And "Saffron Partners" was not reported as skipped
    And "Kestrel Family Office" was not reported as skipped

  # H203 — KYC reminders
  Scenario: KYC reminders
    Given Rohan Desai, Leela Menon and Farhan Ali have pending KYCs
    When Meera drafts KYC reminders for the pending KYCs
    Then the draft result says drafted 3 skipped 0
    And 3 outbox drafts exist

  # H204 — Note accepted
  Scenario: A note is stored with its author
    When Meera drafts capital call reminders for Call 4 with the note "We'd be grateful if you could arrange this week."
    Then the draft of "Arora Holdings" has the note "We'd be grateful if you could arrange this week." written by the agent

  # H205 — Fingerprint stored
  Scenario: The fingerprint is stored with the figures as text
    When Meera drafts capital call reminders for Call 4
    Then the draft of "Arora Holdings" has an outstanding figure "6200000.00"
    And the stored fingerprint of "Arora Holdings" equals the recomputed one

  # H206 — Draft is audited
  Scenario: Every draft is audited with its requester
    When Meera drafts capital call reminders for Call 4
    Then there are 7 create audits for the drafts by "Meera Iyer"

  # E201 — Notice never sent
  Scenario: A call whose notice was never sent
    Given Demo Capital's Call 5 with notices not sent
    When Meera drafts capital call reminders for Call 5
    Then the draft result says drafted 0 skipped 1
    And "Anil Kulkarni" was skipped with "The call notice has not been sent yet — send it from the capital call first."

  # E202 — Already drafted
  Scenario: A second request finds every record already drafted
    Given Meera drafts capital call reminders for Call 4
    When Meera drafts capital call reminders for Call 4
    Then the draft result says drafted 0 skipped 7
    And "Arora Holdings" was skipped with "already has a reminder waiting in the outbox"
    And 7 outbox drafts exist

  # E203 — Closed draft frees the slot
  Scenario: A discarded draft frees its slot
    Given Meera drafts capital call reminders for Call 4
    And the discarded draft of "Arora Holdings"
    When Meera drafts capital call reminders for Call 4
    Then the draft result says drafted 1 skipped 6

  # E204 — Not permitted (the app's permission is per fund, so a read-only user is refused for every remittance of that fund)
  Scenario: A user who may not send for the fund
    Given Meera is an employee with read access to Demo Fund II only
    When Meera drafts capital call reminders for Call 4
    Then the draft result says drafted 0 skipped 7
    And "Arora Holdings" was skipped with "not permitted"

  # E205 — Blocked: call not approved
  Scenario: A call that is not approved
    Given the capital call is not approved
    When Meera drafts capital call reminders for Call 4
    Then the draft result says drafted 0 skipped 7
    And "Arora Holdings" was skipped with "the call is not approved"

  # E206 — Blocked: notices switched off
  Scenario: A call set to not send notices
    Given the capital call is set to not send notices
    When Meera drafts capital call reminders for Call 4
    Then "Arora Holdings" was skipped with "the call is set up to not send notifications"

  # E207 — Blocked: notice pending approval
  Scenario: A generated notice still pending approval
    Given the remittance of "Arora Holdings" has the call notice is pending approval
    When Meera drafts capital call reminders for Call 4
    Then the draft result says drafted 6 skipped 1
    And "Arora Holdings" was skipped with "the generated call notice for this remittance is pending approval"

  # E208 — Blocked: no subscribers
  Scenario: An investor with no contacts subscribed
    Given "Iyer Ventures" has no capital call contacts
    When Meera drafts capital call reminders for Call 4
    Then the draft result says drafted 6 skipped 1
    And "Iyer Ventures" was skipped with "no investor contacts are subscribed to Capital Call notifications"

  # E209 — Blocked: skip doc gen
  Scenario: A commitment that skips doc generation
    Given the commitment of "Mehta & Sons" skips doc generation
    When Meera drafts capital call reminders for Call 4
    Then the draft result says drafted 6 skipped 1
    And "Mehta & Sons" was skipped with "Skip Doc Gen"

  # E210 — Blocked: attachment too large
  Scenario: A notice over the attachment limit
    Given the notice of "Bhavna Shah" is 30 MB
    When Meera drafts capital call reminders for Call 4
    Then the draft result says drafted 6 skipped 1
    And "Bhavna Shah" was skipped with "over the 7 MB limit"

  # E211 — Batched = single-record answer
  Scenario: The batched answer matches the single-record answer
    Given the capital call is set to not send notices
    And "Iyer Ventures" has no capital call contacts
    And the commitment of "Mehta & Sons" skips doc generation
    Then the batched answer for Call 4 equals the single-record answer for each remittance

  # E212 — Exactly 50
  Scenario: Fifty remittances are drafted
    Given Demo Capital has 50 unpaid remittances on a call
    When Meera drafts capital call reminders for Call 4
    Then the draft result says drafted 50 skipped 0

  # E213 — 51
  Scenario: Fifty-one remittances are refused whole
    Given Demo Capital has 51 unpaid remittances on a call
    When Meera drafts capital call reminders for Call 4
    Then the draft result refuses with "That's more than 50 reminders. Draft them in smaller groups."

  # E214 — Draft allowance reached
  Scenario: The firm's daily draft allowance is used up
    Given 200 outbox drafts were made today by Demo Capital
    When Meera drafts capital call reminders for 1 of Call 4's remittances
    Then the draft result refuses with "Your firm has reached today's limit of 200 drafts."

  # E215 — Allowance would be passed
  Scenario: A request that would pass the allowance is refused whole
    Given 196 outbox drafts were made today by Demo Capital
    When Meera drafts capital call reminders for Call 4
    Then the draft result refuses with "Your firm can draft 4 more today."

  # E216 — Allowance resets at midnight
  Scenario: The allowance starts again at midnight
    Given 200 outbox drafts were made yesterday by Demo Capital
    When the clock is set to "2026-12-18 00:01"
    And Meera drafts capital call reminders for Call 4
    Then the draft result says drafted 7 skipped 0

  # E217 — Note exactly 600
  Scenario: A note of exactly 600 characters is accepted
    Given the note is 600 characters long
    When Meera drafts capital call reminders for Call 4 with that note
    Then the draft result says drafted 7 skipped 0

  # E218 — Small numbers and dates are fine
  Scenario: A note with "1st week" and "Dec 6" is accepted
    When Meera drafts capital call reminders for Call 4 with the note "Please pay by the 1st week, Dec 6 if you can."
    Then the draft result says drafted 7 skipped 0

  # E219 — An amount in the note
  Scenario: A note with an amount is refused
    When Meera drafts capital call reminders for Call 4 with the note "Please send ₹62 lakh today"
    Then the draft result refuses with "Notes cannot contain links, contact details, bank details or amounts."

  # E220 — Other ways of writing an amount
  Scenario Outline: Amounts written in words or codes are refused
    When Meera drafts capital call reminders for Call 4 with the note "<note>"
    Then the draft result refuses with "Notes cannot contain links, contact details, bank details or amounts."

    Examples:
      | note                    |
      | Please send INR 5,000   |
      | A balance of 1.2 crore  |
      | The sum is USD 900 now  |

  # E221 — KYC already submitted
  Scenario: A KYC that was already submitted is skipped
    Given Rohan Desai, Leela Menon and Farhan Ali have pending KYCs
    And Leela Menon has already submitted her KYC
    When Meera drafts KYC reminders for the pending KYCs
    Then the draft result says drafted 2 skipped 1
    And "Leela Menon" was skipped with "already submitted"

  # E222 — Verified KYC
  Scenario: A verified KYC is refused
    Given Rohan Desai, Leela Menon and Farhan Ali have pending KYCs
    And Vikram Rao has a verified KYC
    When Meera drafts KYC reminders for Vikram Rao
    Then the draft result says drafted 0 skipped 1
    And "Vikram Rao" was skipped with "already verified"

  # X201 — Note of 601 characters
  Scenario: A note of 601 characters is refused
    Given the note is 601 characters long
    When Meera drafts capital call reminders for Call 4 with that note
    Then the draft result refuses with "Note is too long (maximum is 600 characters)"

  # X202 — Note with a link
  Scenario: A note with a link is refused
    When Meera drafts capital call reminders for Call 4 with the note "pay at https://pay.example.com"
    Then the draft result refuses with "Notes cannot contain links, contact details, bank details or amounts."

  # X203 — Note with an account number or IFSC
  Scenario: A note with bank details is refused
    When Meera drafts capital call reminders for Call 4 with the note "a/c 50100234567890 IFSC HDFC0001234"
    Then the draft result refuses with "Notes cannot contain links, contact details, bank details or amounts."

  # X204 — Note with an email address or phone number
  Scenario: A note with contact details is refused
    When Meera drafts capital call reminders for Call 4 with the note "write to cfo@x.example or +91 98200 12345"
    Then the draft result refuses with "Notes cannot contain links, contact details, bank details or amounts."

  # X205 — Unknown kind
  Scenario: A kind of message that does not exist
    When Meera drafts a "distribution_notice" message for Call 4
    Then the draft result refuses with "That kind of message can't be drafted."

  # X206 — Outbox off
  Scenario: The firm has the outbox switched off
    Given the outbox is off for "Demo Capital"
    When Meera drafts capital call reminders for Call 4
    Then the draft result refuses with "The outbox is not available for your firm."

  # X207 — An agent calls a sender directly
  Scenario: The build refuses agent code that sends directly
    Given a fixture agent file that sends directly
    When the direct-send cop is run over the AI folder
    Then the cop reports the fixture and not AgentOutboxKinds

  # Task 1.8 — the demo seed tops Demo Capital up once, however often it runs
  Scenario: The outbox demo seed is idempotent
    When the outbox demo seed is run twice
    Then Demo Capital has one Call 4 and the outbox switched on
