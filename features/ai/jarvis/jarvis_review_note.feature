# Jarvis note / summary skill (docs/modules/ai/jarvis/jarvis_reviews_design.md, "Note / summary skill", rules NOTE-*). "Write a note on the KPI
# performance for investors": the pack is built from THIS conversation's lookups (nothing new is read), every figure, change, total and date is worked
# out in Ruby, one Gemini 3.8 Flash call writes a title and a few short paragraphs, and every figure is checked against the facts it cites.
# Delivered like a review (card, Ready answers, /jarvis_deep_runs/:id) as a draft with Copy and Print; never sent anywhere. Gemini is never called.
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis note and summary

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis

  # NOTE-H1 — Which portfolio companies' KPIs fell against the previous period? Same unit, currency and period type; by the metric's own direction
  Scenario: Which portfolio companies' KPIs fell against the previous period?
    Given Meera's lookup "fc_k1" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit    | currency | rag_direction    |
      | Aurora Labs | 31/03/2026 | Revenue | 20.0 | quarterly | crores | INR | higher_is_better |
      | Aurora Labs | 30/06/2026 | Revenue | 15.0 | quarterly | crores | INR | higher_is_better |
      | Kestrel Labs | 31/03/2026 | Revenue | 18.2 | quarterly | crores | INR | higher_is_better |
      | Kestrel Labs | 30/06/2026 | Revenue | 16.9 | quarterly | crores | INR | higher_is_better |
      | Nilgiri Health | 31/03/2026 | Revenue | 9.4 | quarterly | crores | INR | higher_is_better |
      | Nilgiri Health | 30/06/2026 | Revenue | 12.0 | quarterly | crores | INR | higher_is_better |
      | Cedar Foods | 31/03/2026 | EBITDA | -1.0 | quarterly | crores | INR | higher_is_better |
      | Cedar Foods | 30/06/2026 | EBITDA | -0.6 | quarterly | crores | INR | higher_is_better |
      | Orion Foods | 31/03/2026 | Revenue | 7.5 | quarterly | crores | INR | higher_is_better |
    And Gemini Flash writes a note titled "KPI performance, second quarter" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "internal"
    Then Jarvis is answered "Note started"
    And Jarvis is not told any figure
    And the review is a review run
    And the deep run is "done"
    And the note's flag in "Performance" saying "Revenue at Aurora Labs (quarterly) fell by INR 5.0 crores (25.0%) from INR 20.0 crores (March 31, 2026) to INR 15.0 crores (June 30, 2026)" is "medium"
    And the note's flag in "Performance" saying "Revenue at Kestrel Labs (quarterly) fell by INR 1.3 crores (7.1%)" is "low"
    And the note's flag in "Performance" saying "Revenue at Nilgiri Health (quarterly) rose by INR 2.6 crores (27.7%)" is "low"
    And the note's flag in "Performance" saying "EBITDA at Cedar Foods (quarterly) rose by INR 0.4 crores (40.0%) from minus INR 1.0 crores" is "low"
    And the review has a fact "Revenue at Kestrel Labs (quarterly), fall in percent" with the value "7.1"
    And every finding of the review is verified
    And the note is a draft titled "KPI performance, second quarter"

  # NOTE-E5 — Is a loss written as a profit? The shared number check is not loosened: a negative value is a "below zero by" magnitude fact and the text says "minus"
  Scenario: A loss is never backed as a profit
    Given Meera's lookup "fc_k1b" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit    | currency | rag_direction    |
      | Cedar Foods | 31/03/2026 | EBITDA | -1.0 | quarterly | crores | INR | higher_is_better |
      | Cedar Foods | 30/06/2026 | EBITDA | -0.6 | quarterly | crores | INR | higher_is_better |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "internal"
    Then the review has a fact "EBITDA at Cedar Foods (quarterly), previous period, below zero by" with the value "INR 1.0 crores"
    And the review finding "EBITDA at Cedar Foods" is "verified"

  # NOTE-H1 — Is a 900% rise really a unit change? Values in different units are never compared; a monthly figure is not compared with a quarterly one
  Scenario: Different units, period types and budgets are never mixed
    Given Meera's lookup "fc_k1c" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit    | currency | rag_direction    |
      | Aurora Labs | 31/03/2026 | Revenue | 200.0 | quarterly | lakhs | INR | higher_is_better |
      | Aurora Labs | 30/06/2026 | Revenue | 15.0 | quarterly | crores | INR | higher_is_better |
      | Kestrel Labs | 31/05/2026 | Revenue | 5.0 | monthly | crores | INR | higher_is_better |
      | Kestrel Labs | 30/06/2026 | Revenue | 16.9 | quarterly | crores | INR | higher_is_better |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "internal"
    Then the note has no flag saying "Revenue at Aurora Labs (quarterly)"
    And the note has no flag saying "Revenue at Kestrel Labs (quarterly)"
    And the note has no flag saying "Revenue at Kestrel Labs (monthly)"
    And the note's flag in "Notes on the data" saying "4 company metrics have a single period" is "low"

  # NOTE-H1 — Are budgets mixed with actuals? Budget rows (report tag Budget) are left out
  Scenario: Budget rows are left out
    Given Meera's lookup "fc_k1d" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit    | currency | rag_direction    | tag_list |
      | Aurora Labs       | 31/03/2026 | Revenue | 20.0  | quarterly | crores  | INR      | higher_is_better | Actual   |
      | Aurora Labs       | 30/06/2026 | Revenue | 15.0  | quarterly | crores  | INR      | higher_is_better | Actual   |
      | Aurora Labs       | 30/06/2026 | Revenue | 30.0  | quarterly | crores  | INR      | higher_is_better | Budget   |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "internal"
    Then the note's flag in "Performance" saying "Revenue at Aurora Labs (quarterly) fell by INR 5.0 crores (25.0%)" is "medium"

  # NOTE-H1 — Is the previous period really the one before? Two years apart is not compared
  Scenario: Periods that are not consecutive are not compared
    Given Meera's lookup "fc_k1e" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit    | currency | rag_direction    |
      | Aurora Labs | 30/06/2024 | Revenue | 20.0 | quarterly | crores | INR | higher_is_better |
      | Aurora Labs | 30/06/2026 | Revenue | 15.0 | quarterly | crores | INR | higher_is_better |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "internal"
    Then the note has no flag saying "Revenue at Aurora Labs"
    And the note's flag in "Notes on the data" saying "1 of 1 company metrics were not compared" is "low"

  # NOTE-H2 — Which moves are bad? Cost rising is bad, a metric with no direction is never called bad, a percentage metric moves in points,
  # and a sign flip has no percentage
  Scenario: Direction, percentage points and sign flips
    Given Meera's lookup "fc_k1f" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit    | currency | rag_direction    |
      | Aurora Labs | 31/03/2026 | Burn | 2.0 | quarterly | crores | INR | lower_is_better |
      | Aurora Labs | 30/06/2026 | Burn | 3.0 | quarterly | crores | INR | lower_is_better |
      | Kestrel Labs | 31/03/2026 | Revenue | 20.0 | quarterly | crores | INR |  |
      | Kestrel Labs | 30/06/2026 | Revenue | 10.0 | quarterly | crores | INR |  |
      | Nilgiri Health | 31/03/2026 | Margin | 12.0 | quarterly | % |  | higher_is_better |
      | Nilgiri Health | 30/06/2026 | Margin | 10.0 | quarterly | % |  | higher_is_better |
      | Cedar Foods | 31/03/2026 | EBITDA | 1.0 | quarterly | crores | INR | higher_is_better |
      | Cedar Foods | 30/06/2026 | EBITDA | -1.0 | quarterly | crores | INR | higher_is_better |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "internal"
    Then the note's flag in "Performance" saying "Burn at Aurora Labs (quarterly) rose by INR 1.0 crores (50.0%)" is "medium"
    And the note's flag in "Performance" saying "Revenue at Kestrel Labs (quarterly) fell by INR 10.0 crores (50.0%)" is "low"
    And the note's flag in "Performance" saying "Whether this is better or worse is not stated for this metric" is "low"
    And the note's flag in "Performance" saying "Margin at Nilgiri Health (quarterly) fell by 2.0 percentage points" is "low"
    And the note's flag in "Performance" saying "EBITDA at Cedar Foods (quarterly) turned negative from INR 1.0 crores" is "medium"
    And the note has no flag saying "EBITDA at Cedar Foods (quarterly) turned negative by"

  # NOTE-H3 — Who has not reported the newest period? (an internal note names the company and how late it is; the investor note says nothing of it)
  Scenario: Who has not reported the newest period?
    Given Meera's lookup "fc_k2" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit    | currency | rag_direction    |
      | Kestrel Labs | 31/03/2026 | Revenue | 18.2 | quarterly | crores | INR | higher_is_better |
      | Kestrel Labs | 30/06/2026 | Revenue | 16.9 | quarterly | crores | INR | higher_is_better |
      | Orion Foods | 31/03/2026 | Revenue | 7.5 | quarterly | crores | INR | higher_is_better |
    And Gemini Flash writes a note titled "KPI reporting" that follows the flags
    When Meera asks Jarvis for a note on "KPI reporting" for "internal"
    Then the note has the sections "Overview, Performance, Points to chase, Notes on the data"
    And the note's flag in "Points to chase" saying "Orion Foods has not reported past March 31, 2026, 91 days before the newest quarterly period" is "medium"
    And the note's flag in "Notes on the data" saying "1 of 2 company metrics have a single period" is "low"
    And the note's flag in "Notes on the data" saying "Named: Revenue at Orion Foods." is "low"
    And every finding of the review is verified

  # NOTE-E6 — What does an investor read? Plain figures; nothing to chase, no data-quality notes, no names of late companies, no "conversation"
  Scenario: What does an investor read?
    Given Meera's lookup "fc_k3" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit    | currency | rag_direction    |
      | Kestrel Labs | 31/03/2026 | Revenue | 18.2 | quarterly | crores | INR | higher_is_better |
      | Kestrel Labs | 30/06/2026 | Revenue | 16.9 | quarterly | crores | INR | higher_is_better |
      | Orion Foods | 31/03/2026 | Revenue | 7.5 | quarterly | crores | INR | higher_is_better |
    And Gemini Flash writes a note titled "Portfolio KPIs" that follows the flags
    When Meera asks Jarvis for a note on "the KPI performance" for "investors"
    Then the note has the sections "Overview, Performance"
    And the note has no flag saying "Orion Foods"
    And the note has no flag saying "single period"
    And the note has no flag saying "Written from"
    And the note has no flag saying "sitting"
    And the note writer's data is for "investors"
    And the note writer was not given the word "Orion Foods"
    And every finding of the review is verified

  # NOTE-E6 — Do other investors' names or amounts reach an investor note? Only investor-safe lookups are used, and only one fund's
  Scenario: An investor note leaves out other investors and other funds
    Given Meera's lookup "fc_r5" of "list_capital_remittances" holds:
      | investor       | call_amount     |
      | Arora Holdings | ₹45,00,000.00   |
      | Chopra Trust   | ₹20,00,000.00   |
    And Meera's lookup "fc_v1" of "list_valuations" holds:
      | fund_name | valuation_date | per_share_value |
      | Fund II   | 2026-09-30     | 10.5            |
    And Meera's lookup "fc_v2" of "list_portfolio_holdings" holds:
      | fund_name | portfolio_company | fmv      |
      | Fund I    | Kestrel Labs      | 1,200.00 |
    And Meera's lookup "fc_k13" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit    | currency | rag_direction    |
      | Kestrel Labs | 31/03/2026 | Revenue | 18.2 | quarterly | crores | INR | higher_is_better |
      | Kestrel Labs | 30/06/2026 | Revenue | 16.9 | quarterly | crores | INR | higher_is_better |
    And Gemini Flash writes a note titled "Fund update" that follows the flags
    When Meera asks Jarvis for a note on "fund update" for "investors"
    Then the note used 2 answers
    And the note writer was not given the word "Arora Holdings"
    And the note writer was not given the word "Fund II"

  # NOTE-X1 — Error case: an investor note with only investor-level lookups missing is told so, no run
  Scenario: An investor note with only remittance answers
    Given Meera's lookup "fc_r6" of "list_capital_remittances" holds:
      | investor       | call_amount     |
      | Arora Holdings | ₹45,00,000.00   |
    When Meera asks Jarvis for a note on "the capital call" for "investors"
    Then Jarvis is answered "None of the answers so far can go in a note for investors"
    And no deep run exists

  # NOTE-H4 — What is the total, split by status, and who is highest and lowest? Only when every row was read
  Scenario: What is the total and who is highest and lowest?
    Given Meera's lookup "fc_r1" of "list_capital_remittances" holds:
      | investor       | call_amount     | status   |
      | Arora Holdings | ₹45,00,000.00   | Verified |
      | Bhatt Family   | ₹30,00,000.00   | Pending  |
      | Chopra Trust   | ₹20,00,000.00   | Verified |
    And Gemini Flash writes a note titled "Call summary" that follows the flags
    When Meera asks Jarvis for a note on "the capital call" for "internal"
    Then the note's flag in "Performance" saying "Total call amount by status, capital remittances: Pending INR 3,000,000.00 (1 row); Verified INR 6,500,000.00 (2 rows)" is "low"
    And the note's flag in "Performance" saying "Arora Holdings has the highest call amount (INR 4,500,000.00) and Chopra Trust the lowest (INR 2,000,000.00)" is "low"
    And the note has no flag saying "Pending has the highest"
    And every finding of the review is verified

  # NOTE-H4 — Is a table of amounts in two currencies, or a NAV column, added up? Never across currencies, never a snapshot
  Scenario: No total across currencies and none for a snapshot column
    Given Meera's lookup "fc_r7" of "list_capital_remittances" holds:
      | investor       | call_amount     | nav_per_unit |
      | Arora Holdings | ₹45,00,000.00   | 12.5         |
      | Chopra Trust   | $20,000.00      | 13.5         |
    And Gemini Flash writes a note titled "Call summary" that follows the flags
    When Meera asks Jarvis for a note on "the capital call" for "internal"
    Then the note's flag in "Performance" saying "Total call amount, capital remittances: INR 4,500,000.00 (1 row); USD 20,000.00 (1 row)" is "low"
    And the note has no flag saying "Total nav per unit"
    And the note has no flag saying "highest call amount"

  # NOTE-H4 — Is a row named by its status? Never: with no name column there is no ranking
  Scenario: A row is never named by its status
    Given Meera's lookup "fc_r8" of "list_capital_remittances" holds:
      | status   | call_amount     |
      | Verified | ₹45,00,000.00   |
      | Pending  | ₹30,00,000.00   |
    And Gemini Flash writes a note titled "Call summary" that follows the flags
    When Meera asks Jarvis for a note on "the capital call" for "internal"
    Then the note has no flag saying "highest call amount"

  # NOTE-E1 — A list the cache only partly holds is "N of M" and nothing, KPI changes included, is worked out from it
  Scenario: A list that is only partly read
    Given Meera's lookup "fc_r2" of "list_capital_remittances" kept these rows out of 120:
      | investor       | call_amount     |
      | Arora Holdings | ₹45,00,000.00   |
      | Bhatt Family   | ₹30,00,000.00   |
    And Meera's lookup "fc_k14" of "list_portfolio_kpis" kept these rows out of 900:
      | portfolio_company | as_of      | name    | value | period    | unit   | currency | rag_direction    |
      | Aurora Labs       | 31/03/2026 | Revenue | 20.0  | quarterly | crores | INR      | higher_is_better |
      | Aurora Labs       | 30/06/2026 | Revenue | 15.0  | quarterly | crores | INR      | higher_is_better |
    And Gemini Flash writes a note titled "Call summary" that follows the flags
    When Meera asks Jarvis for a note on "the capital call and KPI" for "internal"
    Then the note's flag in "Notes on the data" saying "Only 2 of 120 capital remittances rows were read, so no total, ranking or change was worked out from them." is "low"
    And the note's flag in "Notes on the data" saying "Only 2 of 900 portfolio kpis rows were read" is "low"
    And the note has no flag saying "Total call amount"
    And the note has no flag saying "Revenue at Aurora Labs"

  # NOTE-E2 — A blank value is a gap to chase (internal note), counted, never read as zero
  Scenario: Rows with no value
    Given Meera's lookup "fc_r3" of "list_capital_remittances" holds:
      | investor       | call_amount     |
      | Arora Holdings | ₹45,00,000.00   |
      | Bhatt Family   |                 |
      | Chopra Trust   | ₹20,00,000.00   |
    And Gemini Flash writes a note titled "Call summary" that follows the flags
    When Meera asks Jarvis for a note on "the capital call" for "internal"
    Then the note's flag in "Points to chase" saying "1 of 3 capital remittances rows have no call amount." is "medium"
    And the review has a fact "Rows with no call amount: Capital remittances" with the value "1"

  # NOTE-E3 — A topic keeps the note on the lookups about it; the same query twice counts once; the newest 8 are kept
  Scenario: A note on KPIs ignores the capital call answers
    Given Meera's lookup "fc_r4" of "list_capital_remittances" holds:
      | investor       | call_amount     |
      | Arora Holdings | ₹45,00,000.00   |
      | Chopra Trust   | ₹20,00,000.00   |
    And Meera's lookup "fc_k4" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit    | currency | rag_direction    |
      | Kestrel Labs | 31/03/2026 | Revenue | 18.2 | quarterly | crores | INR | higher_is_better |
      | Kestrel Labs | 30/06/2026 | Revenue | 16.9 | quarterly | crores | INR | higher_is_better |
    And Meera's lookup "fc_k4b" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit    | currency | rag_direction    |
      | Kestrel Labs | 31/03/2026 | Revenue | 18.2 | quarterly | crores | INR | higher_is_better |
      | Kestrel Labs | 30/06/2026 | Revenue | 16.9 | quarterly | crores | INR | higher_is_better |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "internal"
    Then the note is written from 1 of 3 answers
    And the note has no flag saying "Arora Holdings"
    And the note's flag in "Overview" saying "Written from 1 of 3 answers held: Portfolio kpis, and 2 more not used." is "low"
    And the note has one flag saying "Revenue at Kestrel Labs (quarterly) fell"

  # NOTE-H5 — "Data as of" is the date of the figures, never the day they were fetched
  Scenario: The data as of line
    Given Meera's lookup "fc_k5" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit    | currency | rag_direction    |
      | Kestrel Labs | 31/03/2026 | Revenue | 18.2 | quarterly | crores | INR | higher_is_better |
      | Kestrel Labs | 30/06/2026 | Revenue | 16.9 | quarterly | crores | INR | higher_is_better |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "investors"
    Then the note's data line is "Data as of June 30, 2026"

  Scenario: The data as of line with a valuation date
    Given Meera's lookup "fc_v3" of "list_valuations" holds:
      | fund_name | valuation_date | per_share_value |
      | Fund I    | 2026-09-30     | 12.0            |
    And Meera's lookup "fc_k5b" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit    | currency | rag_direction    |
      | Kestrel Labs | 31/03/2026 | Revenue | 18.2 | quarterly | crores | INR | higher_is_better |
      | Kestrel Labs | 30/06/2026 | Revenue | 16.9 | quarterly | crores | INR | higher_is_better |
    And Gemini Flash writes a note titled "Fund update" that follows the flags
    When Meera asks Jarvis for a note on "fund update" for "investors"
    Then the note's data line is "Data as of September 30, 2026 (valuations), June 30, 2026 (kpis)"

  Scenario: The data as of line when the answers carry no date
    Given Meera's lookup "fc_r9" of "list_capital_remittances" holds:
      | investor       | call_amount     |
      | Arora Holdings | ₹45,00,000.00   |
    And Gemini Flash writes a note titled "Call summary" that follows the flags
    When Meera asks Jarvis for a note on "the capital call" for "internal"
    Then the note's data line is "The reporting date of the figures is not stated in the answers"

  # NOTE-E5 — Edge case: a wrong figure in a paragraph is shown "Not checked" and is left out of what Copy takes
  Scenario: A wrong figure is not copied
    Given Meera's lookup "fc_k6" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit   | currency | rag_direction    |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  | quarterly | crores | INR | higher_is_better |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  | quarterly | crores | INR | higher_is_better |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    And Gemini Flash changes "7.1%" to "9.9%" in every finding
    When Meera asks Jarvis for a note on "KPI performance" for "investors"
    And Meera opens the page of the review
    Then the review finding "fell by INR 1.3 crores (9.9%)" is "not_checked" because "number_mismatch"
    And the page shows the review marked "Not checked"
    And the text Copy takes does not contain "9.9%"
    And the text Copy takes contains "KPI performance"

  # NOTE-E6 — Edge case: a title with a figure no fact backs is replaced by a plain one
  Scenario: A title with an invented figure
    Given Meera's lookup "fc_k7" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit   | currency | rag_direction    |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  | quarterly | crores | INR | higher_is_better |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  | quarterly | crores | INR | higher_is_better |
    And Gemini Flash writes a note titled "Revenue up 99% across the portfolio" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "investors"
    Then the note's title is "Note on KPI performance" because the writer's title held a figure no fact backs

  # NOTE-E7 — Edge case: a recommendation is never passed as checked
  Scenario: A recommendation in a paragraph
    Given Meera's lookup "fc_k8" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit   | currency | rag_direction    |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  | quarterly | crores | INR | higher_is_better |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  | quarterly | crores | INR | higher_is_better |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    And Gemini Flash rewrites the finding containing "Kestrel Labs (quarterly) fell" as "We recommend you sell the stake in Kestrel Labs."
    When Meera asks Jarvis for a note on "KPI performance" for "investors"
    Then the review finding "sell the stake" is "not_checked" because "recommendation"

  # NOTE-E4 — Does the note forecast or promise? "will", "on track", "consider selling" are never passed as checked, in a paragraph, a title or a next step
  Scenario: A forecast or a promise is not passed as checked
    Given Meera's lookup "fc_k15" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit   | currency | rag_direction    |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  | quarterly | crores | INR      | higher_is_better |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  | quarterly | crores | INR      | higher_is_better |
    And Gemini Flash writes a note titled "Kestrel will recover" that follows the flags
    And Gemini Flash rewrites the finding containing "Kestrel Labs (quarterly) fell" as "Revenue at Kestrel Labs is on track to recover, so consider selling."
    And Gemini Flash adds the next step "Kestrel Labs will report again soon."
    When Meera asks Jarvis for a note on "KPI performance" for "internal"
    Then the review finding "on track" is "not_checked" because "recommendation"
    And the note's title is "Note on KPI performance" because the writer's title held a figure no fact backs
    And the review next step "will report again" is "not_checked"
    And Meera opens the page of the review
    And the page of the review says 1 paragraph is left out of Copy

  # NOTE-E4 — An investor note has no questions or next steps even when the writer adds some
  Scenario: An investor note carries no next steps
    Given Meera's lookup "fc_k16" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit   | currency | rag_direction    |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  | quarterly | crores | INR      | higher_is_better |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  | quarterly | crores | INR      | higher_is_better |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    And Gemini Flash adds the next step "Chase Orion Foods."
    When Meera asks Jarvis for a note on "KPI performance" for "investors"
    Then the note has no next steps

  # NOTE-E3 — Which answers were used and when? The card says
  Scenario: The card lists the answers used
    Given Meera's lookup "fc_k17" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit   | currency | rag_direction    |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  | quarterly | crores | INR      | higher_is_better |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  | quarterly | crores | INR      | higher_is_better |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "investors"
    And Meera opens the page of the review
    Then the note page lists the answer used "Portfolio kpis (2 rows"

  # NOTE-H5 — The note's own page: draft mark, Copy, Print, the data line, the facts each paragraph cites
  Scenario: The note page
    Given Meera's lookup "fc_k9" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit   | currency | rag_direction    |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  | quarterly | crores | INR | higher_is_better |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  | quarterly | crores | INR | higher_is_better |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "investors"
    And Meera opens the page of the review
    Then the note page shows the draft mark, Copy and Print
    And the note page shows the data line "Data as of"
    And the page lists the fact "Revenue at Kestrel Labs (quarterly), latest" under the finding
    And the text Copy takes contains "Revenue at Kestrel Labs (quarterly) fell by INR 1.3 crores (7.1%)"
    And the text Copy takes contains "Data as of"

  # NOTE-X1 — Error case: nothing looked up yet: Jarvis is told to look things up first, no run, no model call
  Scenario: A note with nothing looked up
    Given Gemini Flash writes a note titled "Empty" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "investors"
    Then Jarvis is answered "Ask me the questions first"
    And no deep run exists
    And the review writer was not asked

  # NOTE-X2 — Error case: the audience is one of two; anything else is asked again
  Scenario: Who is the note for?
    Given Meera's lookup "fc_k10" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit   | currency | rag_direction    |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  | quarterly | crores | INR | higher_is_better |
    When Meera asks Jarvis for a note on "KPI performance" for "the press"
    Then Jarvis is answered "Say who the note is for"
    And no deep run exists

  # NOTE-X3 — Error case: a note is Flash only, on the firm's own Gemini key, with no tools and no promises
  Scenario: A note uses Flash only
    Given Demo Capital has no Gemini key but has an Anthropic key
    And Meera's lookup "fc_k11" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit   | currency | rag_direction    |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  | quarterly | crores | INR | higher_is_better |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "investors"
    Then Jarvis is answered "Reviews need the firm's Gemini key."
    And no deep run exists
    And the review writer was not asked

  Scenario: The writer is asked once, with no tools
    Given Meera's lookup "fc_k12" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value | period    | unit   | currency | rag_direction    |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  | quarterly | crores | INR | higher_is_better |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  | quarterly | crores | INR | higher_is_better |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "investors"
    Then the review writer was asked once for the model "gemini-3.8-flash"
    And the note writer's brief forbids promises and recommendations

  # NOTE-X4 — Error case: a note is not asked for as a review of a record
  Scenario: start_review does not write notes
    When Meera asks Jarvis to review the kind "note"
    Then Jarvis is answered "call write_note"
    And no deep run exists

  # NOTE-I1 — The instruction: a request for a note calls write_note, and a follow-up keeps its subject
  Scenario: The instruction names the note tool and keeps the subject
    Then the instruction answer includes "call write_note"
    And the instruction answer includes "Never answer a request for a note or summary with only a table"
    And the instruction answer includes "A follow-up keeps the subject the user was on"
    And the instruction answer includes "those companies' KPIs, not fund ratios or returns"
