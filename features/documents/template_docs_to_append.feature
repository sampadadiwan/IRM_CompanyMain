@documents
Feature: A template's Docs to append list holds up to 2000 characters
  A template lists the investor KYC documents to append to every document generated from it. The list
  holds up to 2000 characters; a longer one is refused with a form message instead of a database error.
  Worked examples: openspec/changes/widen-template-docs-to-append/design.md#worked-examples

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Company"
    And the user has role "company_admin"
    And the entity has a folder "name=Reports"
    And the entity has a child folder "name=Quarterly"
    And the child folder has a template "Commitment Agreement" with the Docs to append list "PAN"

  # H1 — Happy path: a 310-character list saves from the form and shows in full on the template page
  Scenario: A list longer than 255 characters is saved and shown
    When I edit the document
    And I enter a Docs to append list of 310 characters and save
    Then the template's Docs to append list should be the 310-character list
    When I open the show page of the document
    Then the show page should show the whole Docs to append list

  # E1 — Edge case: a list of exactly 2000 characters is saved whole
  Scenario: A list of exactly 2000 characters is saved
    When the template is saved with a Docs to append list of 2000 characters
    Then the template's Docs to append list should be the 2000-character list

  # E2 — Edge case: clearing the list saves a blank list and the template page stops showing it
  Scenario: A blank list is still allowed
    When I edit the document
    And I clear the Docs to append list and save
    Then the template's Docs to append list should be blank
    When I open the show page of the document
    Then the show page should not show a Docs to append list

  # E3 — Edge case: the form's input stops at 2000 characters
  Scenario: The form input is limited to 2000 characters
    When I edit the document
    Then the Docs to append input should accept at most 2000 characters

  # X1 — Error case: a 2001-character list is refused with the length message and the old list is kept
  Scenario: A list of 2001 characters is refused
    When the template is saved with a Docs to append list of 2001 characters
    Then the template should not be saved, with the error "Template docs to append is too long (maximum is 2000 characters)"
    And the template's Docs to append list should still be "PAN"
