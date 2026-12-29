@core
Feature: Quick Capture - add a task, a note or an event to the record on screen with one shortcut — the Quick view sidebar
  Press Alt+T, Alt+N or Alt+E (or use the breadcrumb "+" Quick menu, or Ctrl+K) on any page: a small popup
  opens, already linked to the page's record; type it, Ctrl+Enter, and you are still on the same page.
  Worked examples: openspec/changes/quick-capture-notes-tasks-events/design.md#worked-examples

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is a fund for my company
    And the fund is called "Alpha AIF I"
    And my firm has the employee "Arjun"

  # H12 — Happy path: a note added to a fund shows in Quick view, and See all lists the fund's notes
  # (a fund was not a notes filter before)
  Scenario: H12 Quick view lists the fund's notes and See all opens them
    When I visit the fund page
    And I press the key "Alt+n"
    And I type the quick note "Custodian confirmed the bank change"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Note added to Alpha AIF I"
    When I open Quick view
    Then the Quick view "Notes" section should list, in order, "Custodian confirmed the bank change"
    When I click "See all (1)" in the Quick view "Notes" section
    Then I should see the note "Custodian confirmed the bank change"

  # H18 — Happy path: Quick view shows the 5 open tasks due soonest; done tasks are left out
  Scenario: H18 Quick view lists the 5 open tasks due soonest
    Given the fund has open tasks due in "9, 3, 1, 12, 5, 2, 7" days and 1 done task
    When I visit the fund page
    And I open Quick view
    Then the Quick view "Tasks" section should list, in order, "Task due +1, Task due +2, Task due +3, Task due +5, Task due +7"
    And the Quick view "Tasks" section should say "7 open"
    And the Quick view "Tasks" section should say "See all (7)"

  # H19 — Happy path: Quick view shows the next 5 events, soonest first; past events are left out
  Scenario: H19 Quick view lists the next 5 upcoming events
    Given the fund has events in "-2, 4, 1, 10, 6, 2, 8" days
    When I visit the fund page
    And I open Quick view
    Then the Quick view "Upcoming events" section should list, in order, "Event 1, Event 2, Event 4, Event 6, Event 8"
    And the Quick view "Upcoming events" section should say "6 upcoming"

  # H21 — Happy path: a Quick add from the open sidebar shows up in it straight away
  Scenario: H21 Quick view refreshes after a Quick add
    When I visit the fund page
    And I open Quick view
    Then the Quick view "Tasks" section should say "No open tasks. Press Alt+T to add one."
    When I click "Add" in the Quick view "Tasks" section
    And I type the quick task "Send the LPAC pack"
    And I press "Ctrl+Enter" in the popup
    Then the Quick view "Tasks" section should list, in order, "Send the LPAC pack"

  # H22 — Happy path: a fund's deadlines in the next 30 days show in Quick view (they left the + menu)
  Scenario: H22 Quick view lists the fund's coming deadlines
    Given the fund has the capital call "Q3 2026 Drawdown"
    When I visit the fund page
    And I open Quick view
    Then the Quick view fund deadlines should list "Capital call due: Q3 2026 Drawdown"

  # H23 — Happy path: Q opens Quick view, and Q again closes it
  Scenario: H23 The Q key opens and closes Quick view
    When I visit the fund page
    And I press the key "q"
    Then Quick view should be open
    When I press the key "q"
    Then Quick view should be closed

  # H15 — Happy path (performance): the Quick view sidebar stays within its query budget
  Scenario: H15 Quick view loads within its query budget
    Given the fund has 12 open tasks and 6 done tasks
    When I visit the fund page
    Then opening Quick view runs at most 20 database queries

  # E17 — Edge case: a record with nothing on it shows each section's empty message
  Scenario: E17 Quick view of a record with no tasks, notes or events
    When I visit the fund page
    And I open Quick view
    Then the Quick view "Tasks" section should say "No open tasks. Press Alt+T to add one."
    And the Quick view "Notes" section should say "No notes yet. Press Alt+N to add one."
    And the Quick view "Upcoming events" section should say "Nothing coming up. Press Alt+E to add an event."

  # E18 — Edge case: Esc closes Quick view even when the focus is on the page
  Scenario: E18 Esc closes Quick view
    When I visit the fund page
    And I open Quick view
    And I press Escape on the page
    Then Quick view should be closed

  # E19 — Edge case: Q on a list page (no record) does nothing
  Scenario: E19 Q does nothing on a list page
    When I open the funds list
    And I press the key "q"
    Then Quick view should be closed

  # E20 — Edge case: a record stored as a subclass (an Individual KYC) is linked by its base type,
  # so the task shows in Quick view and the KYC's own lists
  Scenario: E20 A quick task on an Individual KYC shows in its Quick view
    Given my firm has the investor "A Singh and Co" with a note "Intro call"
    And the investor has an individual KYC "A Singh and Co"
    When I open the individual KYC's page
    And I press the key "Alt+t"
    And I type the quick task "Collect the address proof"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Task added to A Singh and Co"
    And the task "Collect the address proof" should be stored on the KYC under its base type
    When I open Quick view
    Then the Quick view "Tasks" section should list, in order, "Collect the address proof"

  # E21 — Edge case: Alt+T / N / E still work with Quick view open, and what they add shows in it
  Scenario: E21 Quick add keys work while Quick view is open
    When I visit the fund page
    And I open Quick view
    And I press the key "Alt+n"
    And I type the quick note "Spoke to the custodian"
    And I press "Ctrl+Enter" in the popup
    Then the Quick view "Notes" section should list, in order, "Spoke to the custodian"
