@core
Feature: Quick Capture - add a task, a note or an event to the record on screen with one shortcut — which record the item is linked to
  Press Alt+T, Alt+N or Alt+E (or use the breadcrumb "+" Quick menu, or Ctrl+K) on any page: a small popup
  opens, already linked to the page's record; type it, Ctrl+Enter, and you are still on the same page.
  Worked examples: openspec/changes/quick-capture-notes-tasks-events/design.md#worked-examples

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is a fund for my company
    And the fund is called "Alpha AIF I"
    And my firm has the employee "Arjun"

  # E23 — Edge case: a contact belongs to its LP only - "Just for me" drops it
  Scenario: E23 Clearing the linked record on a contact's page drops the contact
    Given my firm has the investor "Kotak LP" with a note "Met at the AGM"
    And the investor has the contact "Rahul Mehta"
    When I open the contact page of "Rahul Mehta"
    And I press the key "Alt+n"
    And I clear the linked record
    Then the popup should not say it is with "Rahul Mehta"
    When I type the quick note "Book the dentist"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Note added"
    And a note "Book the dentist" dated today should be saved on "me"
    And the note "Book the dentist" should be recorded with no contact

  # H24 — Happy path: a task linked to an approval
  Scenario: H24 Add a task to an approval
    Given approvals are switched on for my firm and me
    And there is an approval "title=Board consent for the LPAC" for the entity
    When I open the quick capture popup address for the approval
    Then the quick capture popup should be linked to the approval
    When I type the quick task "Chase the two pending approvers"
    And I click "Add task" in the popup
    Then the task "Chase the two pending approvers" should be saved on the approval

  # H25 — Happy path: a task linked to a valuation
  Scenario: H25 Add a task to a valuation
    Given there is a valuation for the fund
    When I open the quick capture popup address for the valuation
    Then the quick capture popup should be linked to the valuation
    When I type the quick task "Get the valuer's sign-off"
    And I click "Add task" in the popup
    Then the task "Get the valuer's sign-off" should be saved on the valuation

  # E22 — Edge case: the company page links the company itself; the message names it
  Scenario: E22 A task on my company's page
    When I open my company's page
    And I press the key "Alt+t"
    Then the quick capture popup should be linked to the company
    When I type the quick task "Renew the SEBI registration"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say the task was added to my company
    And the task "Renew the SEBI registration" should be saved on the company

  # H4 — Happy path: on a capital call page the chip is the capital call, not its fund
  Scenario: H4 A capital call page links the capital call
    Given the fund has the capital call "Q3 2026 Drawdown"
    When I open the capital call's own page
    And I press the key "Alt+t"
    Then the quick capture popup should open with the chip "Q3 2026 Drawdown"

  # H5 — Happy path: the chip switches to the fund from the capital call's breadcrumb trail
  Scenario: H5 Switch the linked record to the fund in the breadcrumb trail
    Given the fund has the capital call "Q3 2026 Drawdown"
    When I open the capital call's own page
    And I press the key "Alt+t"
    And I change the linked record to "Alpha AIF I"
    And I type the quick task "Ask the fund accountant for the call notice"
    And I click "Add task" in the popup
    Then the popup should close and the page should say "Task added to Alpha AIF I"
    And I should still be on that capital_call page
    And a task "Ask the fund accountant for the call notice" should be saved on "the fund"

  # H9 — Happy path: the Quick menu on a fund lists Add task with its key and the fund's open tasks
  Scenario: H9 The Quick menu on a fund page
    Given the fund has 2 open tasks and 1 done task
    When I visit the fund page
    And I open the Quick menu
    Then the Quick menu should list "Add task, Add note, Add event, Quick view"
    When I click "Add task" in the Quick menu
    Then the quick capture popup should open with the chip "Alpha AIF I"

  # H10 — Happy path: clearing the chip saves a personal task
  Scenario: H10 Clear the link to save a task just for me
    When I visit the fund page
    And I press the key "Alt+t"
    And I clear the linked record
    Then the quick capture popup should open with the chip "Just for me"
    When I type the quick task "Book travel for the LPAC"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Task added"
    And a task "Book travel for the LPAC" should be saved on "me"

  # E6 — Edge case: a list page has no single record, so the task is personal
  Scenario: E6 On a list page the popup is just for me
    When I open the funds list
    And I press the key "Alt+t"
    Then the quick capture popup should open with the chip "Just for me"
    When I press "Escape" in the popup
    And I open the Quick menu
    Then the Quick menu should not list "Quick view"

  # E7 — Edge case: the page's own record can't be attached (a task); its trail offers the fund
  Scenario: E7 A page whose record is not attachable offers the breadcrumb fund
    Given I have a task on the fund called "Old follow-up"
    When I open the page of my task on the fund
    And I press the key "Alt+t"
    Then the quick capture popup should open with the chip "Just for me"
    And the change list should offer "Alpha AIF I"

  # E8 — Edge case: a record's edit page links that record
  Scenario: E8 The fund edit page links the fund
    When I open the fund edit page
    And I press the key "Alt+t"
    Then the quick capture popup should open with the chip "Alpha AIF I"

  # E9 — Edge case: a name with HTML in it shows as text
  Scenario: E9 A record name with HTML shows as text in the chip
    Given the fund is called "<b>Bold</b> Fund"
    When I visit the fund page
    And I press the key "Alt+t"
    Then the quick capture popup should open with the chip "<b>Bold</b> Fund"
