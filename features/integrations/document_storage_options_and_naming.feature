@integrations
Feature: Document storage — CapHive's investor documents copied into SharePoint / OneDrive, Google Drive and Box — options and file naming
  The real connectors, run against each vendor's simulated system; sign-in against the vendors' real hosts is stubbed.
  Layout: <folder>/<Fund>/<Investor>/<kind>/<file>. One-way: CapHive never deletes or changes what it didn't put there.
  Worked examples: openspec/changes/document-storage-sync/business-rules.md

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared

  # E1 — Edge case: KYC documents are off unless switched on
  @integration_stubs @rack_test
  Scenario: E1 KYC off by default
    Given my entity has a simulated Google Drive connection copying into its investor folder
    When a KYC document "PAN card" is uploaded for "Showcase LP 06"
    Then Google Drive holds no file named "PAN card.pdf"
    And the newest Google Drive copy is "Delivered" with detail "KYC documents are switched off for this connection"
    Given the Google Drive connection copies "kyc" too
    When a KYC document "Address proof" is uploaded for "Showcase LP 06"
    Then Google Drive holds "Address proof.pdf" in "Investor Documents / KYC / Showcase LP 06"

  # E2 — Edge case: the kinds are chosen on the Storage tab
  @integration_stubs @rack_test
  Scenario: E2 Choose kinds
    Given my entity has a simulated SharePoint connection copying into its investor folder
    When I switch off every kind but "Capital call notices" on the SharePoint Storage tab
    Then the SharePoint connection copies only "call_notices"
    When an agreement "Side letter" is uploaded for "Showcase LP 01"
    Then SharePoint holds no file named "Side letter.pdf"

  # E3 — Edge case: a document event before any folder is chosen fails with what to do; Copy all now later copies it
  @integration_stubs @rack_test
  Scenario: E3 No folder yet
    Given my entity has a simulated Box connection
    When an agreement "Side letter" is uploaded for "Showcase LP 01"
    Then the newest Box copy is "Failed" with detail "Choose the folder CapHive copies into on the Storage tab first"
    And the Box connection is "connected"

  # E5 — Edge case: Copy all now twice queues nothing new
  @integration_stubs @rack_test
  Scenario: E5 Copy all now again
    Given 2 agreements are already uploaded for Showcase LPs
    And my entity has a simulated SharePoint connection copying into its investor folder
    When I click "Copy all now" on the SharePoint connection
    And I click "Copy all now" on the SharePoint connection
    Then the newest SharePoint pass is "Completed" with 0 queued and detail "0 documents queued to copy"
    And SharePoint holds 1 file named "Agreement 1.pdf"

  # E6 — Edge case: the hourly catch-up copies documents approved without an event (a bulk update)
  @integration_stubs @rack_test
  Scenario: E6 Hourly catch-up
    Given my entity has a simulated Google Drive connection copying into its investor folder
    And a call notice for "Showcase LP 07" is generated
    When the call notice is approved without callbacks
    And a Google Drive catch-up pass runs
    Then Google Drive holds "Call notice - Showcase LP 07.pdf" in "Investor Documents / Showcase Fund I / Showcase LP 07 / Capital call notices"

  # E7 — Edge case: characters SharePoint refuses are replaced
  @integration_stubs @rack_test
  Scenario: E7 SharePoint names made safe
    Given my entity has a simulated SharePoint connection copying into its investor folder
    When an agreement "Q3: notice <draft>? *final*" is uploaded for "Showcase LP 08"
    Then SharePoint holds "Q3- notice -draft-- -final-.pdf" in "Investor Documents / Showcase Fund I / Showcase LP 08 / Agreements"

  # E8 — Edge case: Google Drive and Box keep the name as written, except a slash
  @integration_stubs @rack_test
  Scenario Outline: E8 Other vendors keep names
    Given my entity has a simulated <storage> connection copying into its investor folder
    When an agreement "Q3: notice A/B" is uploaded for "Showcase LP 08"
    Then <storage> holds 1 file named "Q3: notice A-B.pdf"

    Examples:
      | storage      |
      | Google Drive |
      | Box          |

  # E9 — Edge case: a file of the same name that CapHive didn't put there is never overwritten
  @integration_stubs @rack_test
  Scenario Outline: E9 Name taken by someone else's file
    Given my entity has a simulated <storage> connection copying into its investor folder
    And someone already keeps a file "Side letter.pdf" in <storage> under "Showcase LP 01"
    When an agreement "Side letter" is uploaded for "Showcase LP 01"
    Then <storage> holds 1 file named "Side letter.pdf"
    And the newest <storage> copy is "Delivered" with detail starting "Copied to"
    And the copy is named after the document's id in <storage>

    Examples:
      | storage      |
      | SharePoint   |
      | Google Drive |
      | Box          |

  # E13 — Edge case: the simulator console shows the copied documents as a folder tree
  @integration_stubs @rack_test
  Scenario: E13 Console folder tree
    Given my entity has a simulated SharePoint connection copying into its investor folder
    And an agreement "Side letter" is uploaded for "Showcase LP 01"
    Then the SharePoint console's folder tree shows "Side letter.pdf"
    And the SharePoint console's folder tree shows "Showcase LP 01"
