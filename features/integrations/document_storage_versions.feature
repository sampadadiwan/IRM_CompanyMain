@integrations
Feature: Document storage — CapHive's investor documents copied into SharePoint / OneDrive, Google Drive and Box — versions, large files and deletes
  The real connectors, run against each vendor's simulated system; sign-in against the vendors' real hosts is stubbed.
  Layout: <folder>/<Fund>/<Investor>/<kind>/<file>. One-way: CapHive never deletes or changes what it didn't put there.
  Worked examples: openspec/changes/document-storage-sync/business-rules.md

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared

  # H6 — Happy path: a file replaced in CapHive becomes a new version of the same file
  @integration_stubs @rack_test
  Scenario Outline: H6 Replaced → new version
    Given my entity has a simulated <storage> connection copying into its investor folder
    And an agreement "Subscription agreement" is uploaded for "Showcase LP 03"
    When its file is replaced in CapHive
    Then <storage> holds 1 file named "Subscription agreement.pdf"
    And <storage>'s "Subscription agreement.pdf" is at version 2 with the replaced file's size
    And the newest <storage> copy is the event "Document replaced"
    And the newest <storage> copy is "Delivered" with detail starting "New version of"

    Examples:
      | storage      |
      | SharePoint   |
      | Google Drive |
      | Box          |

  # H7 — Happy path: a large file goes up in a resumable upload session, chunk by chunk
  @integration_stubs @rack_test
  Scenario Outline: H7 Large file, resumable upload
    Given my entity has a simulated <storage> connection copying into its investor folder
    And <storage> accepts at most 1024 bytes in one request, then chunks of 32768 bytes
    When an agreement "Fund LPA" is uploaded for "Showcase LP 04"
    Then <storage>'s "Fund LPA.pdf" has the uploaded file's size
    And <storage> received an upload session in 3 chunks
    And the newest <storage> copy is "Delivered" with detail starting "Copied to"

    Examples:
      | storage      |
      | SharePoint   |
      | Google Drive |
      | Box          |

  # H8 — Happy path: deleting in CapHive is recorded; the copy in storage is kept
  @integration_stubs @rack_test
  Scenario Outline: H8 Deleted in CapHive, kept in storage
    Given my entity has a simulated <storage> connection copying into its investor folder
    And an agreement "Old side letter" is uploaded for "Showcase LP 05"
    When it is deleted in CapHive
    Then <storage> holds 1 file named "Old side letter.pdf"
    And the newest <storage> copy is the event "Document deleted"
    And the newest <storage> copy is "Delivered" with detail starting "Deleted in CapHive on"

    Examples:
      | storage      |
      | SharePoint   |
      | Google Drive |
      | Box          |
