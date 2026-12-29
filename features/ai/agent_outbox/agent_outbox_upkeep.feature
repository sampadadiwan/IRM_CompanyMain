# add-jarvis-outbox — Phase 5: the hourly upkeep (design card ⑧). Business rules: business-rules.md § 4, E276-E281.
# The job is run by hand at a chosen time (travel_to); nothing is sent.
@outbox @ai @rack_test
Feature: Hourly outbox upkeep

  Background:
    Given Demo Capital has the outbox on
    And "Meera Iyer" is a company admin of "Demo Capital"
    And Demo Capital's Call 4 with 7 unpaid remittances

  Scenario: E276 A draft expires after 72 hours
    Given the clock is set to "2026-12-18 09:00"
    And Meera drafts capital call reminders for Call 4
    When the outbox upkeep runs at "2026-12-21 09:07"
    Then the drafts of "Arora Holdings" are expired

  Scenario: E277 A draft just under 72 hours old is still pending
    Given the clock is set to "2026-12-18 09:00"
    And Meera drafts capital call reminders for Call 4
    When the outbox upkeep runs at "2026-12-21 08:59"
    Then the drafts of "Arora Holdings" are pending

  Scenario: E278 A remittance paid in full is withdrawn, and the Other tab says why
    Given Meera drafts capital call reminders for Call 4
    And the remittance of "Nair Family Trust" is paid in full
    When the outbox upkeep runs now
    Then the drafts of "Nair Family Trust" are withdrawn
    And the drafts of "Arora Holdings" are pending
    And "Meera Iyer" is signed in to the outbox
    When Meera opens the "other" tab on the page
    Then the Other tab shows "Withdrawn · Paid in full"

  Scenario: E279 A KYC that was submitted is withdrawn
    Given Rohan Desai, Leela Menon and Farhan Ali have pending KYCs
    And Meera drafts KYC reminders for the pending KYCs
    And Leela Menon has already submitted her KYC
    When the outbox upkeep runs now
    Then the drafts of "Leela Menon" are withdrawn
    And the withdrawal reason of "Leela Menon" is "submitted"
    And the drafts of "Rohan Desai" are pending

  Scenario: E280 An approved draft nobody sent is queued again, once
    Given Meera drafts capital call reminders for Call 4
    And the send job is held back
    And Meera approves "Arora Holdings" through the service
    When the outbox upkeep runs 15 minutes later
    Then the send job was queued once for "Arora Holdings"

  Scenario: E281 The upkeep's queries do not grow with the number of drafts
    Given 10 unpaid remittances and 10 pending KYCs are drafted
    When the upkeep is run and its queries are counted
    And 20 more unpaid remittances and 20 more pending KYCs are drafted
    And the upkeep is run again and its queries are counted
    Then the second run used no more than 2 queries more than the first per 200 rows

  Scenario: Proposals older than five minutes are expired by the job
    Given Meera drafts capital call reminders for Call 4
    And Meera has proposed approving "Arora Holdings"
    When the outbox upkeep runs 6 minutes later
    Then the outbox approval is expired

  Scenario: A firm with the outbox off is left alone
    Given Meera drafts capital call reminders for Call 4
    And the outbox is off for "Demo Capital"
    And the draft of "Arora Holdings" expired 10 minutes ago
    When the outbox upkeep runs now
    Then the drafts of "Arora Holdings" are pending
