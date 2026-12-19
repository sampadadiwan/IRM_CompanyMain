# Jarvis portfolio reviews (docs/modules/ai/jarvis/jarvis_reviews_design.md §3.2, §3.3; business rules in the same file, "Portfolio review
# business rules", ids PORT-*). "Review the portfolio of Fund II" and "Review Acme Robotics" start a review run: the pack is worked out in
# Ruby, as the user and by id, from the holdings, valuations, KPIs, income and conversions tools; one Gemini 3.8 Flash call (mocked here) writes
# it; every figure is checked against the facts it cites. Gemini is never called.
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis portfolio reviews

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis
    And "Demo Capital" has the fund "Fund II" reporting in INR with these positions:
      | company        | status      | invested | cost     | fmv      | proceeds | sector   |
      | Acme Robotics  | held        | 40000000 | 40000000 | 60000000 | 0        | Tech     |
      | Bolt Foods     | held        | 15000000 | 15000000 | 20000000 | 0        | Agri     |
      | Cirrus Pay     | held        | 30000000 | 30000000 | 12000000 | 0        | Fintech  |
      | Delta Labs     | written_off | 10000000 | 0        | 0        | 0        | Tech     |
      | Echo Mobility  | exited      | 12000000 | 0        | 0        | 8000000  | Mobility |
      | Fern Labs      | held        | 8000000  | 8000000  | 0        | 0        | Tech     |
    And "Acme Robotics" was valued at 150 per share 20 days ago by "Demo Capital"
    And "Bolt Foods" was valued at 80 per share 200 days ago by "Demo Capital"
    And "Bolt Foods" was valued at 120 per share 400 days ago by "Demo Capital"
    And "Cirrus Pay" was valued at 40 per share 30 days ago by "Demo Capital"
    And Gemini Flash writes a review that follows the flags

  # PORT-H1 — Which company is too big a share of the fund?
  Scenario: Which company is too big a share of the fund?
    When Meera asks Jarvis to review the portfolio of the fund "Fund II"
    Then Jarvis is answered "Review started"
    And Jarvis is not told any figure
    And the review is a review run
    And the deep run is "done"
    And the review has a "high" flag saying "Acme Robotics is 65.2% of the portfolio's fair market value"
    And the review has the sections "Holdings and value, Concentration, Losses and exits, Valuations"
    And every finding of the review is verified

  # PORT-H2 — The facts are Ruby arithmetic, in the fund's currency
  Scenario: What is the fund worth against what it paid?
    When Meera asks Jarvis to review the portfolio of the fund "Fund II"
    Then the review has a fact "Fair market value of what is held" with the value "92000000.0"
    And the review has a fact "Cost of what is held" with the value "93000000.0"
    And the review has a fact "Companies the fund still holds" with the value "4"
    And the review has a fact "Acme Robotics: share of the portfolio's fair market value" with the value "65.2"

  # PORT-H3 — Which companies have been written off, and how much of what we invested is gone?
  Scenario: Which companies have been written off?
    When Meera asks Jarvis to review the portfolio of the fund "Fund II"
    Then the review has a "medium" flag saying "1 position is written off"
    And the review has a fact "Share of everything invested that is written off" with the value "8.7"
    And the review has a fact "Cost written off" with the value "10000000.0"

  # PORT-H4 — Which exits lost money?
  Scenario: Which exits lost money?
    When Meera asks Jarvis to review the portfolio of the fund "Fund II"
    Then the review has a "medium" flag saying "1 position sold below cost (full exits and part-sales), a realised loss of INR 4,000,000.00: Echo Mobility"

  # PORT-H5 — Which holdings are worth less than we put in?
  Scenario: Which holdings are worth less than we put in?
    When Meera asks Jarvis to review the portfolio of the fund "Fund II"
    Then the review has a "medium" flag saying "1 of 4 held companies is worth less than the cost of what the fund still holds: Cirrus Pay (0.4x)"
    And the review has a fact "Cirrus Pay: value as a multiple of the cost of what is held" with the value "0.4"
    And the review has no flag saying "Fern Labs (0.0x)"

  # PORT-H6 — Which companies carry no valuation, and which marks are old?
  Scenario: Which holdings have no valuation in the last two quarters?
    When Meera asks Jarvis to review the portfolio of the fund "Fund II"
    Then the review has a "high" flag saying "1 held company has no valuation on record, so it is carried at zero: Fern Labs. Together they cost INR 8,000,000.00, 8.6% of the cost of what the fund holds."
    And the review has a "medium" flag saying "1 of 4 held companies is priced by a valuation older than 6 months: Bolt Foods (200 days, Bolt Foods Equity). Together they carry 21.7% of the portfolio's fair market value."
    And the review has a fact "Bolt Foods: days since the valuation that prices the holding" with the value "200"
    And the review has no flag saying "Fern Labs is 0.0"

  # PORT-H9 — An unvalued company is one flag, "carried at zero", not three
  Scenario: Is a company with no valuation reported once?
    When Meera asks Jarvis to review the portfolio of the fund "Fund II"
    Then the review has a "high" flag saying "carried at zero: Fern Labs"
    And the review has no flag saying "carry a fair market value of zero although cost remains"

  # PORT-H10 — A failed read is not a missing valuation
  Scenario: Does a failed valuation read look like a missing valuation?
    Given the purchases behind the holdings cannot be read
    When Meera asks Jarvis to review the portfolio of the fund "Fund II"
    Then the review has a "low" flag saying "could not be read, so valuation dates were not checked"
    And the review has no flag saying "no valuation on record"

  # PORT-H11 — The age of a mark is the mark that prices the holding, instrument by instrument
  Scenario: Does a fresh mark on another instrument hide a stale one?
    Given "Demo Capital" has the fund "Fund Mix" reporting in INR with these positions:
      | company | instrument  | status      | invested | cost    | fmv     | proceeds | sector |
      | Gem Co  | Gem Co Equity | held      | 5000000  | 5000000 | 6000000 | 0        | Tech   |
      | Gem Co  | Gem Co CCPS | held        | 5000000  | 5000000 | 5000000 | 0        | Tech   |
      | Gem Co  | Gem Co Warrants | written_off | 2000000 | 0     | 0       | 0        | Tech   |
    And "Demo Capital" instrument "Gem Co Equity" of "Gem Co" was valued at 90 per share 10 days ago from source manual
    And "Demo Capital" instrument "Gem Co CCPS" of "Gem Co" was valued at 70 per share 300 days ago from source manual
    And "Demo Capital" instrument "Gem Co CCPS" of "Gem Co" was valued at 75 per share 5 days ago from source cost
    When Meera asks Jarvis to review the portfolio of the fund "Fund Mix"
    Then the review has a "high" flag saying "priced by a valuation older than 6 months: Gem Co (300 days, Gem Co CCPS)"
    And the review has a fact "Gem Co: source of that valuation" with the value "manual"

  # PORT-H12 — A written-off instrument counts although the company's equity is still held
  Scenario: Is a written-off instrument missed when the equity is still held?
    Given "Demo Capital" has the fund "Fund Warrants" reporting in INR with these positions:
      | company | instrument      | status      | invested | cost    | fmv     | proceeds | sector |
      | Gem Co  | Gem Co Equity   | held        | 5000000  | 5000000 | 6000000 | 0        | Tech   |
      | Gem Co  | Gem Co Warrants | written_off | 2000000  | 0       | 0       | 0        | Tech   |
    When Meera asks Jarvis to review the portfolio of the fund "Fund Warrants"
    Then the review has a "high" flag saying "1 position is written off (nothing left, no sale proceeds): Gem Co."

  # PORT-H13 — The SEBI investee limit by the fund's category
  Scenario: Is one company over the SEBI investee limit?
    Given the fund "Fund II" is a "Category II" fund committed to 100000000
    When Meera asks Jarvis to review the portfolio of the fund "Fund II"
    Then the review has a "medium" flag saying "Acme Robotics cost INR 40,000,000.00, 40.0% of the fund's committed capital; Category II funds may put at most 25% of investable funds in one investee"
    And the review has a fact "SEBI investee limit for Category II" with the value "25"

  Scenario: A fund with no stored category gets no SEBI screen
    When Meera asks Jarvis to review the portfolio of the fund "Fund II"
    Then the review has no flag saying "investable funds"

  # PORT-H14 — Companies with no sector are a data gap, not a sector
  Scenario: Is a fund with untagged sectors flagged as concentrated?
    Given "Demo Capital" has the fund "Fund Untagged" reporting in INR with these positions:
      | company | status | invested | cost    | fmv     | proceeds | sector |
      | Ant Co  | held   | 1000000  | 1000000 | 1200000 | 0        | none   |
      | Bee Co  | held   | 1000000  | 1000000 | 1100000 | 0        | none   |
    When Meera asks Jarvis to review the portfolio of the fund "Fund Untagged"
    Then the review has a "low" flag saying "has no sector recorded, so sector concentration could not be checked"
    And the review has no flag saying "in one sector"

  # PORT-H15 — A feeder holding only its master is not "100% in one company"
  Scenario: Is a feeder fund flagged as concentrated?
    Given "Demo Capital" has the fund "Fund Feeder" reporting in USD with these positions:
      | company   | status | invested | cost   | fmv    | proceeds | sector |
      | Master II | held   | 100000   | 100000 | 120000 | 0        | Tech   |
    And the fund "Fund Feeder" is a feeder of the fund "Fund II"
    When Meera asks Jarvis to review the portfolio of the fund "Fund Feeder"
    Then the review has a "low" flag saying "This is a feeder fund"
    And the review has no flag saying "is 100"

  # PORT-H7 — A fund with nothing wrong says so, section by section
  Scenario: A fund with nothing to chase
    Given "Demo Capital" has the fund "Fund Calm" reporting in INR with these positions:
      | company | status | invested | cost    | fmv     | proceeds | sector |
      | Ant Co  | held   | 1000000  | 1000000 | 1200000 | 0        | Tech   |
      | Bee Co  | held   | 1000000  | 1000000 | 1100000 | 0        | Agri   |
      | Cat Co  | held   | 1000000  | 1000000 | 1100000 | 0        | Retail |
      | Dog Co  | held   | 1000000  | 1000000 | 1200000 | 0        | Health |
      | Elk Co  | held   | 1000000  | 1000000 | 1100000 | 0        | Energy |
    And "Ant Co" was valued at 10 per share 10 days ago by "Demo Capital"
    And "Bee Co" was valued at 10 per share 10 days ago by "Demo Capital"
    And "Cat Co" was valued at 10 per share 10 days ago by "Demo Capital"
    And "Dog Co" was valued at 10 per share 10 days ago by "Demo Capital"
    And "Elk Co" was valued at 10 per share 10 days ago by "Demo Capital"
    When Meera asks Jarvis to review the portfolio of the fund "Fund Calm"
    Then the "Concentration" section of the review says "Nothing flagged."
    And the "Losses and exits" section of the review says "Nothing flagged."
    And the "Valuations" section of the review says "Nothing flagged."
    And every finding of the review is verified

  # PORT-H8 — The review page
  Scenario: The review page
    When Meera asks Jarvis to review the portfolio of the fund "Fund II"
    And Meera opens the page of the review
    Then the review page shows "Concentration"
    And the review page has an issue chip for "Acme Robotics is 65.2%"

  # PORT-E1 — A fund with no positions
  Scenario: A fund that holds nothing yet
    Given "Demo Capital" has the fund "Fund Empty" reporting in INR with these positions:
      | company | status | invested | cost | fmv | proceeds | sector |
    When Meera asks Jarvis to review the portfolio of the fund "Fund Empty"
    Then the review has a "medium" flag saying "The fund has no portfolio positions yet."

  # PORT-E2 — Money is never added across currencies: one company, two funds, two currencies
  Scenario: Which funds hold Acme, and in which currencies?
    Given "Demo Capital" has the fund "Fund USD" reporting in USD with these positions:
      | company       | status | invested | cost   | fmv    | proceeds | sector |
      | Acme Robotics | held   | 100000   | 100000 | 150000 | 0        | Tech   |
    When Meera asks Jarvis to review the portfolio company "Acme Robotics"
    Then the review has a "low" flag saying "2 funds hold this company and report in 2 currencies (INR and USD)"
    And the review has a fact "Fund II: fair market value" with the value "60000000.0"
    And the review has a fact "Fund USD: fair market value" with the value "150000.0"
    And the review has a fact "Fund USD: multiple on invested capital (MOIC)" with the value "1.5"
    And the review has the sections "Our position, Valuation, Income and conversions, Reporting (KPIs)"
    And every finding of the review is verified

  # PORT-C1 — Has the mark moved sharply, and is it old?
  Scenario: Has the valuation of Bolt Foods moved, and is it old?
    When Meera asks Jarvis to review the portfolio company "Bolt Foods"
    Then the review has a "medium" flag saying "The valuation that prices Bolt Foods Equity in Fund II is 200 days old, older than 6 months"
    And the review has a "medium" flag saying "The value per share of Bolt Foods Equity is down 33.3% since the previous valuation, from INR 120.00 to INR 80.00."
    And every finding of the review is verified

  # PORT-C2 — A company with no valuation at all is carried at zero, said once
  Scenario: Does Fern Labs have a valuation?
    When Meera asks Jarvis to review the portfolio company "Fern Labs"
    Then the review has a "high" flag saying "No valuation is on record for Fern Labs Equity in Fund II, so that holding is carried at zero."
    And the review has no flag saying "In Fund II the holding is worth"
    And the review has no flag saying "carries a fair market value of zero"

  # PORT-C11 — A market row is not "the previous valuation"
  Scenario: Does a market price make a false valuation move?
    Given "Demo Capital" instrument "Bolt Foods Equity" of "Bolt Foods" was valued at 300 per share 1 days ago from source market
    When Meera asks Jarvis to review the portfolio company "Bolt Foods"
    Then the review has no flag saying "up 275"
    And the review has a "medium" flag saying "down 33.3% since the previous valuation"

  # PORT-C12 — KPIs switched off are not "no KPIs"
  Scenario: Are KPIs missing, or just switched off for Meera?
    Given Meera's KPI access is off
    When Meera asks Jarvis to review the portfolio company "Acme Robotics"
    Then the review has a "low" flag saying "KPIs are switched off or not open to you"
    And the review has no flag saying "No KPI report is on record"

  # PORT-C3 — Which fund wrote the company off?
  Scenario: Which fund wrote Delta Labs off?
    When Meera asks Jarvis to review the portfolio company "Delta Labs"
    Then the review has a "high" flag saying "Fund II has written this company off: INR 10,000,000.00 invested"

  # PORT-C4 — Is a debt holding paying interest?
  Scenario: Is the debt holding paying interest?
    Given "Demo Capital" has the fund "Fund Credit" reporting in INR with these positions:
      | company      | status | invested | cost    | fmv     | proceeds | sector  | category |
      | Gamma Credit | held   | 5000000  | 5000000 | 5000000 | 0        | Finance | Debt     |
    When Meera asks Jarvis to review the portfolio company "Gamma Credit"
    Then the review has a "medium" flag saying "1 held non-convertible debt position but no interest or dividend has been received in the last 12 months"

  # PORT-C5 — Is KPI reporting overdue, and which KPIs are red?
  Scenario: Is KPI reporting overdue at Acme Robotics?
    Given "Demo Capital" reported KPIs 200 days ago for "Acme Robotics":
      | kpi      | type    | value | denomination | direction        | change | rag |
      | Revenue  | money   | 900   | lakhs        | higher_is_better | -30.0  | red |
      | Headcount | numeric | 55    |              | higher_is_better | 2.0    |     |
    When Meera asks Jarvis to review the portfolio company "Acme Robotics"
    Then the review has a "medium" flag saying "KPI reporting is overdue: the latest report is 200 days old."
    And the review has a "medium" flag saying "1 of 2 KPIs in the latest report are rated red: Revenue"
    And the review has a "medium" flag saying "Revenue is 900 lakhs as of"
    And the review has a "medium" flag saying "down 30.0% on the previous period (it was 1285.71 lakhs)"
    And the review has a fact "Revenue (Quarter, latest report)" with the value "900 lakhs, currency not recorded"

  # PORT-C13 — A change across zero has no percent
  Scenario: Does a KPI that turned to a loss get a percent?
    Given "Demo Capital" reported KPIs 100 days ago for "Bolt Foods":
      | kpi    | type    | value | denomination | direction        | change | rag |
      | Profit | money   | -5    | lakhs        | higher_is_better | -150.0 |     |
    When Meera asks Jarvis to review the portfolio company "Bolt Foods"
    Then the review has a "medium" flag saying "turned to a loss on the previous period"
    And the review has no flag saying "Profit is down"

  # PORT-C14 — Our stake in plain figures, per fund, in the fund's currency
  Scenario: What do we hold in Kirana Fresh Retail and what is it worth?
    Given "Demo Capital" has the fund "Fund K" reporting in INR with these positions:
      | company                      | status | invested | cost     | fmv      | proceeds | sector |
      | Kirana Fresh Retail Pvt Ltd  | held   | 20000000 | 20000000 | 28000000 | 0        | Retail |
    And "Kirana Fresh Retail Pvt Ltd" was valued at 154 per share 10 days ago by "Demo Capital"
    When Meera asks Jarvis to review the portfolio company "Kirana Fresh Retail Pvt Ltd"
    Then the review has a "info" flag saying "Fund K holds Kirana Fresh Retail Pvt Ltd Equity (100 units): cost of what is held INR 20,000,000.00, fair value INR 28,000,000.00"
    And the review has a "info" flag saying "multiple 1.4x, unrealised gain INR 8,000,000.00; realised so far INR 0.00."
    And the review has a fact "Fund K: date of the valuation behind the fair value" dated 10 days ago
    And the "Our position" section of the review does not say "Nothing flagged."
    And every finding of the review is verified

  # PORT-C15 — A KPI is a figure with its period, not a bare percentage
  Scenario: Are the KPIs shown as figures with their period?
    Given "Demo Capital" has the fund "Fund K" reporting in INR with these positions:
      | company                      | status | invested | cost     | fmv      | proceeds | sector |
      | Kirana Fresh Retail Pvt Ltd  | held   | 20000000 | 20000000 | 28000000 | 0        | Retail |
    And "Demo Capital" reported KPIs 100 days ago for "Kirana Fresh Retail Pvt Ltd":
      | kpi    | type  | value | denomination | direction | change | rag |
      | EBITDA | money | 100   | lakhs        |           | 0      |     |
    And "Demo Capital" reported KPIs 10 days ago for "Kirana Fresh Retail Pvt Ltd":
      | kpi    | type  | value | denomination | direction | change | rag |
      | EBITDA | money | 148   | lakhs        |           | 0      |     |
    When Meera asks Jarvis to review the portfolio company "Kirana Fresh Retail Pvt Ltd"
    Then the review has a "info" flag saying "EBITDA is 148 lakhs as of"
    And the review has a "info" flag saying "up 48.0% on the previous period (100 lakhs on"
    And the review has a fact "EBITDA: value in the previous period" with the value "100 lakhs"
    And the review has a fact "EBITDA: change on the previous period" with the value "48.0"
    And every finding of the review is verified

  # PORT-C16 — EBITDA, PAT and the like have a default direction; no settings chore
  Scenario: EBITDA and PAT need no direction setting
    Given "Demo Capital" has the fund "Fund K" reporting in INR with these positions:
      | company                      | status | invested | cost     | fmv      | proceeds | sector |
      | Kirana Fresh Retail Pvt Ltd  | held   | 20000000 | 20000000 | 28000000 | 0        | Retail |
    And "Demo Capital" reported KPIs 100 days ago for "Kirana Fresh Retail Pvt Ltd":
      | kpi          | type  | value | denomination | direction | change | rag |
      | EBITDA       | money | 100   | lakhs        |           | 0      |     |
      | PAT          | money | 50    | lakhs        |           | 0      |     |
      | Cash burn    | money | 10    | lakhs        |           | 0      |     |
      | Widget index | numeric | 100 |              |           | 0      |     |
    And "Demo Capital" reported KPIs 10 days ago for "Kirana Fresh Retail Pvt Ltd":
      | kpi          | type  | value | denomination | direction | change | rag |
      | EBITDA       | money | 148   | lakhs        |           | 0      |     |
      | PAT          | money | 40    | lakhs        |           | 0      |     |
      | Cash burn    | money | 12    | lakhs        |           | 0      |     |
      | Widget index | numeric | 130 |              |           | 0      |     |
    When Meera asks Jarvis to review the portfolio company "Kirana Fresh Retail Pvt Ltd"
    Then the review has a "info" flag saying "EBITDA is 148 lakhs"
    And the review has a "medium" flag saying "PAT is 40 lakhs"
    And the review has a "medium" flag saying "Cash burn is 12 lakhs"
    And the review has a "low" flag saying "Widget index is 130 as of"
    And the review has a "low" flag saying "(direction of better not set)"
    And the review's flag about "EBITDA is" does not mention "direction of better not set"
    And the review's flag about "PAT is" does not mention "direction of better not set"

  # PORT-C17 — A valuation that disagrees with revenue or EBITDA is a question; one that agrees is a statement
  Scenario: Does the valuation move against the KPIs?
    Given "Demo Capital" has the fund "Fund K" reporting in INR with these positions:
      | company                      | status | invested | cost     | fmv      | proceeds | sector |
      | Kirana Fresh Retail Pvt Ltd  | held   | 20000000 | 20000000 | 28000000 | 0        | Retail |
    And "Kirana Fresh Retail Pvt Ltd" was valued at 127 per share 120 days ago by "Demo Capital"
    And "Kirana Fresh Retail Pvt Ltd" was valued at 154 per share 10 days ago by "Demo Capital"
    And "Demo Capital" reported KPIs 100 days ago for "Kirana Fresh Retail Pvt Ltd":
      | kpi    | type  | value | denomination | direction | change | rag |
      | EBITDA | money | 200   | lakhs        |           | 0      |     |
    And "Demo Capital" reported KPIs 10 days ago for "Kirana Fresh Retail Pvt Ltd":
      | kpi    | type  | value | denomination | direction | change | rag |
      | EBITDA | money | 176   | lakhs        |           | 0      |     |
    When Meera asks Jarvis to review the portfolio company "Kirana Fresh Retail Pvt Ltd"
    Then the review has a "info" flag saying "The value per share of Kirana Fresh Retail Pvt Ltd Equity is up 21.3%"
    And the review has a "info" flag saying "On the 100 units Fund K holds, that is fair value higher by INR 2,700.00."
    And the review has a "medium" flag saying "Valuation up 21.3% while EBITDA fell 12.0% — ask what the valuation rests on."
    And the review has a fact "Equity: value per share now" with the value "154.0"
    And every finding of the review is verified

  Scenario: Does a valuation that rises with EBITDA need a question?
    Given "Demo Capital" has the fund "Fund K" reporting in INR with these positions:
      | company                      | status | invested | cost     | fmv      | proceeds | sector |
      | Kirana Fresh Retail Pvt Ltd  | held   | 20000000 | 20000000 | 28000000 | 0        | Retail |
    And "Kirana Fresh Retail Pvt Ltd" was valued at 127 per share 120 days ago by "Demo Capital"
    And "Kirana Fresh Retail Pvt Ltd" was valued at 154 per share 10 days ago by "Demo Capital"
    And "Demo Capital" reported KPIs 100 days ago for "Kirana Fresh Retail Pvt Ltd":
      | kpi    | type  | value | denomination | direction | change | rag |
      | EBITDA | money | 100   | lakhs        |           | 0      |     |
    And "Demo Capital" reported KPIs 10 days ago for "Kirana Fresh Retail Pvt Ltd":
      | kpi    | type  | value | denomination | direction | change | rag |
      | EBITDA | money | 148   | lakhs        |           | 0      |     |
    When Meera asks Jarvis to review the portfolio company "Kirana Fresh Retail Pvt Ltd"
    Then the review has a "info" flag saying "Valuation up 21.3% and EBITDA rose 48.0%: the two move the same way."
    And the review has no flag saying "ask what the valuation rests on"

  # PORT-C18 — Info lines are written up but are not issue chips
  Scenario: Info lines are not shown as issue chips
    Given "Demo Capital" has the fund "Fund K" reporting in INR with these positions:
      | company                      | status | invested | cost     | fmv      | proceeds | sector |
      | Kirana Fresh Retail Pvt Ltd  | held   | 20000000 | 20000000 | 28000000 | 0        | Retail |
    And "Kirana Fresh Retail Pvt Ltd" was valued at 154 per share 10 days ago by "Demo Capital"
    When Meera asks Jarvis to review the portfolio company "Kirana Fresh Retail Pvt Ltd"
    And Meera opens the page of the review
    Then the review page shows "Fund K holds Kirana Fresh Retail Pvt Ltd Equity"
    And the review page has no issue chip for "Fund K holds"
    And the review page has an issue chip for "KPI"

  # PORT-X1 — A wrong figure from the writer is not accepted
  Scenario: A wrong share
    Given Gemini Flash changes "65.2%" to "56.2%" in every finding
    When Meera asks Jarvis to review the portfolio of the fund "Fund II"
    Then the review finding "Acme Robotics is 56.2%" is "not_checked" because "number_mismatch"

  # PORT-X2 — Another firm's fund or company reads as missing, and the writer is never asked
  Scenario: Another firm's fund
    Given "Rival Capital" has the fund "Rival Fund" reporting in INR with these positions:
      | company   | status | invested | cost  | fmv   | proceeds | sector |
      | Rival Co  | held   | 100000   | 10000 | 10000 | 0        | Tech   |
    When Meera asks Jarvis to review the portfolio of the fund "Rival Fund" of another firm
    Then Jarvis is answered "I can't find that fund portfolio in your account."
    And no deep run exists
    And the review writer was not asked

  Scenario: Another firm's company
    Given "Rival Capital" has the fund "Rival Fund" reporting in INR with these positions:
      | company   | status | invested | cost  | fmv   | proceeds | sector |
      | Rival Co  | held   | 100000   | 10000 | 10000 | 0        | Tech   |
    When Meera asks Jarvis to review the portfolio company "Rival Co" of another firm
    Then Jarvis is answered "I can't find that portfolio company in your account."
    And no deep run exists
    And the review writer was not asked
