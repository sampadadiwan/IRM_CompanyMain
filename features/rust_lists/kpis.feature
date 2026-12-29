# The KPIs list, on either app (see funds.feature for how to run it). It has no search box, no sort links and no columns button.
@core
Feature: KPIs list
  The figures in the reports of the firm's portfolio companies, with a filter and pages.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm has KPI reports of the companies "Acme Robotics"

  Scenario: The firm's KPIs, filtered
    Given the report of the company "Acme Robotics" has the KPIs "Revenue: 1200, Costs: 700, Headcount: 45"
    And another firm has a KPI report of the company "Someone Elses Company" with the KPI "Other Revenue"
    When I open the "/kpis" page
    Then the page should come from the app being tested
    And the "kpis" table headings should be "Entity, Name, Period, Value, % Change, Notes, Status"
    And the "kpis" list should have exactly the rows of "Note on Revenue, Note on Costs, Note on Headcount"
    And the row "Note on Costs" of the "kpis" list should have the buttons "Show, Delete"
    When I open the "/kpis?filter=true" page
    And I filter the list where "name" "cont" "Head"
    Then the "kpis" list should have exactly the rows of "Note on Headcount"
    And the page should come from the app being tested
    When I clear the list filter
    Then the "kpis" list should have exactly the rows of "Note on Revenue, Note on Costs, Note on Headcount"
    And the page should come from the app being tested

  # KPIs have no access rights of their own: everybody in the firm sees them all, and may delete them
  Scenario: An employee sees every KPI of the firm, a page at a time
    Given the report of the company "Acme Robotics" has the KPIs "K1: 1, K2: 2, K3: 3, K4: 4, K5: 5, K6: 6, K7: 7, K8: 8, K9: 9, K10: 10, K11: 11"
    And another firm has a KPI report of the company "Someone Elses Company" with the KPI "Other Revenue"
    And I am signed in as a plain employee of my firm
    When I open the "/kpis" page
    Then the page should come from the app being tested
    And the "kpis" list should have 10 rows
    And the row "Note on K2" of the "kpis" list should have the buttons "Show, Delete"
    When I open page 2 with the list's page links
    Then the "kpis" list should have 1 row
