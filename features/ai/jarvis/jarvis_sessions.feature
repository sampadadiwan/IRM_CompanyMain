# add-jarvis-voice-spike — sessions and the Gemini token (card ②).
# Worked examples: business-rules.md (H2, H3, E1, E2, E3, E18, E22, X8, X16). The Gemini token call is a WebMock stub;
# an ended or expired session refuses both a reconnect and a lookup.
@jarvis @ai @rack_test
Feature: Jarvis sessions

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on

  # H2 — Happy path: a session opens for 15 minutes and the browser gets a one-use token locked to the voice model
  Scenario: Start a session
    When Meera starts Jarvis
    Then Jarvis answers 201
    And Meera has 1 open Jarvis session expiring in 15 minutes
    And the answer carries a token, the model and the system instruction
    And the token request asked for one use and a one-minute start window with the AUDIO model locked
    And the Gemini key was sent only as a header

  # H3 — Happy path: reconnecting gives a new token for the same session
  Scenario: Reconnect
    Given Meera has started Jarvis
    When Meera reconnects Jarvis
    Then Jarvis answers 200
    And the answer carries a new token and no new session exists

  # E2 — Edge case: starting while one is open ends the old one
  Scenario: Start while one is open
    Given Meera has started Jarvis
    When Meera starts Jarvis
    Then Jarvis answers 201
    And Meera has 1 open Jarvis session and 1 ended

  # E1 — Error case: the 101st session today (default allowance)
  Scenario: Daily session limit
    Given Meera has started 100 Jarvis sessions today
    When Meera starts Jarvis
    Then Jarvis answers 429 "You've reached today's Jarvis limit of 100 sessions. Try again tomorrow."

  # E18 — Edge case: a firm allowance raises the daily limit
  Scenario: Firm allowance raises a limit
    Given Demo Capital has its Jarvis sessions per day set to 200
    And Meera has started 100 Jarvis sessions today
    When Meera starts Jarvis
    Then Jarvis answers 201

  # E22 — Edge case: a lowered limit applies at the next start, and an open session keeps what it started with
  Scenario: Allowance change applies from the next session
    Given Meera has started Jarvis
    And Meera has started 6 Jarvis sessions today
    When CapHive sets Demo Capital's Jarvis sessions per day to 5
    And CapHive sets Demo Capital's Jarvis lookups per session to 20
    Then Meera's open session still has a lookup limit of 150
    When Meera starts Jarvis
    Then Jarvis answers 429 "You've reached today's Jarvis limit of 5 sessions. Try again tomorrow."

  # Also E22 (edge): with room under the new limit, the next session snapshots the new lookup allowance
  Scenario: A new session takes the firm's current allowance
    Given Demo Capital has its Jarvis lookups per session set to 20
    When Meera starts Jarvis
    Then Meera's open session has a lookup limit of 20 and a minute limit of 30

  # E3 — Error case: after 15 minutes the session is gone
  Scenario: Session expired
    Given Meera has started Jarvis
    And the session passed its 15 minutes
    When Meera reconnects Jarvis
    Then Jarvis answers 410 "Jarvis session ended — click Start Jarvis to continue."
    When Meera forwards a lookup to her session
    Then Jarvis answers 410 "Jarvis session ended — click Start Jarvis to continue."

  # E24 — Edge case: a looping browser cannot mint tokens without end
  Scenario: Reconnects are capped
    Given Meera has started Jarvis
    And Meera has reconnected Jarvis 5 times
    When Meera reconnects Jarvis
    Then Jarvis answers 429 "Jarvis has reconnected too many times in this session — start a new one."
    And the Gemini token endpoint was called 6 times in all

  # X8 — Error case: an ended session accepts nothing more
  Scenario: Ended session
    Given Meera has started Jarvis
    When Meera ends Jarvis
    Then Jarvis answers 204
    When Meera reconnects Jarvis
    Then Jarvis answers 410
    When Meera forwards a lookup to her session
    Then Jarvis answers 410
    And no lookup rows exist

  # X16 — Error case: Google refuses or times out; the session is not left open and developers are told
  Scenario Outline: Gemini token call fails
    Given the Gemini token call <failure>
    When Meera starts Jarvis
    Then Jarvis answers 502 "Jarvis couldn't connect — try again"
    And Meera has no open Jarvis session
    And the developers were told about the failure

    Examples:
      | failure              |
      | answers 500          |
      | answers 429          |
      | times out            |
      | answers without a token |
