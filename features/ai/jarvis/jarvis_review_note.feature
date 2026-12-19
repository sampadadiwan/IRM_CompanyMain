# Jarvis note / summary skill (docs/modules/ai/jarvis/jarvis_reviews_design.md, "Note / summary skill", rules NOTE-*). "Write a note on the KPI
# performance for investors": the pack is built from THIS sitting's lookups (nothing new is read), every figure, change, total and date is worked
# out in Ruby, one Gemini 3.8 Flash call writes a title and a few short paragraphs, and every figure is checked against the facts it cites.
# Delivered like a review (card, Ready answers, /jarvis_deep_runs/:id) as a draft with Copy and Print; never sent anywhere. Gemini is never called.
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis note and summary

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis

  # NOTE-H1 — Which portfolio companies' KPIs fell against the previous period?
  Scenario: Which portfolio companies' KPIs fell against the previous period?
    Given Meera's lookup "fc_k1" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value |
      | Aurora Labs       | 31/03/2026 | Revenue | 20.0  |
      | Aurora Labs       | 30/06/2026 | Revenue | 15.0  |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  |
      | Nilgiri Health    | 31/03/2026 | Revenue | 9.4   |
      | Nilgiri Health    | 30/06/2026 | Revenue | 12.0  |
      | Cedar Foods       | 31/03/2026 | EBITDA  | -1.0  |
      | Cedar Foods       | 30/06/2026 | EBITDA  | -0.6  |
      | Orion Foods       | 31/03/2026 | Revenue | 7.5   |
    And Gemini Flash writes a note titled "KPI performance, second quarter" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "internal"
    Then Jarvis is answered "Note started"
    And Jarvis is not told any figure
    And the review is a review run
    And the deep run is "done"
    And the note's flag in "Performance" saying "Revenue at Aurora Labs fell 25.0% from 20.0 (March 31, 2026) to 15.0 (June 30, 2026)" is "medium"
    And the note's flag in "Performance" saying "Revenue at Kestrel Labs fell 7.1%" is "low"
    And the note's flag in "Performance" saying "Revenue at Nilgiri Health rose 27.7%" is "low"
    And the note's flag in "Performance" saying "EBITDA at Cedar Foods rose 40.0% from -1.0" is "low"
    And the review has a fact "Revenue at Kestrel Labs, fall in percent" with the value "7.1"
    And the review has a fact "Revenue at Aurora Labs, fall" with the value "5.0"
    And every finding of the review is verified
    And the note is a draft titled "KPI performance, second quarter"

  # NOTE-H2 — Who has not reported the newest period? (an internal note names the company and how late it is; the investor note does not)
  Scenario: Who has not reported the newest period?
    Given Meera's lookup "fc_k2" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  |
      | Orion Foods       | 31/03/2026 | Revenue | 7.5   |
    And Gemini Flash writes a note titled "KPI reporting" that follows the flags
    When Meera asks Jarvis for a note on "KPI reporting" for "internal"
    Then the note has the sections "Overview, Performance, Points to chase, Notes on the data"
    And the note's flag in "Points to chase" saying "Orion Foods has not reported past March 31, 2026, 91 days before the newest period" is "medium"
    And the note's flag in "Points to chase" saying "1 of 2 company metrics have a single period" is "low"
    And the note's flag in "Points to chase" saying "Named: Revenue at Orion Foods." is "low"
    And every finding of the review is verified

  # NOTE-H3 — What does an investor read? Plain figures, nothing to chase, no names of late companies
  Scenario: What does an investor read?
    Given Meera's lookup "fc_k3" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  |
      | Orion Foods       | 31/03/2026 | Revenue | 7.5   |
    And Gemini Flash writes a note titled "Portfolio KPIs" that follows the flags
    When Meera asks Jarvis for a note on "the KPI performance" for "investors"
    Then the note has the sections "Overview, Performance, Notes on the data"
    And the note's flag in "Notes on the data" saying "1 of 2 companies have not yet reported the newest period" is "low"
    And the note has no flag saying "Orion Foods"
    And the note has no flag saying "Points to chase"
    And the note writer's data is for "investors"
    And the note writer was not given the word "Orion Foods"
    And every finding of the review is verified

  # NOTE-H4 — What is the total and who is highest and lowest? Only when every row was read
  Scenario: What is the total and who is highest and lowest?
    Given Meera's lookup "fc_r1" of "list_capital_remittances" holds:
      | investor       | call_amount     |
      | Arora Holdings | ₹45,00,000.00   |
      | Bhatt Family   | ₹30,00,000.00   |
      | Chopra Trust   | ₹20,00,000.00   |
    And Gemini Flash writes a note titled "Call summary" that follows the flags
    When Meera asks Jarvis for a note on "the capital call" for "internal"
    Then the note's flag in "Performance" saying "Total call amount across 3 capital remittances rows is INR 9,500,000.00" is "low"
    And the note's flag in "Performance" saying "Arora Holdings has the highest call amount (INR 4,500,000.00) and Chopra Trust the lowest (INR 2,000,000.00)" is "low"
    And the review has a fact "Total call amount: Capital remittances" with the value "9500000.0"
    And every finding of the review is verified

  # NOTE-E1 — Edge case: a list the cache only partly holds is "N of M" and is never totalled or ranked
  Scenario: A list that is only partly read
    Given Meera's lookup "fc_r2" of "list_capital_remittances" kept these rows out of 120:
      | investor       | call_amount     |
      | Arora Holdings | ₹45,00,000.00   |
      | Bhatt Family   | ₹30,00,000.00   |
    And Gemini Flash writes a note titled "Call summary" that follows the flags
    When Meera asks Jarvis for a note on "the capital call" for "internal"
    Then the note's flag in "Notes on the data" saying "Only 2 of 120 capital remittances rows were read, so no total or ranking covers all of them." is "low"
    And the note has no flag saying "Total call amount"
    And every finding of the review is verified

  # NOTE-E2 — Edge case: a blank value is a gap to chase, counted, never read as zero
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

  # NOTE-E3 — Edge case: a topic keeps the note on the lookups about it; the others are counted, not mixed in
  Scenario: A note on KPIs ignores the capital call answers
    Given Meera's lookup "fc_r4" of "list_capital_remittances" holds:
      | investor       | call_amount     |
      | Arora Holdings | ₹45,00,000.00   |
      | Chopra Trust   | ₹20,00,000.00   |
    And Meera's lookup "fc_k4" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "investors"
    Then the note is written from 1 of 2 answers
    And the note has no flag saying "Arora Holdings"
    And the note's flag in "Overview" saying "Written from 1 of 2 answers in this sitting: Portfolio kpis, and 1 more not used." is "low"

  # NOTE-E4 — Edge case: the "Data as of" line is the application's: the day the answers were read and the newest KPI period
  Scenario: The data as of line
    Given Meera's lookup "fc_k5" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "investors"
    Then the note's data line is today's date

  # NOTE-E5 — Edge case: a wrong figure in a paragraph is shown "Not checked" and is left out of what Copy takes
  Scenario: A wrong figure is not copied
    Given Meera's lookup "fc_k6" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    And Gemini Flash changes "7.1%" to "9.9%" in every finding
    When Meera asks Jarvis for a note on "KPI performance" for "investors"
    And Meera opens the page of the review
    Then the review finding "fell 9.9%" is "not_checked" because "number_mismatch"
    And the page shows the review marked "Not checked"
    And the text Copy takes does not contain "9.9%"
    And the text Copy takes contains "KPI performance"

  # NOTE-E6 — Edge case: a title with a figure no fact backs is replaced by a plain one
  Scenario: A title with an invented figure
    Given Meera's lookup "fc_k7" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  |
    And Gemini Flash writes a note titled "Revenue up 99% across the portfolio" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "investors"
    Then the note's title is "Note on KPI performance" because the writer's title held a figure no fact backs

  # NOTE-E7 — Edge case: a recommendation is never passed as checked
  Scenario: A recommendation in a paragraph
    Given Meera's lookup "fc_k8" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    And Gemini Flash rewrites the finding containing "Kestrel Labs fell" as "We recommend you sell the stake in Kestrel Labs."
    When Meera asks Jarvis for a note on "KPI performance" for "investors"
    Then the review finding "sell the stake" is "not_checked" because "recommendation"

  # NOTE-H5 — The note's own page: draft mark, Copy, Print, the data line, the facts each paragraph cites
  Scenario: The note page
    Given Meera's lookup "fc_k9" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "investors"
    And Meera opens the page of the review
    Then the note page shows the draft mark, Copy and Print
    And the note page shows the data line "Data as of"
    And the page lists the fact "Revenue at Kestrel Labs, latest" under the finding
    And the text Copy takes contains "Revenue at Kestrel Labs fell 7.1%"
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
      | portfolio_company | as_of      | name    | value |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  |
    When Meera asks Jarvis for a note on "KPI performance" for "the press"
    Then Jarvis is answered "Say who the note is for"
    And no deep run exists

  # NOTE-X3 — Error case: a note is Flash only, on the firm's own Gemini key, with no tools and no promises
  Scenario: A note uses Flash only
    Given Demo Capital has no Gemini key but has an Anthropic key
    And Meera's lookup "fc_k11" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  |
    And Gemini Flash writes a note titled "KPI performance" that follows the flags
    When Meera asks Jarvis for a note on "KPI performance" for "investors"
    Then Jarvis is answered "Reviews need the firm's Gemini key."
    And no deep run exists
    And the review writer was not asked

  Scenario: The writer is asked once, with no tools
    Given Meera's lookup "fc_k12" of "list_portfolio_kpis" holds:
      | portfolio_company | as_of      | name    | value |
      | Kestrel Labs      | 31/03/2026 | Revenue | 18.2  |
      | Kestrel Labs      | 30/06/2026 | Revenue | 16.9  |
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
