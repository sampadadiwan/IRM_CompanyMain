@core @security
Feature: Quick Capture security - the popup and its saves never reach records the user can't open
  Each scenario changes what the browser sends (a hidden field, the popup's address) the way a
  tampered request would, and checks the server refuses it.
  Worked examples: openspec/changes/quick-capture-notes-tasks-events/design.md#worked-examples

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is a fund for my company
    And the fund is called "Alpha AIF I"
    And another firm has a fund "Gamma Fund"

  # X2 — Error case: the popup's hidden record fields pointed at another firm's fund are refused
  @security
  Scenario: X2 A task aimed at another firm's fund is refused
    When I visit the fund page
    And I press the key "Alt+t"
    And I type the quick task "Peek at Gamma"
    And I point the popup at the other firm's fund behind the screen
    And I click "Add task" in the popup
    Then the popup should stay open showing "You can't add tasks to that record. Pick Just for me in the Linked to menu to save it for yourself."
    And the popup should not name "Gamma Fund"
    And no task "Peek at Gamma" should be saved

  # X3 — Error case: a record type that is not on the allow-list is ignored
  @security
  Scenario Outline: X3 The popup ignores a record type it may not attach to
    When I open the quick capture popup address with owner "<type>" and id "<id>"
    Then the quick capture popup should open with the chip "Just for me"

    Examples:
      | type    | id |
      | Kernel  | 1  |
      | User    | 1  |
      | Fund    | x1 |

  # E14 — Edge case: another firm's fund slipped into the breadcrumb trail is not offered
  @security
  Scenario: E14 The change list leaves out another firm's fund
    Given the fund has the capital call "Q3 2026 Drawdown"
    When I open the quick capture popup address for the capital call with the other firm's fund in its trail
    Then the quick capture popup should open with the chip "Q3 2026 Drawdown"
    And the change list should offer "Alpha AIF I"
    And the change list should not offer "Gamma Fund"

  # X7 — Error case: an investor opening the popup address directly is refused
  @security
  Scenario: X7 Investors are refused the popup even by its address
    Given I am acting as an investor
    When I open the quick capture popup address with owner "Fund" and id "1"
    Then I should see the access denied message

  # X5 — Error case: a note aimed at a fund of my own firm that I cannot open is refused (D10),
  # without naming that fund
  @security
  Scenario: X5 A note aimed at a fund I cannot open is refused
    Given my firm also has the fund "Delta Fund" that I cannot open
    And I am signed in as an employee with access to the fund only
    When I visit the fund page
    And I press the key "Alt+n"
    And I type the quick note "Peek at Delta"
    And I point the note at the fund I cannot open behind the screen
    And I click "Add note" in the popup
    Then the popup should stay open showing "You can't add notes to that record. Pick Just for me in the Linked to menu to save it for yourself."
    And the popup should not name "Delta Fund"
    And no note "Peek at Delta" should be saved

  # X6 — Error case: an event aimed at another firm's fund is refused, without naming it
  @security
  Scenario: X6 An event aimed at another firm's fund is refused
    When I visit the fund page
    And I press the key "Alt+e"
    And I fill the quick event "Peek at Gamma" in 2 days at "11:00"
    And I point the event at the other firm's fund behind the screen
    And I click "Add event" in the popup
    Then the popup should stay open showing "You can't add events to that record. Pick Just for me in the Linked to menu to put it on the firm calendar."
    And the popup should not name "Gamma Fund"
    And no event "Peek at Gamma" should be saved

  # X9 — Error case: Quick view of another firm's fund by its address shows nothing of it
  @security
  Scenario: X9 Quick view refuses another firm's fund
    When I open the Quick view address for the other firm's fund
    Then Quick view should say it can't show the record

  # X10 — Error case: another firm's company can't be linked (companies are linkable only as your own firm)
  @security
  Scenario: X10 Another firm's company is not offered as the linked record
    When I open the quick capture popup address for the other firm's company
    Then the quick capture popup should open with the chip "Just for me"

  # DOC-X5 — Error case: a document aimed at another firm's fund is refused, without naming it
  @security
  Scenario: DOC-X5 A document aimed at another firm's fund is refused
    When I visit the fund page
    And I press the key "Alt+d"
    And I choose the quick document file "CashFlow.xlsx"
    And I point the document at the other firm's fund behind the screen
    And I click "Add document" in the popup
    Then the popup should stay open showing "You can't add documents to that record."
    And the popup should not name "Gamma Fund"
    And no document "CashFlow" should be saved

  # DOC-X6 — Error case: a folder that isn't the record's own is refused
  @security
  Scenario: DOC-X6 A document aimed at another firm's folder is refused
    Given the fund has the documents subfolder "LPAC"
    When I visit the fund page
    And I press the key "Alt+d"
    And I choose the quick document file "CashFlow.xlsx"
    And I point the document at the other firm's folder behind the screen
    And I click "Add document" in the popup
    Then the popup should stay open showing "That folder isn't one of Alpha AIF I's folders."
    And no document "CashFlow" should be saved

  # DOC-X7 — Error case: private documents stay out of the picker and Quick view for staff who aren't admins
  @security
  Scenario: DOC-X7 Private folders and their documents are hidden from other staff
    Given the fund has the documents subfolder "LPAC"
    And the fund has the private documents subfolder "Board only" holding "Exit plan"
    And the fund has the document "Board minutes"
    And I am signed in as an employee who can only view the fund
    When I visit the fund page
    And I open Quick view
    Then the Quick view "Documents" section should list, in order, "Board minutes"
    When I click "Add" in the Quick view "Documents" section
    Then the quick document folders should include "LPAC" but not "Board only"
    And the popup should not name "Board only"
