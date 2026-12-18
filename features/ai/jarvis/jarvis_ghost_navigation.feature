# add-jarvis-wow phase 5 — ghost navigation and carry-over: the floating Jarvis window survives Turbo visits, opens records the
# conversation already read, rings named things on the page, and offers to resume after a full page load. The browser runs the real panel
# script against the scripted Gemini stand-in; nothing reaches Google. Business rules: openspec/changes/add-jarvis-wow/business-rules.md
# (H413–H415, E427–E429, X416); the refusals for other firms and other records are in features/security/jarvis_wow_isolation.feature.
@jarvis @ai
Feature: Jarvis ghost navigation

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital has the fund "Fund II" with the capital call "Call 4"

  # H413 — Happy path: Jarvis looked up the calls, then opens Call 4; the browser visits it and the same sitting carries on (same session,
  # same client, microphone still open)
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
    Then the browser is on the page of the capital call "Call 4"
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

  # E428 — Edge case: a session started from the dashboard card is not the floating window: nothing opens
  @rack_test
  Scenario: Inline dashboard card
    Given Meera has started Jarvis
    When Meera's session looks up the capital calls as "fc_1"
    And Gemini calls navigate_to for the capital call "Call 4"
    Then the model hears "Opening records works from the Alt+J panel."
    And nothing is opened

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

  # X416 — Error case: resuming once the session's reconnects are used up says to start a new one
  @rack_test
  Scenario: Resume past the cap
    Given Meera has started Jarvis from the floating window on the page of her call "Call 4"
    And Meera has reconnected Jarvis 5 times
    When Meera asks Jarvis to resume her session
    Then Jarvis answers 429 "Jarvis has reconnected too many times in this session — start a new one."
