@integrations
Feature: Simulated Xero — Xero's report formats
  Worked examples: openspec/changes/xero-connector/business-rules.md § 6

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has portfolio companies "Rhea Tech"
    # The date comes before the connection: connecting seeds the four months up to "today", and the
    # scenarios must see the same months whatever the real date (H11 broke in December 2026)
    And today is Nov 20, 2026
    And "Rhea Tech" has a simulated Xero connection

  # E20 — Edge case: the profit and loss report's shape (latest month first, rows carry account ids)
  @integration_stubs @rack_test
  Scenario: E20 Report shape
    When the Xero client reads the profit and loss for last month with 2 earlier periods
    Then the report has 3 month columns, latest first
    And the parser finds 5 accounts with amounts for each of the 3 months

  # H11 — Happy path: edit an amount in the console, Sync now, the KPI follows
  @integration_stubs @rack_test
  Scenario: H11 Edit an amount, Sync now
    Given "Rhea Tech" has KPIs "Revenue, COGS, Operating expenses, Cash"
    And the Xero amounts are the shared ones for the last three closed months
    And a Xero fetch ran
    And the Xero accounts are mapped by suggestion
    And a Xero fetch ran
    When I change "Oct 2026" Sales to 1240000 in the Xero console
    And I click Sync now on the Xero connection
    Then "Rhea Tech" has "Revenue" for "Oct 2026" of 1290000 "unapproved"

