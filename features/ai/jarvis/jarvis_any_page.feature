# add-jarvis-voice-spike § 9 — Jarvis on any page: Alt+J opens it and "this" means the record the page shows. The browser runs
# the real panel script against the scripted Gemini stand-in; nothing reaches Google. Worked examples: business-rules.md
# (H9–H11, E25–E28, X22–X24).
@jarvis @ai
Feature: Jarvis on any page

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital has the fund "Fund II" with the capital call "Call 4"

  # H9 — Happy path: on a capital call's page Alt+J opens the panel and starts Jarvis
  @javascript
  Scenario: Alt+J opens Jarvis on a record page
    Given Meera visits the page of the capital call "Call 4"
    Then Jarvis is closed
    When Meera presses Alt+J
    Then Jarvis is open and listening

  # On top of the page and as wide as it, like the dashboard's card (owner, 2026-12-27: it was a small window in the corner)
  @javascript
  Scenario: Jarvis opens at the top of the page, full width
    Given Meera visits the page of the capital call "Call 4"
    Then Jarvis is closed
    When Meera presses Alt+J
    Then Jarvis is open and listening
    And Jarvis sits above the page's content and is as wide as it

  # H10 — Happy path: the model is told which call Meera is looking at, and how to narrow its lookups to it
  @javascript
  Scenario: The model is told the page's record
    Given Meera visits the page of the capital call "Call 4"
    When Meera presses Alt+J
    Then Jarvis is open and listening
    And the instruction given to Gemini names the call "Call 4" and its id

  # H11 — Happy path: the dashboard keeps its one card and Alt+J drives it
  @javascript
  Scenario: Dashboard has one panel
    Given Meera opens the dashboard
    Then the page has exactly one Jarvis panel and it is the dashboard card
    When Meera presses Alt+J
    Then the panel state is "Listening"
    And Meera has 1 open Jarvis session

  # E25 — Edge case: Alt+J with the cursor in a text field is left alone
  @javascript
  Scenario: Alt+J in a text field
    Given Meera visits the page of the capital call "Call 4"
    And Meera has the cursor in a text field on the page
    When Meera presses Alt+J
    Then Jarvis is closed
    And Meera has 0 open Jarvis session

  # E26 — Edge case: Alt+J again ends the session and closes the panel. Escape does not (owner, Dec 19, 2026: "Escape should not close the
  # jarvis window" — Esc closes a modal or dropdown on the page, and it ended the sitting with it)
  @javascript
  Scenario: Ending from the keyboard
    Given Meera visits the page of the capital call "Call 4"
    And Meera presses Alt+J
    And Jarvis is open and listening
    When Meera presses Escape
    Then Jarvis is open and listening
    And Meera has 1 open Jarvis session
    When Meera presses Alt+J
    Then Jarvis is closed
    And Meera has 0 open Jarvis session

  # E27 — Edge case: a list has no record, so Jarvis is told only the screen's name
  @javascript
  Scenario: A list page
    Given Meera visits the capital calls list
    When Meera presses Alt+J
    Then Jarvis is open and listening
    And the instruction given to Gemini includes "screen"
    And the instruction given to Gemini does not include "(record_type"

  # E28 — Edge case: a deal's page names the deal lookups, narrowed to this deal
  @rack_test
  Scenario: Deal page
    When Meera starts Jarvis from the page of the deal "Series B"
    Then the instruction answer includes "looking at the deal \"Series B\""
    And the instruction answer includes "Use list_deal_pipeline with deal_id:"
    And the instruction answer does not include "No lookup is available for deal records"

  # X22 — Error case: another firm's record, or an id that does not exist, gives no record reference
  @rack_test
  Scenario Outline: Record the user may not see
    Given "Other Capital" has the capital call "Their call" in the fund "Fund Z"
    When <starts>
    Then Jarvis answers 201
    And the instruction answer does not include "Their call"
    And the instruction answer does not include "looking at"

    Examples:
      | starts                                                |
      | Meera starts Jarvis claiming to be on the other firm's call |
      | Meera starts Jarvis claiming to be on the call with id 999999 |

  # X23 — Error case: an RM or the investor persona gets no panel on that page, only the gated ones get Jarvis
  @javascript
  Scenario Outline: No panel for other roles
    Given Meera <persona>
    When Meera visits the page of the capital call "Call 4"
    Then the page has no Jarvis panel or launcher

    Examples:
      | persona                    |
      | is in the investor persona |
      | holds the RM role          |

  # X24 — Error case: a made-up address, or a label with a new line and a "rule", never becomes an instruction
  @rack_test
  Scenario Outline: Hostile page text
    When <starts>
    Then Jarvis answers 201
    And the instruction answer has no line starting with "- Rule"
    And the instruction answer does not include "Somewhere"

    Examples:
      | starts                                                                   |
      | Meera starts Jarvis from the address "https://evil.example/x"           |
      | Meera starts Jarvis from a screen labelled with a new line and a rule |
