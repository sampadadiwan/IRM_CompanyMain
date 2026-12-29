@core
Feature: Quick Capture - add a task, a note or an event to the record on screen with one shortcut — adding a task, note or event
  Press Alt+T, Alt+N or Alt+E (or use the breadcrumb "+" Quick menu, or Ctrl+K) on any page: a small popup
  opens, already linked to the page's record; type it, Ctrl+Enter, and you are still on the same page.
  Worked examples: openspec/changes/quick-capture-notes-tasks-events/design.md#worked-examples

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is a fund for my company
    And the fund is called "Alpha AIF I"
    And my firm has the employee "Arjun"

  # H1 — Happy path: T on a fund page, Tomorrow, assigned to Arjun, Ctrl+Enter; the page is not reloaded
  Scenario: H1 Add a task to a fund with Alt+T
    When I visit the fund page
    And I press the key "Alt+t"
    Then the quick capture popup should open with the chip "Alpha AIF I"
    When I type the quick task "Chase Kotak for signed side letter"
    And I click the due chip "Tomorrow"
    And I assign the quick task to "Arjun"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Task added to Alpha AIF I"
    And I should still be on that fund page
    And a task "Chase Kotak for signed side letter" should be saved on "the fund"
    And it should be due "tomorrow" and assigned to "Arjun"
    And "Arjun" should get the task assigned email
    When I click View on the page alert
    Then I should see the task "Chase Kotak for signed side letter"

  # H2 — Happy path: N on a fund page saves a note on the fund, dated today
  Scenario: H2 Add a note to a fund with Alt+N
    When I visit the fund page
    And I press the key "Alt+n"
    Then the quick capture popup should open with the chip "Alpha AIF I"
    And the "Note" tab should be open
    When I type the quick note "LPAC wants the Q3 valuation memo before the meeting"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Note added to Alpha AIF I"
    And I should still be on that fund page
    And a note "LPAC wants the Q3 valuation memo before the meeting" dated today should be saved on "the fund"

  # H6 — Happy path: pressed Alt+T but meant a note - the text moves to the Note tab
  Scenario: H6 Switching tabs keeps what was typed
    When I visit the fund page
    And I press the key "Alt+t"
    And I type the quick task "Call Meera re LPAC"
    And I switch to the "Note" tab
    Then the "Note" tab should be open
    And the open tab's text box should read "Call Meera re LPAC"
    When I click "Add note" in the popup
    Then the popup should close and the page should say "Note added to Alpha AIF I"
    And a note "Call Meera re LPAC" dated today should be saved on "the fund"
    And no task "Call Meera re LPAC" should be saved

  # H11 — Happy path: Add note in the Quick menu opens the Note tab
  Scenario: H11 Add note from the Quick menu
    When I visit the fund page
    And I open the Quick menu
    And I click "Add note" in the Quick menu
    Then the quick capture popup should open with the chip "Alpha AIF I"
    And the "Note" tab should be open

  # H20 — Happy path: the Note tab's Tags dropdown offers tags already used on notes
  Scenario: H20 Pick a tag from the note tags dropdown
    Given the fund has a note "Earlier LPAC prep" tagged "LPAC, Valuation"
    When I visit the fund page
    And I press the key "Alt+n"
    And I type the quick note "LPAC agenda agreed"
    And I pick the tag "LPAC" from the note tags dropdown
    Then the note tags box should read "LPAC"
    When I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Note added to Alpha AIF I"
    And a note "LPAC agenda agreed" tagged "LPAC" should be saved on "the fund"

  # H17 — Happy path: More options on the Note tab opens the full note form linked to the fund (D11)
  Scenario: H17 More options carries a fund note to the full note form
    When I visit the fund page
    And I press the key "Alt+n"
    And I type the quick note "Waterfall question from the LP"
    And I click "More options" in the popup
    Then the full note form should open linked to "Fund · Alpha AIF I" with "Waterfall question from the LP"
    When I save the full note form
    Then a note "Waterfall question from the LP" dated today should be saved on "the fund"

  # H3 — Happy path: E on a fund page, 15:00 for one hour → 15:00–16:00 on the fund's calendar
  Scenario: H3 Add an event to a fund with Alt+E
    When I visit the fund page
    And I press the key "Alt+e"
    Then the quick capture popup should open with the chip "Alpha AIF I"
    And the "Event" tab should be open
    When I fill the quick event "LPAC call" in 6 days at "15:00"
    And I click the length "1 hour"
    Then the popup should show the event ending at "16:00"
    When I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Event added to Alpha AIF I"
    And I should still be on that fund page
    And an event "LPAC call" from "15:00" to "16:00" should be saved on "the fund"

  # H13 — Happy path: the Ctrl+K palette offers Add task
  Scenario: H13 Add task from the command palette
    When I visit the fund page
    And I search the palette for "add task" and press Enter
    Then the quick capture popup should open with the chip "Alpha AIF I"
    And the "Task" tab should be open

  # H16 — Happy path: the keyboard shortcuts help lists the Quick add keys
  Scenario: H16 The shortcuts help lists Alt+T, N, E, D and Ctrl+Enter
    When I visit the fund page
    And I open the keyboard shortcuts help
    Then the keyboard shortcuts help should list "Quick add, Alt T, Alt N, Alt E, Alt D, Add a task to this page's record, Add a note to this page's record, Add an event to this page's record, Add a document to this page's record, Save (in the Quick add popup"

  # H7 — Happy path: "Next week" means Monday of next week
  Scenario: H7 The Next week chip picks next Monday
    When I visit the fund page
    And I press the key "Alt+t"
    And I click the due chip "Next week"
    Then the due date field should show "next Monday"

  # H8 — Happy path: More options opens the full form with everything typed so far
  Scenario: H8 More options carries the text, date, assignee and record to the full task form
    When I visit the fund page
    And I press the key "Alt+t"
    And I type the quick task "Review the Q3 valuation memo"
    And I click the due chip "Tomorrow"
    And I assign the quick task to "Arjun"
    And I click "More options" in the popup
    Then the full task form should open with "Review the Q3 valuation memo", due "tomorrow", assigned to "Arjun", for the fund

  # H14 — Happy path (performance): opening the popup on a capital call page stays within its query budget
  Scenario: H14 The popup opens within its query budget
    Given the fund has the capital call "Q3 2026 Drawdown"
    And the fund has 5 open tasks and 0 done tasks
    When I open the capital call's own page
    Then pressing "Alt+t" on the capital call page runs at most 40 database queries

  # E10 — Edge case: a long task text moved to the Event tab is cut to the title's 100 characters
  Scenario: E10 Text moved to the event title is cut to 100 characters
    When I visit the fund page
    And I press the key "Alt+t"
    And I type a 140 character task
    And I switch to the "Event" tab
    Then the event title should hold its first 100 characters

  # E11 — Edge case: Esc closes and discards what was typed
  Scenario: E11 Esc discards the popup
    When I visit the fund page
    And I press the key "Alt+t"
    And I type the quick task "Never mind"
    And I press "Escape" in the popup
    Then the quick capture popup should not open
    When I press the key "Alt+t"
    Then the quick capture popup should open with the chip "Alpha AIF I"
    And no task "Never mind" should be saved

  # E12 — Edge case: a double Ctrl+Enter saves once
  Scenario: E12 Pressing Ctrl+Enter twice saves one task
    When I visit the fund page
    And I press the key "Alt+t"
    And I type the quick task "Only once please"
    And I press "Ctrl+Enter" twice quickly in the popup
    Then the popup should close and the page should say "Task added to Alpha AIF I"
    And 1 task "Only once please" should be saved

  # E16 — Edge case: a task due today is not shown as delayed
  Scenario: E16 The Today chip saves a task due today
    When I visit the fund page
    And I press the key "Alt+t"
    And I type the quick task "Sign the drawdown notice"
    And I click the due chip "Today"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Task added to Alpha AIF I"
    And it should not be delayed

  # X1 — Error case: a view-only fund refuses the task; clearing the link saves it as personal
  Scenario: X1 A view-only fund refuses the task and says how to save it instead
    Given I am signed in as an employee who can only view the fund
    When I visit the fund page
    And I press the key "Alt+t"
    And I type the quick task "Chase the custodian"
    And I press "Ctrl+Enter" in the popup
    Then the popup should stay open showing "You can view Alpha AIF I but can't add tasks to it. Pick Just for me in the Linked to menu to save it for yourself."
    And no task "Chase the custodian" should be saved
    When I clear the linked record
    And I click "Add task" in the popup
    Then the popup should close and the page should say "Task added"
    And a task "Chase the custodian" should be saved on "me"

  # X4 — Error case: empty text is refused inside the popup
  Scenario: X4 An empty task is refused
    When I visit the fund page
    And I press the key "Alt+t"
    And I press "Ctrl+Enter" in the popup
    Then the popup should stay open showing "Please type the task."

  # X8 — Error case: an event that ends before it starts is refused inside the popup
  Scenario: X8 An event ending before it starts is refused
    When I visit the fund page
    And I press the key "Alt+e"
    And I fill the quick event "Backwards call" in 3 days at "15:00"
    And I set the quick event to end at "14:00"
    And I click "Add event" in the popup
    Then the popup should stay open showing "must be on or after the start"
    And no event "Backwards call" should be saved
