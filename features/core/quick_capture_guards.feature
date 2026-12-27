@core
Feature: Quick Capture - add a task, a note or an event to the record on screen with one shortcut — when Quick Capture stays out of the way
  Press Alt+T, Alt+N or Alt+E (or use the breadcrumb "+" Quick menu, or Ctrl+K) on any page: a small popup
  opens, already linked to the page's record; type it, Ctrl+Enter, and you are still on the same page.
  Worked examples: openspec/changes/quick-capture-notes-tasks-events/design.md#worked-examples

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is a fund for my company
    And the fund is called "Alpha AIF I"
    And my firm has the employee "Arjun"

  # E1 — Edge case: typing a "t" in a text box types it; no popup
  Scenario: E1 The T key in a text box is just a letter
    When I type "tt" in the Tags box of the full task form
    Then the Tags box should contain "tt"
    And the quick capture popup should not open

  # E2 — Edge case: another popup is open (the keyboard shortcuts help)
  Scenario: E2 Alt+T does nothing while another popup is open
    When I visit the fund page
    And I open the keyboard shortcuts help and press the key "Alt+t"
    Then the quick capture popup should not open

  # E3 — Edge case: "g" then "t" still goes to the Tasks list
  Scenario: E3 g then t still goes to Tasks
    When I visit the fund page
    And I press "g" then "t"
    Then I should be on the tasks page
    And the quick capture popup should not open

  # E4 — Edge case: a rich-text editor has the focus
  Scenario: E4 Alt+T does nothing in a rich-text editor
    When I click into the task details editor of the full form and press the key "Alt+t"
    Then the quick capture popup should not open

  # E5 — Edge case: Ctrl+T is the browser's own key; the app does not react to it
  Scenario: E5 Ctrl+T does not open the popup
    When I visit the fund page
    And I press the key "Control+t"
    Then the quick capture popup should not open

  # E31 — Edge case: the letter without Alt does nothing. On a list page, which irm-rs draws on staging (RUST=true)
  Scenario: E31 T without Alt does nothing, and a list page shows the Alt keys
    When I open the "/funds" page
    Then the page should come from the app being tested
    When I press the key "t"
    Then the quick capture popup should not open
    When I open the Quick menu
    Then the Quick menu should show the keys "Alt+T, Alt+N, Alt+E"
    When I open the "/funds" page
    And I open the keyboard shortcuts help
    Then the keyboard shortcuts help should list "Alt T, Alt N, Alt E, Alt D"
    When I open the "/funds" page
    And I press the key "Alt+t"
    Then the quick capture popup should open with the chip "Just for me"

  # E13 — Edge case: investor users get neither the Quick menu nor the key
  Scenario: E13 Investors have no Quick Capture
    Given I am acting as an investor
    When I open the funds list as an investor
    And I press the key "Alt+t"
    Then the quick capture popup should not open
    And I should not see the Quick menu

  # E15 — Edge case: an investor's notes list works as it always has
  Scenario: E15 The notes list of an investor is unchanged
    Given my firm has the investor "Kotak Mahindra Trustee" with a note "Annual review call"
    When I open the notes list of the investor
    Then I should see the note "Annual review call"
