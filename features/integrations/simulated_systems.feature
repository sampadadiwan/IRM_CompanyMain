@integrations
Feature: Simulated systems — mock vendor APIs, simulated sign-in, mock caller
  CapHive's own code and endpoints are always real; only the vendor's API is mocked. A simulated
  Slack connection runs CapHive's real Slack client against an in-process mock of Slack's API, signs
  in through a copy of Slack's permission page, and logs every request. WebMock blocks every outbound
  request, so anything that tried the network would fail.
  Worked examples: openspec/changes/integration-simulated-systems/business-rules.md § 1

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on

  # H1 — Happy path: simulated sign-in through the copy of Slack's permission page creates the connection
  @integration_stubs @rack_test
  Scenario: H1 Simulated sign-in creates the connection
    When I start a simulated Slack connection
    Then I see the simulated Slack permission page without a password field
    When I allow it for channel "#simulated"
    Then the connection "Slack · #simulated (simulated)" is "connected"
    And the simulated system of "Slack · #simulated (simulated)" holds the channel "#simulated" and no messages
    And the Slack mock answered the sign-in with Slack's response shape
    And no request left CapHive

  # H2 — Happy path: Send test message runs the real Slack client against the mock
  @integration_stubs @rack_test
  Scenario: H2 Test message through the mock
    Given my entity has a simulated Slack connection
    When I send a test message on it
    Then I should see "Test message sent"
    And its simulated channel holds the welcome message for "Alpha Capital", saying to switch on saving for "Slack · #simulated (simulated)"
    And its Activity has a delivered test message
    And no request left CapHive

  # H4 — Happy path: the call is logged with the webhook's secret masked
  @integration_stubs @rack_test
  Scenario: H4 API call logged and masked
    Given my entity has a simulated Slack connection
    When I send a test message on it
    Then its newest API call is a POST to its webhook with the secret masked, status 200 and body "ok"

  # H8 — Happy path: the mock caller signs exactly like Slack (Slack's documented example)
  @integration_stubs @rack_test
  Scenario: H8 Mock caller signs like Slack
    Then the Slack mock caller reproduces Slack's documented example signature

  # E6 — Edge case: two simulated connections never share records
  @integration_stubs @rack_test
  Scenario: E6 Records separate per connection
    Given my entity has 2 simulated Slack connections
    When I send a test message on the first one
    Then only the first one's simulated channel holds a message

  # E7 — Edge case: removing a simulated connection keeps its records
  @integration_stubs @rack_test
  Scenario: E7 Kept after disconnect
    Given my entity has a simulated Slack connection
    When I send a test message on it
    And I send a test message on it
    And the simulated connection is removed
    Then its simulated channel still holds 2 messages

  # E8 — Edge case: a real connection never touches the mock
  @integration_stubs @rack_test
  Scenario: E8 A real connection never uses the mock
    Given my entity has a Slack connection to "#fund-ops"
    And Slack accepts messages on that connection's webhook
    When I send a test message on it
    Then the real Slack webhook received the test message
    And nothing was simulated or logged for it

  # E9 — Edge case: Cancel on the simulated permission page, as on Slack's
  @integration_stubs @rack_test
  Scenario: E9 Cancel on the simulated page
    When I start a simulated Slack connection
    And I cancel on the simulated permission page
    Then I should see "Connection cancelled. Nothing was saved."
    And my entity has 0 Slack connections

  # E13 — Edge case: records get Slack-format ids
  @integration_stubs @rack_test
  Scenario: E13 Vendor-format ids
    Given my entity has a simulated Slack connection
    When I send a test message on it
    Then its message id looks like a Slack timestamp and its channel id like a Slack channel id

  # E15 — Edge case: a simulated sign-in code works once
  @integration_stubs @rack_test
  Scenario: E15 Code used twice
    When a simulated Slack sign-in code is exchanged twice
    Then the first exchange succeeds and the second is refused with "invalid_code"

  # X1 — Error case: nothing leaves CapHive, and an unknown host is refused, not fetched
  @integration_stubs @rack_test
  Scenario: X1 No request leaves CapHive
    Given my entity has a simulated Slack connection
    When its client is asked to fetch "https://example.com/anything"
    Then the simulated request is refused with "No slack mock for example.com"
    And no request left CapHive

  # X2 — Error case: Slack's no_text for an empty message
  @integration_stubs @rack_test
  Scenario: X2 Empty message
    Given my entity has a simulated Slack connection
    When its Slack client posts an empty message to its webhook
    Then the client reports Slack rejected it with "no_text"

  # X3 — Error case: an old token after disconnect is invalid_auth
  @integration_stubs @rack_test
  Scenario: X3 Revoked token
    Given my entity has a simulated Slack connection
    And the simulated connection is removed
    When its old token is used to revoke again
    Then the Slack mock answers "invalid_auth"

  # X4 — Error case: a Slack method the mock doesn't implement
  @integration_stubs @rack_test
  Scenario: X4 Unknown method
    Given my entity has a simulated Slack connection
    When its client calls Slack method "chat.scheduleMessage"
    Then the Slack mock answers status 404 with "unknown_method"

  # X12 — Error case: the mock caller only ever reaches CapHive
  @integration_stubs @rack_test
  Scenario: X12 Mock caller only reaches CapHive
    Given my entity has a simulated Slack connection
    When the Slack mock caller is asked to deliver to "https://example.com/hook"
    Then it refuses with "The mock caller only delivers to CapHive"
    And no request left CapHive
