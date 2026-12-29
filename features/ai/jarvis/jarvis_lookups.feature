# add-jarvis-voice-spike — the lookup runner (card ④): one tool call relayed by the browser, run as the user.
# Worked examples: business-rules.md (H4, E4, E5, E6, E21, X11, X12, X13). Gemini is never called; the browser's relay
# is posted directly (the text harness, lld Test Plumbing).
@jarvis @ai @rack_test
Feature: Jarvis lookups

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital has the fund "Fund II" with the capital call "Call 4" and 7 investors late
    And Meera has started Jarvis

  # H4 — Happy path: the rows reach the model, one lookup row is written, the rows are kept for the table
  Scenario: Allowed lookup
    When Meera forwards tool call "list_capital_remittances" as "fc_2" for turn 1 with:
      """
      {"query": {"capital_call_id_eq": {call4}}, "limit": 100}
      """
    Then Jarvis answers 200
    And the answer holds 7 rows for the model
    And the lookup "fc_2" is recorded as "ok" with 7 rows
    And the lookup "fc_2" recorded the figure 42000000
    And the lookup "fc_2" is kept for the table
    And the lookup of 5 more rows costs no more queries

  # E4 — Edge case: the browser retries the same call_ref; the tool does not run again and nothing is counted twice
  Scenario: Same call_ref twice
    When Meera forwards tool call "list_capital_remittances" as "fc_2" for turn 1 with:
      """
      {"query": {"capital_call_id_eq": {call4}}, "limit": 100}
      """
    And Meera forwards the same tool call "fc_2" again
    Then Jarvis answers 200
    And the answer holds 7 rows for the model
    And the tool answered once for "fc_2" and the session counts 1 lookup

  # E5 — Edge case: the 151st lookup of a session is refused in words Jarvis can speak
  Scenario: Session lookup limit
    Given Meera's session has made 150 lookups
    When Meera forwards tool call "list_funds" as "fc_9" for turn 1 with:
      """
      {"query": {"name_cont": "Fund"}}
      """
    Then Jarvis answers 200
    And the answer for the model says "I've hit this session's limit of 150 lookups — start a new one."
    And the lookup "fc_9" is recorded as "refused"

  # E6 — Edge case: the 31st lookup inside a minute is refused; once the minute has passed it goes through
  Scenario: Per-minute limit
    Given Meera made 30 lookups in the last minute
    When Meera forwards tool call "list_funds" as "fc_10" for turn 1 with:
      """
      {"query": {"name_cont": "Fund"}}
      """
    Then the answer for the model says "I've hit the limit of 30 lookups a minute — try again in a moment."
    And the lookup "fc_10" is recorded as "refused"
    When 61 seconds pass
    And Meera forwards tool call "list_funds" as "fc_11" for turn 1 with:
      """
      {"query": {"name_cont": "Fund"}}
      """
    Then the lookup "fc_11" is recorded as "ok" with 1 rows

  # E21 — Edge case: lowering the firm's allowance mid-sitting leaves the open session on what it started with
  Scenario: Allowance change mid-session
    Given Meera's session has made 20 lookups
    When CapHive sets Demo Capital's Jarvis lookups per session to 20
    And Meera forwards tool call "list_funds" as "fc_21" for turn 1 with:
      """
      {"query": {"name_cont": "Fund"}}
      """
    Then the lookup "fc_21" is recorded as "ok" with 1 rows
    When Meera starts a new Jarvis session
    And Meera's session has made 20 lookups
    And Meera forwards tool call "list_funds" as "fc_22" for turn 1 with:
      """
      {"query": {"name_cont": "Fund"}}
      """
    Then the answer for the model says "limit of 20 lookups"

  # X11 — Error case: a tool that is not on the read list, or does not exist, is refused and nothing runs
  Scenario Outline: Tool not on the Jarvis list
    When Meera forwards tool call "<tool>" as "fc_30" for turn 1 with:
      """
      {"name": "x"}
      """
    Then Jarvis answers 200
    And the answer for the model says "not allowed"
    And the lookup "fc_30" is recorded as "refused"

    Examples:
      | tool                    |
      | check_document_template |
      | drop_tables             |

  # X12 — Error case: a filter the tool does not accept is refused with the tool's own words and returns no rows
  Scenario: Invalid filter
    When Meera forwards tool call "list_capital_remittances" as "fc_31" for turn 1 with:
      """
      {"query": {"colour_eq": "red"}, "limit": 10}
      """
    Then Jarvis answers 200
    And the answer for the model says "colour"
    And the lookup "fc_31" is recorded as "error"
    And no lookup was kept for the table

  # X13 — Error case: the tool raises; the model is told the lookup failed and the request still answers 200
  Scenario: Tool raises
    Given the list tool will raise
    When Meera forwards tool call "list_capital_remittances" as "fc_32" for turn 1 with:
      """
      {"query": {"capital_call_id_eq": {call4}}, "limit": 10}
      """
    Then Jarvis answers 200
    And the answer for the model says "lookup failed"
    And the lookup "fc_32" is recorded as "error"
