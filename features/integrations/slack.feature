@integrations
Feature: Slack messages for business events
  What Slack receives for each event: literal names, the firm's link, plain counts by default and
  investor names only when an admin switched them on for that channel. Slack's webhook is stubbed.
  Worked examples: openspec/changes/integration-connections/business-rules.md § 5

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And Alpha has the fund "Alpha Growth Fund I" with call "Q3 2026 Drawdown" of 250000000 INR due on "2026-12-15"
    And the call has 20 remittances, 13 of them paid, and Rhea Family Trust's 12500000 is pending
    And my entity has a Slack connection to "#fund-ops" subscribed to "capital_call.approved, capital_remittance.paid, capital_distribution.approved"
    And Slack accepts webhook messages

  # H14 — Happy path: the call approved message
  @integration_stubs @rack_test
  Scenario: H14 Call approved message
    When Raj approves the call
    Then Slack received the text "Capital call Q3 2026 Drawdown approved for Alpha Growth Fund I: INR 25,00,00,000 due on Dec 15, 2026."
    And the message has "Q3 2026 Drawdown" and "Alpha Growth Fund I" in bold
    And the message links "Open in CapHive" to the call

  # H15 — Happy path: the paid count
  @integration_stubs @rack_test
  Scenario: H15 Paid count message
    When Rhea's remittance becomes Paid
    Then Slack received a text ending "14 of 20 investors paid."

  # H16 — Happy path: the distribution message
  @integration_stubs @rack_test
  Scenario: H16 Distribution message
    Given the fund has a distribution "Q3 2026 Income" of 42000000
    When Raj approves the distribution
    Then Slack received the text "Distribution Q3 2026 Income approved for Alpha Growth Fund I: INR 4,20,00,000."

  # H17 — Happy path: Send test message on a real connection
  @integration_stubs @rack_test
  Scenario: H17 Test message
    When I open the connection "Slack · #fund-ops"
    And I click "Send test message"
    Then I should see "Test message sent"
    And Slack received the text "CapHive is connected to this channel."
    And "Slack · #fund-ops" has 1 "Test message" entry "Delivered"

  # H18 — Happy path: with investor details on, the payment message names the investor
  @integration_stubs @rack_test
  Scenario: H18 Payment message with investor details
    Given investor details are on for "Slack · #fund-ops"
    When Rhea's remittance becomes Paid
    Then Slack received the text "Rhea Family Trust paid INR 1,25,00,000 in full on Q3 2026 Drawdown (Alpha Growth Fund I): 14 of 20 investors paid."
    And the message has "Rhea Family Trust" and "Q3 2026 Drawdown" in bold
    And the stored payload does not mention "Rhea Family Trust"

  # E31 — Edge case: formatting characters are literal
  @integration_stubs @rack_test
  Scenario: E31 Names with formatting characters
    Given the fund is renamed "<b>Alpha</b> & *Co*"
    When Raj approves the call
    Then the message has the literal text element "<b>Alpha</b> & *Co*"
    And Slack received a fallback text containing "&lt;b&gt;Alpha&lt;/b&gt; &amp; *Co*"

  # E32 — Edge case: rate limited once, then accepted
  @integration_stubs @rack_test
  Scenario: E32 Rate limited then accepted
    Given Slack answers the webhook with 429 Retry-After 1 once, then 200
    When Raj approves the call
    Then "Slack · #fund-ops" has 1 "Capital call approved" entry "Delivered" after 2 attempts
    And Slack accepted the message once

  # E33 — Edge case: no test message on a paused connection
  @integration_stubs @rack_test
  Scenario: E33 Test message on a paused connection
    Given that connection is "paused"
    When I open the connection "Slack · #fund-ops"
    Then I should not see "Send test message"
    When I post a test message for "Slack · #fund-ops" directly
    Then no message was posted to Slack

  # E36 — Edge case: switching on is confirmed and recorded
  @integration_stubs @rack_test
  Scenario: E36 Switching on is confirmed and recorded
    When I open the connection "Slack · #fund-ops"
    Then the investor details confirmation reads "Everyone in #fund-ops will see investor names and amounts, including guests and shared-channel members. Messages stay in Slack after you disconnect. Include them?"
    When I confirm including investor details
    Then I should see "Investor names and amounts will be included in #fund-ops"
    And the Events tab shows investor details "On, switched on by Meera Shah"
    And a security event "integration.investor_details_on" is recorded

  # E37 — Edge case: switching off restores the default message
  @integration_stubs @rack_test
  Scenario: E37 Switching off
    Given investor details are on for "Slack · #fund-ops"
    When I switch investor details off
    Then I should see "Investor names and amounts will no longer be included in #fund-ops"
    And a security event "integration.investor_details_off" is recorded
    When Rhea's remittance becomes Paid
    Then Slack received a text not mentioning "Rhea Family Trust"

  # E38 — Edge case: the call message is unchanged with details on
  @integration_stubs @rack_test
  Scenario: E38 Call approved unchanged with details on
    Given investor details are on for "Slack · #fund-ops"
    When Raj approves the call
    Then Slack received the text "Capital call Q3 2026 Drawdown approved for Alpha Growth Fund I: INR 25,00,00,000 due on Dec 15, 2026."

  # X14 — Error case: channel archived → refused, Needs reconnecting, one alert
  @integration_stubs @rack_test
  Scenario: X14 Channel archived
    Given Slack answers the webhook with 410 "channel_is_archived"
    When Raj approves the call
    Then "Slack · #fund-ops" has 1 "Capital call approved" entry "Failed" with detail "Slack refused CapHive's access"
    And the connection "Slack · #fund-ops" is "needs_reconnect"
    And "Meera" gets 1 "needs_reconnect" alert

  # X15 — Error case: the test message is refused
  @integration_stubs @rack_test
  Scenario: X15 Test refused
    Given Slack answers the webhook with 404 "no_service"
    When I open the connection "Slack · #fund-ops"
    And I click "Send test message"
    Then I should see "Slack refused the message: CapHive's access was removed. Reconnect to fix this."
    And the connection "Slack · #fund-ops" is "needs_reconnect"

  # X16 — Error case: Slack down on every attempt
  @integration_stubs @rack_test
  Scenario: X16 Slack down
    Given Slack answers the webhook with 503 every time
    When Raj approves the call
    Then "Slack · #fund-ops" has 1 "Capital call approved" entry "Failed" with detail "Slack was unavailable"
    And the connection "Slack · #fund-ops" is "connected" with its first failure time set
