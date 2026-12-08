@integrations @security
Feature: Instant sync — access
  The push token is the only credential: a wrong token, another connection's token and an unknown connection look the
  same; the body is never read; only the firm's own company admin issues a token.
  Worked examples: openspec/changes/integration-instant-sync/business-rules.md (X1–X5)

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has a simulated "salesforce" connection
    And Instant sync is on

  # X1 — Error case: a wrong token, or none
  @security @integration_stubs @rack_test
  Scenario: X1 Wrong token
    When the CRM pushes with the token "chpush_wrong"
    Then the push is answered 401
    And the connection has 0 "Sync (instant)" entries

  # X2 — Error case: another connection's token, and an unknown connection
  @security @integration_stubs @rack_test
  Scenario: X2 Another connection
    Given my entity has a second simulated "salesforce" connection with Instant sync on
    When the CRM pushes to the second connection with the first connection's token
    Then the push is answered 401
    When the CRM pushes to connection 999999 with the token
    Then the push is answered 401

  # X3 — Error case: the body is never read
  @security @integration_stubs @rack_test
  Scenario: X3 Body ignored
    When the CRM pushes with the token and a body claiming a won deal "Fake — Fund IX"
    Then the push is answered 202 "syncing"
    And no review item names "Fake — Fund IX"

  # X4 — Error case: support signed in as the admin can't issue a token
  @security @integration_stubs @rack_test
  Scenario: X4 Support
    When CapHive support signed in as me turns on Instant sync
    Then the Instant sync token is unchanged

  # X5 — Error case: an employee can't open the tab or issue a token
  @security @integration_stubs @rack_test
  Scenario: X5 Employee
    Given I am not a company admin
    When I post Turn on Instant sync directly
    Then the Instant sync token is unchanged
