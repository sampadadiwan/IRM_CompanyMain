@funds
Feature: Help on every compliance screen
  Every screen says what it is for, what its words mean, and what a button will do before it is pressed.
  Worked examples: openspec/changes/compliance-trust-and-daily-use/business-rules.md (group 7)

  Background:
    Given the Horizon compliance setup

  # H19 — Happy path: every page has its guide: what it is for, what to do, an example and its words
  @javascript
  Scenario: H19 Page guide everywhere
    Given one of everything in compliance
    And I am signed in to compliance as "Meera"
    Then every compliance page opens its own guide

  # H20 — Happy path: no heading, card or field label is left without an explanation
  @javascript
  Scenario: H20 Tooltips everywhere
    Given one of everything in compliance
    And I am signed in to compliance as "Meera"
    Then every heading, card and field label on every compliance page has a tooltip

  # H21 — Happy path: each result, breach status and duty state, with its meaning and what to do
  @javascript
  Scenario: H21 Meanings popup
    Given I am signed in to compliance as "Meera"
    When I open Compliance home
    And I press the link "What do these mean?"
    Then the popup explains "Pass, Breach, Needs review, Could not check, Close to limit, Explained"
    When I open the register page
    And I press the link "What do these mean?"
    Then the popup explains "Open, In progress, Pending approval, Explained, Closed"

  # H22 — Happy path: turning monitoring off says what stops and what is kept; Cancel changes nothing
  @javascript
  Scenario: H22 Before-you-click popup
    Given I am signed in to compliance as "Meera"
    When I open the compliance setup
    And I press "Turn monitoring off"
    Then the confirmation says "Nightly checks stop for every fund"
    And the confirmation says "Nothing is deleted"
    When I cancel the confirmation
    Then monitoring is still on for Horizon
    When I press "Turn monitoring off"
    And I go ahead with the confirmation
    Then the compliance page shows "Turn monitoring on"
    And monitoring is now off for Horizon

  # H22 — Happy path: Run now goes ahead after its popup
  @javascript
  Scenario: H22 Run now says what it will do
    Given the nightly compliance run happens on "2026-12-26"
    And I am signed in to compliance as "Meera"
    When I open the compliance checks of "Horizon Growth Fund I"
    And I press "Run now"
    Then the confirmation says "Breaches may open, reopen or close"
    When I go ahead with the confirmation
    Then the compliance page shows "Running"

  # H22 — Happy path: a published version can't be edited, and the popup says so first
  @javascript
  Scenario: H22 Publish says it is final
    Given Meera has a draft v2 of the fund agreement pack
    And the fund agreement draft has been tested
    And I am signed in to compliance as "Meera"
    When I open the publish tab of the fund agreement draft
    And I choose tomorrow as its start date
    And I press the publish button
    Then the confirmation says "It can’t be edited afterwards"
    When I go ahead with the confirmation
    Then the compliance page shows "Published v2"

  # H22 — Happy path: Retire asks first, then retires (it used to fail after the popup)
  @javascript
  Scenario: H22 Retire a pack
    Given "Nora" is a CapHive super admin
    And I am signed in to compliance as "Nora"
    When I retire the SEBI pack
    Then the SEBI pack is retired

  # E46 — Edge case: the Duties tab inside the hub opens the Duties guide, over the hub
  @javascript
  Scenario: E46 Guide from a hub tab
    Given I am signed in to compliance as "Meera"
    When I open the "Duties" tab of the compliance hub
    And I press the guide button of "duties"
    Then the guide "Duties" is open

  # E47 — Edge case: the fund page has its own guide on the Compliance tab
  @javascript
  Scenario: E47 Guide on the fund page
    Given I am signed in to compliance as "Meera"
    When I open the Compliance tab of the fund page of "Horizon Growth Fund I"
    And I press the guide button of "fund"
    Then the guide "Fund: Compliance tab" is open

  # E48 — Edge case: someone who can't edit is told who can
  @javascript
  Scenario: E48 Viewer's guide
    Given I am signed in to compliance as "Vikram"
    When I open the register page
    And I press the guide button of "register"
    Then the guide names "Meera Test" as someone who can make changes

  # E49 — Edge case: on a 390 px phone the guide fits, and a tooltip opens on a tap
  @javascript
  Scenario: E49 Phone width
    Given I am signed in to compliance as "Meera"
    And my browser is 390 pixels wide
    When I open the register page
    And I press the guide button of "register"
    Then the guide fits the screen
    When I close the guide
    And I tap the tooltip beside the page title
    Then the tooltip says "One row per breach episode"

  # E50 — Edge case: no mouse: a tooltip and a guide open from the keyboard, and the focus comes back
  @javascript
  Scenario: E50 Keyboard
    Given I am signed in to compliance as "Meera"
    When I open the register page
    And I move the focus to the tooltip beside the page title
    Then the tooltip says "One row per breach episode"
    When I open the guide of "register" with the Enter key
    Then the guide "Register" is open
    When I press the Escape key
    Then the focus is back on the guide button of "register"

  # X15 — Error case: a page name that isn't in the list
  @rack_test
  Scenario: X15 Unknown page name
    Given I am signed in to compliance as "Meera"
    Then the help page "unknown" is not found
