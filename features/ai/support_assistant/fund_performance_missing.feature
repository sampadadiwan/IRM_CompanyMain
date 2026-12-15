# add-support-assistant fund performance — why a ratio is missing, blank or 0: why_no_fund_ratio gives the first reason that
# applies, in the order of plan § 3.5, and the button or page that fixes it. Same data as fund_performance_explain.feature.
# Worked examples: docs/modules/ai/support_assistant_plans/fund_performance.md § 7 (rows marked fp_missing)
@support_assistant @ai @fund_performance_answers
Feature: Support Assistant explains why a ratio is missing or 0

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on

  # H16 — Happy path: ratios were computed for 31/12/2025 only, so March has none; the nearest dates are named
  Scenario: No ratios for a date
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And the model will call "why_no_fund_ratio" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2026-03-31"}
      """
    And the model will answer "No ratios are stored for 31/03/2026; the nearest date is 31/12/2025. Press Compute Ratios on the fund's Ratios tab for 31/03/2026."
    When Meera asks the Support Assistant "Why is there no IRR for March?"
    Then the Support Assistant answers "Press Compute Ratios"
    And the lookup "why_no_fund_ratio" has "reason" of "not_computed_for_date"
    And the lookup "why_no_fund_ratio" has "nearest_dates" saying "31/12/2025"
    And the lookup "why_no_fund_ratio" has "what_to_do" saying "Compute Ratios"

  # E1 — Edge case: nothing has been distributed yet: DPI is 0, and that is not a problem
  Scenario: No distributions yet
    Given Golden Angels Fund I has the fund performance history "distribution=off"
    And the fund performance ratios were computed for "2025-12-31"
    And the model will call "why_no_fund_ratio" for Golden Angels Fund I with:
      """
      {"name": "DPI", "end_date": "2025-12-31"}
      """
    And the model will answer "DPI is 0 because nothing has been distributed yet. That is not a problem."
    When Meera asks the Support Assistant "Why is DPI 0?"
    Then the Support Assistant answers "nothing has been distributed yet"
    And the lookup "why_no_fund_ratio" has "reason" of "no_distributions"
    And the lookup "why_no_fund_ratio" has "detail" saying "not a problem"

  # E2 — Edge case: the distribution's payments exist but none is marked completed: DPI counts completed payments only
  Scenario: Distribution not completed
    Given Golden Angels Fund I has the fund performance history "distribution=pending"
    And the fund performance ratios were computed for "2025-12-31"
    And the model will call "why_no_fund_ratio" for Golden Angels Fund I with:
      """
      {"name": "DPI", "end_date": "2025-12-31"}
      """
    And the model will answer "DPI is 0 because the 3 distribution payments are not marked completed. Mark them completed, then press Compute Ratios."
    When Meera asks the Support Assistant "Why is DPI 0?"
    Then the Support Assistant answers "not marked completed"
    And the lookup "why_no_fund_ratio" has "reason" of "distributions_not_completed"
    And the lookup "why_no_fund_ratio" has "count" of "3"
    And the lookup "why_no_fund_ratio" has "total" of "₹5,000,000.00"
    And the lookup "why_no_fund_ratio" has "first" saying "/capital_distribution_payments/"
    And the lookup "why_no_fund_ratio" has "inputs.of" of "distributions_not_completed"

  # E3 — Edge case: calls paid, no valuations and no cash entry: every flow is money in, so the IRR is not defined (FP-G3: the job stores NULL + "Not defined", not 0.0 %)
  Scenario: IRR not defined
    Given Golden Angels Fund I has the fund performance history "holdings=off;cash=off;distribution=off;folio_entries=off"
    And the fund performance ratios were computed for "2025-12-31"
    And the model will call "why_no_fund_ratio" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2025-12-31"}
      """
    And the model will answer "The IRR is stored as Not defined: all 5 cash flows are money paid in. Enter the valuations or the Cash In Hand entry, then press Compute Ratios."
    When Meera asks the Support Assistant "IRR shows 0%: is that right?"
    Then the Support Assistant answers "stored as Not defined"
    And the lookup "why_no_fund_ratio" has "reason" of "irr_not_defined"
    And the lookup "why_no_fund_ratio" has "flows" of "5"
    And the lookup "why_no_fund_ratio" has "total" of "-₹20,000,000.00"
    And the lookup "why_no_fund_ratio" has "detail" saying "the IRR is stored as Not defined"
    And the lookup "why_no_fund_ratio" has "inputs.input" of "cash_flows"

  # E4 — Edge case: a holding lost its prices, so the run for March stopped at it: the probe says which
  Scenario: Holding without a valuation
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And the valuations of Acme Robotics are removed
    And the model will call "why_no_fund_ratio" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2026-03-31"}
      """
    And the model will answer "No ratios are stored for 31/03/2026: the run stops at Acme Robotics, which has no valuation."
    When Meera asks the Support Assistant "Why no ratios for 31/03/2026?"
    Then the Support Assistant answers "Acme Robotics, which has no valuation"
    And the lookup "why_no_fund_ratio" has "reason" of "not_computed_for_date"
    And the lookup "why_no_fund_ratio" has "probe" saying "No valuation found for Acme Robotics, Series A CCPS prior to"

  # E10 — Edge case: the IRR in dollars needs the rupee-dollar rate; it was removed after the run, so it can't be rebuilt
  Scenario: Tracking rate missing
    Given Golden Angels Fund I has the fund performance history "tracking=USD"
    And the fund performance ratios were computed for "2025-12-31"
    And the exchange rates from rupees to dollars are removed
    And the model will call "explain_fund_ratio" for Golden Angels Fund I with:
      """
      {"name": "XIRR (USD)", "end_date": "2025-12-31"}
      """
    And the model will answer "XIRR (USD) can't be worked out again: No exchange rate found for INR to USD."
    When Meera asks the Support Assistant "Why can't you explain IRR (USD)?"
    Then the Support Assistant answers "No exchange rate found"
    And the lookup "explain_fund_ratio" has "mode" of "could_not_rebuild"
    And the lookup "explain_fund_ratio" has "reason" saying "exchange rate"

  # E19 — Edge case: at investor level the ratios sit on one of the investor's folios; the other is skipped
  Scenario: Investor-level folio skipped
    Given Golden Angels Fund I reports at investor level
    And Golden Angels Fund I has the fund performance history
    And "Ravi Shah" also holds "GA-6" of "1000000" rupees in "First Close"
    And "GA-6" is set to skip doc gen
    And the fund performance ratios were computed for "2025-12-31" for the fund and every folio
    And the model will call "why_no_fund_ratio" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2025-12-31", "folio_id": "GA-6"}
      """
    And the model will answer "Ravi Shah's ratios are on his folio GA-1; GA-6 is skipped because the fund reports at investor level."
    When Meera asks the Support Assistant "Why no ratios on GA-6?"
    Then the Support Assistant answers "ratios are on his folio GA-1"
    And the lookup "why_no_fund_ratio" has "reason" of "kyc_other_folio"
    And the lookup "why_no_fund_ratio" has "on_folio" saying "GA-1"

  # E20 — Edge case: the fund's ratios were computed without Generate For Each Folio: no investor has ratios
  Scenario: Folios not generated
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And the model will call "why_no_fund_ratio" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2025-12-31", "folio_id": "GA-1"}
      """
    And the model will answer "The run for 31/12/2025 did not tick Generate For Each Folio, so no investor has ratios. Press Compute Ratios with it ticked."
    When Meera asks the Support Assistant "Why does Ravi have no ratios?"
    Then the Support Assistant answers "Generate For Each Folio"
    And the lookup "why_no_fund_ratio" has "reason" of "folios_not_generated"
    And the lookup "why_no_fund_ratio" has "what_to_do" saying "Generate For Each Folio"

  # E21 — Edge case: MOIC is worked out for the fund only, never for one investor's folio
  Scenario: MOIC for a folio
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31" for the fund and every folio
    And the model will call "why_no_fund_ratio" for Golden Angels Fund I with:
      """
      {"name": "MOIC", "end_date": "2025-12-31", "folio_id": "GA-1"}
      """
    And the model will answer "MOIC is only worked out for the whole fund, so Ravi has none."
    When Meera asks the Support Assistant "Why no MOIC for Ravi?"
    Then the Support Assistant answers "only worked out for the whole fund"
    And the lookup "why_no_fund_ratio" has "reason" of "not_for_this_level"

  # E22 — Edge case: the fund records Ravi's value as "FMV", not the "Portfolio FMV" the calculator reads: his RVPI is 0
  Scenario: Folio value names differ
    Given Golden Angels Fund I has the fund performance history "folio_entries=off"
    And Ravi Shah's value is recorded as "FMV" of "2200000" rupees
    And Golden Angels Fund I has a fund formula named "FMV"
    And the fund performance ratios were computed for "2025-12-31" for the fund and every folio
    And the model will call "why_no_fund_ratio" for Golden Angels Fund I with:
      """
      {"name": "RVPI", "end_date": "2025-12-31", "folio_id": "GA-1"}
      """
    And the model will answer "Ravi's RVPI is 0: his value is recorded as FMV, but the calculator reads Portfolio FMV, Cash In Hand and Net Current Assets."
    When Meera asks the Support Assistant "Why is Ravi's RVPI 0?"
    Then the Support Assistant answers "calculator reads Portfolio FMV"
    And the lookup "why_no_fund_ratio" has "reason" of "no_folio_value_entries"
    And the lookup "why_no_fund_ratio" has "similar_names" saying "FMV"
