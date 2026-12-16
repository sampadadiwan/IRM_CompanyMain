# add-support-assistant fund performance — every number can be checked (plan § 3.0): list_ratio_inputs opens the records behind
# any figure of a ratio (the cash flows of an IRR, the remittances in paid in, the holdings and valuations in FMV, an entry, a
# formula, an effect), and they add up to the figure ("ties"). The last scenarios walk every `inputs` reference an answer gives
# and open each one, as the model would, to prove none is a dead end.
# Same data as fund_performance_explain.feature. A page is 50 lines in the app; scenarios that page set it to 3 over the five
# remittances of the data (the paging code is the same).
# Worked examples: docs/modules/ai/support_assistant_plans/fund_performance.md § 7 (rows marked fp_inputs)
@support_assistant @ai @fund_performance_answers
Feature: Support Assistant shows the records behind a figure

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on

  # H7 — Happy path: the IRR's cash flows, one line for each date and kind
  Scenario: Which cash flows
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2025-12-31", "input": "cash_flows"}
      """
    And the model will answer "Five lines: two calls paid in, the distribution, the portfolio value and the cash."
    When Meera asks the Support Assistant "Which cash flows went into this IRR?"
    Then the Support Assistant answers "Five lines"
    And the lookup "list_ratio_inputs" has 5 entries in "lines"
    And the lookup "list_ratio_inputs" lists in "lines":
      | date        | kind                    | count | amount             |
      | 15/01/2024  | Capital paid in         | 2     | -₹10,000,000.00    |
      | 15/07/2024  | Capital paid in         | 3     | -₹10,000,000.00    |
      | 30/06/2025  | Distribution (gross)    | 3     | ₹5,000,000.00      |
      | 31/12/2025  | Portfolio value (FMV)   | 1     | ₹22,000,000.00     |
      | 31/12/2025  | Cash In Hand            | 1     | ₹2,000,000.00      |
    And the lookup "list_ratio_inputs" adds up to "₹9,000,000.00" and ties

  # H17 — Happy path: the remittances in paid in, each with its folio, call, date and amount, and the total ties
  Scenario: Paid in records
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And lookups list 3 lines to a page
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "end_date": "2025-12-31", "input": "paid_in"}
      """
    And the model will answer "Paid in is ₹2,00,00,000 from 5 remittances; here are the first 3."
    When Meera asks the Support Assistant "Which remittances make up paid in?"
    Then the Support Assistant answers "here are the first 3"
    And the lookup "list_ratio_inputs" has 3 entries in "lines"
    And the lookup "list_ratio_inputs" has "more" of "2"
    And the lookup "list_ratio_inputs" lists in "lines":
      | date        | folio_id | investor    | call.name | collected          |
      | 15/01/2024  | GA-2     | Priya Nair  | Call 1    | ₹4,000,000.00      |
      | 15/01/2024  | GA-3     | Ankit Das   | Call 1    | ₹6,000,000.00      |
      | 15/07/2024  | GA-1     | Ravi Shah   | Call 2    | ₹2,000,000.00      |
    And the lookup "list_ratio_inputs" has "lines.0.view_link" saying "/capital_remittances/"
    And the lookup "list_ratio_inputs" adds up to "₹20,000,000.00" and ties

  # H18 — Happy path: FMV per holding: quantity × the valuation used × the rate (the dollar holding) = FMV
  Scenario: FMV per holding
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "end_date": "2025-12-31", "input": "fmv"}
      """
    And the model will answer "FMV of ₹2,20,00,000 is three holdings; Nilgiri Foods is valued in dollars and converted at ₹80."
    When Meera asks the Support Assistant "How is FMV ₹2.2 crore made up?"
    Then the Support Assistant answers "Nilgiri Foods is valued in dollars"
    And the lookup "list_ratio_inputs" has 3 entries in "lines"
    And the lookup "list_ratio_inputs" lists in "lines":
      | holding                        | quantity | valuation.date | valuation.source | valuation.per_share | fmv               |
      | Acme Robotics - Series A CCPS  | 4000     | 30/09/2025     | manual           | ₹2,000.00           | ₹8,000,000.00     |
      | Nilgiri Foods - Series B       | 100      | 31/12/2025     | manual           | $1,250.00           | ₹10,000,000.00    |
      | Kaveri Labs - Equity           | 400      | 31/12/2025     | manual           | ₹10,000.00          | ₹4,000,000.00     |
    And the lookup "list_ratio_inputs" lists in "lines":
      | holding                   | rate.pair    | rate.rate | rate.kind | price             | arithmetic                                     |
      | Nilgiri Foods - Series B  | USD → INR    | 80.0      | direct    | ₹100,000.00       | 100 × ($1,250.00 × 80.0) = ₹10,000,000.00      |
    And the lookup "list_ratio_inputs" has "lines.0.valuation.view_link" saying "/valuations/"
    And the lookup "list_ratio_inputs" adds up to "₹22,000,000.00" and ties

  # H19 — Happy path: the cash is one entry, linked, with a pointer to how the entry itself was made
  Scenario: An entry behind the cash
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "end_date": "2025-12-31", "input": "cash_in_hand"}
      """
    And the model will answer "The ₹20,00,000 cash is the Cash In Hand entry of 31/12/2025."
    When Meera asks the Support Assistant "Where does the ₹20 lakh cash come from?"
    Then the Support Assistant answers "Cash In Hand entry of 31/12/2025"
    And the lookup "list_ratio_inputs" lists in "lines":
      | name          | date        | amount           | trace.lookup             | trace.period_end |
      | Cash In Hand  | 31/12/2025  | ₹2,000,000.00    | trace_allocation_figure  | 2025-12-31       |
    And the lookup "list_ratio_inputs" has "lines.0.view_link" saying "/account_entries/"
    And the lookup "list_ratio_inputs" adds up to "₹2,000,000.00" and ties

  # H20 — Happy path: proving the IRR: each flow's present value at the rate; they add up to nothing
  Scenario: Prove the IRR
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2025-12-31", "input": "cash_flows", "verify": true}
      """
    And the model will answer "At 25.63 % the four dated flows' present values add up to ₹0.00."
    When Meera asks the Support Assistant "Prove the 25.63 %"
    Then the Support Assistant answers "add up to ₹0.00"
    And the lookup "list_ratio_inputs" has "verify.rate" of "25.63 %"
    And the lookup "list_ratio_inputs" has 4 entries in "verify.lines"
    And the lookup "list_ratio_inputs" lists in "verify.lines":
      | date        | years   | factor  | present_value      |
      | 15/07/2024  | 0.4986  | 0.8924  | -₹8,924,491.29     |
      | 30/06/2025  | 1.4575  | 0.7171  | ₹3,585,268.51      |
    And the lookup "list_ratio_inputs" has "verify.sum" of "₹0.00"
    And the lookup "list_ratio_inputs" has "verify.ties" of "true"
    And the lookup "list_ratio_inputs" has "verify.day_count" saying "Actual/365"

  # H22 — Happy path: what is behind the -0.20x: Acme's two valuations, linked, and the amount it moved
  Scenario: Behind an effect
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And Acme Robotics is revalued to "1000" rupees a share on "2026-03-31"
    And the fund performance ratios were computed for "2026-03-31"
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "end_date": "2026-03-31", "input": "effect", "kind": "fmv_revalued", "from_date": "2025-12-31"}
      """
    And the model will answer "Acme Robotics' valuation went from ₹2,000 to ₹1,000 a share: -₹40,00,000."
    When Meera asks the Support Assistant "What's behind the -0.20x?"
    Then the Support Assistant answers "-₹40,00,000"
    And the lookup "list_ratio_inputs" lists in "lines":
      | holding                        | revalued          | was.per_share  | valuation.per_share  | valuation.date |
      | Acme Robotics - Series A CCPS  | -₹4,000,000.00    | ₹2,000.00      | ₹1,000.00            | 31/03/2026     |
    And the lookup "list_ratio_inputs" has "lines.0.valuation.view_link" saying "/valuations/"
    And the lookup "list_ratio_inputs" has "lines.0.was.view_link" saying "/valuations/"
    And the lookup "list_ratio_inputs" adds up to "-₹4,000,000.00" and ties

  # H23 — Happy path: the flows behind "three more months": the same flows, valued on the later date, at 22.55 %
  Scenario: Behind an IRR step
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And Acme Robotics is revalued to "1000" rupees a share on "2026-03-31"
    And the fund performance ratios were computed for "2026-03-31"
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2026-03-31", "input": "irr_step", "step": "A", "from_date": "2025-12-31"}
      """
    And the model will answer "For three more months the same flows are valued on 31/03/2026, which gives 22.55 %."
    When Meera asks the Support Assistant "Which flows did you use for three more months?"
    Then the Support Assistant answers "gives 22.55 %"
    And the lookup "list_ratio_inputs" has "rate" of "22.55 %"
    And the lookup "list_ratio_inputs" has "points" of "-3.08"
    And the lookup "list_ratio_inputs" lists in "lines":
      | date        | kind                    | amount           |
      | 31/03/2026  | Portfolio value (FMV)   | ₹22,000,000.00   |
    And the lookup "list_ratio_inputs" adds up to "₹9,000,000.00" and ties

  # H24 — Happy path: the entries a ratio formula summed, and the formula itself
  Scenario: Behind a formula
    Given Golden Angels Fund I has the fund performance history
    And Golden Angels Fund I has the ratio formula "Net IRR" reducing the cash flow by "Estimated Carry"
    And the fund performance ratios were computed for "2025-12-31"
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with the ratio formula and:
      """
      {"name": "Net IRR", "end_date": "2025-12-31", "input": "formula"}
      """
    And the model will answer "The carry adjustment used one entry: Estimated Carry of ₹5,00,000 on 31/12/2025."
    When Meera asks the Support Assistant "Which entries did the carry adjustment use?"
    Then the Support Assistant answers "Estimated Carry of ₹5,00,000"
    And the lookup "list_ratio_inputs" has "input" of "formula"
    And the lookup "list_ratio_inputs" lists in "lines":
      | name              | date        | amount          |
      | Estimated Carry   | 31/12/2025  | -₹500,000.00    |
    And the lookup "list_ratio_inputs" has "lines.0.view_link" saying "/account_entries/"
    And the lookup "list_ratio_inputs" has "ties" of "true"

  # H25 — Happy path: the folio side of a comparison: Ravi's own remittance, ₹20,00,000
  Scenario: Folio paid in
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31" for the fund and every folio
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "end_date": "2025-12-31", "folio_id": "GA-1", "input": "paid_in"}
      """
    And the model will answer "Ravi's paid in is one remittance: ₹20,00,000 in Call 2."
    When Meera asks the Support Assistant "Show me Ravi's paid in"
    Then the Support Assistant answers "one remittance"
    And the lookup "list_ratio_inputs" has 1 entries in "lines"
    And the lookup "list_ratio_inputs" lists in "lines":
      | folio_id | investor   | call.name | collected          |
      | GA-1     | Ravi Shah  | Call 2    | ₹2,000,000.00      |
    And the lookup "list_ratio_inputs" adds up to "₹2,000,000.00" and ties

  # H26 — Happy path: what changed since the ratio was computed, with the payment, its date, when it was entered and its link
  Scenario: Records changed since
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And "GA-2" paid "1000000" rupees on "2025-12-10" in a call that is not verified
    And everything added since the ratios were computed was entered a day later
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2025-12-31", "input": "changed_since"}
      """
    And the model will answer "One payment was entered after the ratio was computed: dated 10/12/2025."
    When Meera asks the Support Assistant "What changed since it was computed?"
    Then the Support Assistant answers "dated 10/12/2025"
    And the lookup "list_ratio_inputs" lists in "lines":
      | kind      | date        |
      | payments  | 10/12/2025  |
    And the lookup "list_ratio_inputs" has "lines.0.view_link" saying "/capital_remittance_payments/"
    And the lookup "list_ratio_inputs" has "ties" of "true"

  # E28 — Edge case: ₹10,00,000 was paid but the remittance is not verified: left out of paid in, counted in the IRR
  Scenario: Left out, not verified
    Given Golden Angels Fund I has the fund performance history
    And "GA-2" paid "1000000" rupees on "2025-12-10" in a call that is not verified
    And the fund performance ratios were computed for "2025-12-31"
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "end_date": "2025-12-31", "input": "paid_in"}
      """
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "end_date": "2025-12-31", "input": "left_out", "of": "paid_in_not_verified"}
      """
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2025-12-31", "input": "cash_flows"}
      """
    And the model will answer "The ₹10,00,000 is not in paid in because its remittance is not verified; the IRR counts it."
    When Meera asks the Support Assistant "Why isn't the ₹10 lakh in paid in?"
    Then the Support Assistant answers "remittance is not verified"
    And the lookup "list_ratio_inputs#1" adds up to "₹20,000,000.00" and ties
    And the lookup "list_ratio_inputs#1" lists in "left_out":
      | why                       | count | total             | inputs.of                  |
      | Remittance not verified   | 1     | ₹1,000,000.00     | paid_in_not_verified       |
    And the lookup "list_ratio_inputs#2" has 1 entries in "lines"
    And the lookup "list_ratio_inputs#2" lists in "lines":
      | folio_id | investor    | collected          |
      | GA-2     | Priya Nair  | ₹1,000,000.00      |
    And the lookup "list_ratio_inputs#2" has "lines.0.view_link" saying "/capital_remittances/"
    And the lookup "list_ratio_inputs#2" adds up to "₹1,000,000.00" and ties
    And the lookup "list_ratio_inputs#3" lists in "lines":
      | date        | kind             | count | amount            |
      | 10/12/2025  | Capital paid in  | 1     | -₹1,000,000.00    |

  # E29 — Edge case: a distribution payment is not marked completed: left out of DPI, linked
  Scenario: Left out, not completed
    Given Golden Angels Fund I has the fund performance history
    And the distribution payment of "GA-2" is not marked completed
    And the fund performance ratios were computed for "2025-12-31"
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "DPI", "end_date": "2025-12-31", "input": "distributions"}
      """
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "DPI", "end_date": "2025-12-31", "input": "left_out", "of": "distributions_not_completed"}
      """
    And the model will answer "Priya Nair's ₹20,00,000 payment is not marked completed, so DPI leaves it out."
    When Meera asks the Support Assistant "Why is this distribution not in DPI?"
    Then the Support Assistant answers "not marked completed"
    And the lookup "list_ratio_inputs#1" adds up to "₹3,000,000.00" and ties
    And the lookup "list_ratio_inputs#1" lists in "left_out":
      | why                            | count | total             | inputs.of                        |
      | Payment not marked completed   | 1     | ₹2,000,000.00     | distributions_not_completed      |
    And the lookup "list_ratio_inputs#2" has 1 entries in "lines"
    And the lookup "list_ratio_inputs#2" has "lines.0.view_link" saying "/capital_distribution_payments/"
    And the lookup "list_ratio_inputs#2" adds up to "₹2,000,000.00" and ties

  # E30, X9 — Edge case and Not allowed: only a rupee-to-dollar rate exists, so the dollar rate is worked out the other way round;
  # the lookup shows it as reverse and writes no exchange rate
  Scenario: Derived rate shown and not stored
    Given Golden Angels Fund I has the fund performance history "rate=reverse"
    And the fund performance ratios were computed for "2025-12-31"
    And the exchange rates and the stored ratios are noted
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "end_date": "2025-12-31", "input": "fmv"}
      """
    And the model will answer "Nilgiri Foods is valued in dollars; the rupee rate is the dollar-to-rupee rate worked out from the rupee-to-dollar rate."
    When Meera asks the Support Assistant "Which rate did you use for Nilgiri?"
    Then the Support Assistant answers "worked out from the rupee-to-dollar rate"
    And the lookup "list_ratio_inputs" lists in "lines":
      | holding                   | rate.pair    | rate.kind  |
      | Nilgiri Foods - Series B  | USD → INR    | reverse    |
    And the lookup "list_ratio_inputs" adds up to "₹22,000,000.00" and ties
    And the stored ratios and exchange rates are as they were

  # E31 — Edge case: the next page keeps the total: the other 2 lines, and the total and "ties" still cover all 5 remittances
  Scenario: Paging keeps the total
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And lookups list 3 lines to a page
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "end_date": "2025-12-31", "input": "paid_in", "offset": 3}
      """
    And the model will answer "The last 2 remittances; the total of all 5 is ₹2,00,00,000."
    When Meera asks the Support Assistant "Next page"
    Then the Support Assistant answers "The last 2 remittances"
    And the lookup "list_ratio_inputs" has 2 entries in "lines"
    And the lookup "list_ratio_inputs" has "more" of "0"
    And the lookup "list_ratio_inputs" has "lines.0.folio_id" of "GA-2"
    And the lookup "list_ratio_inputs" adds up to "₹20,000,000.00" and ties

  # E33 — Edge case: the inputs of an out-of-date ratio are today's records, and the answer says so
  Scenario: Inputs of an out-of-date ratio
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And "GA-2" paid "1000000" rupees on "2025-12-10" in a call that is not verified
    And everything added since the ratios were computed was entered a day later
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2025-12-31", "input": "cash_flows"}
      """
    And the model will answer "These are today's records; the 25.63 % was computed from an earlier set. One payment was added since."
    When Meera asks the Support Assistant "Show me the inputs of the 25.63 %"
    Then the Support Assistant answers "computed from an earlier set"
    And the lookup "list_ratio_inputs" has "mode" of "rebuilt_differs"
    And the lookup "list_ratio_inputs" has "note" saying "today's records"
    And the lookup "list_ratio_inputs" has "changed_since.input" of "changed_since"
    And the lookup "list_ratio_inputs" lists in "lines":
      | date        | kind             | count | amount            |
      | 10/12/2025  | Capital paid in  | 1     | -₹1,000,000.00    |

  # E34 — Edge case: an uploaded ratio has no inputs: the upload is linked
  Scenario: Uploaded ratio has no inputs
    Given the fund has a TVPI of "1.6" for "2025-12-31" that came from an upload
    And the model will call "list_ratio_inputs" for the uploaded ratio with:
      """
      {"input": "paid_in"}
      """
    And the model will answer "This ratio was uploaded; CapHive did not compute it, so there are no records to list."
    When Meera asks the Support Assistant "Show me the inputs"
    Then the Support Assistant answers "did not compute it"
    And the lookup "list_ratio_inputs" has "mode" of "uploaded"
    And the lookup "list_ratio_inputs" has "message" saying "uploaded"
    And the lookup "list_ratio_inputs" has "upload.view_link" saying "/import_uploads/"
    And the lookup "list_ratio_inputs" has no "lines"

  # E35 — Edge case: the IRR in dollars: each payment carries its dollar amount, and the value is converted at the date's rate
  Scenario: Tracking-currency flows
    Given Golden Angels Fund I has the fund performance history "tracking=USD"
    And the fund performance ratios were computed for "2025-12-31"
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "IRR (USD)", "end_date": "2025-12-31", "input": "cash_flows"}
      """
    And the model will answer "The dollar IRR uses each payment's dollar amount and converts the value at the rate of 31/12/2025."
    When Meera asks the Support Assistant "Which flows went into IRR (USD)?"
    Then the Support Assistant answers "converts the value at the rate"
    And the lookup "list_ratio_inputs" has "ties" of "true"
    And the lookup "list_ratio_inputs" lists in "lines":
      | date        | kind                   | count | amount          |
      | 15/01/2024  | Capital paid in        | 2     | -$125,000.00    |
      | 15/07/2024  | Capital paid in        | 3     | -$125,000.00    |
      | 31/12/2025  | Portfolio value (FMV)  | 1     | $275,000.00     |
      | 31/12/2025  | Cash In Hand           | 1     | $25,000.00      |

  # E36 — Edge case: the records and the engine disagree. The paid-in set reads the calculator's own scope, so its total
  # cannot drift from the figure; what can drift is the left-out rule the review builds itself. Here it cuts on the
  # call's remittance date while the fund counts the date paid, so a verified payment made after the date (in a call
  # dated before it) is neither counted nor listed as left out: the closure check (paid in + left out = every remittance)
  # finds ₹250,000 unaccounted for and the set does not tie.
  Scenario: Set does not tie
    Given Golden Angels Fund I has the fund performance history
    And "GA-2" paid "250000" rupees on "2026-01-15" in a call dated "2025-12-10" that is verified
    And the fund performance ratios were computed for "2025-12-31"
    And the review's left-out rule cuts paid in on the remittance date, not the date paid
    And the model will call "list_ratio_inputs" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "end_date": "2025-12-31", "input": "paid_in"}
      """
    And the model will answer "The remittances add up to the figure, but ₹250,000 of remittances are neither counted nor listed as left out: the records and the figure disagree. I can escalate this to support."
    When Meera asks the Support Assistant "Which remittances make up paid in?"
    Then the Support Assistant answers "the records and the figure disagree"
    And the lookup "list_ratio_inputs" does not tie, "₹250,000.00" short
    And the lookup "list_ratio_inputs" has "closure_difference" of "₹250,000.00"

  # T10b — every reference a TVPI answer gives opens and adds up: the paid in, the distributions, the holdings, the cash, the left-out lines
  Scenario: Every reference of a TVPI answer opens and ties
    Given Golden Angels Fund I has the fund performance history
    And "GA-2" paid "1000000" rupees on "2025-12-10" in a call that is not verified
    And the distribution payment of "GA-2" is not marked completed
    And the fund performance ratios were computed for "2025-12-31"
    And the model will call "explain_fund_ratio" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "end_date": "2025-12-31"}
      """
    And the model will answer "TVPI is 1.1x: here is the working."
    When Meera asks the Support Assistant "How is TVPI worked out?"
    And Meera asks the Support Assistant "Show me the records behind each figure" about every record the answer points to
    Then every record the answer pointed to opened and added up to its figure
    And the answer pointed to at least 6 different records

  # T10b — the same for an IRR: the flows, the value lines and the proof
  Scenario: Every reference of an IRR answer opens and ties
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And the model will call "explain_fund_ratio" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2025-12-31"}
      """
    And the model will answer "The IRR is 25.63 %."
    When Meera asks the Support Assistant "Why is our IRR 25.63%?"
    And Meera asks the Support Assistant "Show me the records behind each figure" about every record the answer points to
    Then every record the answer pointed to opened and added up to its figure
    And the answer pointed to at least 4 different records

  # T10b — the same for a folio's IRR (its value lines are the folio's own entries)
  Scenario: Every reference of a folio's answer opens and ties
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31" for the fund and every folio
    And the model will call "explain_fund_ratio" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "end_date": "2025-12-31", "folio_id": "GA-1"}
      """
    And the model will answer "Ravi's TVPI is 1.43x."
    When Meera asks the Support Assistant "Why is Ravi's TVPI 1.43x?"
    And Meera asks the Support Assistant "Show me the records behind each figure" about every record the answer points to
    Then every record the answer pointed to opened and added up to its figure
    And the answer pointed to at least 4 different records

  # T10b — the same for a change: each effect's records and each IRR step's flows
  Scenario: Every reference of a change answer opens and ties
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And Acme Robotics is revalued to "1000" rupees a share on "2026-03-31"
    And the fund performance ratios were computed for "2026-03-31"
    And the answer to follow is the one of "explain_ratio_change"
    And the model will call "explain_ratio_change" for Golden Angels Fund I with:
      """
      {"name": "IRR", "from_date": "2025-12-31", "to_date": "2026-03-31"}
      """
    And the model will call "explain_ratio_change" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "from_date": "2025-12-31", "to_date": "2026-03-31"}
      """
    And the model will answer "Both changed because Acme Robotics was revalued."
    When Meera asks the Support Assistant "What moved IRR and TVPI?"
    And Meera asks the Support Assistant "Show me the records behind each figure" about every record the answer points to
    Then every record the answer pointed to opened and added up to its figure
    And the answer pointed to at least 3 different records

  # T10b — the same for a comparison: the folio's side and the fund's side of every row
  Scenario: Every reference of a comparison opens and ties
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31" for the fund and every folio
    And the answer to follow is the one of "compare_folio_with_fund"
    And the model will call "compare_folio_with_fund" for Golden Angels Fund I with:
      """
      {"name": "DPI", "end_date": "2025-12-31", "folio_id": "GA-1"}
      """
    And the model will answer "Ravi's DPI counts the net of what was withheld."
    When Meera asks the Support Assistant "Why is Ravi's DPI lower?"
    And Meera asks the Support Assistant "Show me the records behind each figure" about every record the answer points to
    Then every record the answer pointed to opened and added up to its figure
    And the answer pointed to at least 3 different records

  # T10b — the same for a reason: the records a zero DPI counts, and the left-out lines that explain it
  Scenario: Every reference of a missing-ratio answer opens and ties
    Given Golden Angels Fund I has the fund performance history "distribution=pending"
    And the fund performance ratios were computed for "2025-12-31"
    And the answer to follow is the one of "why_no_fund_ratio"
    And the model will call "why_no_fund_ratio" for Golden Angels Fund I with:
      """
      {"name": "DPI", "end_date": "2025-12-31"}
      """
    And the model will answer "DPI is 0 because the payments are not marked completed."
    When Meera asks the Support Assistant "Why is DPI 0?"
    And Meera asks the Support Assistant "Show me the records behind each figure" about every record the answer points to
    Then every record the answer pointed to opened and added up to its figure
