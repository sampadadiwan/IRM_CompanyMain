# A lookup that returns only part of what matched says so and gives the true count, and nothing drawn or said from it totals the
# part as the whole (jarvis_capabilities_review.md §2.1). The limit argument stands in for the 500-row cap.
@jarvis @ai @rack_test
Feature: Jarvis cut lists

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital has the fund "Fund II" with the capital call "Call 4" and 7 investors late
    And Meera has started Jarvis
    And Meera forwards tool call "list_capital_remittances" as "cut_1" for turn 1 with:
      """
      {"query": {"capital_call_id_eq": {call4}}, "limit": 3}
      """

  Scenario: A cut list gives the true count and no totals
    Then the answer holds 3 rows for the model
    And the cut answer says 3 of 7 rows with no totals
    And the lookup "cut_1" did not record a total of its rows as a figure

  Scenario: The table of a cut list has no Total row
    When Meera forwards tool call "show_table" as "cut_2" for turn 1 with:
      """
      {"call_ref": "cut_1", "columns": ["investor", "due_amount"]}
      """
    Then the screen has 3 table rows
    And the screen shows "and 4 more"
    And the screen shows the header "first 3 of 7 rows"
    And the screen does not show "Total ("

  Scenario: No tile totals a cut list, and the count tile is the true count
    When Meera forwards tool call "show_kpis" as "cut_3" for turn 1 with:
      """
      {"items": [{"label": "Due", "call_ref": "cut_1", "column": "due_amount", "pick": "total"},
                 {"label": "Investors late", "call_ref": "cut_1", "pick": "count"}]}
      """
    Then the answer for the model says "the list is cut: use a lookup with aggregate sum"
    And the screen shows "Investors late"

  Scenario: A list that returns everything is as before
    When Meera forwards tool call "list_capital_remittances" as "all_1" for turn 1 with:
      """
      {"query": {"capital_call_id_eq": {call4}}, "limit": 7}
      """
    Then the answer for the model is not marked as cut

  # /mcp clients and the Support Assistant read the same rows; the notice is a second part beside them
  Scenario Outline: MCP lookups say when rows were left out
    When the "<tool>" MCP lookup is run for Meera with a limit of 2
    Then the MCP rows are a plain list of 2
    And the MCP notice says 2 of 7 rows

    Examples:
      | tool                     |
      | list_capital_remittances |
      | list_investors           |

  Scenario: The in-app assistants are told too
    When the Fund Assistant lists Meera's capital remittances with a limit of 2
    Then the assistant text says 2 of 7 rows
