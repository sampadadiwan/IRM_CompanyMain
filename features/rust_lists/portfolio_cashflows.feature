# The Portfolio Income list, on either app (see funds.feature for how to run it). It is sorted, searched and paged in the browser,
# and has no filter panel.
@core
Feature: Portfolio income list
  What the firm's holdings paid: dividends, interest.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm has funds "Growth Fund I, Income Fund"
    And my firm's fund "Growth Fund I" bought the companies "Acme Robotics, Beta Foods"
    And my firm's fund "Income Fund" bought the companies "Gamma Health"
    And the holdings received the income "Acme Robotics: 5000 Dividend, Beta Foods: 3000 Interest, Gamma Health: 7000 Coupon"

  Scenario: The firm's income, sorted and searched
    Given another firm's fund bought the company "Someone Elses Company"
    And the holdings received the income "Someone Elses Company: 9000 Royalty"
    When I open the "/portfolio_cashflows" page
    Then the page should come from the app being tested
    And the "portfolio_cashflows" table headings should be "Instrument, Payment Date, Amount, Tag, Notes"
    And the "portfolio_cashflows" list should have exactly the rows of "Paid by Acme Robotics, Paid by Beta Foods, Paid by Gamma Health"
    And the row "Paid by Acme Robotics" of the "portfolio_cashflows" list should have the buttons "Show, Edit"
    When I sort the "portfolio_cashflows" list by "Amount"
    Then the "portfolio_cashflows" list should show "Beta Foods, Acme Robotics, Gamma Health" in this order
    When I sort the "portfolio_cashflows" list by "Amount"
    Then the "portfolio_cashflows" list should show "Gamma Health, Acme Robotics, Beta Foods" in this order
    When I search the DataTables list for "interest"
    Then the "portfolio_cashflows" list should show only "Beta Foods"
    When I clear the DataTables search
    Then the "portfolio_cashflows" list should have exactly the rows of "Acme Robotics, Beta Foods, Gamma Health"

  Scenario: Change the columns
    Given my firm has no saved "PortfolioCashflow" columns
    When I open the "/portfolio_cashflows" page
    And I open the columns panel
    And I remove the column "tag"
    And I add the column "Fund Name"
    And I save the columns
    Then the "portfolio_cashflows" table headings should include "Fund Name"
    When I open the "/portfolio_cashflows" page
    Then the page should come from the app being tested
    And the "portfolio_cashflows" table headings should be "Instrument, Payment Date, Amount, Notes, Fund Name"
    And the "portfolio_cashflows" table should show "Income Fund"

  # Income has no access rights of its own, and the fund's are not asked: an employee who was given the fund still sees none of it
  Scenario: An employee sees no income, not even of a fund they were given
    Given I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/portfolio_cashflows" page
    Then the page should come from the app being tested
    And the "portfolio_cashflows" list should be empty
