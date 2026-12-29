# The Investment Instruments list, on either app (see funds.feature for how to run it). It is sorted, searched and paged in the browser,
# and has no filter panel.
@core
Feature: Investment instruments list
  The instruments of the firm's portfolio companies.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm has the instruments "Alpha Equity, Bravo Bond" of the company "Acme Robotics"
    And my firm has the instruments "Charlie Note" of the company "Beta Foods"

  Scenario: The firm's instruments, sorted and searched
    Given another firm has the instrument "Someone Elses Share"
    When I open the "/investment_instruments" page
    Then the page should come from the app being tested
    And the "investment_instruments" table headings should be "Portfolio Company, Name, Currency"
    And the "investment_instruments" list should have exactly the rows of "Alpha Equity, Bravo Bond, Charlie Note"
    And the "investment_instruments" list should link each name to its record
    And the row "Bravo Bond" of the "investment_instruments" list should have the buttons "Show"
    When I sort the "investment_instruments" list by "Name"
    Then the "investment_instruments" list should show "Alpha Equity, Bravo Bond, Charlie Note" in this order
    When I sort the "investment_instruments" list by "Name"
    Then the "investment_instruments" list should show "Charlie Note, Bravo Bond, Alpha Equity" in this order
    When I search the DataTables list for "bravo"
    Then the "investment_instruments" list should show only "Bravo Bond"
    When I clear the DataTables search
    Then the "investment_instruments" list should have exactly the rows of "Alpha Equity, Bravo Bond, Charlie Note"

  Scenario: Change the columns
    Given my firm has no saved "InvestmentInstrument" columns
    When I open the "/investment_instruments" page
    And I open the columns panel
    And I remove the column "currency"
    And I add the column "Sector"
    And I save the columns
    Then the "investment_instruments" table headings should include "Sector"
    When I open the "/investment_instruments" page
    Then the page should come from the app being tested
    And the "investment_instruments" table headings should be "Portfolio Company, Name, Sector"
    And the "investment_instruments" table should show "Tech"

  # Instruments have no access rights of their own: everybody in the firm sees them all
  Scenario: An employee sees every instrument of the firm
    Given another firm has the instrument "Someone Elses Share"
    And I am signed in as a plain employee of my firm
    When I open the "/investment_instruments" page
    Then the page should come from the app being tested
    And the "investment_instruments" list should have exactly the rows of "Alpha Equity, Bravo Bond, Charlie Note"
    And the row "Alpha Equity" of the "investment_instruments" list should have the buttons "Show"
