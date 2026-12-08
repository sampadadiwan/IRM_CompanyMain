@integrations
Feature: Simulated webhook receiver
  A simulated endpoint receives CapHive's messages in process: it checks the signature, lists what
  arrived in the simulator console and can be told to fail. Nothing is posted to the network.
  Worked examples: openspec/changes/integration-webhook-out/business-rules.md § 4

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has a simulated webhook endpoint

  # H5 — Happy path: the ping arrives with a valid signature
  @integration_stubs @rack_test
  Scenario: H5 Simulated receiver
    When I send a test message on the endpoint
    Then I should see "Test message sent"
    And the simulated receiver lists a "ping" with signature "valid"
    And the console lists the "ping" with "valid"
    And no request left CapHive

  # E7 — Edge case: an unavailable receiver is retried, then delivered
  @integration_stubs @rack_test
  Scenario: E7 Simulated fault
    Given that connection is subscribed to "capital_call.approved"
    And Alpha has the fund "Alpha Growth Fund I" with call "Q3 2026 Drawdown" of 250000000 INR due on "2026-12-15"
    And a fault "unavailable" is set for "next" call
    When Raj approves the call
    Then "Webhook · simulated receiver (simulated)" has 1 "Capital call approved" entry "Delivered" after 2 attempts
    And the simulated receiver holds 1 deliveries
    And no request left CapHive
