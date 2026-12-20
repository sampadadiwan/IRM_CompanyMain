# add-jarvis-voice-spike — the answer table (cards ⑤ ⑥): drawn only from the rows a lookup of the same session returned.
# Worked examples: business-rules.md (H5, E7, E8, E9, X14).
@jarvis @ai @rack_test
Feature: Jarvis answer table

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital has the fund "Fund II" with the capital call "Call 4" and 7 investors late
    And Meera has started Jarvis
    And Meera forwards tool call "list_capital_remittances" as "fc_2" for turn 1 with:
      """
      {"query": {"capital_call_id_eq": {call4}}, "limit": 100}
      """

  # H5 — Happy path: the table shows the lookup's rows under a header CapHive wrote from the lookup actually made
  Scenario: Table from a lookup
    When Meera forwards tool call "show_table" as "fc_3" for turn 1 with:
      """
      {"call_ref": "fc_2", "columns": ["investor", "due_amount", "remittance_date"], "title": "Late on Call 4"}
      """
    Then Jarvis answers 200
    And the screen shows the header "Call 4"
    And the screen has 7 table rows
    And the screen shows "Anil Kulkarni"
    And the screen shows "Total (7)"
    And the screen shows "Jarvis: Late on Call 4"
    And the answer for the model says "table shown"

  # Each row's name opens that record; the path comes from the lookup's `view_link`, never from the model
  Scenario: Rows link to their records
    When Meera forwards tool call "show_table" as "fc_3" for turn 1 with:
      """
      {"call_ref": "fc_2", "columns": ["investor", "due_amount", "view_link"]}
      """
    Then "Anil Kulkarni" in the answer table opens their remittance
    And the screen has no heading "View link"

  # E7 — Edge case: a column the lookup did not return is left out and named to the model
  Scenario: Column not returned
    When Meera forwards tool call "show_table" as "fc_3" for turn 1 with:
      """
      {"call_ref": "fc_2", "columns": ["investor", "irr"]}
      """
    Then the screen shows "Anil Kulkarni"
    And the screen has no heading "Irr"
    And the answer for the model says "irr not available"

  # E443 — Edge case (owner, Dec 19, 2026): the model asked for "due_amount_spoken", the words it is given to SAY an amount, and the table
  # showed investors with no amounts. A `_spoken` column is shown as its money column
  Scenario: The spoken form of an amount asks for the amount
    When Meera forwards tool call "show_table" as "fc_3" for turn 1 with:
      """
      {"call_ref": "fc_2", "columns": ["investor", "due_amount_spoken"]}
      """
    Then the screen shows "Anil Kulkarni"
    And the screen shows "Total (7)"
    And the answer for the model says "table shown"
    And the answer for the model does not say "not available"

  # E8 — Edge case: more than 50 rows show 50 and say how many more
  Scenario: More than 50 rows
    Given Demo Capital's capital call "Call 5" has 62 investors late
    And Meera forwards tool call "list_capital_remittances" as "fc_5" for turn 2 with:
      """
      {"query": {"capital_call_id_eq": {call5}}, "limit": 100}
      """
    When Meera forwards tool call "show_table" as "fc_6" for turn 2 with:
      """
      {"call_ref": "fc_5", "columns": ["investor", "due_amount"]}
      """
    Then the screen has 50 table rows
    And the screen shows "and 12 more"
    And the screen shows "Total of the 50 shown"

  # E9 — Edge case: the total is added up by CapHive from the rows shown
  Scenario: Totals
    When Meera forwards tool call "show_table" as "fc_3" for turn 1 with:
      """
      {"call_ref": "fc_2", "columns": ["investor", "due_amount"]}
      """
    Then the screen shows "Total (7)"
    And the screen shows the due amounts total of "42000000"

  # X14 — Error case: a reference that never ran, or has expired, draws nothing
  Scenario Outline: Unknown or expired call_ref
    Given the lookup "fc_2" has expired from the cache
    When Meera forwards tool call "show_table" as "fc_3" for turn 1 with:
      """
      {"call_ref": "<ref>", "columns": ["investor"]}
      """
    Then Jarvis answers 200
    And the answer has no screen
    And the answer for the model says "unknown lookup reference"

    Examples:
      | ref  |
      | fc_9 |
      | fc_2 |

  # Phase 4 review — a column with no value in any row is not drawn and the model is told; money reads in the app's own format
  # for the currency (INR: Indian grouping, as on every other screen), the Total in the same format
  Scenario: All-blank column and the app's money format
    When Meera forwards tool call "show_table" as "fc_3" for turn 1 with:
      """
      {"call_ref": "fc_2", "columns": ["investor", "due_amount", "remittance_date"]}
      """
    Then the screen shows "₹1,10,00,000.00"
    And the screen shows "₹4,20,00,000.00"
    And the screen has no heading "Remittance date"
    And the answer for the model says "remittance_date had no values"
