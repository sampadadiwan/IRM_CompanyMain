@documents @security
Feature: Document storage — tenant isolation and sign-in safety
  Worked examples: openspec/changes/document-storage-sync/business-rules.md (X1, X2, X5–X9)

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared

  # X5 — Error case: another firm's admin can't see or change this firm's storage connection
  @security @integration_stubs @rack_test
  Scenario Outline: X5 Another firm's connection
    Given my entity has a simulated <storage> connection copying into its investor folder
    When an admin of another firm opens and changes my <storage> Storage tab
    Then every one of those storage requests is refused
    And nothing changed on the <storage> connection

    Examples:
      | storage      |
      | SharePoint   |
      | Google Drive |
      | Box          |

  # X6 — Error case: an employee who isn't a company admin can't change it either
  @security @integration_stubs @rack_test
  Scenario: X6 Employee
    Given my entity has a simulated Google Drive connection copying into its investor folder
    When an employee of my firm opens and changes my Google Drive Storage tab
    Then every one of those storage requests is refused
    And nothing changed on the Google Drive connection

  # X7 — Error case: another firm's documents never reach this firm's storage — by event or by a forged entry
  @security @integration_stubs @rack_test
  Scenario: X7 Other firm's documents
    Given my entity has a simulated SharePoint connection copying into its investor folder
    And the SharePoint connection copies "fund_documents" too
    And another firm "Beta Partners" uploads an agreement "Beta PPM" for its own investor
    Then there is no SharePoint copy
    When an Activity entry of my SharePoint connection names the other firm's document
    Then the newest SharePoint copy is "Delivered" with detail "The document no longer exists in CapHive"
    And SharePoint holds no file named "Beta PPM.pdf"

  # X8 — Error case: a reconnect that signs in to another account is refused; the connection keeps its grant
  @security @integration_stubs @rack_test
  Scenario Outline: X8 Reconnect to another account
    Given I connect <storage> as account "acct-1"
    And the <storage> connection is marked as needing reconnecting
    When I reconnect <storage> signing in as account "acct-2"
    Then I should see "That sign-in is for a different"
    And the <storage> connection is "needs_reconnect"

    Examples:
      | storage      |
      | SharePoint   |
      | Google Drive |
      | Box          |

  # X9 — Error case: the simulated vendors refuse a request without a live token, and nothing leaves CapHive
  @security @integration_stubs @rack_test
  Scenario: X9 Unknown token refused by the simulators
    Given my entity has a simulated Box connection copying into its investor folder
    When a request with an unknown token reaches each simulated storage system
    Then each answers 401 and no request left CapHive
