# add-jarvis-console (Phase 1) — the result cache (500 rows, 256 KB, 12 entries) and comparison tables (`show_table` with `pivot`).
# Business rules: openspec/changes/add-jarvis-console/business-rules.md § 1 (H101, H102, E101–E113, X101–X103).
# Gemini is never called: the browser's relay is posted directly (the text harness) and lookups are cached as the tools wrote them.
@jarvis @ai @rack_test
Feature: Jarvis comparison tables

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Meera has started Jarvis

  # H101 — Happy path: two quarters side by side with the change between them
  Scenario: Two quarters compared
    Given Meera's lookup "fc_k1" holds the quarterly Revenue of the three companies
    And Meera's lookup "fc_k1" holds only the quarters "31/03/2026" and "30/06/2026" of that Revenue
    When Jarvis shows a comparison of "fc_k1" by "portfolio_company" across "as_of" of "value"
    Then Jarvis answers 200
    And the comparison reads:
      | Portfolio company | 31/03/2026 | 30/06/2026 | Change | %      |
      | Kestrel Labs      | 18.2       | 16.9       | -1.3   | -7.1%  |
      | Nilgiri Health    | 9.4        | 12.1       | +2.7   | +28.7% |
      | Saffron Foods     | 42.0       | 47.5       | +5.5   | +13.1% |
    And the screen shows "Revenue · by portfolio company × as of"
    And the screen shows the header "Portfolio KPI"
    And the answer for the model says "table shown"

  # H102 — Happy path: a money comparison adds a Total row with its own Change
  Scenario: Money comparison totals
    Given Demo Capital has remittances of "Call 3" and "Call 4" for "Fund II":
      | investor            | Call 3   | Call 4   |
      | Kotak Family Office | 10000000 | 11000000 |
      | Arora Holdings      | 8000000  | 8500000  |
      | Nair Trust          | 6000000  | 6200000  |
    And Meera forwards tool call "list_capital_remittances" as "fc_r1" for turn 1 with:
      """
      {"query": {"fund_id_eq": {fund2}}, "limit": 100}
      """
    When Jarvis shows a comparison of "fc_r1" by "investor" across "capital_call" of "call_amount"
    Then the comparison reads:
      | Investor            | Call 3          | Call 4          | Change        | %      |
      | Arora Holdings      | ₹80,00,000.00   | ₹85,00,000.00   | +₹5,00,000.00 | +6.3%  |
      | Kotak Family Office | ₹1,00,00,000.00 | ₹1,10,00,000.00 | +₹10,00,000.00 | +10.0% |
      | Nair Trust          | ₹60,00,000.00   | ₹62,00,000.00   | +₹2,00,000.00 | +3.3%  |
      | Total (3)           | ₹2,40,00,000.00 | ₹2,57,00,000.00 | +₹17,00,000.00 | +7.1%  |

  # E101 — Edge case: three or more periods are columns oldest first, with no Change
  Scenario: Three or more periods compared
    Given Meera's lookup "fc_k2" holds the quarterly Revenue of the three companies
    When Jarvis shows a comparison of "fc_k2" by "portfolio_company" across "as_of" of "value"
    Then the comparison columns are "Portfolio company | 31/12/2025 | 31/03/2026 | 30/06/2026 | 30/09/2026"
    And the comparison has no Change column
    And the comparison has 3 body rows

  # E102 — Edge case: KPI values are never added up
  Scenario: KPI values are never totalled
    Given Meera's lookup "fc_k1" holds the quarterly Revenue of the three companies
    When Jarvis shows a comparison of "fc_k1" by "portfolio_company" across "as_of" of "value"
    Then the comparison has no Total row

  # E103 — Edge case: two cached rows in one cell show "2 values" and are named to the model; nothing is summed or picked
  Scenario: Duplicate cells
    Given Meera's lookup "fc_k3" holds a duplicate Revenue of "Saffron Foods" for 31/03/2026
    When Jarvis shows a comparison of "fc_k3" by "portfolio_company" across "as_of" of "value"
    Then the comparison shows the cell "2 values" in the row "Saffron Foods"
    And the answer for the model says "1 cell had more than one value: Saffron Foods × 31/03/2026"
    And the answer for the model says "narrow the lookup (e.g. by period)"

  # E104 — Edge case: 15 periods keep the newest 12 columns and say so
  Scenario: Too many columns
    Given Meera's lookup "fc_k4" holds the Revenue of "Saffron Foods" for each month from "31/07/2025" to "30/09/2026"
    When Jarvis shows a comparison of "fc_k4" by "portfolio_company" across "as_of" of "value"
    Then the comparison columns are "Portfolio company | 31/10/2025 | 30/11/2025 | 31/12/2025 | 31/01/2026 | 28/02/2026 | 31/03/2026 | 30/04/2026 | 31/05/2026 | 30/06/2026 | 31/07/2026 | 31/08/2026 | 30/09/2026"
    And the answer for the model says "and 3 earlier periods"

  # E105 — Edge case: 62 row labels show 50 and a Total over the 50 shown
  Scenario: Too many rows
    Given Demo Capital has the fund "Fund II" with the capital call "Call 4" and 7 investors late
    And Demo Capital's capital call "Call 5" has 62 investors late
    And Meera forwards tool call "list_capital_remittances" as "fc_5" for turn 1 with:
      """
      {"query": {"capital_call_id_eq": {call5}}, "limit": 100}
      """
    When Jarvis shows a comparison of "fc_5" by "investor" across "capital_call" of "due_amount"
    Then the comparison has 50 body rows
    And the screen shows "and 12 more"
    And the screen shows "Total of the 50 shown"

  # E106 — Edge case: Change from zero is a number, its percentage is a dash
  Scenario: Change from zero
    Given Meera's lookup "fc_k5" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value |
      | Zero Labs         | 31/03/2026 | Revenue | 0.0   |
      | Zero Labs         | 30/06/2026 | Revenue | 3.0   |
    When Jarvis shows a comparison of "fc_k5" by "portfolio_company" across "as_of" of "value"
    Then the comparison reads:
      | Portfolio company | 31/03/2026 | 30/06/2026 | Change | % |
      | Zero Labs         | 0.0        | 3.0        | +3.0   | — |

  # E107 — Edge case: two row-label columns are joined, company then KPI name
  Scenario: Two row-label columns
    Given Meera's lookup "fc_k6" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value |
      | Kestrel Labs      | 31/03/2026 | EBITDA  | -1.0  |
      | Kestrel Labs      | 30/06/2026 | EBITDA  | -0.6  |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  |
    When Jarvis shows a comparison of "fc_k6" by "portfolio_company, name" across "as_of" of "value"
    Then the comparison reads:
      | Portfolio company · Name | 31/03/2026 | 30/06/2026 | Change | %      |
      | Kestrel Labs · EBITDA    | -1.0       | -0.6       | +0.4   | +40.0% |
      | Kestrel Labs · Revenue   | 18.2       | 16.9       | -1.3   | -7.1%  |

  # E108 — Edge case: text across values compare their numbers as numbers
  Scenario: Text across values in natural order
    Given Meera's lookup "fc_k7" of "list_capital_calls" holds:
      | investor      | capital_call | call_amount |
      | Kotak Family  | Call 10      | 5           |
      | Kotak Family  | Call 3       | 4           |
    When Jarvis shows a comparison of "fc_k7" by "investor" across "capital_call" of "call_amount"
    Then the comparison columns are "Investor | Call 3 | Call 10 | Change | %"

  # E109 — Edge case: a missing cell is blank and has no Change
  Scenario: Missing cell
    Given Meera's lookup "fc_k8" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  |
      | Nilgiri Health    | 31/03/2026 | Revenue | 9.4   |
    When Jarvis shows a comparison of "fc_k8" by "portfolio_company" across "as_of" of "value"
    Then the comparison reads:
      | Portfolio company | 31/03/2026 | 30/06/2026 | Change | %     |
      | Kestrel Labs      | 18.2       | 16.9       | -1.3   | -7.1% |
      | Nilgiri Health    | 9.4        |            |        |       |

  # E110 — Edge case: the cache keeps every row the tool returned (not the 50 a table shows), so the pivot sees them all
  Scenario: Comparison uses all source rows
    Given the KPI tool will answer 40 companies for 3 months
    When Meera forwards tool call "list_portfolio_kpis" as "fc_k9" for turn 1 with:
      """
      {"limit": 500}
      """
    Then the lookup "fc_k9" keeps 120 rows for the table
    When Jarvis shows a comparison of "fc_k9" by "portfolio_company" across "as_of" of "value"
    Then the comparison has 40 body rows
    And the answer for the model says "table shown"

  # E111 — Edge case: only the newest 12 lookups of a session are kept; the 13th drops the oldest
  Scenario: Older lookups dropped
    Given Demo Capital has the fund "Fund II" with the capital call "Call 4" and 7 investors late
    And Meera runs the lookups "fc_1" to "fc_12" of "list_funds"
    When Meera forwards tool call "list_funds" as "fc_13" for turn 1 with:
      """
      {}
      """
    Then Meera's session keeps 12 lookups for the table
    And the lookup "fc_13" is kept for the table
    And the lookup "fc_1" is no longer kept for the table
    When Jarvis shows a comparison of "fc_1" by "name" across "currency" of "name"
    Then the answer for the model says "unknown lookup reference"

  # E112 — Edge case: an entry over the 256 KB cap keeps the rows that fit, marks itself cut, and the comparison says so
  Scenario: Entry over the size cap
    Given the KPI tool will answer 500 rows of about 1 KB each
    When Meera forwards tool call "list_portfolio_kpis" as "fc_big" for turn 1 with:
      """
      {"limit": 500}
      """
    Then the lookup "fc_big" keeps fewer than 500 rows within the size cap
    When Jarvis shows a comparison of "fc_big" by "portfolio_company" across "as_of" of "value"
    Then the answer for the model says "built from the first"
    And the answer for the model says "of 500 rows"

  # E113 — Edge case: a plain table is unchanged by the larger cache (Phase 0 E8 still holds)
  Scenario: Plain table unchanged
    Given Demo Capital has the fund "Fund II" with the capital call "Call 4" and 7 investors late
    And Demo Capital's capital call "Call 5" has 62 investors late
    And Meera forwards tool call "list_capital_remittances" as "fc_5" for turn 1 with:
      """
      {"query": {"capital_call_id_eq": {call5}}, "limit": 100}
      """
    When Meera forwards tool call "show_table" as "fc_6" for turn 1 with:
      """
      {"call_ref": "fc_5", "columns": ["investor", "due_amount"]}
      """
    Then the screen has 50 table rows
    And the screen shows "and 12 more"
    And the lookup "fc_5" keeps 62 rows for the table

  # X101 — Error case: a column the lookup did not return draws nothing
  Scenario: Unknown pivot column
    Given Meera's lookup "fc_k1" holds the quarterly Revenue of the three companies
    When Jarvis shows a comparison of "fc_k1" by "portfolio_company" across "as_of" of "irr"
    Then Jarvis answers 200
    And the answer has no screen
    And the answer for the model says "NOTHING WAS DRAWN. Do not say a table, chart or figures are on screen. Reason: no table shown: irr not available"

  # X102 — Error case: a reference that never ran draws nothing
  Scenario: Pivot on an unknown reference
    When Jarvis shows a comparison of "fc_99" by "portfolio_company" across "as_of" of "value"
    Then the answer has no screen
    And the answer for the model says "unknown lookup reference"

  # X103 — Error case: a pivot that cannot be laid out is refused with the rule. Not a KPI lookup: there the server lays the periods out
  # itself, whatever pivot was asked for (JarvisKpiLayout)
  Scenario Outline: Malformed pivot
    Given Meera's lookup "fc_k1" of "list_capital_commitments" holds:
      | investor | as_of      | value |
      | Kotak    | 31/03/2026 | 1.00  |
      | Kotak    | 30/06/2026 | 2.00  |
    When Jarvis shows a comparison of "fc_k1" with the pivot:
      """
      <pivot>
      """
    Then the answer has no screen
    And the answer for the model says "pivot needs 1 or 2 row columns, an across column different from them, and a value column"

    Examples:
      | pivot                                                                                              |
      | {"rows": ["portfolio_company"], "across": "portfolio_company", "value": "value"}                   |
      | {"rows": ["portfolio_company"], "across": "as_of"}                                                 |
      | {"rows": ["portfolio_company", "name", "as_of"], "across": "period", "value": "value"}             |
      | {"rows": [], "across": "as_of", "value": "value"}                                                  |

  # Task 1.5 — the console demo seed is idempotent: a second run leaves one copy of each
  Scenario: Demo seed twice
    When the Jarvis demo seed runs twice
    Then the demo firm has one "Saffron Foods" portfolio company with 4 quarterly Revenue figures
    And the demo firm has one investor "Arora Family Trust"
    And the demo firm has one investor "Mehta & Sons"
