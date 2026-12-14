@integrations
Feature: Copy an account mapping from another connection
  Twenty companies on the same chart of accounts need the same mapping once, not twenty times.
  Worked examples: openspec/changes/integration-portfolio-scale/business-rules.md § 1

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And today is Nov 20, 2026
    And my entity has portfolio companies "Rhea Tech, Orbit Labs"
    And "Rhea Tech" has KPIs "Revenue, COGS, Operating expenses, Cash"
    And "Rhea Tech" has a simulated Xero connection with the shared amounts
    And a Xero fetch ran
    And the Xero accounts are mapped by suggestion
    And account "493" of "Rhea Tech" is ignored
    And "Orbit Labs" has KPIs "Revenue, COGS, Operating expenses"
    And "Orbit Labs" has a second simulated Xero connection

  # H1 — Happy path: accounts paired by code, KPIs by name; a KPI the company lacks is reported
  @integration_stubs @rack_test
  Scenario: H1 Copy from a sibling connection
    When I copy the mapping of "Rhea Tech" on the Mapping tab
    Then I should see "5 accounts copied from Xero · Rhea Tech (simulated)"
    And I should see "Not copied (no matching KPI here): 090 Business bank account"
    And the Xero accounts are mapped:
      | 200 | Revenue            |
      | 260 | Revenue            |
      | 310 | COGS               |
      | 477 | Operating expenses |
    And account "493" is "ignored"
    And account "090" is "unmapped"
    And the mapped KPIs are "Orbit Labs"'s own

  # E1 — Edge case: what was already chosen here is kept
  @integration_stubs @rack_test
  Scenario: E1 Rows already set are left alone
    Given account "200" is set to Ignore
    When I copy the mapping of "Rhea Tech" on the Mapping tab
    Then I should see "4 accounts copied"
    And account "200" is "ignored"

  # E2 — Edge case: nothing to copy (a company with no matching accounts left)
  @integration_stubs @rack_test
  Scenario: E2 Copying twice copies nothing the second time
    When I copy the mapping of "Rhea Tech" on the Mapping tab
    And I copy the mapping of "Rhea Tech" on the Mapping tab
    Then I should see "Not copied (no matching KPI here): 090 Business bank account"
    And I should see "0 accounts copied"

  # E3 — Edge case: only connections of the same system with a mapping are offered
  @integration_stubs @rack_test
  Scenario: E3 Which connections are offered
    When I open the Mapping tab of the Xero connection
    Then the copy list offers only "Xero · Rhea Tech (simulated)"
