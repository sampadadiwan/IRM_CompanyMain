# Worked examples H1–H3, E1–E6, X1 — openspec/changes/portfolio-income-grid-column/design.md#worked-examples
@funds
Feature: Portfolio Income column on the holdings table
  A company admin can add Portfolio Income, the total of a holding's Actual cashflows, as a column of the fund's
  holdings table and sort by it. The default columns and the transactions grid are unchanged.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And there is a fund "name=Growth Fund I;currency=INR" for the entity
    And the fund has holdings "Acme Robotics/Equity, Beta Foods/CCPS, Gamma Health/Equity"
    And the holding "Acme Robotics" has Actual cashflows "1250000|250000"
    And the holding "Acme Robotics" has a "Projected" cashflow of "500000"
    And the holding "Beta Foods" has Actual cashflows "420000"

  # H1 — Happy path: the admin adds Portfolio Income from the columns panel; cells sum Actual cashflows only
  Scenario: Add Portfolio Income from the columns panel
    Given my firm has no saved "AggregatePortfolioInvestment" columns
    When I open the holdings table of the fund
    And I open the columns panel
    Then "Portfolio Income" should be offered under "Aggregate portfolio investment"
    When I add the column "Portfolio Income"
    And I save the columns
    Then the "aggregate_portfolio_investments" table headings should include "Portfolio Income"
    And the holding "Acme Robotics" should show "₹15,00,000.00" under "Portfolio Income"
    And the holding "Beta Foods" should show "₹4,20,000.00" under "Portfolio Income"
    And the "Portfolio Income" heading should explain "Cash received from this holding (dividends, interest…): Actual cashflows only"

  # H2 — Happy path: sorting by Portfolio Income descending puts the highest earner first
  Scenario: Sort by Portfolio Income, highest first
    Given my firm's "AggregatePortfolioInvestment" columns are "portfolio_company_name, fmv, portfolio_income"
    When I sort the holdings table by "portfolio_income" "desc"
    Then the holdings table rows should be in the order "Acme Robotics, Beta Foods, Gamma Health"

  # H3 — Happy path: Configure Grids for the holding record type offers Portfolio Income
  Scenario: Offered in Configure Grids
    Given my firm has a "AggregatePortfolioInvestment" form type
    When I open Configure Grids for my firm's "AggregatePortfolioInvestment" form type
    Then "Portfolio Income" should be offered under "Aggregate portfolio investment"

  # E1 — Edge case: a holding with no Actual cashflows shows zero
  Scenario: No Actual cashflows shows zero
    Given my firm's "AggregatePortfolioInvestment" columns are "portfolio_company_name, fmv, portfolio_income"
    When I open the holdings table of the fund
    Then the holding "Gamma Health" should show "₹0.00" under "Portfolio Income"

  # E2 — Edge case: sorting ascending puts the holding with no income first
  Scenario: Sort by Portfolio Income, lowest first
    Given my firm's "AggregatePortfolioInvestment" columns are "portfolio_company_name, fmv, portfolio_income"
    When I sort the holdings table by "portfolio_income" "asc"
    Then the holdings table rows should be in the order "Gamma Health, Beta Foods, Acme Robotics"

  # E3 — Edge case: a firm with no saved columns sees today's default columns, without Portfolio Income
  Scenario: Default columns unchanged
    Given my firm has no saved "AggregatePortfolioInvestment" columns
    When I open the holdings table of the fund
    Then the "aggregate_portfolio_investments" table headings should be "Portfolio Company, Instrument, Current Quantity, Net Bought Amount, Sold Amount, Fmv, Unrealized Gain, Realized Gain, Avg Cost / Share"

  # E4 — Edge case: once listed, Portfolio Income is not offered again
  Scenario: Not offered twice
    Given my firm's "AggregatePortfolioInvestment" columns are "portfolio_company_name, fmv, portfolio_income"
    When I open the holdings table of the fund
    And I open the columns panel
    Then "Portfolio Income" should not be offered under "Aggregate portfolio investment"

  # E5 — Edge case: the per-transaction grid does not offer the holding's Portfolio Income
  Scenario: Not offered on the transactions grid
    Given my firm has a "PortfolioInvestment" form type
    When I open Configure Grids for my firm's "PortfolioInvestment" form type
    Then "Fmv" should be offered under "Aggregate portfolio investment"
    And "Portfolio Income" should not be offered under "Aggregate portfolio investment"

  # E6 — Edge case: a plain employee sees the column the firm saved
  Scenario: Employee sees the saved column
    Given my firm's "AggregatePortfolioInvestment" columns are "portfolio_company_name, fmv, portfolio_income"
    And I am signed in as a plain employee of my firm
    And I am "given" employee access to the fund
    When I open the holdings table of the fund
    Then the holding "Acme Robotics" should show "₹15,00,000.00" under "Portfolio Income"

  # X1 — Error case: saving the holding's Portfolio Income as a transactions-grid column directly is refused
  @rack_test
  Scenario: Direct save on the transactions grid refused
    When I save the "PortfolioInvestment" columns "aggregate_portfolio_investment.portfolio_income" directly
    Then the columns save should be refused with "aggregate_portfolio_investment.portfolio_income cannot be added"
