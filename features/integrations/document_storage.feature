@integrations @slow
Feature: Document storage — CapHive's investor documents copied into SharePoint / OneDrive, Google Drive and Box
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

  # E13 — Edge case: the simulator console shows the copied documents as a folder tree
  @integration_stubs @rack_test
  Scenario: E13 Console folder tree
    Given my entity has a simulated SharePoint connection copying into its investor folder
    And an agreement "Side letter" is uploaded for "Showcase LP 01"
    Then the SharePoint console's folder tree shows "Side letter.pdf"
    And the SharePoint console's folder tree shows "Showcase LP 01"

  # E15 — Edge case: the chosen folder deleted in storage is noticed by the daily check, even with no document changes
  @integration_stubs @rack_test
  Scenario: E15 Folder deleted in storage
    Given my entity has a simulated Box connection copying into its investor folder
    And the Box investor folder is deleted in Box
    When a Box catch-up pass runs
    Then the newest Box pass is "Failed" with detail "The folder All Files / Investor Relations no longer exists in Box. Choose another on the Storage tab"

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
