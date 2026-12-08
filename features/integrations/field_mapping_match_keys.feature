@integrations
Feature: Field mapping — match keys
  Investors pair with Accounts by the keys an admin chooses, in order: external id, tax id (PAN, EIN or
  SSN/TIN), a Contact's email, exact name. Worked examples:
  openspec/changes/integration-field-mapping/business-rules.md § 3

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared
    And my entity has a simulated Salesforce connection

  # H4 — Happy path: tax id first, then exact name; the tax id is never logged
  @integration_stubs @rack_test
  Scenario: H4 Tax id, then name
    Given showcase LPs 01 to 16 have their tax id in their Account's "PAN__c"
    And the match keys are tax id in "PAN__c", then name
    When I open the Matches tab of the Salesforce connection
    And I click Suggest matches
    Then I see 16 suggestions by "tax id" and 4 by "name"
    And I should see "20 suggested (16 by tax id, 4 by name)"
    And no LP's tax id appears in the Salesforce API log

  # H5 — Happy path: a Contact's email
  @integration_stubs @rack_test
  Scenario: H5 Email
    Given showcase LPs 01 to 05 have a Contact with their email on their Account
    And the match keys are email
    When I open the Matches tab of the Salesforce connection
    And I click Suggest matches
    Then I see 5 suggestions by "email" and 0 by "name"

  # E4 — Edge case: no verified tax id, falls back to name
  @integration_stubs @rack_test
  Scenario: E4 No tax id, falls back
    Given showcase LPs 01 to 20 have their tax id in their Account's "PAN__c"
    And "Showcase LP 17" has no verified KYC
    And the match keys are tax id in "PAN__c", then name
    When I open the Matches tab of the Salesforce connection
    And I click Suggest matches
    Then "Showcase LP 17" is suggested by "name"
    And I see 19 suggestions by "tax id" and 1 by "name"

  # E5 — Edge case: one tax id on two Accounts isn't suggested by tax id
  @integration_stubs @rack_test
  Scenario: E5 Two Accounts, one tax id
    Given showcase LPs 01 to 20 have their tax id in their Account's "PAN__c"
    And the Account of "Showcase LP 04" also carries the tax id of "Showcase LP 03"
    And the match keys are tax id in "PAN__c", then name
    When I open the Matches tab of the Salesforce connection
    And I click Suggest matches
    Then "Showcase LP 03" is suggested by "name"

  # E6 — Edge case: CapHive's investor id in an external-id field
  @integration_stubs @rack_test
  Scenario: E6 External id
    Given showcase LPs 01 to 03 have their CapHive id in their Account's "CapHive_Investor_Id__c"
    And the match keys are external id in "CapHive_Investor_Id__c"
    When I open the Matches tab of the Salesforce connection
    And I click Suggest matches
    Then I see 3 suggestions by "external id" and 0 by "name"

  # E9 — Edge case: a US EIN written differently in the two systems
  @integration_stubs @rack_test
  Scenario: E9 US EIN written differently
    Given an investor "Oak Ridge Partners LLC" with the verified tax id "12-3456789"
    And a Salesforce Account "Oak Ridge" with "Tax_ID__c" "123456789"
    And the match keys are tax id in "Tax_ID__c"
    When I open the Matches tab of the Salesforce connection
    And I click Suggest matches
    Then "Oak Ridge Partners LLC" is suggested by "tax id" with the Account "Oak Ridge"

  # X9 — Error case: the key's field isn't on Account
  @integration_stubs @rack_test
  Scenario: X9 Key field not on Account
    When I save the match keys tax id in "Tax__c" on the Fields tab
    Then I should see "Tax__c isn't a field of Account"
    And the connection still matches by exact name
