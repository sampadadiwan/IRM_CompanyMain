@integrations
Feature: Business events reach subscribed connections
  A committed business change (call approved, investor paid in full, distribution approved) sends one
  delivery to each subscribed, healthy connection of the firm. Slack's webhook is stubbed.
  Worked examples: openspec/changes/integration-connections/business-rules.md § 4

  Background:
    Given Im logged in as a user "first_name=Raj" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And Alpha has the fund "Alpha Growth Fund I" with call "Q3 2026 Drawdown" of 250000000 INR due on "2026-12-15"
    And the call has 20 remittances, 13 of them paid, and Rhea Family Trust's 12500000 is pending
    And Slack accepts webhook messages

  # H10 — Happy path: one delivery per subscribed connection
  @integration_stubs @rack_test
  Scenario: H10 Call approved reaches every subscribed connection
    Given my entity has Slack connections "#fund-ops" and "#deals" subscribed to "capital_call.approved"
    When Raj approves the call
    Then "Slack · #fund-ops" has 1 "Capital call approved" entry "Delivered"
    And "Slack · #deals" has 1 "Capital call approved" entry "Delivered"

  # H11 — Happy path: a remittance becoming Paid
  @integration_stubs @rack_test
  Scenario: H11 Remittance becomes Paid
    Given my entity has a Slack connection to "#fund-ops" subscribed to "capital_remittance.paid"
    When Rhea's remittance becomes Paid
    Then "Slack · #fund-ops" has 1 "Investor payment received in full" entry "Delivered"

  # H12 — Happy path: distribution approved
  @integration_stubs @rack_test
  Scenario: H12 Distribution approved
    Given my entity has a Slack connection to "#fund-ops" subscribed to "capital_distribution.approved"
    And the fund has a distribution "Q3 2026 Income" of 42000000
    When Raj approves the distribution
    Then "Slack · #fund-ops" has 1 "Distribution approved" entry "Delivered"

  # H13 — Happy path: the Events tab
  @integration_stubs @rack_test
  Scenario: H13 Events tab
    Given my entity has a Slack connection to "#fund-ops"
    When I open the Events tab of "Slack · #fund-ops"
    Then I see 3 events, all off
    When I switch on the events "capital_call.approved, capital_remittance.paid" and save
    Then I should see "Events saved"
    And "Slack · #fund-ops" is subscribed to "capital_call.approved, capital_remittance.paid"

  # E12 — Edge case: firms with Integrations off get nothing
  @integration_stubs @rack_test
  Scenario: E12 Feature off
    Given my entity has a Slack connection to "#fund-ops" subscribed to "capital_call.approved"
    And the entity has integrations switched off
    When Raj approves the call
    And the integrations sweep runs
    Then "Slack · #fund-ops" has no activity
    And no message was posted to Slack

  # E22 — Edge case: editing an approved call sends nothing new
  @integration_stubs @rack_test
  Scenario: E22 Approved call edited
    Given my entity has a Slack connection to "#fund-ops" subscribed to "capital_call.approved"
    When Raj approves the call
    And Raj edits the call's notes
    Then "Slack · #fund-ops" has 1 "Capital call approved" entry "Delivered"

  # E23 — Edge case: a rolled-back approval sends nothing
  @integration_stubs @rack_test
  Scenario: E23 Change rolled back
    Given my entity has a Slack connection to "#fund-ops" subscribed to "capital_call.approved"
    When Raj approves the call in a transaction that rolls back
    Then "Slack · #fund-ops" has no activity

  # E24 — Edge case: Paid, reversed, Paid again → two deliveries
  @integration_stubs @rack_test
  Scenario: E24 Paid, reversed, Paid again
    Given my entity has a Slack connection to "#fund-ops" subscribed to "capital_remittance.paid"
    When Rhea's remittance becomes Paid
    And Rhea's payment is reversed
    And Rhea's remittance becomes Paid
    Then "Slack · #fund-ops" has 2 "Investor payment received in full" entries "Delivered"

  # E25 — Edge case: two saves in one transaction → one delivery
  @integration_stubs @rack_test
  Scenario: E25 Two saves in one transaction
    Given my entity has a Slack connection to "#fund-ops" subscribed to "capital_call.approved"
    When Raj approves the call and edits it in one transaction
    Then "Slack · #fund-ops" has 1 "Capital call approved" entry "Delivered"

  # E26 — Edge case: no subscribers, nothing written
  @integration_stubs @rack_test
  Scenario: E26 No subscribers
    Given my entity has a Slack connection to "#fund-ops" subscribed to "capital_call.approved"
    And the fund has a distribution "Q3 2026 Income" of 42000000
    When Raj approves the distribution
    Then "Slack · #fund-ops" has no activity

  # E27 — Edge case: paused → one Skipped "Paused" entry, no request
  @integration_stubs @rack_test
  Scenario: E27 Paused connection
    Given my entity has a Slack connection to "#fund-ops" subscribed to "capital_call.approved"
    And that connection is "paused"
    When Raj approves the call
    Then "Slack · #fund-ops" has 1 "Capital call approved" entry "Skipped" with detail "Paused"
    And no message was posted to Slack

  # E28 — Edge case: Needs reconnecting or Disconnected → nothing
  @integration_stubs @rack_test
  Scenario: E28 Unhealthy connections
    Given my entity has Slack connections "#fund-ops" and "#deals" subscribed to "capital_call.approved"
    And "Slack · #fund-ops" is "needs_reconnect" and "Slack · #deals" is "disconnected"
    When Raj approves the call
    Then "Slack · #fund-ops" has no activity
    And "Slack · #deals" has no activity

  # E29 — Edge case: an unknown event in the form is dropped
  @integration_stubs @rack_test
  Scenario: E29 Unknown event submitted
    Given my entity has a Slack connection to "#fund-ops"
    When I save the events "fund.deleted, capital_call.approved" for "Slack · #fund-ops"
    Then "Slack · #fund-ops" is subscribed to "capital_call.approved"

  # E30 — Edge case: the payload and default message carry no investor data
  @integration_stubs @rack_test
  Scenario: E30 Payload has no investor data
    Given my entity has a Slack connection to "#fund-ops" subscribed to "capital_remittance.paid"
    When Rhea's remittance becomes Paid
    Then the stored payload and the Slack message mention "Q3 2026 Drawdown", "Alpha Growth Fund I" and "14 of 20"
    And neither mentions "Rhea Family Trust" nor "1,25,00,000"

  # slack-firm-owned-app X14 — Error case: an entry whose event belongs to another firm is never sent
  @integration_stubs @rack_test
  Scenario: slack-firm-owned-app X14 Mismatched firm
    Given Beta Partners has a Slack connection to "#beta-ops"
    And a "capital_call.approved" delivery carrying "Alpha Capital"'s event is Queued for that connection
    And developer alerts are captured
    When the delivery runs
    Then "Slack · #beta-ops" has 1 "Capital call approved" entry "Failed" with detail "Not sent: this event belongs to another firm"
    And no message was posted to Slack
    And a developer alert names the firm mismatch
    And "Slack · #beta-ops" is still "connected"

  # X12 — Error case: the queue is down at approval; the sweep delivers later
  @integration_stubs @rack_test
  Scenario: X12 Queue unavailable at approval
    Given my entity has a Slack connection to "#fund-ops" subscribed to "capital_call.approved"
    And the job queue is unavailable
    When Raj approves the call
    Then the call is approved
    And "Slack · #fund-ops" has 1 "Capital call approved" entry "Queued"
    When the job queue is back and the sweep runs 11 minutes later
    Then "Slack · #fund-ops" has 1 "Capital call approved" entry "Delivered"
