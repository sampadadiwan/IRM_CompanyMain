@core
Feature: New / Edit Task opens in a popup
  From a tasks list, board or tab, New Task and Edit open the task form as a
  popup over the page (layouts/_frame_popup + frame_popup_controller.js) instead
  of pushing it into the page above the list. Opened as its own page
  (/tasks/new, /tasks/:id/edit) the form is still a page.

  Background:
    Given Im logged in as a user "first_name=John;email=admin@example.com" for an entity "name=Acme Fund;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there are following board tasks for the entity:
      | details       | status |
      | Draft the LPA | todo   |

  # H1 — New Task from the list opens a popup; Save closes it and the new row
  # appears in the list without leaving the page
  Scenario: New Task opens a popup, and saving adds the row in place
    When I go to the tasks page
    And I open New Task from the tasks list
    Then the "New Task" popup should be open
    When I fill the popup task details with "Book the auditor" and save
    Then the form popup should be closed
    And the task list row "Book the auditor" should be shown
    And I should still be on the tasks list

  # H2 — Edit on a list row opens the same popup, prefilled; Save updates the row
  Scenario: Edit from a list row opens a popup, and saving updates the row in place
    When I go to the tasks page
    And I edit the task "Draft the LPA" from its list row
    Then the "Edit Task" popup should be open
    When I fill the popup task details with "Draft the side letter" and save
    Then the form popup should be closed
    And the task list row "Draft the side letter" should be shown
    And I should still be on the tasks list

  # H3 — Close dismisses the popup and saves nothing
  Scenario: Closing the popup saves nothing
    When I go to the tasks page
    And I open New Task from the tasks list
    Then the "New Task" popup should be open
    When I close the form popup
    Then the form popup should be closed
    And there should be 1 task

  # H4 — the board's card title opens the edit form as a popup too
  Scenario: A board card opens its edit form in a popup
    When I go to the tasks board page
    And I open the "Draft the LPA" card's edit form
    Then the "Edit Task" popup should be open

  # E1 — Edge case: a save that fails validation keeps the popup open with the
  # error, rather than closing it (only the popup's body frame is re-rendered)
  Scenario: A rejected save keeps the popup open and shows why
    Given the task "Draft the LPA" no longer passes validation
    When I go to the tasks page
    And I edit the task "Draft the LPA" from its list row
    And I save the popup form
    Then the "Edit Task" popup should show "too long"

  # E2 — Edge case: opened as its own page, the form is a page, not a popup
  Scenario: The standalone New Task page is not a popup
    When I visit the standalone New Task page
    Then the form should be on the page, not in a popup
