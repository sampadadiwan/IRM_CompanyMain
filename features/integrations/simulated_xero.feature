Feature: Simulated Xero — Xero's report formats
  Worked examples: openspec/changes/xero-connector/business-rules.md § 6

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has portfolio companies "Rhea Tech"
    And "Rhea Tech" has a simulated Xero connection

  # E20 — Edge case: the profit and loss report's shape (latest month first, rows carry account ids)
  @integrations @rack_test
  Scenario: E20 Report shape
    When the Xero client reads the profit and loss for last month with 2 earlier periods
    Then the report has 3 month columns, latest first
    And the parser finds 5 accounts with amounts for each of the 3 months
