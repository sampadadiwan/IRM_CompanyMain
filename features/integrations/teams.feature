@integrations
Feature: Microsoft Teams channels receive CapHive's events
  A company admin adds a Teams channel with the address Teams Workflows gives. Each subscribed event posts
  an Adaptive Card with the same sentence as Slack, names in bold and never formatted, and an Open in
  CapHive button. The address is a secret: only its host is shown. Real addresses are stubbed.
  Worked examples: openspec/changes/teams-alerts/business-rules.md

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And Alpha has the fund "Alpha Growth Fund I" with call "Q3 2026 Drawdown" of 250000000 INR due on "2026-12-15"

  # H1 — Happy path: add a channel from the Integrations page; no secret page, the address is not shown
  @integration_stubs @rack_test
  Scenario: H1 Add a Teams channel
    When I open the Integrations page
    And I click "Add channel" on the "teams" card
    And I add the endpoint "#fund-ops" at "https://prod-00.westeurope.logic.azure.com:443/workflows/abc123/triggers/manual/paths/invoke?api-version=2016-06-01&sp=%2Ftriggers&sv=1.0&sig=S3cr3tSig"
    Then I should see "#fund-ops added. Choose its events, then send a test message."
    And the connection "#fund-ops" is "connected"
    And the page shows the address "prod-00.westeurope.logic.azure.com/…/paths/invoke" and not "S3cr3tSig"
    And a security event "integration.connected" is recorded

  # X1 — Error case: only a Teams Workflows address is accepted
  @integration_stubs @rack_test
  Scenario: X1 Not a Teams address
    When I open the Add Teams channel form
    And I add the endpoint "#fund-ops" at "https://hooks.northwind.example/caphive"
    Then I should see "That isn't a Teams Workflows address."
    And my entity has 0 Teams channels

  # X2 — Error case: the webhook address rules apply too
  @integration_stubs @rack_test
  Scenario: X2 Teams host on a private network
    Given "prod-00.westeurope.logic.azure.com" now resolves to "10.0.0.5"
    When I open the Add Teams channel form
    And I add the endpoint "#fund-ops" at "https://prod-00.westeurope.logic.azure.com/workflows/abc/triggers/manual/paths/invoke?sig=x"
    Then I should see "That address is on a private network"
    And my entity has 0 Teams channels

  # H2 — Happy path: the call approved card
  @integration_stubs @rack_test
  Scenario: H2 Call approved card
    Given my entity has a Teams channel "#fund-ops" subscribed to "capital_call.approved"
    And Teams accepts the channel's messages
    When Raj approves the call
    Then Teams received the card text "Capital call Q3 2026 Drawdown approved for Alpha Growth Fund I: INR 25,00,00,000 due on Dec 15, 2026."
    And the card has "Q3 2026 Drawdown" and "Alpha Growth Fund I" in bold
    And the card's button opens the call in CapHive
    And "#fund-ops" has 1 "Capital call approved" entry "Delivered"

  # H3 — Happy path: Send test message
  @integration_stubs @rack_test
  Scenario: H3 Test message
    Given my entity has a Teams channel "#fund-ops" subscribed to "capital_call.approved"
    And Teams accepts the channel's messages
    When I send a test message on the endpoint
    Then I should see "Test message sent"
    And Teams received the card text "CapHive is connected to this channel."

  # H4 — Happy path: investor details, only when switched on (as Slack D14)
  @integration_stubs @rack_test
  Scenario: H4 Payment card with investor details
    Given the call has 20 remittances, 13 of them paid, and Rhea Family Trust's 12500000 is pending
    And my entity has a Teams channel "#fund-ops" subscribed to "capital_remittance.paid"
    And Teams accepts the channel's messages
    And investor details are on for "#fund-ops"
    When Rhea's remittance becomes Paid
    Then Teams received the card text "Rhea Family Trust paid INR 1,25,00,000 in full on Q3 2026 Drawdown (Alpha Growth Fund I): 14 of 20 investors paid."

  # E1 — Edge case: names are literal text, never markdown or HTML
  @integration_stubs @rack_test
  Scenario: E1 Names with formatting characters
    Given my entity has a Teams channel "#fund-ops" subscribed to "capital_call.approved"
    And Teams accepts the channel's messages
    And the fund is renamed "[Alpha](https://evil.example) <b>*Co*</b>"
    When Raj approves the call
    Then the card has the literal text run "[Alpha](https://evil.example) <b>*Co*</b>"

  # E2 — Edge case: Teams throttling is retried
  @integration_stubs @rack_test
  Scenario: E2 Throttled, then delivered
    Given my entity has a Teams channel "#fund-ops" subscribed to "capital_call.approved"
    And Teams answers 429 with Retry-After 30 once, then 202
    When Raj approves the call
    Then "#fund-ops" has 1 "Capital call approved" entry "Delivered" after 2 attempts

  # X3 — Error case: a deleted or turned-off workflow (404) needs reconnecting, with one alert; Reconnect resumes
  @integration_stubs @rack_test
  Scenario: X3 Workflow gone, then reconnected
    Given my entity has a Teams channel "#fund-ops" subscribed to "capital_call.approved"
    And Teams answers 404
    When Raj approves the call
    Then "#fund-ops" has 1 "Capital call approved" entry "Failed"
    And the connection "#fund-ops" is "needs_reconnect"
    And "Meera" gets 1 "needs_reconnect" alert
    When I reconnect "#fund-ops"
    Then the connection "#fund-ops" is "connected"

  # H5 — Happy path: a simulated channel lists what arrived; nothing leaves CapHive
  @integration_stubs @rack_test
  Scenario: H5 Simulated Teams channel
    Given my entity has a simulated Teams channel
    When I send a test message on the endpoint
    Then I should see "Test message sent"
    And the simulated channel lists the message "CapHive is connected to this channel."
    And no request left CapHive

  # E3 — Edge case: a simulated fault is retried, then delivered
  @integration_stubs @rack_test
  Scenario: E3 Simulated fault
    Given my entity has a simulated Teams channel
    And that connection is subscribed to "capital_call.approved"
    And a fault "unavailable" is set for "next" call
    When Raj approves the call
    Then "Teams · simulated channel (simulated)" has 1 "Capital call approved" entry "Delivered" after 2 attempts
    And the simulated channel lists the message "Capital call **Q3 2026 Drawdown** approved for **Alpha Growth Fund I**: INR 25,00,00,000 due on Dec 15, 2026."
