@integrations
Feature: Document storage — CapHive's investor documents copied into SharePoint / OneDrive, Google Drive and Box — lost access and missing folders
  The real connectors, run against each vendor's simulated system; sign-in against the vendors' real hosts is stubbed.
  Layout: <folder>/<Fund>/<Investor>/<kind>/<file>. One-way: CapHive never deletes or changes what it didn't put there.
  Worked examples: openspec/changes/document-storage-sync/business-rules.md

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared

  # X2 — Error case: access revoked is noticed by the daily check → Needs reconnecting, one alert
  @integration_stubs @rack_test
  Scenario: X2 Access revoked, noticed by the hourly pass
    Given my entity has a simulated SharePoint connection copying into its investor folder
    And the simulated SharePoint answers "refused" on every call
    When a SharePoint catch-up pass runs
    Then the newest SharePoint pass is "Failed" with detail "SharePoint / OneDrive refused CapHive's access"
    And the SharePoint connection is "needs_reconnect" with 1 alert to Meera

  # X1 — Error case: the folder's permission is removed → Needs reconnecting, one alert
  @integration_stubs @rack_test
  Scenario Outline: X1 Permission revoked
    Given my entity has a simulated <storage> connection copying into its investor folder
    And the simulated <storage> answers "refused" on every call
    When an agreement "Side letter" is uploaded for "Showcase LP 01"
    And an agreement "Side letter 2" is uploaded for "Showcase LP 02"
    Then the newest <storage> copy is "Failed" with detail "<label> refused CapHive's access"
    And the <storage> connection is "needs_reconnect" with 1 alert to Meera

    Examples:
      | storage      | label                 |
      | SharePoint   | SharePoint / OneDrive |
      | Google Drive | Google Drive          |
      | Box          | Box                   |

  # X3 — Error case: the vendor stays down → Failed after every retry, the failure clock starts
  @integration_stubs @rack_test
  Scenario: X3 Unavailable
    Given my entity has a simulated Google Drive connection copying into its investor folder
    And the simulated Google Drive answers "unavailable" on every call
    When an agreement "Side letter" is uploaded for "Showcase LP 01"
    Then the newest Google Drive copy is "Failed" with detail "Google Drive was unavailable"
    And the newest Google Drive copy is "Failed" after 6 attempts

  # X4 — Error case: a folder that no longer exists can't be chosen
  @integration_stubs @rack_test
  Scenario: X4 Folder gone
    Given my entity has a simulated Box connection
    When I try to use a Box folder that doesn't exist
    Then I should see "That folder no longer exists in Box. Choose another."
    And the Box Storage tab says "Choose the folder in"
