@integrations
Feature: Field mapping — won deals in
  An admin chooses which deals count as won and which fields fill a draft commitment in Review.
  Worked examples: openspec/changes/integration-field-mapping/business-rules.md § 4

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared
    And my entity has a simulated Salesforce connection

  # H6 — Happy path: the fund's own amount field
  @integration_stubs @rack_test
  Scenario: H6 Their amount field
    Given a Salesforce opportunity "Horizon Capital — Fund I" at stage "Closed Won" with "Commitment_Amount__c" 30000000
    When I set the won deals' amount to "Commitment_Amount__c" on the Fields tab
    Then I should see "Won deals: Opportunity where IsWon = true"
    When a Salesforce pass runs
    Then the review item "Horizon Capital — Fund I" has the amount 30000000

  # E7 — Edge case: the fund's own won stage
  @integration_stubs @rack_test
  Scenario: E7 Their won rule
    Given a Salesforce opportunity "Horizon Capital — Fund I" at stage "Signed" with "Commitment_Amount__c" 30000000
    And a Salesforce opportunity "Old Deal — Fund I" at stage "Closed Won" with "Commitment_Amount__c" 10000000
    When I set the won deals to "StageName" = "Signed" on the Fields tab
    And a Salesforce pass runs
    Then the review list holds "Horizon Capital — Fund I" and not "Old Deal — Fund I"

  # X10 — Error case: a field the object doesn't have
  @integration_stubs @rack_test
  Scenario: X10 Unreadable field
    When I set the won deals' amount to "Nope__c" on the Fields tab
    Then I should see "Nope__c isn't a field of Opportunity"
    And the won deals still use CapHive's defaults

  # X11 — Error case: a checkbox won field with a value that isn't true or false
  @integration_stubs @rack_test
  Scenario: X11 Checkbox won value
    When I set the won deals to "IsWon" = "Won!" on the Fields tab
    Then I should see "IsWon is a checkbox; its value is true or false"
    And the won deals still use CapHive's defaults

