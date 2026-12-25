# The KPI Mappings list, on either app (see funds.feature for how to run it). It is sorted, searched and paged in the browser,
# and has no filter panel.
@core
Feature: Investor KPI mappings list
  The firm's own name for each figure its portfolio companies report.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the company "Acme Robotics" has the KPI mappings "Sales as Revenue, Staff as Headcount"
    And the company "Beta Foods" has the KPI mappings "Turnover as Gross Revenue"

  Scenario: The firm's mappings, sorted and searched
    Given another firm has a KPI report of the company "Someone Elses Company" with the KPI "Other Figure"
    When I open the "/investor_kpi_mappings" page
    Then the page should come from the app being tested
    And the "investor_kpi_mappings" table headings should be "Position, Investor, Reported Kpi Name, Standard Kpi Name, Category, Auto Fill, Common Size, Show In Report, Lower Threshhold, Upper Threshold, RAG Rule"
    And the "investor_kpi_mappings" list should have exactly the rows of "Sales, Staff, Turnover"
    And the row "Staff" of the "investor_kpi_mappings" list should have the buttons "Show, Edit"
    When I sort the "investor_kpi_mappings" list by "Reported Kpi Name"
    Then the "investor_kpi_mappings" list should show "Sales, Staff, Turnover" in this order
    When I sort the "investor_kpi_mappings" list by "Reported Kpi Name"
    Then the "investor_kpi_mappings" list should show "Turnover, Staff, Sales" in this order
    When I search the DataTables list for "beta"
    Then the "investor_kpi_mappings" list should show only "Turnover"
    When I clear the DataTables search
    Then the "investor_kpi_mappings" list should have exactly the rows of "Sales, Staff, Turnover"

  Scenario: Change the columns
    Given my firm has no saved "InvestorKpiMapping" columns
    When I open the "/investor_kpi_mappings" page
    And I open the columns panel
    And I remove the column "lower_threshold"
    And I remove the column "upper_threshold"
    And I save the columns
    Then the columns panel should close
    When I open the "/investor_kpi_mappings" page
    Then the page should come from the app being tested
    And the "investor_kpi_mappings" table headings should be "Position, Investor, Reported Kpi Name, Standard Kpi Name, Category, Auto Fill, Common Size, Show In Report, RAG Rule"

  # Everybody in the firm sees the mappings; editing one needs more
  Scenario: An employee sees every mapping of the firm and may not edit them
    Given I am signed in as a plain employee of my firm
    When I open the "/investor_kpi_mappings" page
    Then the page should come from the app being tested
    And the "investor_kpi_mappings" list should have exactly the rows of "Sales, Staff, Turnover"
    And the row "Sales" of the "investor_kpi_mappings" list should have the buttons "Show"
