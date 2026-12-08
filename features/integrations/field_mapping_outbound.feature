@integrations
Feature: Field mapping — figures to the fund's own object
  An admin picks the object, the external-id field and a field per figure; the mapping is checked against
  Salesforce's description of the object before it's saved. Worked examples:
  openspec/changes/integration-field-mapping/business-rules.md § 2

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared
    And my entity has a simulated Salesforce connection
    And all showcase LPs are matched to their Salesforce Accounts

  # H2 — Happy path: their own object, set up on the Fields tab, then sent
  @integration_stubs @rack_test
  Scenario: H2 Their own object
    When I map the figures on the Fields tab to "Fund_Commitment__c" with CapHive's id in "CapHive_Id__c":
      | Account (matched) | LP_Account__c    |
      | Committed         | LP_Commitment__c |
      | Paid              | LP_Paid__c       |
      | Fund              | Fund_Name__c     |
    Then I should see "Field mapping saved (4 fields)"
    When I click "Send all figures" on the Salesforce connection
    Then the newest delivery is "Delivered" with 20 sent
    And the simulated Salesforce has 20 "Fund_Commitment__c" records with fields "CapHive_Id__c, LP_Account__c, LP_Commitment__c, LP_Paid__c, Fund_Name__c"
    And the simulated Salesforce has no "CapHive_Commitment__c" records

  # H3 — Happy path: a fixed value on every record
  @integration_stubs @rack_test
  Scenario: H3 Fixed value
    Given the figures are mapped to "Fund_Commitment__c" with "From CapHive" fixed in "Note__c"
    When I click "Send all figures" on the Salesforce connection
    Then every "Fund_Commitment__c" record has "Note__c" "From CapHive"

  # E2 — Edge case: a figure that isn't mapped isn't sent
  @integration_stubs @rack_test
  Scenario: E2 Unmapped figure not sent
    Given the figures are mapped to "Fund_Commitment__c" with "From CapHive" fixed in "Note__c"
    When I click "Send all figures" on the Salesforce connection
    Then no "Fund_Commitment__c" record carries a Called value

  # E3 — Edge case: changing the object starts afresh; records on the old object are left alone
  @integration_stubs @rack_test
  Scenario: E3 Changing the object starts afresh
    Given all figures were sent
    And the figures are mapped to "Fund_Commitment__c" with "From CapHive" fixed in "Note__c"
    When I click "Send all figures" on the Salesforce connection
    Then the newest delivery is "Delivered" with 20 sent
    And the simulated Salesforce has 20 "Fund_Commitment__c" records
    And the 20 "CapHive_Commitment__c" records are unchanged

  # X1 — Error case: a field that doesn't exist
  @integration_stubs @rack_test
  Scenario: X1 Field doesn't exist
    When I save a mapping to "Fund_Commitment__c" with "Paid" in "LP_Paidd__c"
    Then the mapping isn't saved and the answer says "LP_Paidd__c isn't a field of Fund_Commitment__c"

  # X2 — Error case: a field of the wrong type
  @integration_stubs @rack_test
  Scenario: X2 Wrong type
    When I save a mapping to "Fund_Commitment__c" with "Paid" in "Paid_Text__c"
    Then the mapping isn't saved and the answer says "Paid_Text__c is a text field; Paid needs a number field"

  # X3 — Error case: the external-id field isn't an external id
  @integration_stubs @rack_test
  Scenario: X3 External id not marked
    When I save a mapping to "Fund_Commitment__c" with CapHive's id in "Fund_Name__c"
    Then the mapping isn't saved and the answer says "Fund_Name__c isn't an external id field in Salesforce"

  # X5 — Error case: an object that doesn't exist
  @integration_stubs @rack_test
  Scenario: X5 Object doesn't exist
    When I load the fields of "Nope__c" on the Fields tab
    Then I should see "Salesforce has no object Nope__c"

  # X6 — Error case: a mapped field removed in Salesforce after saving
  @integration_stubs @rack_test
  Scenario: X6 Field deleted after saving
    Given the figures are mapped to "Fund_Commitment__c" with "From CapHive" fixed in "Note__c"
    And the simulated Salesforce rejects field "LP_Paid__c" on the next call
    When I click "Send all figures" on the Salesforce connection
    Then the newest delivery is "Failed" with detail "Salesforce rejected field LP_Paid__c"
