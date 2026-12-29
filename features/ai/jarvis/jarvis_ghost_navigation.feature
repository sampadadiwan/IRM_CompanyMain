# add-jarvis-wow phase 5 — ghost navigation and carry-over: the floating Jarvis window survives Turbo visits, opens records the
# conversation already read, rings named things on the page, and offers to resume after a full page load. The browser runs the real panel
# script against the scripted Gemini stand-in; nothing reaches Google. Business rules: openspec/changes/add-jarvis-wow/business-rules.md
# (H413–H415, E427–E429, X416); the refusals for other firms and other records are in features/security/jarvis_wow_isolation.feature.
@jarvis @ai
Feature: Jarvis ghost navigation

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital has the fund "Fund II" with the capital call "Call 4"

  # H413 — Happy path: Jarvis looked up the calls, then opens Call 4 in a new tab; this page stays where it is and the same sitting carries
  # on (same session, same client, microphone still open). Every surface opens records this way (owner, Dec 19, 2026)
  @javascript
  Scenario: Open Call 4
    Given Meera has Jarvis listening on the capital calls list
    And the fake Gemini will reply:
      """
      [{"heard": "open call four"},
       {"toolCall": {"id": "fc_1", "name": "list_capital_calls", "args": {"limit": 20}}},
       {"toolCall": {"id": "fc_2", "name": "navigate_to", "args": {"type": "capital_call", "id": {call4}}}},
       {"spoken": "Opening Call 4."}, {"turnComplete": true}]
      """
    When Meera holds the mic button and lets go
    Then a new tab opens the page of the capital call "Call 4"
    And the browser is still on the capital calls list
    And Jarvis is still the same sitting

  # H414 — Happy path: on Call 4's page "show me the outstanding" rings the Due card for a few seconds, then the ring goes
  @javascript
  Scenario: Ring the outstanding
    Given Meera has Jarvis listening on the page of the capital call "Call 4"
    And the fake Gemini will reply:
      """
      [{"heard": "show me the outstanding"},
       {"toolCall": {"id": "fc_1", "name": "highlight", "args": {"key": "call-outstanding"}}},
       {"spoken": "That is the outstanding amount."}, {"turnComplete": true}]
      """
    When Meera holds the mic button and lets go
    Then the "call-outstanding" card is ringed
    And the "call-outstanding" card is no longer ringed

  # H415 — Happy path: Meera clicks a link to Fund II mid-session; the session continues and current_page now says Fund II
  @javascript
  Scenario: Link clicked mid-session
    Given Meera has Jarvis listening on the capital calls list
    When Meera clicks the link to the fund "Fund II"
    Then Jarvis is still the same sitting
    And Jarvis knows the page is the fund "Fund II"

  # E427 — Edge case: a full reload lets go of the microphone and offers Resume Jarvis for 2 minutes; resuming continues the same session
  # (one reconnect counted); after 2 minutes there is no button
  @javascript
  Scenario: Full reload
    Given Meera has Jarvis listening on the page of the capital call "Call 4"
    When the page is loaded again in full
    Then Jarvis is off and offers "Resume Jarvis"
    And the Jarvis session is still open on the server
    When Meera clicks "Resume Jarvis" in the Jarvis window
    Then Jarvis carries on in the same session after 1 reconnect
    When the page is loaded again in full
    Then Jarvis is off and offers "Resume Jarvis"
    Given the saved resume offer is 3 minutes old
    When the page is loaded again in full
    Then Jarvis does not offer "Resume Jarvis"

  # E428 — Edge case (owner, Dec 19, 2026: "All jarvis should work the same"): the dashboard card is offered navigate_to and highlight like
  # the floating window, and opens the record in a new tab. It used to have neither, and Gemini said "I already have Fund 1 open" when
  # nothing had opened
  @rack_test
  Scenario: Inline dashboard card
    Given Meera has started Jarvis
    Then the "inline" session is offered navigate_to and highlight
    When Meera's session looks up the capital calls as "fc_1"
    And Gemini calls navigate_to for the capital call "Call 4"
    Then the model hears "in a new tab; this conversation carries on here."
    And the model hears a path to "Call 4"

  # E431 — Edge case: when the browser blocks the new tab (a voice answer can come after the click allowance runs out), the panel shows a
  # link to the record instead, and the sitting carries on
  @javascript
  Scenario: The browser blocks the new tab
    Given Meera has Jarvis listening on the capital calls list
    And the browser blocks new tabs
    And the fake Gemini will reply:
      """
      [{"heard": "open call four"},
       {"toolCall": {"id": "fc_1", "name": "list_capital_calls", "args": {"limit": 20}}},
       {"toolCall": {"id": "fc_2", "name": "navigate_to", "args": {"type": "capital_call", "id": {call4}}}},
       {"spoken": "Opening Call 4."}, {"turnComplete": true}]
      """
    When Meera holds the mic button and lets go
    Then the Jarvis window shows a link "Open Call 4 ›" to the capital call "Call 4"
    And the browser is still on the capital calls list
    And Jarvis is still the same sitting

  # E429 — Edge case: a key from another page rings nothing
  @rack_test
  Scenario: Key from another page
    Given Meera has started Jarvis from the floating window on the page of the fund "Fund II"
    When Gemini calls highlight with "call-outstanding"
    Then the model hears "There's nothing called that I can point to on this page."
    And nothing is ringed

  # E430 — Edge case: after a Turbo visit the "This page" pill shows the NEW record and the server's page limit follows it, so a question on
  # Fund II's page is never answered about the record the session started on
  @javascript
  Scenario: Pill and limit follow the page
    Given Meera has Jarvis listening on the capital calls list
    When Meera clicks the link to the fund "Fund II"
    Then the "This page" pill reads "Fund II"
    And Jarvis limits lookups to the fund "Fund II"

  # E452 — Edge case (owner, Dec 19, 2026: "Jarvis needs a close btn on the top right"): the × at the top right of the floating window ends
  # the sitting like Alt+J, so nothing keeps listening behind a closed window
  @javascript
  Scenario: Close button at the top right
    Given Meera has Jarvis listening on the capital calls list
    When Meera clicks the close button of the Jarvis window
    Then Jarvis is closed
    And Meera has 0 open Jarvis session

  # E453 — Edge case (owner, Dec 19, 2026): Jarvis closed on one page and reopened on another starts about the NEW page, on a clean screen.
  # The window is kept across page changes; it used to keep the old page (the new sitting was limited to the record visited before) and
  # the last sitting's answers, so the new conversation looked like the old one
  @javascript
  Scenario: Reopened on another page
    Given Meera has Jarvis listening on the capital calls list
    And the Jarvis screen shows an answer from this conversation
    When Meera clicks the close button of the Jarvis window
    And Meera clicks the link to the fund "Fund II"
    And Meera presses Alt+J
    Then Jarvis is open and listening
    And the "This page" pill reads "Fund II"
    And Jarvis limits lookups to the fund "Fund II"
    And the Jarvis screen shows nothing from the last conversation

  # E454 — Happy path (owner, Dec 19, 2026: "I cant go to a new conversation"): New ends this sitting and starts a fresh one on this page,
  # on a clean screen, in one click
  @javascript
  Scenario: New conversation
    Given Meera has Jarvis listening on the capital calls list
    And the Jarvis screen shows an answer from this conversation
    When Meera clicks the "New conversation" button of the Jarvis window
    Then Jarvis is open and listening
    And Meera has 1 open Jarvis session and 1 ended
    And the Jarvis screen shows nothing from the last conversation

  # X416 — Error case: resuming once the session's reconnects are used up says to start a new one
  @rack_test
  Scenario: Resume past the cap
    Given Meera has started Jarvis from the floating window on the page of her call "Call 4"
    And Meera has reconnected Jarvis 5 times
    When Meera asks Jarvis to resume her session
    Then Jarvis answers 429 "Jarvis has reconnected too many times in this session — start a new one."
