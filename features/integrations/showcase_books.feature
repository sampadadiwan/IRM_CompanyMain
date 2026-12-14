@integrations
Feature: Showcase scenarios for QuickBooks Online, Zoho Books and Tally
  Prepare adds a Showcase Portco per accounting system, with the standard KPIs and simulated books; each has a
  "Portco books → KPIs" scenario that runs CapHive's real provider, parser, mapping, pass and KPI import.
  Worked examples: openspec/changes/accounting-connectors/business-rules.md § 6

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared

  # SH1 — Happy path: Prepare adds a portco per accounting system
  @integration_stubs @rack_test
  Scenario: SH1 Prepared books
    Then Alpha's showcase has "Showcase Retail" with the standard KPIs and a simulated "QuickBooks" connection
    And Alpha's showcase has "Showcase SaaS" with the standard KPIs and a simulated "Zoho Books" connection
    And Alpha's showcase has "Showcase Traders" with the standard KPIs and a simulated "Tally" connection

  # SH2 — Happy path: each system's books become KPIs; a correction waits for approval
  @integration_stubs @rack_test
  Scenario Outline: SH2 Portco books → KPIs
    When I run all of the scenario "<scenario>"
    Then the run of "<scenario>" is "passed"

    Examples:
      | scenario                        |
      | portco_books_to_kpis_quickbooks |
      | portco_books_to_kpis_zoho_books |
      | portco_books_to_kpis_tally      |

  # SH3 — Edge case: a firm prepared before this change prepares again and gets the three portcos, keeping the rest
  @integration_stubs @rack_test
  Scenario: SH3 Prepared before the accounting connectors
    Given the showcase was prepared before the accounting connectors
    When I open the Scenarios tab
    Then I should see "Prepare again"
    When I prepare the showcase
    Then Alpha's showcase has its three accounting connections and kept its Xero connection
