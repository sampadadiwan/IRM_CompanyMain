@integrations @security
Feature: Salesforce and pull passes — isolation
  Worked examples: openspec/changes/salesforce-connector/business-rules.md (X4, X7, X8, X12)

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has investors "Rhea Family Trust"
    And my entity has a Test fetcher connection

  # X4 — Error case: matches belong to one firm
  @security @integration_stubs @rack_test
  Scenario: X4 Matches belong to one firm
    Given there is another tenant "Beta Partners" with a fund "Beta Fund"
    And "Beta Partners" has a Test fetcher connection with "C-1" matched to its investor "Orion Pension"
    And the test fetcher returns "C-1" for "Rhea Family Trust" named "Rhea"
    When a pass runs
    Then "C-1" is matched to "Rhea Family Trust" with origin "external"
    And Beta's match for "C-1" is unchanged

  # X12 — Error case: a simulated Salesforce connection never reaches the network
  @security @integration_stubs @rack_test
  Scenario: X12 Never the network
    Given my entity has a simulated Salesforce connection
    And the Salesforce opportunity "Zeta — Fund II" is Closed Won
    When a Salesforce pass runs
    And I click "Send all figures" on the Salesforce connection
    Then no request left CapHive for Salesforce

  # X7 — Error case: another firm's admin can't accept this firm's item
  @security @integration_stubs @rack_test
  Scenario: X7 Another firm's item
    Given my entity has a simulated Salesforce connection
    And the Salesforce opportunity "Zeta — Fund II" is Closed Won
    And a Salesforce pass ran
    When an admin of another firm posts Accept for "Zeta — Fund II"
    Then the review item "Zeta — Fund II" is "pending"
    And there is no investor "Zeta Capital"

  # X8 — Error case: an employee can't accept, dismiss or confirm matches
  @security @integration_stubs @rack_test
  Scenario: X8 Non-admin
    Given my entity has a simulated Salesforce connection
    And the Salesforce opportunity "Zeta — Fund II" is Closed Won
    And a Salesforce pass ran
    When an employee of my firm posts Accept, Dismiss and Confirm matches directly
    Then the review item "Zeta — Fund II" is "pending"
    And no investor is matched on the Salesforce connection

  # X1 (salesforce-two-way-sync) — Error case: an employee can't switch off Put right edits
  @security @integration_stubs @rack_test
  Scenario: X1 Employee switches Put right edits off
    Given my entity has a simulated Salesforce connection
    And I am not a company admin
    When I switch Put right edits off directly
    Then Put right edits is still on for the Salesforce connection
