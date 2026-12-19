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
    And "Acme Robotics" was valued at 150 per share 20 days ago by "Demo Capital"
    And "Bolt Foods" was valued at 80 per share 200 days ago by "Demo Capital"
    And "Bolt Foods" was valued at 120 per share 400 days ago by "Demo Capital"
    And Gemini Flash writes a review that follows the flags

  # PORT-H1 — Which company is too big a share of the fund?
  Scenario: Which company is too big a share of the fund?
    When Meera asks Jarvis to review the portfolio of the fund "Fund II"
    Then Jarvis is answered "Review started"
    And Jarvis is not told any figure
    And the review is a review run
    And the deep run is "done"
    And the review has a "high" flag saying "Acme Robotics is 65.2% of the fund's fair market value"
    And the review has the sections "Holdings and value, Concentration, Losses and exits, Valuations"
    And every finding of the review is verified

  # PORT-H2 — The facts are Ruby arithmetic, in the fund's currency
  Scenario: What is the fund worth against what it paid?
    When Meera asks Jarvis to review the portfolio of the fund "Fund II"
    Then the review has a fact "Fair market value of what is held" with the value "92000000.0"
    And the review has a fact "Cost of what is held" with the value "85000000.0"
    And the review has a fact "Companies the fund still holds" with the value "3"
    And the review has a fact "Acme Robotics: share of the fund's fair market value" with the value "65.2"

  # PORT-H3 — Which companies have been written off, and how much of what we invested is gone?
  Scenario: Which companies have been written off?
    When Meera asks Jarvis to review the portfolio of the fund "Fund II"
    Then the review has a "medium" flag saying "1 company is written off"
    And the review has a fact "Share of everything invested that is written off" with the value "9.3"
    And the review has a fact "Cost written off" with the value "10000000.0"

  # PORT-H4 — Which exits lost money?
  Scenario: Which exits lost money?
    When Meera asks Jarvis to review the portfolio of the fund "Fund II"
    Then the review has a "medium" flag saying "1 fully exited position sold below cost, a realised loss of INR 4,000,000.00: Echo Mobility"

  # PORT-H5 — Which holdings are worth less than we put in?
  Scenario: Which holdings are worth less than we put in?
    When Meera asks Jarvis to review the portfolio of the fund "Fund II"
    Then the review has a "medium" flag saying "1 of 3 held companies is worth less than was invested: Cirrus Pay (0.4x)"
    And the review has a fact "Cirrus Pay: multiple on invested capital (MOIC)" with the value "0.4"

  # PORT-H6 — Which holdings have no valuation in the last two quarters?
  Scenario: Which holdings have no valuation in the last two quarters?
    When Meera asks Jarvis to review the portfolio of the fund "Fund II"
    Then the review has a "high" flag saying "1 held company has no valuation on record"
    And the review has a "medium" flag saying "1 of 3 held companies has not been valued in the last 6 months: Bolt Foods (200 days). Together they carry 21.7% of the fund's fair market value."
    And the review has a fact "Bolt Foods: days since the last valuation" with the value "200"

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
    And the review page shows "High: Acme Robotics is 65.2%"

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
    Then the review has a "medium" flag saying "The latest valuation is 200 days old, older than 6 months"
    And the review has a "medium" flag saying "The value per share of Bolt Foods Equity is down 33.3% since the previous valuation, from INR 120.00 to INR 80.00."
    And every finding of the review is verified

  # PORT-C2 — A company with no valuation at all
  Scenario: Does Cirrus Pay have a valuation?
    When Meera asks Jarvis to review the portfolio company "Cirrus Pay"
    Then the review has a "high" flag saying "No valuation is on record for this company"
    And the review has a "medium" flag saying "In Fund II the holding is worth INR 12,000,000.00 against a cost of INR 30,000,000.00"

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
    Then the review has a "medium" flag saying "1 held debt position but no interest or dividend has been received in the last 12 months"

  # PORT-C5 — Is KPI reporting overdue, and which KPIs are red?
  Scenario: Is KPI reporting overdue at Acme Robotics?
    Given "Demo Capital" reported KPIs 200 days ago for "Acme Robotics":
      | kpi      | type    | value | denomination | direction        | change | rag |
      | Revenue  | money   | 900   | lakhs        | higher_is_better | -30.0  | red |
      | Headcount | numeric | 55    |              | higher_is_better | 2.0    |     |
    When Meera asks Jarvis to review the portfolio company "Acme Robotics"
    Then the review has a "medium" flag saying "KPI reporting is overdue: the latest report is 200 days old."
    And the review has a "medium" flag saying "1 of 2 KPIs in the latest report are rated red: Revenue"
    And the review has a "medium" flag saying "Revenue moved the wrong way: down 30.0% on the previous period."
    And the review has a fact "Revenue (Quarter, latest report)" with the value "900 lakhs"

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
