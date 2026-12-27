# add-jarvis-console (Phase 2) — charts drawn from a lookup's cached rows (show_chart).
# Business rules: openspec/changes/add-jarvis-console/business-rules.md § 2 (H103, H104, E114–E118, X104–X107). X108 is in
# features/security/jarvis_console_isolation.feature. Gemini is never called.
@jarvis @ai @rack_test
Feature: Jarvis charts

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Meera has started Jarvis

  # H103 — Happy path: three lines of four points, oldest first, drawn by the existing chart-renderer
  Scenario: KPI trend chart
    Given Meera's lookup "fc_k2" holds the quarterly Revenue of the three companies
    When Jarvis draws a "line" chart of "fc_k2" with x "as_of" and y "value" by "portfolio_company"
    Then Jarvis answers 200
    And the answer is for the "chart" slot
    And the chart is a "line" chart with 3 datasets
    And the chart dataset names are "Kestrel Labs, Nilgiri Health, Saffron Foods"
    And the chart labels are "31/12/2025, 31/03/2026, 30/06/2026, 30/09/2026"
    And the chart dataset "Saffron Foods" has the data "39.0, 42.0, 47.5, 51.0"
    And the chart is drawn by the chart-renderer controller
    And the screen shows the header "Portfolio KPI"
    And the answer for the model says "chart shown"

  # H104 — Happy path: a bar chart without series; money is in major units and the axis names the currency
  Scenario: Bar chart without series
    Given Meera's lookup "fc_r1" of "list_capital_remittances" holds:
      | investor            | capital_call | call_amount     |
      | Kotak Family Office | Call 4       | ₹1,10,00,000.00 |
      | Arora Holdings      | Call 4       | ₹85,00,000.00   |
      | Nair Trust          | Call 4       | ₹62,00,000.00   |
    When Jarvis draws a "bar" chart of "fc_r1" with x "investor" and y "call_amount"
    Then the chart is a "bar" chart with 1 datasets
    And the chart labels are "Arora Holdings, Kotak Family Office, Nair Trust"
    And the chart dataset "Call amount" has the data "8500000, 11000000, 6200000"
    And the chart y axis is titled "INR"

  # E114 — Edge case: a stacked bar stacks both scales and has one dataset per series
  Scenario: Stacked bar
    Given Meera's lookup "fc_r2" of "list_capital_remittances" holds:
      | investor            | capital_call | call_amount     |
      | Kotak Family Office | Call 3       | ₹1,00,00,000.00 |
      | Kotak Family Office | Call 4       | ₹1,10,00,000.00 |
      | Nair Trust          | Call 3       | ₹60,00,000.00   |
      | Nair Trust          | Call 4       | ₹62,00,000.00   |
    When Jarvis draws a "stacked_bar" chart of "fc_r2" with x "investor" and y "call_amount" by "capital_call"
    Then the chart is a "bar" chart with 2 datasets
    And the chart stacks both scales
    And the chart dataset "Call 3" has the data "10000000, 6000000"

  # E115 — Edge case: more than 8 series keep the first 8 by name and say so
  Scenario: Too many series
    Given Meera's lookup "fc_k3" holds the Revenue of 11 companies for 1 months
    When Jarvis draws a "bar" chart of "fc_k3" with x "as_of" and y "value" by "portfolio_company"
    Then the chart is a "bar" chart with 8 datasets
    And the answer for the model says "chart shown"
    And the answer for the model says "and 3 more series"

  # E116 — Edge case: more than 24 x values keep the newest 24 and say how many earlier ones were left out
  Scenario: Too many x values
    Given Meera's lookup "fc_k4" holds the Revenue of "Saffron Foods" for each month from "31/01/2024" to "30/06/2026"
    When Jarvis draws a "line" chart of "fc_k4" with x "as_of" and y "value"
    Then the chart has 24 labels
    And the answer for the model says "and 6 earlier points"

  # E117 — Edge case: a duplicate point is left empty and named, never summed or picked
  Scenario: Duplicate point
    Given Meera's lookup "fc_k5" holds a duplicate Revenue of "Saffron Foods" for 31/03/2026
    When Jarvis draws a "line" chart of "fc_k5" with x "as_of" and y "value" by "portfolio_company"
    Then the chart dataset "Saffron Foods" has the data "10.0, 11.0, 12.0, 13.0, 14.0, 15.0, 16.0, 17.0, null, 19.0, 20.0, 21.0, 22.0, 23.0, 24.0"
    And the answer for the model says "Saffron Foods × 31/03/2026"

  # E118 — Edge case: a second chart in the same turn replaces the first
  Scenario: Second chart in one turn
    Given Meera's lookup "fc_k2" holds the quarterly Revenue of the three companies
    When Jarvis draws a "line" chart of "fc_k2" with x "as_of" and y "value" by "portfolio_company" in turn 3
    Then the answer says the chart is the first of its turn
    When Jarvis draws a "bar" chart of "fc_k2" with x "as_of" and y "value" by "portfolio_company" in turn 3
    Then the answer says the chart replaces the last one
    And the answer for the model says "chart replaced"
    When Jarvis draws a "bar" chart of "fc_k2" with x "as_of" and y "value" by "portfolio_company" in turn 4
    Then the answer says the chart is the first of its turn

  # X104 — Error case: only line, bar, stacked_bar and scatter are drawn
  Scenario: Unknown chart kind
    Given Meera's lookup "fc_k2" holds the quarterly Revenue of the three companies
    When Jarvis draws a "pie" chart of "fc_k2" with x "as_of" and y "value"
    Then the answer has no screen
    And the answer for the model says "chart kind must be line, bar, stacked_bar or scatter"

  # X105 — Error case: a column with no numbers cannot be the y axis
  Scenario: Nothing to plot
    Given Meera's lookup "fc_k2" holds the quarterly Revenue of the three companies
    When Jarvis draws a "bar" chart of "fc_k2" with x "as_of" and y "portfolio_company"
    Then the answer has no screen
    And the answer for the model says "portfolio_company has no numbers to plot"

  # X106 — Edge case: amounts in two currencies are never drawn on one axis: one chart per currency in the same card (changed Dec 19,
  # 2026; it was refused, and "plot them separately for Rs and dollars" could not work because a second chart replaces the first)
  Scenario: Mixed currencies
    Given Meera's lookup "fc_m1" of "list_capital_commitments" holds:
      | investor       | committed_amount |
      | Kotak Family   | ₹1,00,00,000.00  |
      | Nair Trust     | $1,100,000.00    |
      | Rao Holdings   | $250,000.00      |
    When Jarvis draws a "bar" chart of "fc_m1" with x "investor" and y "committed_amount"
    Then Jarvis answers 200
    And the answer for the model says "drawn as 2 charts, one per currency (INR and USD)"
    And the card holds 2 charts: "INR" labelled "Kotak Family" and "USD" labelled "Nair Trust, Rao Holdings"

  # E434 — Edge case: Jarvis asks for one currency: only that currency's rows are drawn; a currency the lookup lacks is said
  Scenario: One currency of a mixed lookup
    Given Meera's lookup "fc_m2" of "list_capital_commitments" holds:
      | investor       | committed_amount |
      | Kotak Family   | ₹1,00,00,000.00  |
      | Nair Trust     | $1,100,000.00    |
    When Jarvis draws a "bar" chart of "fc_m2" with x "investor" and y "committed_amount" in "USD"
    Then the card holds 1 chart: "USD" labelled "Nair Trust"
    When Jarvis draws a "bar" chart of "fc_m2" with x "investor" and y "committed_amount" in "EUR"
    Then the answer has no screen
    And the answer for the model says "no EUR amounts to chart; the lookup has INR and USD"

  # X107 — Error case: a lookup that never ran draws nothing
  Scenario: Chart on an unknown reference
    When Jarvis draws a "line" chart of "fc_99" with x "as_of" and y "value"
    Then the answer has no screen
    And the answer for the model says "unknown lookup reference"

  # Column the lookup did not return (names the column, draws nothing)
  Scenario: Unknown chart column
    Given Meera's lookup "fc_k2" holds the quarterly Revenue of the three companies
    When Jarvis draws a "line" chart of "fc_k2" with x "as_of" and y "irr"
    Then the answer has no screen
    And the answer for the model says "no chart shown: irr not available"

  # H170 — Happy path: realized and unrealized gains plotted together, one dataset per column, named after the column
  Scenario: Two columns in one chart
    Given Meera's lookup "fc_g1" of "list_capital_commitments" holds:
      | investor     | realized_gain | unrealized_gain |
      | Kotak Family | ₹10,00,000.00 | ₹4,00,000.00    |
      | Nair Trust   | ₹6,00,000.00  | ₹9,00,000.00    |
    When Jarvis draws a "bar" chart of "fc_g1" with x "investor" and y columns "realized_gain, unrealized_gain"
    Then the chart is a "bar" chart with 2 datasets
    And the chart dataset names are "Realized gain, Unrealized gain"
    And the chart dataset "Unrealized gain" has the data "400000, 900000"
    And the chart y axis is titled "INR"
    And the answer for the model says "chart shown"

  # H171 — Happy path: the snapshot kept for Jarvis activity holds every dataset
  Scenario: Snapshot keeps both datasets
    Given Meera's lookup "fc_g1" of "list_capital_commitments" holds:
      | investor     | realized_gain | unrealized_gain |
      | Kotak Family | ₹10,00,000.00 | ₹4,00,000.00    |
    When Jarvis draws a "line" chart of "fc_g1" with x "investor" and y columns "realized_gain, unrealized_gain"
    Then the turn's snapshot holds a chart with 2 datasets

  # E290 — Edge case: several y columns together with series are refused in words
  Scenario: Several columns and series
    Given Meera's lookup "fc_g1" of "list_capital_commitments" holds:
      | investor     | fund   | realized_gain | unrealized_gain |
      | Kotak Family | Fund I | ₹10,00,000.00 | ₹4,00,000.00    |
    When Jarvis draws a "bar" chart of "fc_g1" with x "investor" and y columns "realized_gain, unrealized_gain" by "fund"
    Then the answer has no screen
    And the answer for the model says "Chart several columns, or one column split by series, not both"

  # E291 — Edge case: columns in different currencies are not drawn on one axis
  Scenario: Several columns in different currencies
    Given Meera's lookup "fc_g2" of "list_capital_commitments" holds:
      | investor     | realized_gain | unrealized_gain |
      | Kotak Family | ₹10,00,000.00 | $4,000.00       |
    When Jarvis draws a "bar" chart of "fc_g2" with x "investor" and y columns "realized_gain, unrealized_gain"
    Then the answer has no screen
    And the answer for the model says "are in different currencies; chart them separately"

  # E292 — Edge case: at most four columns
  Scenario: Five columns
    Given Meera's lookup "fc_g3" of "list_capital_commitments" holds:
      | investor | a    | b    | c    | d    | e    |
      | Kotak    | 1.00 | 2.00 | 3.00 | 4.00 | 5.00 |
    When Jarvis draws a "bar" chart of "fc_g3" with x "investor" and y columns "a, b, c, d, e"
    Then the answer has no screen
    And the answer for the model says "Chart at most 4 columns at once"

  # E293 — Edge case: a duplicate point in one of several columns is still left empty and named, never summed
  Scenario: Duplicate point with several columns
    Given Meera's lookup "fc_g4" of "list_capital_commitments" holds:
      | investor | realized_gain | unrealized_gain |
      | Kotak    | ₹1,00.00      | ₹2,00.00        |
      | Kotak    | ₹3,00.00      | ₹4,00.00        |
      | Tata     | ₹5,00.00      | ₹6,00.00        |
    When Jarvis draws a "bar" chart of "fc_g4" with x "investor" and y columns "realized_gain, unrealized_gain"
    Then the chart dataset "Realized gain" has the data "null, 500.0"
    And the answer for the model says "had more than one value and is left empty"
