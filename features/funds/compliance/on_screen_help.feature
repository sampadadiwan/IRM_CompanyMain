@funds
Feature: Help on every compliance screen
  Every screen says what its words mean, and what a button will do before it is pressed.
  Worked examples: openspec/changes/compliance-trust-and-daily-use/business-rules.md (group 7)

  Background:
    Given the Horizon compliance setup

  # The per-page guide button is gone: Key concepts explains the whole (features/funds/key_concepts.feature)
  @javascript
  Scenario: No page has a guide button of its own
    Given one of everything in compliance
    And I am signed in to compliance as "Meera"
    Then no compliance page has a "How this page works" button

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

  # E49 — Edge case: on a 390 px phone the popup fits, and a tooltip opens on a tap
  @javascript
  Scenario: E49 Phone width
    Given I am signed in to compliance as "Meera"
    And my browser is 390 pixels wide
    When I open the register page
    And I press the link "What do these mean?"
    Then the help popup fits the screen
    When I close the help popup
    And I tap the tooltip beside the page title
    Then the tooltip says "One row per breach episode"

  # E50 — Edge case: no mouse: a tooltip and a popup open from the keyboard, and the focus comes back
  @javascript
  Scenario: E50 Keyboard
    Given I am signed in to compliance as "Meera"
    When I open the register page
    And I move the focus to the tooltip beside the page title
    Then the tooltip says "One row per breach episode"
    When I open the meanings of "statuses" with the Enter key
    Then the popup explains "Open, In progress, Pending approval, Explained, Closed"
    When I press the Escape key
    Then the focus is back on the meanings button of "statuses"

  # X15 — Error case: a page name that isn't in the list
  @rack_test
  Scenario: X15 Unknown page name
    Given I am signed in to compliance as "Meera"
    Then the help page "unknown" is not found
