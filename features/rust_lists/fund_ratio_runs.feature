# The Ratio Runs list, on either app (see funds.feature for how to run it). It has no search box, no sort links and no columns button.
@core
Feature: Fund ratio runs list
  The dates the firm's fund ratios were worked out, and for what, the latest first.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm has the ratio run templates "Quarterly ratios, Sector ratios"
    And the ratio run templates "Quarterly ratios, Sector ratios" were run

  Scenario: The firm's runs, filtered
    Given another firm has the ratio run template "Someone Elses ratios", already run
    When I open the "/fund_ratio_runs" page
    Then the page should come from the app being tested
    And the page's only table should have the headings "End Date, Scope, Sectors, Tags, Run By, Created At"
    And the page's only table should list exactly "Sector ratios, Quarterly ratios" in this order
    When I open the "/fund_ratio_runs?filter=true" page
    And I filter the list where "portfolio_companies_tags" "cont" "Nothing"
    Then the page's only table should list exactly "No ratio runs found." in this order
    And the page should come from the app being tested
    When I clear the list filter
    Then the page's only table should list exactly "Sector ratios, Quarterly ratios" in this order
    And the page should come from the app being tested

  # Every employee sees the firm's runs: no access right is asked
  Scenario: An employee sees every run of the firm, a page at a time
    Given another firm has the ratio run template "Someone Elses ratios", already run
    And my firm has 24 more ratio runs
    And I am signed in as a plain employee of my firm
    When I open the "/fund_ratio_runs" page
    Then the page should come from the app being tested
    And the page's only table should have 25 rows
    When I open page 2 with the list's page links
    Then the page's only table should list exactly "Extra1" in this order
