# Jarvis reviews, the KPI comparison across portfolio companies (docs/modules/ai/jarvis/jarvis_reviews_design.md §3.6; rules KPI-* in "KPI business rules").
# "Compare revenue across my portfolio" starts a review run: the pack is worked out in Ruby from list_portfolio_kpis as the user, Gemini 3.8 Flash
# (mocked here) writes it, and every figure is checked against the facts it cites.
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis KPI comparison review

  Background:
    Given it is 2026-10-20 for the KPI comparison review
    And "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And "Demo Capital" has the KPI screens switched on
    And Meera has started Jarvis
    And "Demo Capital" has the portfolio company "Acme" reporting "Revenue" as "Net sales" "quarterly" in "crores INR" with these figures:
      | as of      | actual | budget |
      | 2025-09-30 | 80     |        |
      | 2026-06-30 | 100    |        |
      | 2026-09-30 | 120    | 118    |
    And "Demo Capital" has the portfolio company "Bolt" reporting "Revenue" "quarterly" in "crores INR" with these figures:
      | as of      | actual | budget |
      | 2025-09-30 | 200    |        |
      | 2026-06-30 | 200    |        |
      | 2026-09-30 | 140    | 200    |
    And "Demo Capital" has the portfolio company "Cobalt" reporting "Revenue" "quarterly" in "crores INR" with these figures:
      | as of      | actual |
      | 2026-06-30 | 50     |
      | 2026-09-30 | 55     |
    And "Demo Capital" has the portfolio company "Delta" reporting "Revenue" "quarterly" in "crores INR" with these figures:
      | as of      | actual |
      | 2026-03-31 | 90     |

  # KPI-H1 — Which companies are growing and which are shrinking?
  Scenario: Which companies are growing and which are shrinking?
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to compare the KPIs "Revenue" across her portfolio companies
    Then Jarvis is answered "Review started"
    And Jarvis is not told any figure
    And the review is a review run
    And the deep run is "done"
    And the review has a "low" flag in "Who is growing and who is shrinking" saying "Revenue: 2 of 3 companies grew on the previous quarter. Fastest: Acme up 20.0 percent (latest 120.0); Cobalt up 10.0 percent (latest 55.0)."
    And the review has a "medium" flag in "Who is growing and who is shrinking" saying "Revenue: 1 of 3 companies fell on the previous quarter. Bolt down 30.0 percent (latest 140.0)."
    And the review has a "medium" flag in "Who is growing and who is shrinking" saying "against the same quarter last year: 1 of 2 companies are lower. Bolt down 30.0 percent. Strongest on last year: Acme (up 50.0 percent)."
    And the review has a "low" flag in "Who is growing and who is shrinking" saying "not judged good or bad"
    And every finding of the review is verified
    And the review has the sections "Who is growing and who is shrinking, Who has not reported, Against plan and thresholds, What could not be compared"

  # KPI-H2 — Which company has not sent its latest figures?
  Scenario: Which company has not sent its latest figures?
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to compare the KPIs "Revenue" across her portfolio companies
    Then the review has a "high" flag in "Who has not reported" saying "1 of 4 companies have not reported Revenue for the newest quarter (2026-09-30). Delta last reported 2026-03-31, 2 quarters behind."
    And the review has a fact "Delta: Revenue last reported" with the value "2026-03-31"
    And the review has a fact "Revenue: newest quarter reported" with the value "2026-09-30"

  # KPI-H3 — Who is off plan?
  Scenario: Who is off plan?
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to compare the KPIs "Revenue" across her portfolio companies
    Then the review has a "medium" flag in "Against plan and thresholds" saying "Revenue: 1 of 2 companies with a budget are more than 10 percent away from it (higher or lower is better is not set, so either way counts). Bolt actual 140.0 against budget 200.0 (30.0 percent below)."
    And the review has a fact "Bolt: Revenue actual below budget" with the value "30.0"
    And the review has a fact "Bolt: Revenue actual (INR crores)" with the value "140.0"
    And every finding of the review is verified

  # KPI-H4 — Which companies are below the firm's own RAG threshold?
  Scenario: Which companies are below their RAG threshold?
    Given "Demo Capital" has the portfolio company "Hale" reporting "Revenue" with a red threshold of 60 and a green one of 100 with these figures:
      | as of      | actual |
      | 2026-06-30 | 70     |
      | 2026-09-30 | 55     |
    And "Demo Capital" has the portfolio company "Iris" reporting "Revenue" with a red threshold of 60 and a green one of 100 with these figures:
      | as of      | actual |
      | 2026-06-30 | 90     |
      | 2026-09-30 | 80     |
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to compare the KPIs "Revenue" across her portfolio companies
    Then the review has a "high" flag in "Against plan and thresholds" saying "1 of 5 companies are red on the firm's own threshold for the newest quarter. Hale (55.0; red below 60.0, judged on the figure itself)."
    And the review has a "low" flag in "Against plan and thresholds" saying "1 of 5 companies are amber on the firm's own threshold for the newest quarter. Iris (80.0; red below 60.0, judged on the figure itself)."
    And every finding of the review is verified

  # KPI-H5 — Is a margin improving? A percentage KPI changes in points, never in percent of a percent
  Scenario: Is a margin improving?
    Given "Demo Capital" has the portfolio company "Acme" reporting the percentage "Gross margin" with these figures:
      | as of      | actual |
      | 2026-06-30 | 40     |
      | 2026-09-30 | 45     |
    And "Demo Capital" has the portfolio company "Bolt" reporting the percentage "Gross margin" with these figures:
      | as of      | actual |
      | 2026-06-30 | 50     |
      | 2026-09-30 | 42     |
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to compare the KPIs "Gross margin" across her portfolio companies
    Then the review has a "low" flag in "Who is growing and who is shrinking" saying "Gross margin: 1 of 2 companies grew on the previous quarter. Fastest: Acme up 5.0 percentage points (latest 45.0)."
    And the review has a "medium" flag in "Who is growing and who is shrinking" saying "Bolt down 8.0 percentage points (latest 42.0)"
    And every finding of the review is verified

  # KPI-H6 — With no KPI named, the defaults are compared where they exist and the others are not mentioned
  Scenario: Default KPIs
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to compare the default KPIs across her portfolio companies
    Then the review has a "high" flag in "Who has not reported" saying "Delta last reported 2026-03-31"
    And the review's KPI flags do not mention "EBITDA"
    And the review's KPI flags do not mention "Gross margin"

  # KPI-E1 — Who was left out of the comparison, and why? Another unit, another period type, no figures at all
  Scenario: Who was left out of the comparison and why?
    Given "Demo Capital" has the portfolio company "Eon" reporting "Revenue" "quarterly" in "lakhs INR" with these figures:
      | as of      | actual |
      | 2026-09-30 | 5000   |
    And "Demo Capital" has the portfolio company "Fresh" reporting "Revenue" "yearly" in "crores INR" with these figures:
      | as of      | actual |
      | 2026-03-31 | 30     |
    And "Demo Capital" has a portfolio company "Gamma" that has reported no KPIs
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to compare the KPIs "Revenue" across her portfolio companies
    Then the review has a "low" flag in "What could not be compared" saying "Revenue: 2 of 7 companies were left out of the comparison."
    And the review has a "low" flag in "What could not be compared" saying "Eon reports Revenue in INR lakhs, not INR crores"
    And the review has a "low" flag in "What could not be compared" saying "Fresh reports Revenue yearly, not quarterly"
    And the review has a "high" flag in "Who has not reported" saying "1 of 7 companies have never reported an approved Revenue figure: Gamma."
    And the review has a fact "Revenue: companies left out of the comparison" with the value "2"
    And every finding of the review is verified

  # KPI-E2 — A company with a single figure is not given a growth rate
  Scenario: A company with one figure is not given a growth rate
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to compare the KPIs "Revenue" across her portfolio companies
    Then the review has a fact "Revenue: companies with a previous quarter to compare" with the value "3"

  # KPI-E3 — Nobody has the asked-for KPI
  Scenario: A KPI nobody reports
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to compare the KPIs "Headcount" across her portfolio companies
    Then the review has a "medium" flag in "What could not be compared" saying "No portfolio company has Headcount reported under that standard KPI name"
    And every finding of the review is verified

  # KPI-E4 — Which companies of this fund are growing? Only the fund's own companies
  Scenario: Which companies of this fund are growing?
    Given the portfolio company "Acme" is held by the fund "Fund II"
    And the portfolio company "Bolt" is held by the fund "Fund II"
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to compare the KPIs "Revenue" across the fund "Fund II"
    Then the review has a "low" flag in "Who is growing and who is shrinking" saying "Revenue: 1 of 2 companies grew on the previous quarter. Fastest: Acme up 20.0 percent (latest 120.0)."
    And the review's KPI flags do not mention "Cobalt"
    And the review's KPI flags do not mention "Delta"

  # KPI-E5 — A small read limit never hides a late company: the read goes company by company instead
  Scenario: A late company survives a small read limit
    Given the review reads at most 4 KPI figures
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to compare the KPIs "Revenue" across her portfolio companies
    Then the review has a "high" flag in "Who has not reported" saying "Delta last reported 2026-03-31, 2 quarters behind"
    And the review's KPI flags do not mention "Only the newest"

  # CFO 1 — A figure still waiting for review is not a reported figure
  Scenario: Unapproved figures are not compared
    Given "Demo Capital" has the portfolio company "Pending" reporting "Revenue" "quarterly" in "crores INR" with these unapproved figures:
      | as of      | actual |
      | 2026-06-30 | 10     |
      | 2026-09-30 | 90     |
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to compare the KPIs "Revenue" across her portfolio companies
    Then the review's KPI flags do not mention "Pending up"
    And the review has a "high" flag in "Who has not reported" saying "have never reported an approved Revenue figure: Pending."

  # CFO 7 — A quarter the system built from the months is not a reported quarter
  Scenario: Auto-calculated quarters are not reported figures
    Given "Demo Capital" has the portfolio company "Calc" reporting "Revenue" "quarterly" in "crores INR" with these auto-calculated figures:
      | as of      | actual |
      | 2026-06-30 | 10     |
      | 2026-09-30 | 3      |
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to compare the KPIs "Revenue" across her portfolio companies
    Then the review has a "low" flag in "What could not be compared" saying "were calculated by the system"
    And the review's KPI flags do not mention "Calc down"

  # CFO 5 — A swing from loss to profit has no percent
  Scenario: A change of sign has no percent
    Given "Demo Capital" has the portfolio company "Swing" reporting "EBITDA" "quarterly" in "crores INR" with these figures:
      | as of      | actual |
      | 2026-06-30 | -10    |
      | 2026-09-30 | 5      |
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to compare the KPIs "EBITDA" across her portfolio companies
    Then the review has a "low" flag in "Who is growing and who is shrinking" saying "Swing turned to a profit"
    And the review's KPI flags do not mention "150"

  # CFO 7 — A lakhs-for-crores keying error is not growth
  Scenario: A tenfold jump is a possible keying error
    Given "Demo Capital" has the portfolio company "Typo" reporting "Revenue" "quarterly" in "crores INR" with these figures:
      | as of      | actual |
      | 2026-06-30 | 10     |
      | 2026-09-30 | 100    |
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to compare the KPIs "Revenue" across her portfolio companies
    Then the review has a "medium" flag in "Who is growing and who is shrinking" saying "more likely a keying error"
    And the review's KPI flags do not mention "Typo up"

  # CFO 7 — Money of unknown currency is kept apart
  Scenario: A company with no currency is kept out of the ranking
    Given "Demo Capital" has the portfolio company "Nocur" reporting "Revenue" "quarterly" in crores with no currency set with these figures:
      | as of      | actual |
      | 2026-09-30 | 70     |
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to compare the KPIs "Revenue" across her portfolio companies
    Then the review has a "low" flag in "What could not be compared" saying "Nocur reports Revenue in crores of unknown currency"

  # CFO 10 — A company the fund no longer holds is not "late"
  Scenario: An exited company is not compared
    Given the portfolio company "Acme" is held by the fund "Fund II"
    And the portfolio company "Delta" is no longer held by the fund "Fund II"
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to compare the KPIs "Revenue" across her portfolio companies
    Then the review has a "low" flag in "What could not be compared" saying "no longer held"
    And the review's KPI flags do not mention "Delta last reported"

  # KPI-X1 — A fund of another firm reads as missing
  Scenario: A fund the user cannot see
    Given the other firm "Other Capital" has a fund "Their Fund"
    When Meera asks Jarvis to compare the KPIs "Revenue" across the fund "Their Fund"
    Then Jarvis is answered "I can't find that KPI comparison in your account."
    And the review writer was not asked

  # KPI-X2 — Another firm's companies are never in the comparison
  Scenario: Another firm's company is not compared
    Given "Other Capital" has the portfolio company "Rival" reporting "Revenue" "quarterly" in "crores INR" with these figures:
      | as of      | actual |
      | 2026-06-30 | 10     |
      | 2026-09-30 | 20     |
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to compare the KPIs "Revenue" across her portfolio companies
    Then the review's KPI flags do not mention "Rival"

  # KPI-X3 — A figure the writer changes is not spoken
  Scenario: A wrong number
    Given Gemini Flash changes "Bolt down 30.0 percent" to "Bolt down 35.0 percent" in every finding
    When Meera asks Jarvis to compare the KPIs "Revenue" across her portfolio companies
    Then the deep run is "done"
    And the review finding "Bolt down 35.0 percent" is "not_checked" because "number_mismatch"
