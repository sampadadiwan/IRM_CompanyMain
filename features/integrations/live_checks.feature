@integrations
Feature: Live connection checks (rake integrations:live:*)
  Developers set up and test REAL connections with these tasks and the guides in
  docs/modules/integrations/live_testing/. They never touch simulated connections, writes to the
  external system are a dry run unless EXECUTE=1, and the report holds no secrets.

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on

  # L1 — readiness names the guide; a form connector needs no app credentials
  @integration_stubs @rack_test
  Scenario: L1 Readiness of a form connector
    When I run the live task "integrations:live:readiness[webhook]"
    Then the live task output includes "docs/modules/integrations/live_testing/webhook.md"
    And the live task output includes "connected by a form"
    And the live task did not abort

  # L2 — an unknown connector is refused with the known ones listed
  @integration_stubs @rack_test
  Scenario: L2 Unknown connector
    When I run the live task "integrations:live:readiness[nope]"
    Then the live task aborted with "Unknown connector \"nope\""

  # L3 — only real connections are listed; a simulated one is refused by probe and exercise
  @integration_stubs @rack_test
  Scenario: L3 Simulated connections are never touched
    Given a real webhook endpoint "Ops receiver" at "https://receiver.example.com/caphive"
    And my entity has 1 simulated Slack connections
    When I run the live task "integrations:live:connections"
    Then the live task output includes "Ops receiver"
    And the live task output does not include "(simulated)"
    When I run the live task "integrations:live:probe[{simulated}]"
    Then the live task aborted with "is simulated; live checks need a real connection"
    When I run the live task "integrations:live:exercise[{simulated}]" with EXECUTE=1
    Then the live task aborted with "is simulated"

  # L4 — exercise is a dry run unless EXECUTE=1; then the signed test message is sent and recorded
  @integration_stubs @rack_test
  Scenario: L4 Exercise sends a test message only with EXECUTE=1
    Given a real webhook endpoint "Ops receiver" at "https://receiver.example.com/caphive"
    And the receiver answers 200
    When I run the live task "integrations:live:exercise[{real}]"
    Then the live task output includes "dry run: would run test_message"
    And no request reached the receiver
    When I run the live task "integrations:live:exercise[{real},test_message]" with EXECUTE=1
    Then the live task output includes "test_message: sent"
    And 1 request reached the receiver
    And the real connection has a "test_message" Activity entry that "succeeded"

  # L5 — a step the connector doesn't have is refused
  @integration_stubs @rack_test
  Scenario: L5 Step not available for the connector
    Given a real webhook endpoint "Ops receiver" at "https://receiver.example.com/caphive"
    When I run the live task "integrations:live:exercise[{real},reconcile]" with EXECUTE=1
    Then the live task aborted with "has no reconcile step"

  # L6 — the receiver refuses (410): as the screen's button, the connection needs reconnecting
  @integration_stubs @rack_test
  Scenario: L6 Refused test message
    Given a real webhook endpoint "Ops receiver" at "https://receiver.example.com/caphive"
    And the receiver answers 410
    When I run the live task "integrations:live:exercise[{real},test_message]" with EXECUTE=1
    Then the live task output includes "test_message: Refused"
    And the real connection is "needs_reconnect"
    And the real connection has a "test_message" Activity entry that "failed"

  # L7 — the probe of a form connector: nothing to renew, no read-only calls, switched on for the firm
  @integration_stubs @rack_test
  Scenario: L7 Probe a real webhook endpoint
    Given a real webhook endpoint "Ops receiver" at "https://receiver.example.com/caphive"
    When I run the live task "integrations:live:probe[{real}]"
    Then the live task output includes "Webhook switched on for Alpha Capital"
    And the live task output includes "no renewable sign-in"
    And the live task did not abort

  # L8 — the report lists the Activity for manual review and never prints the signing secret
  @integration_stubs @rack_test
  Scenario: L8 Report for review
    Given a real webhook endpoint "Ops receiver" at "https://receiver.example.com/caphive"
    And the receiver answers 200
    And I run the live task "integrations:live:exercise[{real},test_message]" with EXECUTE=1
    When I run the live task "integrations:live:report[{real}]"
    Then the live task output includes "Report written: tmp/integration_live/webhook-"
    And the report includes "| test_message | manual |"
    And the report includes "## Manual review"
    And the report does not include the signing secret

  # L9 — switched off for the firm: exercise refuses, and the screen offers no Send test message
  @integration_stubs @rack_test
  Scenario: L9 Switched off for the firm
    Given a real webhook endpoint "Ops receiver" at "https://receiver.example.com/caphive"
    And the receiver answers 200
    And "webhook" is switched off for my firm
    When I run the live task "integrations:live:exercise[{real},test_message]" with EXECUTE=1
    Then the live task aborted with "isn't enabled for your firm"
    And no request reached the receiver
    When I visit the real connection's page
    Then I should not see "Send test message"
