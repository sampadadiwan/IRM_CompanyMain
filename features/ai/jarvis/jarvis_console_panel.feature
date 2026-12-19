# add-jarvis-console (Phase 7) — the panel: typed questions, "Speak answers", and the comparison, tiles and chart drawn. The browser runs
# the real panel script against the scripted stand-in for Gemini (test environment only); nothing reaches Google, no microphone is used.
# Business rules: openspec/changes/add-jarvis-console/business-rules.md § 8 (H118, H119, E176–E179, X131).
@jarvis @ai @javascript
Feature: Jarvis console panel

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital has the fund "Fund II" with the capital call "Call 4" and 7 investors late
    And Meera opens the dashboard
    And Meera starts Jarvis in the panel

  # H118 — Happy path: a typed question reaches Gemini as text, is captioned "You typed:", answered with a table, and recorded as typed
  Scenario: Typed question
    Given the fake Gemini will reply:
      """
      [{"toolCall": {"id": "fc_2", "name": "list_capital_remittances", "args": {"query": {"capital_call_id_eq": {call4}}, "limit": 100}}},
       {"turnComplete": true},
       {"toolCall": {"id": "fc_3", "name": "show_table", "args": {"call_ref": "fc_2", "columns": ["investor", "due_amount"], "title": "Late on Call 4"}}},
       {"turnComplete": true},
       {"spoken": "Seven investors are late on Call 4."}, {"audio": true}, {"turnComplete": true}]
      """
    Then the question box is a one-line text field
    When Meera types "who is late on call 4" and presses Enter
    Then the fake Gemini received the text "who is late on call 4"
    And the caption "You typed" reads "who is late on call 4"
    And the panel table has 7 rows and shows "Total (7)"
    And Jarvis recorded turn 1 as a "text" turn
    And Meera's Jarvis session has 1 recorded turn

  # H119 — Happy path: tiles above, a comparison table and a chart drawn by the chart-renderer controller
  Scenario: KPI trend chart
    Given Meera's lookup "fc_k1" holds the quarterly Revenue of the three companies
    And Meera's lookup "fc_k1" holds only the quarters "31/03/2026" and "30/06/2026" of that Revenue
    And the fake Gemini will reply:
      """
      [{"heard": "compare revenue"},
       {"toolCall": {"id": "fc_2", "name": "list_capital_remittances", "args": {"query": {"capital_call_id_eq": {call4}}, "limit": 100}}},
       {"turnComplete": true},
       {"toolCall": {"id": "s1", "name": "show_kpis", "args": {"items": [{"label": "Late investors", "call_ref": "fc_2", "pick": "count"}]}}},
       {"turnComplete": true},
       {"toolCall": {"id": "s2", "name": "show_table", "args": {"call_ref": "fc_k1", "pivot": {"rows": ["portfolio_company"], "across": "as_of", "value": "value"}}}},
       {"turnComplete": true},
       {"toolCall": {"id": "s3", "name": "show_chart", "args": {"call_ref": "fc_k1", "kind": "line", "x": "as_of", "y": "value", "series": "portfolio_company"}}},
       {"turnComplete": true},
       {"spoken": "Here is the comparison."}, {"turnComplete": true}]
      """
    When Meera holds the mic button and lets go
    Then the panel shows 1 tiles, a comparison with a Change column and a chart drawn by the chart-renderer controller

  # E176 — Edge case: Speak answers off drops the audio before playback; the captions still show the answer
  Scenario: Speak answers off
    When Meera switches Speak answers off
    And the fake Gemini will reply:
      """
      [{"spoken": "Seven investors are late."}, {"audio": true}, {"audio": true}, {"turnComplete": true}]
      """
    And Meera types "who is late" and presses Enter
    Then the caption "Jarvis" reads "Seven investors are late."
    And no audio chunk was played

  # E176 (contrast) — with Speak answers on the same reply is played
  Scenario: Speak answers on
    Given the fake Gemini will reply:
      """
      [{"spoken": "Seven investors are late."}, {"audio": true}, {"audio": true}, {"turnComplete": true}]
      """
    When Meera types "who is late" and presses Enter
    Then the caption "Jarvis" reads "Seven investors are late."
    And 2 audio chunks were played

  # E177 — Edge case: 2,001 characters are refused with a message and nothing is sent (limit raised from 500 to 2,000 by add-jarvis-slow-brain D49)
  Scenario: Question too long
    When Meera types a question of 2001 characters and presses Enter
    Then the panel shows the question error "Question is too long (2,000 characters at most)"
    And the fake Gemini received no text

  # E178 — Edge case: a new question clears the tiles and the chart; the earlier table moves to the history
  Scenario: Tiles from a lookup
    Given Meera's lookup "fc_k1" holds the quarterly Revenue of the three companies
    And Meera's lookup "fc_k1" holds only the quarters "31/03/2026" and "30/06/2026" of that Revenue
    And the fake Gemini will reply:
      """
      [{"toolCall": {"id": "fc_2", "name": "list_capital_remittances", "args": {"query": {"capital_call_id_eq": {call4}}, "limit": 100}}},
       {"turnComplete": true},
       {"toolCall": {"id": "s1", "name": "show_kpis", "args": {"items": [{"label": "Late investors", "call_ref": "fc_2", "pick": "count"}]}}},
       {"turnComplete": true},
       {"toolCall": {"id": "s2", "name": "show_table", "args": {"call_ref": "fc_k1", "pivot": {"rows": ["portfolio_company"], "across": "as_of", "value": "value"}}}},
       {"turnComplete": true},
       {"toolCall": {"id": "s3", "name": "show_chart", "args": {"call_ref": "fc_k1", "kind": "line", "x": "as_of", "y": "value", "series": "portfolio_company"}}},
       {"turnComplete": true},
       {"spoken": "Done."}, {"turnComplete": true}]
      """
    When Meera types "compare revenue" and presses Enter
    Then the panel shows 1 tiles, a comparison with a Change column and a chart drawn by the chart-renderer controller
    Given the fake Gemini will reply:
      """
      [{"toolCall": {"id": "s4", "name": "show_table", "args": {"call_ref": "fc_2", "columns": ["investor", "due_amount"]}}},
       {"turnComplete": true}, {"spoken": "Just the table."}, {"turnComplete": true}]
      """
    When Meera types "just the late investors" and presses Enter
    Then the panel shows no tiles and no chart, and the earlier table in the history

  # E179 — Edge case: Space in a text box that holds text types a space; the microphone stays closed. In the EMPTY box, holding
  # Space talks (owner, 2026-12-18: "the cursor starts moving in the text area — hold Space to speak is broken")
  Scenario: Space in the text box
    When Meera types "who is" in the question box
    And Meera presses Space in the question box
    Then the question box holds "who is "
    And the panel state is "Listening"

  # E179 — Edge case: the empty question box does not take Space: holding it talks, and nothing is typed
  Scenario: Space in the empty text box talks
    When Meera holds Space in the empty question box and lets go
    Then the panel state is "Thinking…"
    And the question box is empty

  # E179 — Edge case: after a typed question is sent, the box lets go of the cursor, so the next Space talks
  Scenario: Space after a typed question talks
    Given the fake Gemini will reply:
      """
      [{"spoken": "Noted."}, {"turnComplete": true}]
      """
    When Meera types "list the funds" and presses Enter
    Then the panel state is "Listening"
    And the question box does not have the cursor

  # X131 — Error case: typed HTML is shown as the literal text; no element is created
  Scenario: Typed HTML
    Given the fake Gemini will reply:
      """
      [{"spoken": "Noted."}, {"turnComplete": true}]
      """
    When Meera types "<b>x</b>" and presses Enter
    Then the caption "You typed" reads "<b>x</b>"
    And the panel has no img, b or script element
