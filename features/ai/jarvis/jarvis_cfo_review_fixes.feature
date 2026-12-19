# CFO review (docs/modules/ai/jarvis/jarvis_cfo_review.md) rows B4, B5, B7, B8: claims need a row, wrong argument keys name the fix, and the
# instruction rules that keep the spoken answer honest. Business rules: openspec/changes/add-jarvis-wow/business-rules.md (E437-E442, X417-X418).
# Gemini is never called; the browser's relay is posted directly.
@jarvis @ai @rack_test
Feature: Jarvis CFO review fixes

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital has the fund "Fund II" with the capital call "Call 4" and 7 investors late
    And Meera has started Jarvis
    And Meera forwards tool call "list_capital_remittances" as "fc_2" for turn 1 with:
      """
      {"query": {"capital_call_id_eq": {call4}}, "limit": 100}
      """

  # E437 — CFO review B4: a table put on screen leaves its own row, and takes no slot from the session's limits
  Scenario: Screen tool recorded without a slot
    When Meera forwards tool call "show_table" as "fc_3" for turn 1 with:
      """
      {"call_ref": "fc_2", "columns": ["investor", "due_amount"], "title": "Late on Call 4"}
      """
    Then the lookup "fc_3" is recorded as the screen action "show_table"
    And the lookup "fc_3" is recorded as "ok"
    And the session counts 1 lookups

  # E438 — CFO review B4: a browser retry of a screen call writes one row, not two
  Scenario: Screen tool retried
    When Meera forwards tool call "show_table" as "fc_3" for turn 1 with:
      """
      {"call_ref": "fc_2", "columns": ["investor"], "title": "Late"}
      """
    And Meera forwards the same tool call "fc_3" again
    Then Jarvis answers 200
    And the lookup "fc_3" is recorded as "ok"
    And the session counts 1 lookups

  # X417 — CFO review B4: a table of a lookup that never happened is refused, and the refusal is on record (a "plotted it" claim can be audited)
  Scenario: Screen tool refused
    When Meera forwards tool call "show_chart" as "fc_4" for turn 1 with:
      """
      {"call_ref": "never_ran", "x": "investor", "y": "due_amount"}
      """
    Then the lookup "fc_4" is recorded as the screen action "show_chart"
    And the lookup "fc_4" is recorded as "refused" with the reason "not_shown"
    And the session counts 1 lookups

  # X418 — CFO review B7: a bare field in query is answered with the key to use, costs no extra attempt, and says why on record
  Scenario: Bare field in query
    When Meera forwards tool call "list_capital_remittances" as "fc_5" for turn 1 with:
      """
      {"query": {"capital_call_id": {call4}}, "limit": 100}
      """
    Then the answer for the model says "capital_call_id_eq"
    And the lookup "fc_5" is recorded as "error" with the reason "invalid_arguments"

  # E439 — CFO review B7: a top-level key the tool does not take says which keys it takes and where conditions go; no slot is used
  Scenario: Unknown top-level key
    When Meera forwards tool call "list_capital_remittances" as "fc_6" for turn 1 with:
      """
      {"filter": {"capital_call_id_eq": 1}}
      """
    Then the answer for the model says "does not take filter"
    And the answer for the model says "Conditions go inside query"
    And the lookup "fc_6" is recorded as "error" with the reason "invalid_arguments"
    And the session counts 1 lookups

  # E440 — CFO review B4, B5, B8: the instruction tells Jarvis not to claim an action the tool did not confirm, to rephrase refusals, and to filter in the lookup
  Scenario: Instruction rules for honest answers
    When Meera starts Jarvis
    Then the instruction answer includes "only when the tool for it answered that it was"
    And the instruction answer includes "Never read a tool's refusal or error text out word for word"
    And the instruction answer includes "The table on screen must be the answer"
    And the instruction answer includes "fund_id_eq, not fund_id"
    And the instruction answer includes "one answer per turn"
