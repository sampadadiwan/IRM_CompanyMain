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

  # "How to use": the examples name the firm's own records, and a click asks Jarvis
  Scenario: Trying an example from How to use
    Given the fake Gemini will reply:
      """
      [{"spoken": "Seven investors are late."}, {"turnComplete": true}]
      """
    And "Call 4" fell due yesterday
    When Meera opens How to use
    And Meera tries the example "Who is late on Call 4 of Fund II?"
    Then the caption "You typed" reads "Who is late on Call 4 of Fund II?"
    And the How to use guide is closed

  # E435 — CFO review B1: people let go while still saying the last word; the microphone stays open a short tail, so a word spoken just
  # after release still reaches Gemini, before the end-of-turn
  Scenario: Voice tail keeps the last word
    Given the fake Gemini will reply:
      """
      [{"heard": "open fund eleven"}, {"spoken": "Opening fund eleven."}, {"audio": true}, {"turnComplete": true}]
      """
    When Meera holds the mic button, lets go, and says one more word
    Then Gemini was sent that word before the end of the turn
    And the caption "You said" reads "open fund eleven"

  # E436 — CFO review B1: pressing again inside the tail continues the same turn (no second start; the pending end is cancelled)
  Scenario: Pressing again during the tail continues the turn
    Given the fake Gemini will reply:
      """
      [{"heard": "open fund eleven"}, {"spoken": "Opening fund eleven."}, {"audio": true}, {"turnComplete": true}]
      """
    When Meera holds the mic button, lets go, and presses it again before the tail ends
    Then Gemini was sent one start and one end for the turn
    And the caption "You said" reads "open fund eleven"

  # E441 — CFO review B5: parts of the spoken answer that arrive with no space between sentences are recorded with one
  Scenario: Spoken parts joined with a space
    Given the fake Gemini will reply:
      """
      [{"heard": "why is it late"}, {"spoken": "That takes about a minute."}, {"spoken": "The detailed table is on screen."}, {"audio": true}, {"turnComplete": true}]
      """
    When Meera holds the mic button and lets go
    Then Jarvis recorded turn 1 with the spoken text "That takes about a minute. The detailed table is on screen."

  # E14 — Edge case: Space types in a text field and leaves the microphone closed; with focus elsewhere it talks
  Scenario: Hold to talk
    When Meera presses Space in the dashboard's search box
    Then the search box holds a space
    And the panel state is "Listening"
    When Meera holds Space with focus on the page and lets go
    Then the panel state is "Thinking…"
    And the app's loader shows beside the badge

  # E156 — Edge case: a link Jarvis shows opens in a new tab and the sitting on this page goes on; a link that acts in place (the
  # Approve card's Turbo stream) does not (owner, Dec 19, 2026: "all links from Jarvis should open in a new window")
  Scenario: Links open in a new tab
    When Meera clicks a record link in the Jarvis answer
    Then the record opens in a new tab
    And the dashboard is still showing with the panel state "Listening"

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

  # E208 — Edge case: Gemini says "complete" part-way through an answer and carries on (owner's real sitting: "…414.9 crore rupees, with a"
  # became a turn of its own with no question). Words with no new question belong to the turn: one turn, the whole answer.
  Scenario: Answer split by an early turnComplete
    Given the fake Gemini will reply:
      """
      [{"heard": "portfolio investments for fund one"}, {"spoken": "I've pulled up the portfolio investments for Fund 1. The total is 414.9 "}, {"audio": true},
       {"turnComplete": true}, {"spoken": "crore rupees, with a"}, {"turnComplete": true}, {"spoken": " small gain."}, {"turnComplete": true}]
      """
    When Meera holds the mic button and lets go
    Then Jarvis recorded turn 1 with the spoken text "I've pulled up the portfolio investments for Fund 1. The total is 414.9 crore rupees, with a small gain."
    And Meera's Jarvis session has 1 recorded turn

  # E209 — Edge case: the tail arrives after the turn was already reported: the same turn is reported again with the longer text,
  # never a new turn. The user says the amount: one Jarvis had made up would be sent back to be looked up (JarvisAnswerGuard)
  Scenario: Tail after the report
    Given the fake Gemini will reply:
      """
      [{"heard": "are undrawn commitments 4.2 crore"}, {"spoken": "It is about 4.2 crore"}, {"audio": true}, {"turnComplete": true}]
      """
    When Meera holds the mic button and lets go
    Then Jarvis recorded turn 1 with the spoken text "It is about 4.2 crore"
    When Gemini goes on talking after a quiet moment: " rupees in all."
    Then Jarvis recorded turn 1 with the spoken text "It is about 4.2 crore rupees in all."
    And Meera's Jarvis session has 1 recorded turn

  # E210 — Edge case: the user asks again before Jarvis said anything: the first turn is kept, marked Interrupted, and the second is its own
  Scenario: Interrupted before an answer
    Given the fake Gemini will reply:
      """
      [{"heard": "who is late on call four"}]
      """
    When Meera holds the mic button and lets go
    Then the panel state is "Thinking…"
    And the question has been sent to Gemini
    Given the fake Gemini will reply:
      """
      [{"heard": "no, Fund III"}, {"spoken": "Fund III then."}, {"turnComplete": true}]
      """
    When Meera holds the mic button and lets go
    Then Jarvis recorded turn 1 as interrupted with the question "who is late on call four"
    And Jarvis recorded turn 2 with the spoken text "Fund III then."

  # X17 — Error case: markup in what was heard is shown as text. In what Jarvis said the tags are dropped (Gemini sometimes adds layout
  # code to its answer) and the words kept. Neither creates an element
  Scenario: Caption with markup
    Given the fake Gemini will reply:
      """
      [{"heard": "<img src=x onerror=alert(1)>"}, {"spoken": "<b>bold</b> <script>alert(2)</script>"}, {"turnComplete": true}]
      """
    When Meera holds the mic button and lets go
    Then the caption "You said" reads "<img src=x onerror=alert(1)>"
    And the caption "Jarvis" reads "bold alert(2)"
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
