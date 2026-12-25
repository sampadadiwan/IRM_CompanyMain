# The Investments list (who invested in the portfolio companies), on either app (see funds.feature for how to run it).
@core
Feature: Investments list
  The investments in the firm's portfolio companies, with sort links, a filter, columns and pages.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the company "Acme Robotics" has investments by "Asha Capital, Birch Ventures, Cedar Partners"

  Scenario: The firm's investments, sorted and filtered
    Given another firm has an investment by "Someone Elses Investor"
    When I open the "/investments" page
    Then the page should come from the app being tested
    And the "investments" table headings should be "Portfolio Company, Category, Investor Name, Investment Type, Funding Round, Quantity, Price, Amount, Investment Date"
    And the "investments" list should have exactly the rows of "Asha Capital, Birch Ventures, Cedar Partners"
    And the "investments" list should link each name to its record
    And the row "Birch Ventures" of the "investments" list should have the buttons "Show, Edit"
    When I sort the "investments" list with its "Investor Name" link
    Then the "investments" list should show "Asha Capital, Birch Ventures, Cedar Partners" in this order
    When I sort the "investments" list with its "Investor Name" link
    Then the "investments" list should show "Cedar Partners, Birch Ventures, Asha Capital" in this order
    When I open the "/investments?filter=true" page
    And I filter the list where "investor_name" "cont" "Birch"
    Then the "investments" list should have exactly the rows of "Birch Ventures"
    And the page should come from the app being tested
    When I clear the list filter
    Then the "investments" list should have exactly the rows of "Asha Capital, Birch Ventures, Cedar Partners"
    And the page should come from the app being tested

  Scenario: Change the columns
    Given my firm has no saved "Investment" columns
    When I open the "/investments" page
    And I open the columns panel
    And I remove the column "category"
    And I add the column "Currency"
    And I save the columns
    Then the "investments" table headings should include "Currency"
    When I open the "/investments" page
    Then the page should come from the app being tested
    And the "investments" table headings should be "Portfolio Company, Investor Name, Investment Type, Funding Round, Quantity, Price, Amount, Investment Date, Currency"

  # The list has no access rights of its own: everybody in the firm sees every investment, and may edit it
  Scenario: An employee sees every investment of the firm, a page at a time
    Given another firm has an investment by "Someone Elses Investor"
    And the company "Acme Robotics" has 9 more investments
    And I am signed in as a plain employee of my firm
    When I open the "/investments" page
    Then the page should come from the app being tested
    And the "investments" list should have 10 rows
    And the row "Birch Ventures" of the "investments" list should have the buttons "Show, Edit"
    When I open page 2 with the list's page links
    Then the "investments" list should have 2 rows
    And the "investments" list should show "Extra Investor" and not "Someone Elses Investor"
