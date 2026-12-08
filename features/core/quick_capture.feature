@core @slow
Feature: Quick Capture - add a task, a note or an event to the record on screen with one key
  Press T, N or E (or use the breadcrumb "+" Quick menu, or Ctrl+K) on any page: a small popup
  opens, already linked to the page's record; type it, Ctrl+Enter, and you are still on the same page.
  Worked examples: openspec/changes/quick-capture-notes-tasks-events/design.md#worked-examples

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is a fund for my company
    And the fund is called "Alpha AIF I"
    And my firm has the employee "Arjun"

  # H1 — Happy path: T on a fund page, Tomorrow, assigned to Arjun, Ctrl+Enter; the page is not reloaded
  Scenario: H1 Add a task to a fund with the T key
    When I visit the fund page
    And I press the key "t"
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
  Scenario: H2 Add a note to a fund with the N key
    When I visit the fund page
    And I press the key "n"
    Then the quick capture popup should open with the chip "Alpha AIF I"
    And the "Note" tab should be open
    When I type the quick note "LPAC wants the Q3 valuation memo before the meeting"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Note added to Alpha AIF I"
    And I should still be on that fund page
    And a note "LPAC wants the Q3 valuation memo before the meeting" dated today should be saved on "the fund"

  # H6 — Happy path: pressed T but meant a note - the text moves to the Note tab
  Scenario: H6 Switching tabs keeps what was typed
    When I visit the fund page
    And I press the key "t"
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

  # H12 — Happy path: a note added to a fund shows in Quick view, and See all lists the fund's notes
  # (a fund was not a notes filter before)
  Scenario: H12 Quick view lists the fund's notes and See all opens them
    When I visit the fund page
    And I press the key "n"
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

  # H20 — Happy path: the Note tab's Tags dropdown offers tags already used on notes
  Scenario: H20 Pick a tag from the note tags dropdown
    Given the fund has a note "Earlier LPAC prep" tagged "LPAC, Valuation"
    When I visit the fund page
    And I press the key "n"
    And I type the quick note "LPAC agenda agreed"
    And I pick the tag "LPAC" from the note tags dropdown
    Then the note tags box should read "LPAC"
    When I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Note added to Alpha AIF I"
    And a note "LPAC agenda agreed" tagged "LPAC" should be saved on "the fund"

  # H21 — Happy path: a Quick add from the open sidebar shows up in it straight away
  Scenario: H21 Quick view refreshes after a Quick add
    When I visit the fund page
    And I open Quick view
    Then the Quick view "Tasks" section should say "No open tasks. Press T to add one."
    When I click "Add" in the Quick view "Tasks" section
    And I type the quick task "Send the LPAC pack"
    And I press "Ctrl+Enter" in the popup
    Then the Quick view "Tasks" section should list, in order, "Send the LPAC pack"

  # H26 — Happy path: a Quick add on the tasks list shows in that list, and its stat cards count it,
  # without leaving the page (before, only the Quick view sidebar refreshed)
  Scenario: H26 The tasks list on screen refreshes after a Quick add
    When I open the tasks list
    Then the "Incomplete" task card should show 0
    When I press the key "t"
    And I type the quick task "Book the LPAC venue"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Task added"
    And the tasks list should show "Book the LPAC venue" without the page reloading
    And the "Incomplete" task card should show 1

  # H27 — Happy path: a Quick add on the notes list shows in that list without leaving the page
  Scenario: H27 The notes list on screen refreshes after a Quick add
    When I open the notes list
    And I press the key "n"
    And I type the quick note "Kotak asked for the Q3 NAV pack"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Note added"
    And the notes list should show "Kotak asked for the Q3 NAV pack" without the page reloading

  # H28 — Happy path: a Quick add on a fund page with its Calendar tab open shows on that calendar
  Scenario: H28 The fund's calendar on screen refreshes after a Quick add
    When I open the fund's Calendar tab
    And I press the key "e"
    And I fill the quick event "LPAC call" in 0 days at "09:00"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Event added to Alpha AIF I"
    And the fund's calendar should show "LPAC call" without the page reloading

  # H29 — Happy path: a Quick add on an investor page with its Tasks tab open shows in that tab
  # (its frame is task_list, not tasks_frame - missed at first)
  Scenario: H29 The investor's Tasks tab on screen refreshes after a Quick add
    Given my firm has the investor "Kotak LP" with a note "Met at the AGM"
    When I open the Tasks tab of the investor
    And I press the key "t"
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
    And I press the key "n"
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
    And I press the key "t"
    And I type the quick task "Call Rahul about the side letter"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Task added to Kotak LP"
    And the contact's Tasks tab should show "Call Rahul about the side letter" without the page reloading
    And the task "Call Rahul about the side letter" should be recorded on the investor with the contact "Rahul Mehta"

  # E23 — Edge case: a contact belongs to its LP only - "Just for me" drops it
  Scenario: E23 Clearing the linked record on a contact's page drops the contact
    Given my firm has the investor "Kotak LP" with a note "Met at the AGM"
    And the investor has the contact "Rahul Mehta"
    When I open the contact page of "Rahul Mehta"
    And I press the key "n"
    And I clear the linked record
    Then the popup should not say it is with "Rahul Mehta"
    When I type the quick note "Book the dentist"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Note added"
    And a note "Book the dentist" dated today should be saved on "me"
    And the note "Book the dentist" should be recorded with no contact

  # H17 — Happy path: More options on the Note tab opens the full note form linked to the fund (D11)
  Scenario: H17 More options carries a fund note to the full note form
    When I visit the fund page
    And I press the key "n"
    And I type the quick note "Waterfall question from the LP"
    And I click "More options" in the popup
    Then the full note form should open linked to "Fund · Alpha AIF I" with "Waterfall question from the LP"
    When I save the full note form
    Then a note "Waterfall question from the LP" dated today should be saved on "the fund"

  # H3 — Happy path: E on a fund page, 15:00 for one hour → 15:00–16:00 on the fund's calendar
  Scenario: H3 Add an event to a fund with the E key
    When I visit the fund page
    And I press the key "e"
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
  Scenario: H16 The shortcuts help lists T, N, E and Ctrl+Enter
    When I visit the fund page
    And I open the keyboard shortcuts help
    Then the keyboard shortcuts help should list "Quick add, Add a task to this page's record, Add a note to this page's record, Add an event to this page's record, Save (in the Quick add popup"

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
    And I press the key "t"
    Then the quick capture popup should be linked to the company
    When I type the quick task "Renew the SEBI registration"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say the task was added to my company
    And the task "Renew the SEBI registration" should be saved on the company

  # H4 — Happy path: on a capital call page the chip is the capital call, not its fund
  Scenario: H4 A capital call page links the capital call
    Given the fund has the capital call "Q3 2026 Drawdown"
    When I open the capital call's own page
    And I press the key "t"
    Then the quick capture popup should open with the chip "Q3 2026 Drawdown"

  # H5 — Happy path: the chip switches to the fund from the capital call's breadcrumb trail
  Scenario: H5 Switch the linked record to the fund in the breadcrumb trail
    Given the fund has the capital call "Q3 2026 Drawdown"
    When I open the capital call's own page
    And I press the key "t"
    And I change the linked record to "Alpha AIF I"
    And I type the quick task "Ask the fund accountant for the call notice"
    And I click "Add task" in the popup
    Then the popup should close and the page should say "Task added to Alpha AIF I"
    And I should still be on that capital_call page
    And a task "Ask the fund accountant for the call notice" should be saved on "the fund"

  # H7 — Happy path: "Next week" means Monday of next week
  Scenario: H7 The Next week chip picks next Monday
    When I visit the fund page
    And I press the key "t"
    And I click the due chip "Next week"
    Then the due date field should show "next Monday"

  # H8 — Happy path: More options opens the full form with everything typed so far
  Scenario: H8 More options carries the text, date, assignee and record to the full task form
    When I visit the fund page
    And I press the key "t"
    And I type the quick task "Review the Q3 valuation memo"
    And I click the due chip "Tomorrow"
    And I assign the quick task to "Arjun"
    And I click "More options" in the popup
    Then the full task form should open with "Review the Q3 valuation memo", due "tomorrow", assigned to "Arjun", for the fund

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
    And I press the key "t"
    And I clear the linked record
    Then the quick capture popup should open with the chip "Just for me"
    When I type the quick task "Book travel for the LPAC"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Task added"
    And a task "Book travel for the LPAC" should be saved on "me"

  # H14 — Happy path (performance): opening the popup on a capital call page stays within its query budget
  Scenario: H14 The popup opens within its query budget
    Given the fund has the capital call "Q3 2026 Drawdown"
    And the fund has 5 open tasks and 0 done tasks
    When I open the capital call's own page
    Then pressing "t" on the capital call page runs at most 40 database queries

  # H15 — Happy path (performance): the Quick view sidebar stays within its query budget
  Scenario: H15 Quick view loads within its query budget
    Given the fund has 12 open tasks and 6 done tasks
    When I visit the fund page
    Then opening Quick view runs at most 20 database queries

  # E1 — Edge case: typing a "t" in a text box types it; no popup
  Scenario: E1 The T key in a text box is just a letter
    When I type "tt" in the Tags box of the full task form
    Then the Tags box should contain "tt"
    And the quick capture popup should not open

  # E2 — Edge case: another popup is open (the keyboard shortcuts help)
  Scenario: E2 T does nothing while another popup is open
    When I visit the fund page
    And I open the keyboard shortcuts help and press the key "t"
    Then the quick capture popup should not open

  # E3 — Edge case: "g" then "t" still goes to the Tasks list
  Scenario: E3 g then t still goes to Tasks
    When I visit the fund page
    And I press "g" then "t"
    Then I should be on the tasks page
    And the quick capture popup should not open

  # E4 — Edge case: a rich-text editor has the focus
  Scenario: E4 T in a rich-text editor is just a letter
    When I click into the task details editor of the full form and press the key "t"
    Then the quick capture popup should not open

  # E5 — Edge case: Ctrl+T is the browser's own key; the app does not react to it
  Scenario: E5 Ctrl+T does not open the popup
    When I visit the fund page
    And I press the key "Control+t"
    Then the quick capture popup should not open

  # E6 — Edge case: a list page has no single record, so the task is personal
  Scenario: E6 On a list page the popup is just for me
    When I open the funds list
    And I press the key "t"
    Then the quick capture popup should open with the chip "Just for me"
    When I press "Escape" in the popup
    And I open the Quick menu
    Then the Quick menu should not list "Quick view"

  # E7 — Edge case: the page's own record can't be attached (a task); its trail offers the fund
  Scenario: E7 A page whose record is not attachable offers the breadcrumb fund
    Given I have a task on the fund called "Old follow-up"
    When I open the page of my task on the fund
    And I press the key "t"
    Then the quick capture popup should open with the chip "Just for me"
    And the change list should offer "Alpha AIF I"

  # E8 — Edge case: a record's edit page links that record
  Scenario: E8 The fund edit page links the fund
    When I open the fund edit page
    And I press the key "t"
    Then the quick capture popup should open with the chip "Alpha AIF I"

  # E9 — Edge case: a name with HTML in it shows as text
  Scenario: E9 A record name with HTML shows as text in the chip
    Given the fund is called "<b>Bold</b> Fund"
    When I visit the fund page
    And I press the key "t"
    Then the quick capture popup should open with the chip "<b>Bold</b> Fund"

  # E10 — Edge case: a long task text moved to the Event tab is cut to the title's 100 characters
  Scenario: E10 Text moved to the event title is cut to 100 characters
    When I visit the fund page
    And I press the key "t"
    And I type a 140 character task
    And I switch to the "Event" tab
    Then the event title should hold its first 100 characters

  # E11 — Edge case: Esc closes and discards what was typed
  Scenario: E11 Esc discards the popup
    When I visit the fund page
    And I press the key "t"
    And I type the quick task "Never mind"
    And I press "Escape" in the popup
    Then the quick capture popup should not open
    When I press the key "t"
    Then the quick capture popup should open with the chip "Alpha AIF I"
    And no task "Never mind" should be saved

  # E12 — Edge case: a double Ctrl+Enter saves once
  Scenario: E12 Pressing Ctrl+Enter twice saves one task
    When I visit the fund page
    And I press the key "t"
    And I type the quick task "Only once please"
    And I press "Ctrl+Enter" twice quickly in the popup
    Then the popup should close and the page should say "Task added to Alpha AIF I"
    And 1 task "Only once please" should be saved

  # E13 — Edge case: investor users get neither the Quick menu nor the key
  Scenario: E13 Investors have no Quick Capture
    Given I am acting as an investor
    When I open the funds list as an investor
    And I press the key "t"
    Then the quick capture popup should not open
    And I should not see the Quick menu

  # E15 — Edge case: an investor's notes list works as it always has
  Scenario: E15 The notes list of an investor is unchanged
    Given my firm has the investor "Kotak Mahindra Trustee" with a note "Annual review call"
    When I open the notes list of the investor
    Then I should see the note "Annual review call"

  # E17 — Edge case: a record with nothing on it shows each section's empty message
  Scenario: E17 Quick view of a record with no tasks, notes or events
    When I visit the fund page
    And I open Quick view
    Then the Quick view "Tasks" section should say "No open tasks. Press T to add one."
    And the Quick view "Notes" section should say "No notes yet. Press N to add one."
    And the Quick view "Upcoming events" section should say "Nothing coming up. Press E to add an event."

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
    And I press the key "t"
    And I type the quick task "Collect the address proof"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Task added to A Singh and Co"
    And the task "Collect the address proof" should be stored on the KYC under its base type
    When I open Quick view
    Then the Quick view "Tasks" section should list, in order, "Collect the address proof"

  # E21 — Edge case: T / N / E still work with Quick view open, and what they add shows in it
  Scenario: E21 Quick add keys work while Quick view is open
    When I visit the fund page
    And I open Quick view
    And I press the key "n"
    And I type the quick note "Spoke to the custodian"
    And I press "Ctrl+Enter" in the popup
    Then the Quick view "Notes" section should list, in order, "Spoke to the custodian"

  # E16 — Edge case: a task due today is not shown as delayed
  Scenario: E16 The Today chip saves a task due today
    When I visit the fund page
    And I press the key "t"
    And I type the quick task "Sign the drawdown notice"
    And I click the due chip "Today"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Task added to Alpha AIF I"
    And it should not be delayed

  # X1 — Error case: a view-only fund refuses the task; clearing the link saves it as personal
  Scenario: X1 A view-only fund refuses the task and says how to save it instead
    Given I am signed in as an employee who can only view the fund
    When I visit the fund page
    And I press the key "t"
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
    And I press the key "t"
    And I press "Ctrl+Enter" in the popup
    Then the popup should stay open showing "Please type the task."

  # X8 — Error case: an event that ends before it starts is refused inside the popup
  Scenario: X8 An event ending before it starts is refused
    When I visit the fund page
    And I press the key "e"
    And I fill the quick event "Backwards call" in 3 days at "15:00"
    And I set the quick event to end at "14:00"
    And I click "Add event" in the popup
    Then the popup should stay open showing "must be on or after the start"
    And no event "Backwards call" should be saved
