@integrations @security
Feature: Integration showcase — who may prepare and run scenarios
  Worked examples: openspec/changes/integration-showcase/design.md#worked-examples (X2)

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on

  # X2 — Error case: an employee, or another firm's admin, can't prepare or run Alpha's showcase
  @security @integration_stubs @rack_test
  Scenario: X2 Not allowed
    Given there is another tenant "Beta Partners" with a fund "Beta Fund"
    When I prepare the showcase for "Beta Partners"
    Then I am denied access
    And "Beta Partners" has no showcase
    Given I am not a company admin
    When I prepare the showcase
    Then I am denied access
