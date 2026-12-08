@integrations
Feature: Document storage — CapHive's investor documents copied into SharePoint / OneDrive, Google Drive and Box — connecting and copying documents
  The real connectors, run against each vendor's simulated system; sign-in against the vendors' real hosts is stubbed.
  Layout: <folder>/<Fund>/<Investor>/<kind>/<file>. One-way: CapHive never deletes or changes what it didn't put there.
  Worked examples: openspec/changes/document-storage-sync/business-rules.md

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared

  # H1 — Happy path: a real sign-in to each vendor connects; nothing is copied until a folder is chosen
  @integration_stubs @rack_test
  Scenario Outline: H1 Connect
    When I connect <storage> as account "acct-4417"
    Then I was sent to "<host>" to sign in
    And the <storage> connection "<name>" is connected with no folder chosen
    And a security event "integration.connected" is recorded
    And the <storage> Storage tab says "Choose the folder in"

    Examples:
      | storage      | host                      | name                                   |
      | SharePoint   | login.microsoftonline.com | SharePoint · meera@alpha.example.com   |
      | Google Drive | accounts.google.com       | Google Drive · meera@alpha.example.com |
      | Box          | account.box.com           | Box · meera@alpha.example.com          |

  # H2 — Happy path: the folder is chosen by browsing the account's own storage
  @integration_stubs @rack_test
  Scenario Outline: H2 Choose the folder
    Given my entity has a simulated <storage> connection
    When I choose "<folder>" in "<location>" on the <storage> Storage tab
    Then the <storage> connection copies into "<location> / <folder>"
    And the <storage> Storage tab says "Documents go into <location> / <folder>"

    Examples:
      | storage      | location                       | folder             |
      | SharePoint   | Fund Operations / Documents    | Investor Documents |
      | Google Drive | Fund Operations (shared drive) | Investor Documents |
      | Box          | All Files                      | Investor Relations |

  # H3 — Happy path: an uploaded agreement is copied to <folder>/<Fund>/<Investor>/Agreements
  @integration_stubs @rack_test
  Scenario Outline: H3 Agreement copied
    Given my entity has a simulated <storage> connection copying into its investor folder
    When an agreement "Side letter" is uploaded for "Showcase LP 01"
    Then <storage> holds "Side letter.pdf" in "<folder> / Showcase Fund I / Showcase LP 01 / Agreements"
    And <storage>'s "Side letter.pdf" has the uploaded file's SHA-256
    And the newest <storage> copy is the event "Document ready"
    And the newest <storage> copy is "Delivered" with detail "Copied to <location> / <folder> / Showcase Fund I / Showcase LP 01 / Agreements / Side letter.pdf"

    Examples:
      | storage      | location                       | folder             |
      | SharePoint   | Fund Operations / Documents    | Investor Documents |
      | Google Drive | Fund Operations (shared drive) | Investor Documents |
      | Box          | All Files                      | Investor Relations |

  # H4 — Happy path: a generated call notice is copied only once it is approved
  @integration_stubs @rack_test
  Scenario Outline: H4 Call notice copied on approval
    Given my entity has a simulated <storage> connection copying into its investor folder
    When a call notice for "Showcase LP 02" is generated
    Then there is no <storage> copy
    When the call notice is approved
    Then <storage> holds "Call notice - Showcase LP 02.pdf" in "<folder> / Showcase Fund I / Showcase LP 02 / Capital call notices"

    Examples:
      | storage      | folder             |
      | SharePoint   | Investor Documents |
      | Google Drive | Investor Documents |
      | Box          | Investor Relations |

  # H5 — Happy path: Copy all now queues every document not yet copied, each its own Activity entry
  @integration_stubs @rack_test
  Scenario Outline: H5 Copy all now
    Given 3 agreements are already uploaded for Showcase LPs
    And my entity has a simulated <storage> connection copying into its investor folder
    When I click "Copy all now" on the <storage> connection
    Then the newest <storage> pass is "Completed" with 3 queued and detail "3 documents queued to copy"
    And 3 <storage> copies are "Delivered"
    And <storage> holds "Agreement 2.pdf" in "<folder> / Showcase Fund I / Showcase LP 02 / Agreements"
    And the <storage> Storage tab shows 3 copied and 0 waiting

    Examples:
      | storage      | folder             |
      | SharePoint   | Investor Documents |
      | Google Drive | Investor Documents |
      | Box          | Investor Relations |
