@integrations
Feature: Simulated Salesforce — the console and Salesforce's API answers
  Worked examples: openspec/changes/salesforce-connector/business-rules.md § 4

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has a simulated Salesforce connection

  # H14 — Happy path: Mark Closed Won in the console, then Sync now
  @integration_stubs @rack_test
  Scenario: H14 Mark Closed Won, Sync now
    When I mark "Zeta — Fund II" Closed Won in the Salesforce console
    And I click Sync now on the Salesforce connection
    Then the review list holds "Zeta — Fund II" for "Zeta Capital" with amount 20000000, closed today and owner "Anika Rao"
    And the Salesforce API log shows a query on Opportunity

  # E23 — Edge case: a query outside Salesforce's subset is refused like Salesforce
  @integration_stubs @rack_test
  Scenario: E23 SOQL outside the subset
    When the Salesforce client queries "SELECT COUNT() FROM Account"
    Then the client is told "Salesforce rejected the query"
    And the simulated Salesforce answered 400 "MALFORMED_QUERY"

  # E24 — Edge case: large results are paged
  @integration_stubs @rack_test
  Scenario: E24 Paged results
    Given 450 Salesforce opportunities are Closed Won
    When a Salesforce pass runs
    Then the review list holds 450 items
    And the Salesforce API log shows 3 query pages

  # X13 — Error case: an unknown token is refused like Salesforce
  @integration_stubs @rack_test
  Scenario: X13 Bad token
    When a request reaches the simulated Salesforce with an unknown token
    Then the simulated Salesforce answered 401 "INVALID_SESSION_ID"

  # E8 (integration-field-mapping) — Edge case: describe answers like Salesforce (external ids, lookups, types)
  @integration_stubs @rack_test
  Scenario: E8 Describe shape
    When the Salesforce client describes "Fund_Commitment__c"
    Then the described field "CapHive_Id__c" is an external id
    And the described field "LP_Account__c" is a lookup to "Account"
    And the described field "LP_Paid__c" has type "currency"
    And the described field "Paid_Text__c" has type "string"

  # E10 (integration-field-mapping) — Edge case: a query longer than the log keeps is logged, tax ids masked
  @integration_stubs @rack_test
  Scenario: E10 Long query logged
    Given the match keys are tax id in "PAN__c", then name
    When the Salesforce client looks up 150 names and the tax id "AAACS1234F"
    Then the Salesforce API log has those calls with "AAACS1234F" masked

