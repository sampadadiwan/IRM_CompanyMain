@integrations
Feature: Xero — map a company's accounts to its KPIs
  Each Xero account feeds one of the company's KPIs, or is ignored; several accounts add up to one KPI.
  Worked examples: openspec/changes/xero-connector/business-rules.md § 2

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And today is Nov 20, 2026
    And my entity has portfolio companies "Rhea Tech, Orbit Labs"
    And "Rhea Tech" has KPIs "Revenue, COGS, Operating expenses, Cash"
    And "Rhea Tech" has a simulated Xero connection with the shared amounts
    And a Xero fetch ran

  # H5 — Happy path: suggestions by account type, then Confirm
  @integration_stubs @rack_test
  Scenario: H5 Suggest and confirm
    When I open the Mapping tab of the Xero connection
    And I click Suggest on the Mapping tab
    Then 6 accounts are suggested
    When I confirm the mapping suggestions
    Then I should see "6 accounts mapped"
    And the Xero accounts are mapped:
      | 200 | Revenue            |
      | 260 | Revenue            |
      | 310 | COGS               |
      | 477 | Operating expenses |
      | 493 | Operating expenses |
      | 090 | Cash               |

  # H6 — Happy path: accounts on the same KPI are added
  @integration_stubs @rack_test
  Scenario: H6 Sum of accounts
    Given the Xero accounts are mapped by suggestion
    When a Xero fetch runs
    Then "Rhea Tech" has "Revenue" for "Oct 2026" of 1240000 "unapproved"
    And "Rhea Tech" has "Operating expenses" for "Oct 2026" of 365000 "unapproved"

  # E5 — Edge case: an ignored account is left out
  @integration_stubs @rack_test
  Scenario: E5 Ignore
    Given the Xero accounts are mapped by suggestion
    When I set account "493" to "Ignore" on the Mapping tab
    And a Xero fetch runs
    Then "Rhea Tech" has "Operating expenses" for "Oct 2026" of 320000 "unapproved"
    And account "493" is "ignored"

  # E6 — Edge case: a new account arrives Not mapped and changes nothing
  @integration_stubs @rack_test
  Scenario: E6 New account
    Given the Xero accounts are mapped by suggestion
    And the accountant adds account "270" "Interest income" of type "OTHERINCOME" with 30000 a month
    When a Xero fetch runs
    Then account "270" is "unmapped" with a latest amount of 30000
    And "Rhea Tech" has "Revenue" for "Oct 2026" of 1240000 "unapproved"

  # E7 — Edge case: a company without KPIs gets the standard set
  @integration_stubs @rack_test
  Scenario: E7 Add standard KPIs
    Given "Orbit Labs" has a second simulated Xero connection
    When I click Add standard KPIs on the Mapping tab of "Orbit Labs"
    Then "Orbit Labs" now has KPIs "Revenue, COGS, Gross profit, Operating expenses, Net profit, Cash"
    And "Orbit Labs"'s "Gross profit" is computed as "Revenue - COGS"
