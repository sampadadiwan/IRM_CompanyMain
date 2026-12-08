@integrations
Feature: Document storage — CapHive's investor documents copied into SharePoint / OneDrive, Google Drive and Box — retries and storage-side changes
  The real connectors, run against each vendor's simulated system; sign-in against the vendors' real hosts is stubbed.
  Layout: <folder>/<Fund>/<Investor>/<kind>/<file>. One-way: CapHive never deletes or changes what it didn't put there.
  Worked examples: openspec/changes/document-storage-sync/business-rules.md

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared

  # E4 — Edge case: the same document sent again unchanged makes no second file
  @integration_stubs @rack_test
  Scenario Outline: E4 Re-delivery is idempotent
    Given my entity has a simulated <storage> connection copying into its investor folder
    And an agreement "Side letter" is uploaded for "Showcase LP 01"
    When the <storage> delivery of it is sent again
    Then <storage> holds 1 file named "Side letter.pdf"
    And the newest <storage> copy is "Delivered" with detail "Already copied, unchanged"

    Examples:
      | storage      |
      | SharePoint   |
      | Google Drive |
      | Box          |

  # E10 — Edge case: a copy deleted in storage is copied again when the document next changes
  @integration_stubs @rack_test
  Scenario: E10 Deleted in storage → copied again
    Given my entity has a simulated Box connection copying into its investor folder
    And an agreement "Side letter" is uploaded for "Showcase LP 01"
    And its copy is deleted in Box
    When its file is replaced in CapHive
    Then Box holds 1 file named "Side letter.pdf"
    And the newest Box copy is "Delivered" with detail starting "Copied to"

  # E11 — Edge case: an expired access token is renewed once, unseen
  @integration_stubs @rack_test
  Scenario Outline: E11 Token renewed
    Given my entity has a simulated <storage> connection copying into its investor folder
    And the <storage> access token has expired
    When an agreement "Side letter" is uploaded for "Showcase LP 01"
    Then the newest <storage> copy is "Delivered" with detail starting "Copied to"

    Examples:
      | storage      |
      | SharePoint   |
      | Google Drive |
      | Box          |

  # E12 — Edge case: rate limited, retried
  @integration_stubs @rack_test
  Scenario Outline: E12 Rate limited, retried
    Given my entity has a simulated <storage> connection copying into its investor folder
    And the simulated <storage> answers "rate_limited" on the next call
    When an agreement "Side letter" is uploaded for "Showcase LP 01"
    Then the newest <storage> copy is "Delivered" after 2 attempts
    And <storage> holds 1 file named "Side letter.pdf"

    Examples:
      | storage      |
      | SharePoint   |
      | Google Drive |
      | Box          |

  # E15 — Edge case: the chosen folder deleted in storage is noticed by the daily check, even with no document changes
  @integration_stubs @rack_test
  Scenario: E15 Folder deleted in storage
    Given my entity has a simulated Box connection copying into its investor folder
    And the Box investor folder is deleted in Box
    When a Box catch-up pass runs
    Then the newest Box pass is "Failed" with detail "The folder All Files / Investor Relations no longer exists in Box. Choose another on the Storage tab"
