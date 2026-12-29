# The Deal Investors list, on either app (see funds.feature for how to run it). It is sorted, searched and paged in the browser,
# and has no filter panel.
@core
Feature: Deal investors list
  The investors of the firm's deals.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm has the deals "Alpha Round, Bravo Round"
    And the deal "Alpha Round" has the investors "Asha Capital, Birch Ventures"
    And the deal "Bravo Round" has the investors "Cedar Partners"

  Scenario: The investors of the firm's deals, sorted and searched
    Given another firm has the deal "Someone Elses Round" with the investor "Someone Elses Investor"
    When I open the "/deal_investors" page
    Then the page should come from the app being tested
    And the "deal_investors" table headings should be "Deal, Start Date, Investor, Entity, Pre Money Valuation, Primary Amount, Secondary Investment, Company Advisor, Investor Advisor"
    And the "deal_investors" list should have exactly the rows of "Asha Capital, Birch Ventures, Cedar Partners"
    And the "deal_investors" list should link each name to its record
    And the row "Birch Ventures" of the "deal_investors" list should have the buttons "Show"
    When I sort the "deal_investors" list by "Investor"
    Then the "deal_investors" list should show "Asha Capital, Birch Ventures, Cedar Partners" in this order
    When I sort the "deal_investors" list by "Investor"
    Then the "deal_investors" list should show "Cedar Partners, Birch Ventures, Asha Capital" in this order
    When I search the DataTables list for "bravo"
    Then the "deal_investors" list should show only "Cedar Partners"
    When I clear the DataTables search
    Then the "deal_investors" list should have exactly the rows of "Asha Capital, Birch Ventures, Cedar Partners"

  Scenario: Change the columns
    Given my firm has no saved "DealInvestor" columns
    When I open the "/deal_investors" page
    And I open the columns panel
    And I remove the column "company_advisor"
    And I add the column "Tier"
    And I save the columns
    Then the "deal_investors" table headings should include "Tier"
    When I open the "/deal_investors" page
    Then the page should come from the app being tested
    And the "deal_investors" table headings should be "Deal, Start Date, Investor, Entity, Pre Money Valuation, Primary Amount, Secondary Investment, Investor Advisor, Tier"

  Scenario: An employee sees the investors of the deals they were given
    Given I am signed in as a plain employee of my firm
    And I was given access to the deal "Alpha Round" to look only
    When I open the "/deal_investors" page
    Then the page should come from the app being tested
    And the "deal_investors" list should have exactly the rows of "Asha Capital, Birch Ventures"
    And the row "Asha Capital" of the "deal_investors" list should have the buttons "Show"
