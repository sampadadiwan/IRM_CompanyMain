@integrations
Feature: Integration simulators
  Every connector ships a simulator that behaves like it without contacting the outside world, so
  staff can set up a working connection for any entity in any environment (rake
  integrations:simulate:*, which calls the same IntegrationSimulation service as these steps).
  WebMock blocks every outside request, so any network call fails the scenario.
  Worked examples: openspec/changes/integration-connections/business-rules.md § 7

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on

  # H20 — Happy path: a simulated Slack connection for the entity, badged and recorded
  @integration_stubs @rack_test
  Scenario: H20 Simulated Slack for an entity
    When staff simulate a "slack" connection for my entity with execute "on"
    Then a simulated connection "Slack · #simulated (simulated)" is connected and badged Simulated
    And a security event "integration.connected" is recorded
    And no request was made to Slack

  # E44 — Edge case: dry run by default creates nothing
  @integration_stubs @rack_test
  Scenario: E44 Dry run by default
    When staff simulate a "slack" connection for my entity with execute "off"
    Then the simulation output says "Dry run: would create Slack · #simulated (simulated) for Alpha Capital"
    And my entity has no integration connections

  # E45 — Edge case: a simulated refusal alerts once; reconnect finishes without leaving CapHive
  @integration_stubs @rack_test
  Scenario: E45 Simulated refusal and recovery
    Given there is another company admin "Kiran" in my entity
    When staff simulate a "slack" connection for my entity with execute "on"
    And staff simulate a refusal for that connection
    Then "Meera" and "Kiran" each get 1 "needs_reconnect" alert
    When I reconnect the simulated connection
    Then the connection "Slack · #simulated (simulated)" is "connected"
    And no request was made to Slack

  # E46 — Edge case: every connectable connector has a simulator that makes no requests
  @integration_stubs @rack_test
  Scenario: E46 Every connector has a simulator
    Then every connectable connector has a simulator that makes no requests

  # X19 — Error case: unknown entity or system stops with an error and creates nothing
  @integration_stubs @rack_test
  Scenario: X19 Unknown entity or system
    When staff simulate a "slack" connection for entity id 999999999
    Then the simulation stopped with "No entity 999999999"
    When staff simulate a "acme" connection for my entity, expecting an error
    Then the simulation stopped with "Unknown system acme"
    And my entity has no integration connections
