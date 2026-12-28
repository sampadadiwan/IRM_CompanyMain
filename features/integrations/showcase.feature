@integrations
Feature: Integration showcase — prepare a firm and run scenarios
  The Scenarios tab of the Simulators page: prepare demo data in a firm, then step through or run
  scripted scenarios that show CapHive and the simulated vendor side by side. Each scenario is also
  this test. Worked examples: openspec/changes/integration-showcase/design.md#worked-examples

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the entity has "enable_funds" switched on

  # H1 — Happy path: Prepare creates the showcase through CapHive's services
  @integration_stubs @rack_test
  Scenario: H1 Prepare
    When I prepare the showcase
    Then I see the scenarios message "Preparing the showcase"
    And Alpha's showcase is ready with "Showcase Fund I", 20 LPs with commitments and a simulated Slack connection
    And the simulated Slack workspace has a user for every active user of Alpha
    And Alpha's showcase has "Showcase Portco" with the standard KPIs and a simulated Xero connection

  # H2 — Happy path: the catalogue before preparing
  @integration_stubs @rack_test
  Scenario: H2 Catalogue
    When I open the Scenarios tab
    Then the scenario "slack_test_message" says it needs "Showcase prepared"
    And the scenario "portco_books_to_kpis" says it needs "Showcase prepared"

  # H3 — Happy path: step through, both columns fill
  @integration_stubs @rack_test
  Scenario: H3 Step through
    Given the showcase is prepared
    When I step the scenario "slack_test_message"
    Then step 1 of "slack_test_message" passed with "Sent from Slack · #simulated (simulated)" in the CapHive column
    When I step the scenario "slack_test_message"
    Then step 2 of "slack_test_message" passed with the Slack welcome for "Alpha Capital", saying to switch on saving for "Slack · #simulated (simulated)", in the vendor column
    And the run of "slack_test_message" is "passed"

  # H4 — Happy path: every available scenario runs all its steps and passes
  @integration_stubs @rack_test
  Scenario: H4 Run all available scenarios
    Given the showcase is prepared
    When I run all of every available scenario
    Then every available scenario has passed

  # H5 — Happy path: access removed, one alert, reconnect, messages flow again
  @integration_stubs @rack_test
  Scenario: H5 Access removed → reconnect
    Given there is another company admin "Kiran" in my entity
    And the showcase is prepared
    When I run all of the scenario "access_removed_reconnect"
    Then the run of "access_removed_reconnect" is "passed"
    And the showcase's Slack connection is "connected" with no fault

  # E1 — Edge case: preparing again creates nothing
  @integration_stubs @rack_test
  Scenario: E1 Prepare again
    Given the showcase is prepared
    When I prepare the showcase
    Then I see the scenarios message "Showcase already prepared (Showcase Fund I)"
    And Alpha has 1 fund named "Showcase Fund I"

  # E4 — Edge case: a firm prepared before M3 prepares again and gets Showcase Portco and its Xero
  @integration_stubs @rack_test
  Scenario: E4 Prepared before Xero
    Given the showcase is prepared
    And the showcase was prepared before Xero
    When I open the Scenarios tab
    Then I should see "Prepare again"
    When I prepare the showcase
    Then Alpha's showcase has "Showcase Portco" with the standard KPIs and a simulated Xero connection
    And Alpha has 1 fund named "Showcase Fund I"

  # E2 — Edge case: Reset run starts the scenario again
  @integration_stubs @rack_test
  Scenario: E2 Reset run
    Given the showcase is prepared
    When I run all of the scenario "slack_test_message"
    And I reset the run of "slack_test_message"
    And I step the scenario "slack_test_message"
    Then the run of "slack_test_message" is at step 1 of 2

  # E3 — Edge case: scenarios never touch the firm's real data
  @integration_stubs @rack_test
  Scenario: E3 Real data untouched
    Given there is a fund "name=Alpha Growth Fund I" for the entity
    And the showcase is prepared
    When I run all of every available scenario
    Then the fund "Alpha Growth Fund I" has no capital calls and Alpha's other investors have no notes

  # X1 — Error case: a step whose outcome doesn't happen fails with expected / got and stops the run
  @integration_stubs @rack_test
  Scenario: X1 A step fails
    Given the showcase is prepared
    When I step the scenario "slack_test_message"
    And the message is deleted from the simulated channel before it is checked
    And I step the scenario "slack_test_message"
    Then the run of "slack_test_message" is "failed" at step 2 with "no new message"
    And the run of "slack_test_message" has 2 step results

  # H15 — Happy path (salesforce-connector): LP pays → CRM updated
  @integration_stubs @rack_test
  Scenario: H15 LP pays → CRM updated
    Given the showcase is prepared
    When I run all of the scenario "lp_pays_to_crm"
    Then the run of "lp_pays_to_crm" is "passed"

  # H16 — Happy path (salesforce-connector): Opportunity won → draft LP
  @integration_stubs @rack_test
  Scenario: H16 Opportunity won → draft LP
    Given the showcase is prepared
    When I run all of the scenario "won_opportunity_to_draft_lp"
    Then the run of "won_opportunity_to_draft_lp" is "passed"

  # H12 — Happy path (xero-connector): Portco books → KPIs, a correction waits, then is approved
  @integration_stubs @rack_test
  Scenario: H12 Portco books → KPIs
    Given the showcase is prepared
    When I run all of the scenario "portco_books_to_kpis"
    Then the run of "portco_books_to_kpis" is "passed"

  # H6 — Happy path (integration-webhook-out): Call approved → webhook, signed
  @integration_stubs @rack_test
  Scenario: H6 Call approved → webhook
    Given the showcase is prepared
    When I run all of the scenario "call_approved_to_webhook"
    Then the run of "call_approved_to_webhook" is "passed"

  # H6 — Happy path (xero-fund-ledger-sync): Showcase Fund I's books both ways with a simulated Xero
  @integration_stubs @rack_test
  Scenario: H6 Fund books both ways
    Given the showcase is prepared
    When I run all of the scenario "fund_books_both_ways"
    Then the run of "fund_books_both_ways" is "passed"
