@integrations @security
Feature: Simulator console — access
  Worked examples: openspec/changes/integration-simulated-systems/business-rules.md § 2 (X8–X10)

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on

  # X8 — Error case: no console for a real connection
  @security @integration_stubs @rack_test
  Scenario: X8 Console for a real connection
    Given my entity has a Slack connection to "#fund-ops"
    When I open the console of that connection
    Then the console request is not found

  # X9 — Error case: no console for another firm's simulated connection
  @security @integration_stubs @rack_test
  Scenario: X9 Another firm's console
    Given there is another tenant "Beta Partners" with a fund "Beta Fund"
    And "Beta Partners" has a simulated Slack connection
    When I open the console of that connection
    Then I am denied access

  # X10 — Edge case: support signed in as Meera may open Alpha's console, not Beta's
  @security @integration_stubs @rack_test
  Scenario: X10 Support signed in as a client
    Given my entity has a simulated Slack connection
    And there is another tenant "Beta Partners" with a fund "Beta Fund"
    And "Beta Partners" has a simulated Slack connection
    When CapHive support signed in as me opens the console of Alpha's simulated connection
    Then the support console request succeeds
    When CapHive support signed in as me opens the console of Beta's simulated connection
    Then the support console request is refused
