# add-jarvis-outbox — Phase 4: re-check, the send job and what an investor receives (design card ⑦).
# Business rules: openspec/changes/add-jarvis-outbox/business-rules.md § 4. The confirmation itself is agent_outbox_approval.feature;
# here a draft is approved through the service layer (standing in for a passkey) and the job's behaviour is the subject. No email leaves the
# machine (ActionMailer test deliveries); WhatsApp is forced off in test, so E273 checks that no notification parameter holds the note (the popup says so too, E242).
@outbox @ai @rack_test
Feature: Re-checking and sending approved drafts

  Background:
    Given Demo Capital has the outbox on
    And "Meera Iyer" is a company admin of "Demo Capital"
    And Demo Capital's Call 4 with 7 unpaid remittances
    And Meera drafts capital call reminders for Call 4 with the note "We'd be grateful if you could arrange this week."

  Scenario: H216 The email carries the note above the reminder and the remittance is marked notified
    When Meera approves "Arora Holdings" through the service
    Then 2 emails went to the contacts of "Arora Holdings" with the note "We'd be grateful if you could arrange this week."
    And the draft of "Arora Holdings" is sent
    And the remittance of "Arora Holdings" is marked notified

  Scenario: H217 The draft page shows who drafted, approved and sent it
    When Meera approves "Arora Holdings" through the service
    And "Meera Iyer" is signed in to the outbox
    And Meera opens the draft of "Arora Holdings"
    Then the outbox page shows "Drafted by Jarvis for Meera Iyer"
    And the outbox page shows "Approved by Meera Iyer with passkey"
    And the outbox page shows "Sent"

  Scenario: E263 A figure that changed after review is not sent and is refreshed
    Given Meera has proposed approving "Anil Kulkarni, Arora Holdings, Bhavna Shah, Bluepeak Capital, Mehta & Sons"
    And the remittance of "Arora Holdings" has 3000000 rupees collected
    When Meera confirms the proposal
    Then the outbox confirmation says "4 reminders sent."
    And the outbox confirmation says "1 not sent because it changed after you reviewed it: Arora Holdings (outstanding is now ₹32,00,000.00)"
    And the outbox confirmation says "Review it again in the Outbox."
    And the draft of "Arora Holdings" is pending
    And the draft of "Arora Holdings" quotes an outstanding figure of "3200000.00"

  Scenario: E275 The skipped draft and its reason are written on the approval
    Given Meera has proposed approving "Arora Holdings, Bhavna Shah"
    And the remittance of "Arora Holdings" has 3000000 rupees collected
    When Meera confirms the proposal
    Then the approval result names "Arora Holdings" as skipped because "changed"

  Scenario: E264 Over the day's send allowance nothing changes
    Given 197 outbox sends were approved today by Demo Capital
    And Meera has proposed approving "Anil Kulkarni, Arora Holdings, Bhavna Shah, Bluepeak Capital, Mehta & Sons"
    When Meera confirms the proposal
    Then the outbox confirmation says "Your firm can send 3 more outbox messages today. Select 3 or fewer."
    And the outbox approval is refused
    And the drafts of "Anil Kulkarni, Arora Holdings, Bhavna Shah, Bluepeak Capital, Mehta & Sons" are pending

  Scenario: E265 Exactly at the allowance is allowed
    Given 195 outbox sends were approved today by Demo Capital
    When Meera approves "Anil Kulkarni, Arora Holdings, Bhavna Shah, Bluepeak Capital, Mehta & Sons" through the service
    Then the drafts of "Anil Kulkarni, Arora Holdings, Bhavna Shah, Bluepeak Capital, Mehta & Sons" are sent

  Scenario: E266 Paid in full between the proposal and the confirmation
    Given Meera has proposed approving "Nair Family Trust, Anil Kulkarni"
    And the remittance of "Nair Family Trust" is paid in full
    When Meera confirms the proposal
    Then the outbox confirmation says "1 reminder sent."
    And the outbox confirmation says "Nair Family Trust not sent: paid in full."
    And the draft of "Nair Family Trust" is withdrawn

  Scenario: E267 A note edited by someone else after the proposal
    Given Meera has proposed approving "Mehta & Sons, Anil Kulkarni"
    And the note of "Mehta & Sons" is edited to "Please call us"
    When Meera confirms the proposal
    Then the approval result names "Mehta & Sons" as skipped because "changed"
    And the draft of "Anil Kulkarni" is sent

  Scenario: E268 A changed reminder template skips all of them
    Given Meera has proposed approving "Anil Kulkarni, Arora Holdings"
    And the reminder template of Call 4 is saved again
    When Meera confirms the proposal
    Then the approval result names "Arora Holdings" as skipped because "changed"
    And the approval result names "Anil Kulkarni" as skipped because "changed"

  Scenario: E269 A new contact skips that investor
    Given Meera has proposed approving "Arora Holdings, Anil Kulkarni"
    And "Arora Holdings" gains a third contact
    When Meera confirms the proposal
    Then the approval result names "Arora Holdings" as skipped because "changed"
    And the draft of "Anil Kulkarni" is sent

  Scenario: E270 A change between the confirmation and the job
    Given the send job is held back
    And Meera approves "Arora Holdings" through the service
    And the remittance of "Arora Holdings" has 3000000 rupees collected
    When the send job runs for "Arora Holdings"
    Then the draft of "Arora Holdings" is pending
    And no email was sent

  Scenario: E271 A job run again after sending does nothing
    When Meera approves "Arora Holdings" through the service
    And the send job runs for "Arora Holdings"
    Then 2 reminder emails were sent in total

  Scenario: E272 An interrupted send is never retried
    Given the send job is held back
    And Meera approves "Arora Holdings" through the service
    And the draft of "Arora Holdings" was left sending
    When the send job runs for "Arora Holdings"
    Then the draft of "Arora Holdings" is failed with "May have been sent; check the remittance's notifications before drafting again."
    And Meera was told "Reminder to Arora Holdings could not be queued."
    And no email was sent

  # E273 — WhatsApp is forced off in the test environment, so the delivery method itself cannot run here. What is checkable, and is the
  # rule: the note travels only as the email's own parameter, so no notification parameter (what a WhatsApp message is built from) holds it
  Scenario: E273 The note goes in the email and in no WhatsApp text
    Given Bhavna Shah's contact has WhatsApp
    When Meera approves "Bhavna Shah" through the service
    Then 1 emails went to the contacts of "Bhavna Shah" with the note "We'd be grateful if you could arrange this week."
    And no notification parameter holds the note "We'd be grateful if you could arrange this week."

  Scenario: E274 A KYC reminder carries the note
    Given Rohan Desai, Leela Menon and Farhan Ali have pending KYCs
    And Meera drafts KYC reminders for the pending KYCs with the note "Thank you for your help."
    When Meera approves "Rohan Desai" through the service
    Then 1 emails went to the contacts of "Rohan Desai" with the note "Thank you for your help."
    And the KYC of "Rohan Desai" is marked as reminded

  Scenario: X223 A sender that raises fails the draft without retrying
    Given the sender raises
    When Meera approves "Arora Holdings" through the service
    Then the draft of "Arora Holdings" is failed with "The email could not be queued."
    And Meera was told "Reminder to Arora Holdings could not be queued."
    And the developers were told about the outbox failure

  Scenario: X224 An approver who lost permission before the job runs
    Given the send job is held back
    And Meera approves "Arora Holdings" through the service
    And Meera is no longer allowed to send reminders
    When the send job runs for "Arora Holdings"
    Then the draft of "Arora Holdings" is failed with "The approver is no longer allowed to send this."
    And no email was sent

  # N+1 guard for task 4.10: the cost of a confirmation does not grow with the number of drafts
  Scenario: E283 Confirming fifty drafts costs three queries a draft and a constant of 40
    Given 50 unpaid remittances and 0 pending KYCs are drafted
    And the send job is held back
    And Meera has proposed approving the 50 drafts of the upkeep call
    When Meera confirms the proposal and its queries are counted
    Then the confirmation ran at most 3 queries per draft plus 40
