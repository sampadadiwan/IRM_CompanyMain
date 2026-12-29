# The holdings list, on either app (see funds.feature for how to run it).
# Not repeated here: changing the columns, which features/funds/portfolio/portfolio_income_column.feature checks on this list.
@core
Feature: Holdings list
  One row for each instrument a fund holds, all funds together or one fund at a time.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm has funds "Growth Fund I, Income Fund"
    And my firm's fund "Growth Fund I" bought the companies "Acme Robotics, Beta Foods"
    And my firm's fund "Income Fund" bought the companies "Gamma Health"

  Scenario: The firm's holdings, sorted, filtered and searched
    Given another firm's fund bought the company "Someone Elses Company"
    And the search index holds the "AggregatePortfolioInvestment" records
    When I open the "/aggregate_portfolio_investments" page
    Then the page should come from the app being tested
    And the "aggregate_portfolio_investments" table headings should be "Fund Name, Portfolio Company, Instrument, Current Quantity, Net Bought Amount, Sold Amount, Fmv, Unrealized Gain, Realized Gain, Avg Cost / Share"
    And the "aggregate_portfolio_investments" list should have exactly the rows of "Acme Robotics, Beta Foods, Gamma Health"
    And the Actions menu of the row "Beta Foods" in the "aggregate_portfolio_investments" list should offer "Show, Add Valuation, New Investment"
    When I sort the "aggregate_portfolio_investments" list with its "Portfolio Company" link
    Then the "aggregate_portfolio_investments" list should show "Acme Robotics, Beta Foods, Gamma Health" in this order
    When I sort the "aggregate_portfolio_investments" list with its "Portfolio Company" link
    Then the "aggregate_portfolio_investments" list should show "Gamma Health, Beta Foods, Acme Robotics" in this order
    When I open the "/aggregate_portfolio_investments?filter=true" page
    And I filter the list of all funds where "portfolio_company_name" "cont" "Beta"
    Then the "aggregate_portfolio_investments" list should have exactly the rows of "Beta Foods"
    And the page should come from the app being tested
    When I clear the list filter
    Then the "aggregate_portfolio_investments" list should have exactly the rows of "Acme Robotics, Beta Foods, Gamma Health"
    And the page should come from the app being tested
    When I search the table for "Gamma"
    Then the "aggregate_portfolio_investments" list should have exactly the rows of "Gamma Health"

  Scenario: An employee sees the holdings of the funds they were given, a page at a time
    Given my firm's fund "Income Fund" bought the companies "C1, C2, C3, C4, C5, C6, C7, C8, C9, C10"
    And I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/aggregate_portfolio_investments" page
    Then the page should come from the app being tested
    And the "aggregate_portfolio_investments" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "aggregate_portfolio_investments" list should have 1 row
    When I open the "/aggregate_portfolio_investments?per_page=20" page
    Then the page should come from the app being tested
    And the "aggregate_portfolio_investments" list should have 11 rows
    And the "aggregate_portfolio_investments" list should show "Gamma Health" and not "Acme Robotics, Beta Foods"
    And the Actions menu of the row "Gamma Health" in the "aggregate_portfolio_investments" list should offer "Show"
