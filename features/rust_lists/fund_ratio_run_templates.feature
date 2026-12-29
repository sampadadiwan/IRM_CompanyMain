# The Ratio Run Templates list, on either app (see funds.feature for how to run it). It is sorted and searched in the browser, and has
# no filter panel and no columns button. Running a template from its menu: features/funds/ledger/fund_ratio_run_template.feature.
@core
Feature: Fund ratio run templates list
  The saved settings for working out fund ratios, in the order they run.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm has the ratio run templates "Quarterly ratios, Annual ratios, Sector ratios"
    And another firm has the ratio run template "Someone Elses ratios", already run

  Scenario: The firm's templates, sorted and searched
    When I open the "/fund_ratio_run_templates" page
    Then the page should come from the app being tested
    And the page's only table should have the headings "Position, Name, Tags, Type, Anchor Fund"
    And the page's only table should list exactly "Quarterly ratios, Annual ratios, Sector ratios" in this order
    When I sort the page's only table by "Name"
    Then the page's only table should list exactly "Annual ratios, Quarterly ratios, Sector ratios" in this order
    When I sort the page's only table by "Name"
    Then the page's only table should list exactly "Sector ratios, Quarterly ratios, Annual ratios" in this order
    When I search the DataTables list for "annual"
    Then the page's only table should list exactly "Annual ratios" in this order
    When I clear the DataTables search
    Then the page's only table should have 3 rows

  # Every employee sees the firm's templates and may run them: no access right is asked
  Scenario: An employee sees every template of the firm
    Given I am signed in as a plain employee of my firm
    When I open the "/fund_ratio_run_templates" page
    Then the page should come from the app being tested
    And the page's only table should have 3 rows
    And I should see the "New Template" button above the list
