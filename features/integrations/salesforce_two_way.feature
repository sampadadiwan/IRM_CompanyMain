@integrations
Feature: Salesforce two-way sync — edits put right, Accounts gone, resend all
  CapHive owns the figures it sends; each sync reads them back and puts right what someone edited or deleted in
  Salesforce. A matched Account that no longer exists is unmatched with one alert. Resend all sends everything again.
  Worked examples: openspec/changes/salesforce-two-way-sync/business-rules.md

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared
    And my entity has a simulated Salesforce connection
    And all showcase LPs are matched to their Salesforce Accounts
    And Showcase Fund I has an approved call with a remittance per LP
    And all figures were sent

  # H1 — Happy path: a figure edited in Salesforce is put right
  @integration_stubs @rack_test
  Scenario: H1 Edited figure put right
    Given "Showcase LP 01"'s Salesforce record has "Called__c" edited to "1"
    When a Salesforce sync runs
    Then "Showcase LP 01"'s Salesforce record has "Called__c" as in CapHive
    And the newest Salesforce pass is "Completed" with detail containing "1 edited in Salesforce, put right (Called__c)"

  # H2 — Happy path: a record deleted in Salesforce is put back
  @integration_stubs @rack_test
  Scenario: H2 Deleted record put back
    Given "Showcase LP 02"'s Salesforce record is deleted in Salesforce
    When a Salesforce sync runs
    Then "Showcase LP 02"'s Salesforce record has "Called__c" as in CapHive
    And the newest Salesforce pass is "Completed" with detail containing "1 deleted in Salesforce, put right"

  # H3 — Happy path: nothing drifted, nothing sent
  @integration_stubs @rack_test
  Scenario: H3 Nothing drifted
    When a Salesforce sync runs
    Then the sync made no upsert request
    And the newest Salesforce pass has no detail

  # E1 — Edge case: a matched Account deleted in Salesforce is unmatched, with one alert
  @integration_stubs @rack_test
  Scenario: E1 Account gone
    Given "Showcase LP 03"'s Salesforce Account is deleted in Salesforce
    When a Salesforce sync runs
    Then "Showcase LP 03" is not matched to a Salesforce Account
    And "Meera" gets 1 "accounts_gone" alert
    And the newest Salesforce pass is "Completed" with detail containing "1 matched Account gone from Salesforce"

  # E2 — Edge case: 1000.0 and 1000 are the same figure
  @integration_stubs @rack_test
  Scenario: E2 Numbers compare as numbers
    Given "Showcase LP 04"'s Salesforce record has "Committed__c" stored as text
    When a Salesforce sync runs
    Then the sync made no upsert request

  # E3 — Edge case: with the switch off, edits are only counted
  @integration_stubs @rack_test
  Scenario: E3 Switch off
    Given Put right edits is off for the Salesforce connection
    And "Showcase LP 01"'s Salesforce record has "Called__c" edited to "1"
    When a Salesforce sync runs
    Then "Showcase LP 01"'s Salesforce record has "Called__c" still "1"
    And the newest Salesforce pass is "Completed" with detail containing "not corrected (off)"

  # H4 — Happy path: Resend all sends every matched record, unchanged ones too
  @integration_stubs @rack_test
  Scenario: H4 Resend all
    When I resend all figures on the Salesforce connection
    Then the newest delivery is "Delivered" with 20 sent and 0 skipped
