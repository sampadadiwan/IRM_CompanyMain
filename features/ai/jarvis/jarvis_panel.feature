# add-jarvis-voice-spike — the dashboard panel and the voice client (card ① Panel). The browser runs the real panel script
# against a scripted stand-in for Gemini (test environment only); nothing reaches Google and no microphone is used.
# Worked examples: business-rules.md (H7, E14, E15, X17).
@jarvis @ai @javascript
Feature: Jarvis panel

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital has the fund "Fund II" with the capital call "Call 4" and 7 investors late
    And Meera opens the dashboard
    And Meera starts Jarvis in the panel

  # H7 — Happy path: hold the mic button, let go, hear and read the answer: captions, then the table of 7, back to Listening.
  # Like the real Gemini, the script closes the model turn after each tool call before the answer comes: the question and its
  # answer must still be one recorded turn (first real run, 2026-12-18).
  Scenario: Spoken answer with captions
    Given the fake Gemini will reply:
      """
      [{"heard": "who is late on call four"},
       {"toolCall": {"id": "fc_1", "name": "list_capital_remittances", "args": {"query": {"capital_call_id_eq": {call4}}, "limit": 100}}},
       {"turnComplete": true},
       {"toolCall": {"id": "fc_2", "name": "show_table", "args": {"call_ref": "fc_1", "columns": ["investor", "due_amount"], "title": "Late on Call 4"}}},
       {"turnComplete": true},
       {"spoken": "Seven investors are late on Call 4. Details on screen."},
       {"audio": true},
       {"turnComplete": true}]
      """
    When Meera holds the mic button and lets go
    Then the panel state is "Listening"
    And the caption "You said" reads "who is late on call four"
    And the caption "Jarvis" reads "Seven investors are late on Call 4. Details on screen."
    And the panel table has 7 rows and shows "Total (7)"
    And Jarvis recorded turn 1 with the first word timed
    And Jarvis recorded turn 1 with the spoken text "Seven investors are late on Call 4. Details on screen."
    And Meera's Jarvis session has 1 recorded turn

  # E14 — Edge case: Space types in a text field and leaves the microphone closed; with focus elsewhere it talks
  Scenario: Hold to talk
    When Meera presses Space in the dashboard's search box
    Then the search box holds a space
    And the panel state is "Listening"
    When Meera holds Space with focus on the page and lets go
    Then the panel state is "Thinking…"
    And the app's loader shows beside the badge

  # E15 — Edge case: Jarvis is speaking and Gemini reports an interruption: the speaker is flushed, the panel hears again, and the
  # next question is a new turn
  Scenario: Interruption
    Given the fake Gemini will reply:
      """
      [{"heard": "list the funds"}, {"spoken": "You have two funds, Fund II and"}, {"audio": true}]
      """
    When Meera holds the mic button and lets go
    Then the panel state is "Speaking"
    When Gemini reports an interruption
    Then the panel state is "Hearing"
    And Jarvis recorded turn 1 with the spoken text "You have two funds, Fund II and"
    Given the fake Gemini will reply:
      """
      [{"heard": "no, Fund III"}, {"spoken": "Fund III then."}, {"turnComplete": true}]
      """
    When Meera holds the mic button and lets go
    Then the panel state is "Listening"
    And Jarvis recorded turn 2 with the spoken text "Fund III then."

  # X17 — Error case: markup in what was heard or said is shown as text; no element is created
  Scenario: Caption with markup
    Given the fake Gemini will reply:
      """
      [{"heard": "<img src=x onerror=alert(1)>"}, {"spoken": "<b>bold</b> <script>alert(2)</script>"}, {"turnComplete": true}]
      """
    When Meera holds the mic button and lets go
    Then the caption "You said" reads "<img src=x onerror=alert(1)>"
    And the caption "Jarvis" reads "<b>bold</b> <script>alert(2)</script>"
    And the panel has no img, b or script element

  # Connection lost (proposal UI Behavior): one retry with a fresh token on the same session, then back to Listening
  Scenario: One reconnect
    When the connection to Gemini drops
    Then the panel state is "Listening"
    And the Gemini token endpoint was called 2 times in all
    And Meera has 1 open Jarvis session

  # Connection lost and the retry fails: "Jarvis is off" and the session is ended
  Scenario: Reconnect fails
    Given the Gemini token call answers 500
    When the connection to Gemini drops
    Then the panel says "Jarvis is off"
    And the panel offers "Start Jarvis"
    And Meera has no open Jarvis session

  # The panel's own buttons
  Scenario: End Jarvis
    When Meera ends Jarvis in the panel
    Then the panel offers "Start Jarvis"
    And Meera has no open Jarvis session

  # The panel is drawn only when the gate is open (H1); with the firm's switch off it is not on the page at all
  Scenario: No panel when Jarvis is off for the firm
    Given Jarvis is off for "Demo Capital"
    When Meera opens the dashboard
    Then the page has no Jarvis panel
