@core
Feature: New Note and Edit Note open in a popup
  On a notes list, New Note and a row's Edit open the note form as a popup
  (layouts/_frame_popup via notes/new + notes/edit). Saving updates the list in
  place and closes it; as its own page the form stays a page.

  Background:
    Given Im logged in as a user "first_name=Ann" for an entity "entity_type=Company"
    And the user has role "company_admin"
    And there is a note on the notes list "Call the LP back"

  # H1 — New Note opens a popup; Save adds the row and closes it
  Scenario: New Note opens a popup and adds the note to the list
    When I go to the notes list
    And I open New Note from the notes list
    Then the "New Note" popup should be open
    # H1 — On starts as today for a new note
    And the popup note date should be today
    When I fill the popup note details with "Send the side letter" and save
    Then the form popup should be closed
    And the notes list should show "Send the side letter"
    And there should be 2 notes
    And the newest note should be dated today
    And I should still be on the notes list

  # H2 — Edit on a row opens the same popup, prefilled; Save redraws that row
  Scenario: Edit from a list row opens a popup and updates the row in place
    When I go to the notes list
    And I edit the note "Call the LP back" from its list row
    Then the "Edit Note" popup should be open
    When I fill the popup note details with "Called the LP, follow up Friday" and save
    Then the form popup should be closed
    And the note row should show "Called the LP, follow up Friday"
    And there should be 1 note
    And I should still be on the notes list

  # H3 — Close dismisses the popup and saves nothing
  Scenario: Closing the popup saves nothing
    When I go to the notes list
    And I open New Note from the notes list
    Then the "New Note" popup should be open
    When I close the form popup
    Then the form popup should be closed
    And there should be 1 note

  # E1 — Edge case: a save without details is refused and the popup stays open
  Scenario: A note without details is not saved and the popup stays open
    When I go to the notes list
    And I open New Note from the notes list
    Then the "New Note" popup should be open
    When I save the popup form
    Then the "New Note" popup should show "can't be blank"
    And there should be 1 note

  # E2 — Edge case: opened as its own page, Edit is a page, not a popup, and
  # its save redirects to the note
  Scenario: The standalone edit page is not a popup
    When I visit the standalone edit page for the note
    Then the form should be on the page, not in a popup
    When I set the note details to "Edited on its own page" and save the page form
    Then I should be on the note's page
    And the note should read "Edited on its own page"
