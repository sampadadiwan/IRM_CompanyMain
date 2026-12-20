# add-jarvis-console (Phase 2) — headline tiles read from a lookup's cached rows (show_kpis).
# Business rules: openspec/changes/add-jarvis-console/business-rules.md § 2 (H105, E119–E122). X107 for tiles is in
# features/security/jarvis_console_isolation.feature. Gemini is never called.
@jarvis @ai @rack_test
Feature: Jarvis headline tiles

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital has the fund "Fund II" with the capital call "Call 4" and 7 investors late
    And Meera has started Jarvis
    And Meera forwards tool call "list_capital_remittances" as "fc_2" for turn 1 with:
      """
      {"query": {"capital_call_id_eq": {call4}}, "limit": 100}
      """

  # H105 — Happy path: a total and a count, each read from the lookup by the server, with the lookup's own header line
  Scenario: Tiles from a lookup
    When Jarvis shows tiles:
      | label          | call_ref | column     | pick  |
      | Outstanding    | fc_2     | due_amount | total |
      | Late investors | fc_2     |            | count |
    Then Jarvis answers 200
    And the answer is for the "tiles" slot
    And the tiles read:
      | ₹4,20,00,000.00 | Outstanding    |
      | 7               | Late investors |
    And the screen shows "Call 4"
    And the answer for the model says "tiles shown"

  # E119 — Edge case: only four tiles fit
  Scenario: More than four tiles
    When Jarvis shows tiles:
      | label | call_ref | column     | pick  |
      | A     | fc_2     | due_amount | total |
      | B     | fc_2     |            | count |
      | C     | fc_2     | due_amount | total |
      | D     | fc_2     |            | count |
      | E     | fc_2     |            | count |
    Then 4 tiles are drawn
    And the answer for the model says "only 4 tiles fit; 1 not shown"

  # E120 — Edge case: a value read from several rows is refused, the model must say which row
  Scenario: Value of several rows
    When Jarvis shows tiles:
      | label       | call_ref | column     | pick  |
      | Outstanding | fc_2     | due_amount | value |
    Then the answer has no screen
    And the answer for the model says "Outstanding: matched 7 rows, pick total or count"

  # E121 — Edge case: a value with a match reads the one row
  Scenario: Value with a match
    Given Meera's lookup "fc_c1" of "list_capital_commitments" holds:
      | investor       | committed_amount |
      | Arora Holdings | ₹2,50,00,000.00  |
      | Nair Trust     | ₹1,00,00,000.00  |
    When Jarvis shows tiles:
      | label     | call_ref | column           | pick  | match_column | match_equals   |
      | Committed | fc_c1    | committed_amount | value | investor     | Arora Holdings |
    Then the tiles read:
      | ₹2,50,00,000.00 | Committed |

  # E122 — Edge case: a total of a column that is not money is refused (KPI values are never added up)
  Scenario: Total of a non-money column
    Given Meera's lookup "fc_k1" holds the quarterly Revenue of the three companies
    When Jarvis shows tiles:
      | label   | call_ref | column | pick  |
      | Revenue | fc_k1    | value  | total |
    Then the answer has no screen
    And the answer for the model says "value is not money: use count or value"

  # A label is escaped and cut to 30 characters
  Scenario: Long and HTML labels
    When Jarvis shows tiles:
      | label                                          | call_ref | pick  |
      | <b>Late</b> investors with a very long label   | fc_2     | count |
    Then no HTML element named "b" is in the screen
    And the tiles read:
      | 7 | <b>Late</b> investors with ... |

  # A tile covers every row of its lookup, like the table under it. Before, a total or count could carry its own match and
  # show "2 late investors" over a table of 3 (owner, 2026-12-20)
  Scenario: A count or total cannot pick its own rows
    Given Meera's lookup "fc_c1" of "list_capital_commitments" holds:
      | investor       | committed_amount |
      | Arora Holdings | ₹2,50,00,000.00  |
      | Arora Holdings | ₹1,00,00,000.00  |
      | Nair Trust     | ₹1,00,00,000.00  |
    When Jarvis shows tiles:
      | label     | call_ref | column           | pick           | match_column | match_equals   |
      | Committed | fc_c1    | committed_amount | total          | investor     | Arora Holdings |
    Then the answer has no screen
    And the answer for the model says "match is only for pick value"
    When Jarvis shows tiles:
      | label     | call_ref | column   | pick           |
      | Investors | fc_c1    | investor | count_distinct |
    Then the tiles read:
      | 2 | Investors |
