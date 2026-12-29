# add-jarvis-console (Phase 5) — the turn report carries the input mode and where the time went; each lookup records its server time and
# the size of what the model was sent. Business rules: openspec/changes/add-jarvis-console/business-rules.md § 6
# (H114, E161–E164, X122, X123). X124 is in features/security/jarvis_console_isolation.feature. Gemini is never called.
@jarvis @ai @rack_test
Feature: Jarvis turn timings

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital has the fund "Fund II" with the capital call "Call 4" and 7 investors late
    And Meera has started Jarvis

  # H114 — Happy path: the three marks are stored as sent
  Scenario: Turn recorded with split timings
    When the browser reports turn 3 with:
      """
      {"heard_text": "who is late", "spoken_text": "Seven are late", "first_tool_ms": 1200, "tools_ms": 400, "after_tools_ms": 800, "first_word_ms": 2400}
      """
    Then Jarvis answers 201
    And Meera's turn 3 was stored with the timings 1200, 400, 800 and the first word at 2400

  # E161 — Edge case: a lookup records its server time and the size of the answer the model got
  Scenario: Lookup size and server time
    When Meera forwards tool call "list_capital_remittances" as "fc_1" for turn 1 with:
      """
      {"query": {"capital_call_id_eq": {call4}}, "limit": 100}
      """
    Then Jarvis answers 200
    And the lookup "fc_1" recorded a server time and the size of what the model was sent

  # E162 — Edge case: a turn with no lookups has no tool timings
  Scenario: Turn with no lookups
    When the browser reports turn 1 with:
      """
      {"heard_text": "good morning", "spoken_text": "Good morning", "first_word_ms": 700}
      """
    Then Meera's turn 1 has no tool timings and the first word at 700

  # E163 — Edge case: a Phase 0 browser sends only the old fields
  Scenario: Phase 0 report shape
    When the browser reports turn 1 with:
      """
      {"heard_text": "good morning", "spoken_text": "Good morning", "first_word_ms": 700, "total_ms": 3000}
      """
    Then Jarvis answers 201
    And Meera's turn 1 is a "voice" turn with no timings except the first word

  # E164 — Edge case: a typed turn, in a session that started under house rules version 2
  Scenario: Typed turn and house rules version
    Given Meera's session started under house rules version 2
    When the browser reports turn 1 with:
      """
      {"heard_text": "how much is outstanding", "spoken_text": "Nothing", "input_mode": "text"}
      """
    Then Meera's session started under house rules version 2 and her turn 1 is a "text" turn

  # X122, X123 — Error cases: a timing out of range, or an input mode that is neither voice nor text, stores nothing
  Scenario Outline: Report refused
    When the browser reports turn 1 with:
      """
      <body>
      """
    Then Jarvis answers 422 "<message>"
    And no turn was stored

    Examples:
      | body                                                  | message                      |
      | {"heard_text": "x", "first_tool_ms": -5}              | First tool ms must be        |
      | {"heard_text": "x", "tools_ms": 130000}               | Tools ms must be             |
      | {"heard_text": "x", "input_mode": "video"}            | Input must be voice or text  |
