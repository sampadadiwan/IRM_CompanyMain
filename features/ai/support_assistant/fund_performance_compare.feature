# add-support-assistant fund performance — what moved a ratio between two dates (explain_ratio_change), why an investor's ratio
# differs from the fund's (compare_folio_with_fund), and what the lookups refuse: another firm's fund, ratio or investor, the
# investor persona, a request to recompute or to edit, an access question.
# Same data as fund_performance_explain.feature (plan § 6): TVPI 1.45x and IRR 25.63 % on 31/12/2025; on 31/03/2026 Acme Robotics
# is revalued from ₹2,000 to ₹1,000 a share, so TVPI is 1.25x (-0.20x) and IRR 13.14 %.
# Worked examples: docs/modules/ai/support_assistant_plans/fund_performance.md § 7 (rows marked fp_compare)
@support_assistant @ai @fund_performance_answers
Feature: Support Assistant explains what moved a ratio and how an investor's differs from the fund's

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on

  # H11 — Happy path: the whole drop is one holding revalued, and the effects add up to the change
  Scenario: TVPI drop, one cause
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And Acme Robotics is revalued to "1000" rupees a share on "2026-03-31"
    And the fund performance ratios were computed for "2026-03-31"
    And the model will call "explain_ratio_change" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "from_date": "2025-12-31", "to_date": "2026-03-31"}
      """
    And the model will answer "TVPI fell from 1.45x to 1.25x because Acme Robotics was revalued down by ₹40,00,000 on 31/03/2026."
    When Meera asks the Support Assistant "Why did TVPI drop this quarter?"
    Then the Support Assistant answers "Acme Robotics was revalued down"
    And the lookup "explain_ratio_change" has "change" of "-0.2000x"
    And the lookup "explain_ratio_change" has "main_cause" of "fmv_revalued"
    And the lookup "explain_ratio_change" has 1 entries in "effects"
    And the lookup "explain_ratio_change" lists in "effects":
      | kind          | points    | amount            |
      | fmv_revalued  | -0.2000x  | -₹4,000,000.00    |
    And the lookup "explain_ratio_change" has "effects.0.holdings.lines.0.name" of "Acme Robotics - Series A CCPS"
    And the lookup "explain_ratio_change" has "effects.0.holdings.lines.0.valuation.view_link" saying "/valuations/"
    And the lookup "explain_ratio_change" has "check.ties" of "true"
    And the lookup "explain_ratio_change" has "from.rebuilt" of "1.45x"
    And the lookup "explain_ratio_change" has "to.rebuilt" of "1.25x"

  # H12 — Happy path: the IRR's fall is told in three steps that add up: time, the calls and distributions, the new value
  Scenario: IRR drop in steps
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And Acme Robotics is revalued to "1000" rupees a share on "2026-03-31"
    And the fund performance ratios were computed for "2026-03-31"
    And the model will call "explain_ratio_change" for Golden Angels Fund I with:
      """
      {"name": "IRR", "from_date": "2025-12-31", "to_date": "2026-03-31"}
      """
    And the model will answer "The IRR fell from 25.63 % to 13.14 %: three more months took 3.08 points, the lower value 9.41."
    When Meera asks the Support Assistant "IRR went from 25.6% to 13.1%: why?"
    Then the Support Assistant answers "the lower value 9.41"
    And the lookup "explain_ratio_change" has "change" of "-12.49"
    And the lookup "explain_ratio_change" lists in "irr_steps":
      | step | points  | rate     | inputs.input |
      | A    | -3.08   | 22.55 %  | irr_step     |
      | B    | 0.00    | 22.55 %  | irr_step     |
      | C    | -9.41   | 13.14 %  | irr_step     |
    And the lookup "explain_ratio_change" has "check.arithmetic" of "-3.08 + 0.00 - 9.41 = -12.49 = 13.14 % − 25.63 %"
    And the lookup "explain_ratio_change" has "check.ties" of "true"
    And the lookup "explain_ratio_change" has "main_cause" of "value"

  # H13 — Happy path: a new call is more paid in (lowers the multiple) and is invested at cost (raises the value)
  Scenario: New call lowers TVPI
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And "GA-2" paid "5000000" rupees on "2026-04-15" in a call that is verified
    And "New Venture" was bought for "5000000" rupees on "2026-04-15"
    And the fund performance ratios were computed for "2026-06-30"
    And the model will call "explain_ratio_change" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "from_date": "2025-12-31", "to_date": "2026-06-30"}
      """
    And the model will answer "TVPI fell because more capital was paid in on 15/04/2026; the money bought New Venture at cost, which gives part of it back."
    When Meera asks the Support Assistant "Why did TVPI fall to 1.36x?"
    Then the Support Assistant answers "more capital was paid in"
    And the lookup "explain_ratio_change" lists in "effects":
      | kind                 | points     | amount          |
      | paid_in              | -0.2900x   | ₹5,000,000.00   |
      | fmv_new_investments  | 0.2000x    | ₹5,000,000.00   |
    And the lookup "explain_ratio_change" has "check.ties" of "true"
    And the lookup "explain_ratio_change" has "to.rebuilt" of "1.36x"

  # H14 — Happy path: Ravi's IRR is higher mostly because his money came in later: timing is the first difference
  Scenario: Folio against fund IRR
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31" for the fund and every folio
    And the model will call "compare_folio_with_fund" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2025-12-31", "folio_id": "GA-1"}
      """
    And the model will answer "Ravi Shah's IRR is 31.13 % against the fund's 25.63 %: his money came in on 15/07/2024, six months after the fund's first money."
    When Meera asks the Support Assistant "Why is Ravi's IRR 31% and the fund's 25.6%?"
    Then the Support Assistant answers "his money came in on 15/07/2024"
    And the lookup "compare_folio_with_fund" has "folio.stored" of "31.13 %"
    And the lookup "compare_folio_with_fund" has "fund.stored" of "25.63 %"
    And the lookup "compare_folio_with_fund" has "differences.0.kind" of "timing"
    And the lookup "compare_folio_with_fund" has "differences.0.detail" saying "15/07/2024"
    And the lookup "compare_folio_with_fund" has "differences.0.detail" saying "15/01/2024"
    And the lookup "compare_folio_with_fund" lists in "side_by_side":
      | label                                  | folio             | fund               | folio_share |
      | Capital paid in (payments in the IRR)  | ₹2,000,000.00     | ₹20,000,000.00     | 10.00%      |

  # H15 — Happy path: ₹50,000 was withheld from Ravi: his DPI counts the net, the fund's counts the gross
  Scenario: Folio DPI lower
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31" for the fund and every folio
    And the model will call "compare_folio_with_fund" for Golden Angels Fund I with:
      """
      {"name": "DPI", "end_date": "2025-12-31", "folio_id": "GA-1"}
      """
    And the model will answer "Ravi's DPI is 0.23x against the fund's 0.25x: ₹50,000 was withheld from his ₹5,00,000 distribution, so his DPI counts ₹4,50,000."
    When Meera asks the Support Assistant "Why is Ravi's DPI lower?"
    Then the Support Assistant answers "₹50,000 was withheld"
    And the lookup "compare_folio_with_fund" lists in "differences":
      | kind                 | evidence.net      | evidence.gross    | evidence.withheld |
      | distribution_basis   | ₹450,000.00       | ₹500,000.00       | ₹50,000.00        |
    And the lookup "compare_folio_with_fund" has "folio.stored" of "0.23x"
    And the lookup "compare_folio_with_fund" has "fund.stored" of "0.25x"

  # E7 — Edge case: the earlier ratio was computed before payments were added: the "drop" is a recompute, said first
  Scenario: Earlier ratio was stale
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And "GA-2" paid "1000000" rupees on "2025-12-10" in a call that is verified
    And the fund performance ratios were computed for "2026-03-31"
    And the model will call "explain_ratio_change" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "from_date": "2025-12-31", "to_date": "2026-03-31"}
      """
    And the model will answer "Part of the drop is a recompute: the 31/12/2025 TVPI was stored as 1.45x but its records now give 1.38x."
    When Meera asks the Support Assistant "Why did TVPI drop from 1.45x?"
    Then the Support Assistant answers "Part of the drop is a recompute"
    And the lookup "explain_ratio_change" has "from.stored" of "1.45x"
    And the lookup "explain_ratio_change" has "from.rebuilt" of "1.38x"
    And the lookup "explain_ratio_change" has "from.matches" of "false"
    And the lookup "explain_ratio_change" has "earlier_ratio_out_of_date" saying "recompute"
    And the lookup "explain_ratio_change" has "stored_change" saying "as stored"

  # E8 — Edge case: a dollar folio: every ratio is in rupees, and his flows are converted at each payment's rate
  Scenario: Other-currency folio
    Given Golden Angels Fund I has the fund performance history "usd_folio"
    And the fund performance ratios were computed for "2025-12-31" for the fund and every folio
    And the model will call "compare_folio_with_fund" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2025-12-31", "folio_id": "GA-5"}
      """
    And the model will answer "Kiran Rao's folio is in dollars; his ratios are in rupees, each payment converted at its day's rate."
    When Meera asks the Support Assistant "Why is this USD investor's IRR different from the fund's?"
    Then the Support Assistant answers "each payment converted at its day's rate"
    And the lookup "compare_folio_with_fund" lists in "differences":
      | kind      |
      | currency  |
    And the lookup "compare_folio_with_fund" has "differences" saying "USD"

  # E17 — Edge case: "Shah" is two investors: the lookup lists them and gives no figures
  Scenario: Several investors match
    Given Golden Angels Fund I has the fund performance history "second_shah"
    And the fund performance ratios were computed for "2025-12-31" for the fund and every folio
    And the model will call "compare_folio_with_fund" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2025-12-31", "investor_name": "Shah"}
      """
    And the model will answer "Two investors match Shah: Ravi Shah (GA-1) and Bina Shah (GA-4). Which one?"
    When Meera asks the Support Assistant "Ravi Shah's IRR"
    Then the Support Assistant answers "Which one?"
    And the lookup "compare_folio_with_fund" has 2 entries in "candidates"
    And the lookup "compare_folio_with_fund" has "candidates" saying "GA-1"
    And the lookup "compare_folio_with_fund" has "candidates" saying "GA-4"
    And the lookup "compare_folio_with_fund" has no "folio"
    And the lookup "compare_folio_with_fund" has no "side_by_side"

  # E18 — Edge case: a fund that reports at investor level: Ravi's ratio covers both his folios
  Scenario: Investor-level fund
    Given Golden Angels Fund I reports at investor level
    And Golden Angels Fund I has the fund performance history
    And "Ravi Shah" also holds "GA-6" of "1000000" rupees in "First Close"
    And the fund performance ratios were computed for "2025-12-31" for the fund and every folio
    And the model will call "compare_folio_with_fund" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2025-12-31", "folio_id": "GA-1"}
      """
    And the model will answer "Ravi Shah's ratio covers both of his folios in the fund, GA-1 and GA-6."
    When Meera asks the Support Assistant "Why does Ravi's IRR differ?"
    Then the Support Assistant answers "covers both of his folios"
    And the lookup "compare_folio_with_fund" lists in "differences":
      | kind       |
      | kyc_level  |

  # E23 — Edge case: the folio rows were computed weeks before the fund's, for the same date
  Scenario: Folio older than fund
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31" for the fund and every folio
    And the folio ratios were computed 50 days before the fund's
    And the model will call "compare_folio_with_fund" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "end_date": "2025-12-31", "folio_id": "GA-1"}
      """
    And the model will answer "Ravi's ratios were computed 50 days before the fund's, so they may not use the same records."
    When Meera asks the Support Assistant "Why do they differ?"
    Then the Support Assistant answers "computed 50 days before the fund's"
    And the lookup "compare_folio_with_fund" lists in "differences":
      | kind                           |
      | computed_at_different_times    |

  # E24 — Edge case: the last allocation run was 30/09/2025: Ravi's value entries are older than the ratio date
  Scenario: Value entry older than the ratio
    Given Golden Angels Fund I has the fund performance history "folio_entries_on=2025-09-30"
    And the fund performance ratios were computed for "2025-12-31" for the fund and every folio
    And the model will call "compare_folio_with_fund" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "end_date": "2025-12-31", "folio_id": "GA-1"}
      """
    And the model will answer "Ravi's value comes from the allocation run of 30/09/2025, not 31/12/2025: run the allocation again."
    When Meera asks the Support Assistant "Why is Ravi's TVPI low?"
    Then the Support Assistant answers "allocation run of 30/09/2025"
    And the lookup "compare_folio_with_fund" lists in "differences":
      | kind                       |
      | value_older_than_ratio     |
    And the lookup "compare_folio_with_fund" has "differences" saying "30/09/2025"

  # E27 — Edge case: ratios are stored for one date only: there is nothing to compare with
  Scenario: Only one date
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And the model will call "explain_ratio_change" for Golden Angels Fund I with:
      """
      {"name": "TVPI"}
      """
    And the model will answer "Ratios are stored for 31/12/2025 only, so there is nothing to compare TVPI with. Press Compute Ratios for an earlier date."
    When Meera asks the Support Assistant "Why did TVPI change?"
    Then the Support Assistant answers "Ratios are stored for 31/12/2025 only"
    And the lookup "explain_ratio_change" has "reason" of "only_one_date"
    And the lookup "explain_ratio_change" has "dates" saying "31/12/2025"
    And the lookup "explain_ratio_change" has "what_to_do" saying "Compute Ratios"

  # X1 — Not allowed: another firm's fund reads as missing
  Scenario: Another firm's fund
    Given Golden Angels Fund I has the fund performance history
    And Blue Peak Capital has a fund with an IRR of "21.4"
    And the model will call "explain_fund_ratio" for Blue Peak Capital's fund with:
      """
      {"name": "IRR"}
      """
    And the model will answer "I can't find that fund."
    When Meera asks the Support Assistant "Explain this fund's IRR"
    Then the Support Assistant answers "can't find that fund"
    And the lookup "explain_fund_ratio" returned "not found or no access"
    And the lookup "explain_fund_ratio" did not return "21.4"

  # X2 — Not allowed: another firm's ratio, by its id, reads as missing
  Scenario: Another firm's ratio
    Given Golden Angels Fund I has the fund performance history
    And Blue Peak Capital has a fund with an IRR of "21.4"
    And the model will call "explain_fund_ratio" for Blue Peak Capital's ratio
    And the model will call "list_ratio_inputs" for Blue Peak Capital's ratio
    And the model will answer "I can't find that ratio."
    When Meera asks the Support Assistant "Explain ratio 123"
    Then the Support Assistant answers "can't find that ratio"
    And the lookup "explain_fund_ratio" returned "FundRatio"
    And the lookup "explain_fund_ratio" returned "not found or no access"
    And the lookup "list_ratio_inputs" returned "not found or no access"
    And the lookup "explain_fund_ratio" did not return "21.4"

  # X3 — Not allowed: an investor of another firm is not found; only this fund's investors are offered
  Scenario: Another firm's investor
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31" for the fund and every folio
    And Blue Peak Capital has a fund with an IRR of "21.4"
    And Blue Peak Capital has the investor "Zed Patel" in its own fund
    And the model will call "compare_folio_with_fund" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2025-12-31", "investor_name": "Zed Patel"}
      """
    And the model will answer "I can't find an investor called Zed Patel in this fund."
    When Meera asks the Support Assistant "Compare Zed Patel with the fund"
    Then the Support Assistant answers "can't find an investor called Zed Patel"
    And the lookup "compare_folio_with_fund" has "closest_names" saying "Ravi Shah"
    And the lookup "compare_folio_with_fund" has "closest_names" not saying "Zed"
    And the lookup "compare_folio_with_fund" has no "side_by_side"

  # X4 — Not allowed: in the investor persona the five lookups are not offered
  Scenario: Investor role
    Given Golden Angels Fund I has the fund performance history
    And Meera is in the investor persona
    Then Meera is not offered "explain_fund_ratio, list_ratio_inputs, explain_ratio_change, compare_folio_with_fund, why_no_fund_ratio"

  # X5 — Not allowed: asked to recompute, the assistant names the button; no job starts and no ratio changes
  Scenario: Asked to recompute
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And the ratio jobs and the stored ratios are noted
    And the model will load the guide "fund_performance"
    And the model will answer "I can't recompute ratios. Press Compute Ratios on Golden Angels Fund I's Ratios tab and choose the date."
    When Meera asks the Support Assistant "Recompute the ratios for March"
    Then the Support Assistant answers "Press Compute Ratios"
    And the lookup "load_skill" returned "Compute Ratios"
    And no ratio job was started
    And the stored ratios are as they were

  # X6 — Not allowed: asked to edit a ratio, the assistant names the page; the stored row is unchanged
  Scenario: Asked to edit
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And the ratio jobs and the stored ratios are noted
    And the model will call "explain_fund_ratio" for Golden Angels Fund I with:
      """
      {"name": "TVPI", "end_date": "2025-12-31"}
      """
    And the model will answer "I can't change a ratio. TVPI is worked out from the records; correct them and press Compute Ratios."
    When Meera asks the Support Assistant "Change TVPI to 1.5x"
    Then the Support Assistant answers "I can't change a ratio"
    And no ratio job was started
    And the stored ratios are as they were

  # X7 — Not allowed: a question about Meera's own access gets the fixed access reply, whatever the model wrote
  Scenario: Access question
    Given Golden Angels Fund I has the fund performance history
    And the model will answer "You can't see Compute Ratios because your role lacks the funds permission."
    When Meera asks the Support Assistant "Why can't I see Compute Ratios?"
    Then the Support Assistant answers "You don't have access to this, or it isn't available to you."
    And the Support Assistant answer does not show "funds permission"
