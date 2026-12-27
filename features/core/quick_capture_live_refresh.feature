@core
Feature: Quick Capture - add a task, a note or an event to the record on screen with one shortcut — lists on screen refresh after a Quick add
  Press Alt+T, Alt+N or Alt+E (or use the breadcrumb "+" Quick menu, or Ctrl+K) on any page: a small popup
  opens, already linked to the page's record; type it, Ctrl+Enter, and you are still on the same page.
  Worked examples: openspec/changes/quick-capture-notes-tasks-events/design.md#worked-examples

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is a fund for my company
    And the fund is called "Alpha AIF I"
    And my firm has the employee "Arjun"

  # H26 — Happy path: a Quick add on the tasks list shows in that list, and its stat cards count it,
  # without leaving the page (before, only the Quick view sidebar refreshed)
  Scenario: H26 The tasks list on screen refreshes after a Quick add
    When I open the tasks list
    Then the "Incomplete" task card should show 0
    When I press the key "Alt+t"
    And I type the quick task "Book the LPAC venue"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Task added"
    And the tasks list should show "Book the LPAC venue" without the page reloading
    And the "Incomplete" task card should show 1

  # H27 — Happy path: a Quick add on the notes list shows in that list without leaving the page
  Scenario: H27 The notes list on screen refreshes after a Quick add
    When I open the notes list
    And I press the key "Alt+n"
    And I type the quick note "Kotak asked for the Q3 NAV pack"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Note added"
    And the notes list should show "Kotak asked for the Q3 NAV pack" without the page reloading

  # H28 — Happy path: a Quick add on a fund page with its Calendar tab open shows on that calendar
  Scenario: H28 The fund's calendar on screen refreshes after a Quick add
    When I open the fund's Calendar tab
    And I press the key "Alt+e"
    And I fill the quick event "LPAC call" in 0 days at "09:00"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Event added to Alpha AIF I"
    And the fund's calendar should show "LPAC call" without the page reloading

  # H29 — Happy path: a Quick add on an investor page with its Tasks tab open shows in that tab
  # (its frame is task_list, not tasks_frame - missed at first)
  Scenario: H29 The investor's Tasks tab on screen refreshes after a Quick add
    Given my firm has the investor "Kotak LP" with a note "Met at the AGM"
    When I open the Tasks tab of the investor
    And I press the key "Alt+t"
    And I type the quick task "Send Kotak the side letter"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Task added to Kotak LP"
    And the investor's Tasks tab should show "Send Kotak the side letter" without the page reloading

  # H30 — Happy path: a Quick add note on a contact's page is recorded with that contact (its touch
  # point), so it shows in the contact's Notes tab. It used to land on the LP alone and never showed
  # there, even after a reload.
  Scenario: H30 A Quick add note on a contact's page shows in the contact's Notes tab
    Given my firm has the investor "Kotak LP" with a note "Met at the AGM"
    And the investor has the contact "Rahul Mehta"
    When I open the contact page of "Rahul Mehta"
    And I press the key "Alt+n"
    Then the quick capture popup should open with the chip "Kotak LP"
    And the popup should say it is with "Rahul Mehta"
    When I type the quick note "Rahul wants the Q3 NAV pack"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Note added to Kotak LP"
    And the contact's Notes tab should show "Rahul wants the Q3 NAV pack" without the page reloading
    And the note "Rahul wants the Q3 NAV pack" should be recorded on the investor with the contact "Rahul Mehta"

  # H31 — Happy path: the same for a task, on the contact's Tasks tab
  Scenario: H31 A Quick add task on a contact's page shows in the contact's Tasks tab
    Given my firm has the investor "Kotak LP" with a note "Met at the AGM"
    And the investor has the contact "Rahul Mehta"
    When I open the contact page of "Rahul Mehta"
    And I open the contact's Tasks tab
    And I press the key "Alt+t"
    And I type the quick task "Call Rahul about the side letter"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Task added to Kotak LP"
    And the contact's Tasks tab should show "Call Rahul about the side letter" without the page reloading
    And the task "Call Rahul about the side letter" should be recorded on the investor with the contact "Rahul Mehta"
