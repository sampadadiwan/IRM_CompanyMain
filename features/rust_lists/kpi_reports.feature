# The KPI Reports list, on either app (see funds.feature for how to run it).
@core
Feature: KPI reports list
  The reports of the firm's portfolio companies, with search, sort links, a filter, columns and pages.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm has KPI reports of the companies "Acme Robotics, Beta Foods, Gamma Health"

  Scenario: The firm's reports, sorted, filtered and searched
    Given another firm has a KPI report of the company "Someone Elses Company" with the KPI "Other Revenue"
    And the search index holds the "KpiReport" records
    When I open the "/kpi_reports" page
    Then the page should come from the app being tested
    And the "kpi_reports" table headings should be "As Of, Period, Notes, User, For"
    And the "kpi_reports" list should have exactly the rows of "Report of Acme Robotics, Report of Beta Foods, Report of Gamma Health"
    And the row "Report of Beta Foods" of the "kpi_reports" list should have the buttons "Show, Edit"
    When I sort the "kpi_reports" list with its "As Of" link
    Then the "kpi_reports" list should show "Report of Acme Robotics, Report of Beta Foods, Report of Gamma Health" in this order
    When I sort the "kpi_reports" list with its "As Of" link
    Then the "kpi_reports" list should show "Report of Gamma Health, Report of Beta Foods, Report of Acme Robotics" in this order
    When I open the "/kpi_reports?filter=true" page
    And I filter the list where "portfolio_company_investor_name" "cont" "Beta"
    Then the "kpi_reports" list should have exactly the rows of "Report of Beta Foods"
    And the page should come from the app being tested
    When I clear the list filter
    Then the "kpi_reports" list should have exactly the rows of "Report of Acme Robotics, Report of Beta Foods, Report of Gamma Health"
    And the page should come from the app being tested
    When I search the table for "Gamma"
    Then the "kpi_reports" list should have exactly the rows of "Report of Gamma Health"

  Scenario: Change the columns
    Given my firm has no saved "KpiReport" columns
    When I open the "/kpi_reports" page
    And I open the columns panel
    And I remove the column "notes"
    And I add the column "Tags"
    And I save the columns
    Then the "kpi_reports" table headings should include "Tags"
    When I open the "/kpi_reports" page
    Then the page should come from the app being tested
    And the "kpi_reports" table headings should be "As Of, Period, User, For, Tags"
    And the "kpi_reports" table should show "Actual"

  # Reports have no access rights of their own: everybody in the firm sees them all, and may edit them
  Scenario: An employee sees every report of the firm, a page at a time
    Given another firm has a KPI report of the company "Someone Elses Company" with the KPI "Other Revenue"
    And the company "Acme Robotics" has 9 more KPI reports
    And I am signed in as a plain employee of my firm
    When I open the "/kpi_reports" page
    Then the page should come from the app being tested
    And the "kpi_reports" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "kpi_reports" list should have 2 rows
    When I open the "/kpi_reports?per_page=20" page
    Then the page should come from the app being tested
    And the "kpi_reports" list should have 12 rows
    And the "kpi_reports" list should show "Report of Beta Foods, Report of Gamma Health" and not "Someone Elses Company"
    And the row "Report of Gamma Health" of the "kpi_reports" list should have the buttons "Show, Edit"
