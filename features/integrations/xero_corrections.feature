@integrations
Feature: Xero — corrections after approval
  Xero's new value for an approved figure waits as an unapproved KPI; approving it is the existing KPI
  approval. Worked examples: openspec/changes/xero-connector/business-rules.md § 4

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And today is Nov 20, 2026
    And my entity has portfolio companies "Rhea Tech"
    And "Rhea Tech" has KPIs "Revenue, COGS, Operating expenses, Cash"
    And "Rhea Tech" has a simulated Xero connection with the shared amounts
    And a Xero fetch ran
    And the Xero accounts are mapped by suggestion
    And a Xero fetch ran
    And the "Oct 2026" KPIs of "Rhea Tech" are approved
    And the accountant changes "Oct 2026" Sales to 1240000
    And a Xero fetch ran

  # H9 — Happy path: approving the waiting value replaces the approved one
  @integration_stubs @rack_test
  Scenario: H9 Correction approved
    When the waiting "Revenue" for "Oct 2026" of "Rhea Tech" is approved
    Then "Rhea Tech" has "Revenue" for "Oct 2026" of 1290000 "approved"
    And "Rhea Tech" has 0 unapproved "Revenue" for "Oct 2026"

  # H10 — Happy path: left unapproved, nothing changes and nothing is sent again
  @integration_stubs @rack_test
  Scenario: H10 Correction left
    When a Xero fetch runs
    Then "Rhea Tech" has "Revenue" for "Oct 2026" of 1240000 "approved"
    And "Rhea Tech" has "Revenue" for "Oct 2026" of 1290000 "unapproved"
    And there are 2 Xero KPI imports

  # E18 — Edge case: a newer Xero value updates the waiting one (never a second copy)
  @integration_stubs @rack_test
  Scenario: E18 A newer value updates the waiting one
    Given the accountant changes "Oct 2026" Sales to 1300000
    When a Xero fetch runs
    Then "Rhea Tech" has "Revenue" for "Oct 2026" of 1350000 "unapproved"
    And "Rhea Tech" has 1 unapproved "Revenue" for "Oct 2026"
    And "Rhea Tech" has "Revenue" for "Oct 2026" of 1240000 "approved"

  # X11 — Error case: nobody to run the import as
  @integration_stubs @rack_test
  Scenario: X11 No one to run the import as
    Given the admin who connected Xero no longer exists
    And the accountant changes "Oct 2026" Sales to 1300000
    When a Xero fetch runs
    Then the connection has 4 pass "Skipped" with detail "Reconnect Xero: no one to run the import as"
    And there are 2 Xero KPI imports
