@integrations @security
Feature: Field mapping — access and injection
  Worked examples: openspec/changes/integration-field-mapping/business-rules.md (X4, X7, X8)

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has a simulated Salesforce connection

  # X4 — Error case: a name that isn't a field name never reaches Salesforce
  @security @integration_stubs @rack_test
  Scenario: X4 Name that isn't a field name
    When I save a mapping to "Fund_Commitment__c" with "Paid" in "LP_Paid__c FROM Account--"
    Then the mapping isn't saved and the answer says "isn't a Salesforce field name"
    And Salesforce was not asked to describe anything

  # X7 — Error case: an employee can't change the mapping
  @security @integration_stubs @rack_test
  Scenario: X7 Employee saves
    When an employee of my firm posts a field mapping directly
    Then the connection still uses CapHive's default fields

  # X8 — Error case: another firm's admin can't reach the connection
  @security @integration_stubs @rack_test
  Scenario: X8 Another firm's connection
    When an admin of another firm posts a field mapping to my connection
    Then the field mapping request is refused
    And the connection still uses CapHive's default fields
