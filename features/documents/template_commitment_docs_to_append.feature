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
