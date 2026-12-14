@integrations
Feature: Field mapping — defaults keep today's behaviour
  Without a saved mapping, a Salesforce connection sends, matches and fetches exactly as before, and the
  change doesn't resend anything. Worked examples: openspec/changes/integration-field-mapping/business-rules.md § 1

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared
    And my entity has a simulated Salesforce connection
    And all showcase LPs are matched to their Salesforce Accounts

  # H1 — Happy path: no mapping, today's object and fields
  @integration_stubs @rack_test
  Scenario: H1 No mapping, today's fields
    When I click "Send all figures" on the Salesforce connection
    Then the newest delivery is "Delivered" with 20 sent
    And the simulated Salesforce has 20 "CapHive_Commitment__c" records with today's 11 fields

  # E1 — Edge case: records sent before field mapping existed aren't sent again
  @integration_stubs @rack_test
  Scenario: E1 Upgrade doesn't resend
    Given all figures were sent the way they were before field mapping existed
    When I click "Send all figures" on the Salesforce connection
    Then the newest delivery is "Delivered" with 0 sent and 20 skipped
