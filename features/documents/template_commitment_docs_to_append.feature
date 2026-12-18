@documents
Feature: A commitment template appends documents attached to the commitment, picked by name and tag
  A generated document and its e-signed copy share one name and differ only in their tag. Each entry of the
  template's "Commitment docs to append" is "Name" (any copy) or "Name:Tag" (only that copy).

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Company"
    And the user has role "company_admin"
    And the entity has a folder "name=Reports"
    And the entity has a child folder "name=Quarterly"
    And the child folder has a template "Commitment Agreement" with the Docs to append list "PAN"

  # H1 — Happy path: the list saves from the form and shows on the template page
  Scenario: The commitment docs list is saved and shown
    When I edit the document
    And I enter the commitment docs "Side Letter:Signed, NDA:Generated" and save
    Then the template's commitment docs should be "Side Letter:Signed, NDA:Generated"
    When I open the show page of the document
    Then the show page should show the commitment docs "Side Letter:Signed, NDA:Generated"

  # H6 — Happy path: the form explains wildcards, and how one entry can add several documents
  Scenario: The wildcard help opens under the append lists
    When I edit the document
    Then the wildcard help should be closed
    When I open the wildcard help
    Then the wildcard help should explain that one entry can add several documents

  # H2 — Happy path: each entry takes its own tag, in the listed order
  Scenario: Different tags per document
    Given a commitment has documents "Side Letter" tagged "Generated" and "Side Letter" tagged "Signed"
    And the commitment also has a document "NDA" tagged "Generated"
    When the template lists the commitment docs "NDA:Generated, Side Letter:Signed"
    Then the commitment docs picked should be "NDA/Generated, Side Letter/Signed"

  # E1 — Edge case: an entry without a tag accepts every copy
  Scenario: No tag picks every copy
    Given a commitment has documents "Side Letter" tagged "Generated" and "Side Letter" tagged "Signed"
    When the template lists the commitment docs "Side Letter"
    Then the commitment docs picked should be 2 documents

  # X1 — Error case: a tag nothing carries, or a missing name, is skipped without an error
  Scenario: A tag nothing carries picks nothing
    Given a commitment has documents "Side Letter" tagged "Generated" and "Side Letter" tagged "Signed"
    When the template lists the commitment docs "Side Letter:Approved, Missing Doc"
    Then the commitment docs picked should be 0 documents

  # H3 — Happy path: * matches names that vary per investor; several matches go in name order
  Scenario: A wildcard picks every matching name, alphabetically
    Given a commitment has documents "Side Letter - Fund II" tagged "Signed" and "Side Letter - Fund I" tagged "Signed"
    And the commitment also has a document "NDA" tagged "Generated"
    When the template lists the commitment docs "side letter*, NDA"
    Then the commitment docs picked should be "Side Letter - Fund I/Signed, Side Letter - Fund II/Signed, NDA/Generated"

  # H4 — Happy path: a wildcard combines with a tag; a doc picked twice is appended once, at its first entry
  Scenario: Wildcard with a tag, and no duplicates
    Given a commitment has documents "Side Letter - Fund I" tagged "Generated" and "Side Letter - Fund I" tagged "Signed"
    And the commitment also has a document "NDA" tagged "Generated"
    When the template lists the commitment docs "*Fund I:Signed, NDA, Side Letter*"
    Then the commitment docs picked should be "Side Letter - Fund I/Signed, NDA/Generated, Side Letter - Fund I/Generated"

  # E2 — Edge case: SQL LIKE characters in a name are literal, and a lone * is ignored
  Scenario: % and _ are literal and a lone star picks nothing
    Given a commitment has documents "Fee 2%" tagged "Generated" and "Fee 25" tagged "Generated"
    When the template lists the commitment docs "Fee 2%, *"
    Then the commitment docs picked should be "Fee 2%/Generated"

  # H5 — Happy path: the KYC list takes the same wildcards
  Scenario: The KYC list matches with a wildcard
    Given a KYC has documents "Address Proof - Front, Address Proof - Back, PAN"
    When the template lists the KYC docs "address proof*"
    Then the KYC docs picked should be "Address Proof - Back, Address Proof - Front"

  # H7 — Happy path: only templates that read an append list offer it
  Scenario Outline: The append lists show only where generation reads them
    Given the template is tagged "<tag>" with no append lists
    When I edit the document
    Then the KYC append list should be <kyc>
    And the commitment append list should be <commitment>

    Examples:
      | tag                         | kyc    | commitment |
      | Commitment Template         | shown  | shown      |
      | Investor Statement Template | shown  | hidden     |
      | Call Template               | hidden | hidden     |

  # E3 — Edge case: a list that already holds names stays visible even where it would not apply
  Scenario: A filled list is never hidden
    Given the template is tagged "Call Template" with the commitment docs "NDA"
    When I edit the document
    Then the KYC append list should be hidden
    And the commitment append list should be shown
