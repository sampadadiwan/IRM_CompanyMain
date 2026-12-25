# The list of purchases and sales of the funds, on either app (see funds.feature for how to run it).
@core
Feature: Portfolio investments list
  Every purchase and sale of the firm's funds, with search, sort links, filters, columns and pages.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm has funds "Growth Fund I, Income Fund"
    And my firm's fund "Growth Fund I" bought the companies "Acme Robotics, Beta Foods"
    And my firm's fund "Income Fund" bought the companies "Gamma Health"

  Scenario: The firm's purchases, sorted, searched and filtered
    Given another firm's fund bought the company "Someone Elses Company"
    And the search index holds the "PortfolioInvestment" records
    When I open the "/portfolio_investments" page
    Then the page should come from the app being tested
    And the "portfolio_investments" table headings should be "Portfolio Company, Instrument, Investment Date, Amount, Quantity, Cost Per Share, FMV, Unrealized Gain, Realized Gain, FIFO Cost, Notes"
    And the "portfolio_investments" list should have the rows "Acme Robotics, Beta Foods, Gamma Health" in any order
    And the "portfolio_investments" list should link each name to its record
    And the row "Beta Foods" of the "portfolio_investments" list should have the buttons "Show"
    When I sort the "portfolio_investments" list with its "Portfolio Company" link
    Then the "portfolio_investments" list should have the rows "Acme Robotics, Beta Foods, Gamma Health" in this order
    When I sort the "portfolio_investments" list with its "Portfolio Company" link
    Then the "portfolio_investments" list should have the rows "Gamma Health, Beta Foods, Acme Robotics" in this order
    When I open the "/portfolio_investments?filter=true" page
    And I filter the list of all funds where "portfolio_company_name" "cont" "Beta"
    Then the "portfolio_investments" list should have the rows "Beta Foods" in any order
    And the page should come from the app being tested
    When I clear the list filter
    Then the "portfolio_investments" list should have the rows "Acme Robotics, Beta Foods, Gamma Health" in any order
    And the page should come from the app being tested
    When I search the table for "Gamma"
    Then the "portfolio_investments" list should have the rows "Gamma Health" in any order

  Scenario: Change the columns
    Given my firm has no saved "PortfolioInvestment" columns
    When I open the "/portfolio_investments" page
    And I open the columns panel
    And I remove the column "notes"
    And I add the column "Sector"
    And I save the columns
    Then the "portfolio_investments" table headings should include "Sector"
    When I open the "/portfolio_investments" page
    Then the page should come from the app being tested
    And the "portfolio_investments" table headings should be "Portfolio Company, Instrument, Investment Date, Amount, Quantity, Cost Per Share, FMV, Unrealized Gain, Realized Gain, FIFO Cost, Sector"
    And the "portfolio_investments" table should show "Tech"

  Scenario: An employee sees the purchases of the funds they were given, a page at a time
    Given my firm's fund "Income Fund" bought the companies "C1, C2, C3, C4, C5, C6, C7, C8, C9, C10"
    And I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/portfolio_investments" page
    Then the page should come from the app being tested
    And the "portfolio_investments" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "portfolio_investments" list should have 1 row
    When I open the "/portfolio_investments?per_page=20" page
    Then the page should come from the app being tested
    And the "portfolio_investments" list should have the rows "Gamma Health, C1, C2, C3, C4, C5, C6, C7, C8, C9, C10" in any order
    And the row "Gamma Health" of the "portfolio_investments" list should have the buttons "Show"
