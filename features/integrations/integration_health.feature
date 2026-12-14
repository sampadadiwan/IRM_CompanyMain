@integrations
Feature: Integrations health across firms (CapHive staff)
  CapHive staff see every firm's connections that need attention — refused access, failing, quiet for two days,
  API limit low, switched off for the firm, paused for a month — before the firm notices. Super users see every firm,
  support users only the firms they are mapped to. Read-only.
  Worked examples: openspec/changes/integration-health-console/business-rules.md

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has a Slack connection to "#fund-ops" that is "needs_reconnect"
    And my entity has a Slack connection to "#deals"
    And there is a firm "Beta Partners" with Integrations off
    And "Beta Partners" has a Salesforce connection that is "sync_failing" with error "Salesforce was unavailable"

  # H1 — Happy path: a super user sees both firms' problems, not the healthy connection
  @integration_stubs @rack_test
  Scenario: H1 Across firms
    Given CapHive "super" user "Sam" signs in
    When staff open the Integrations health page
    Then the health page lists "Slack · #fund-ops" of "Alpha Capital" needing "Needs reconnecting"
    And the health page lists "Salesforce · beta" of "Beta Partners" needing "Failing, Not enabled for the firm"
    And the health page does not list "Slack · #deals"
    And the health count "Needs reconnecting" is 1

  # H2 — Happy path: filter by an issue; show healthy connections too
  @integration_stubs @rack_test
  Scenario: H2 Filters
    Given CapHive "super" user "Sam" signs in
    When staff open the Integrations health page for "sync_failing"
    Then the health page lists only "Salesforce · beta"
    When staff open the Integrations health page with healthy connections
    Then the health page lists "Slack · #deals" of "Alpha Capital" needing ""

  # E1 — Edge case: quiet for two days, and an API limit running low
  @integration_stubs @rack_test
  Scenario: E1 Quiet and API low
    Given my entity has a Salesforce connection last successful 3 days ago with 85 of 100 API calls used
    And CapHive "super" user "Sam" signs in
    When staff open the Integrations health page
    Then the health page lists "Salesforce · alpha" of "Alpha Capital" needing "No success for 2 days, API limit low"

  # E2 — Edge case: simulated connections only when asked
  @integration_stubs @rack_test
  Scenario: E2 Simulated left out
    Given my entity has a simulated Slack connection that is "needs_reconnect"
    And CapHive "super" user "Sam" signs in
    When staff open the Integrations health page
    Then the health page does not list "Slack · #simulated (simulated)"
    When staff open the Integrations health page including simulated
    Then the health page lists "Slack · #simulated (simulated)" of "Alpha Capital" needing "Needs reconnecting"

  # X1 — Error case: a support user sees only the firms they are mapped to
  @integration_stubs @rack_test
  Scenario: X1 Mapped support user
    Given the entity has "enable_support" switched on
    And CapHive "support" user "Priya" signs in
    And the support user has an enabled support mapping for "Alpha Capital"
    When staff open the Integrations health page
    Then the health page lists "Slack · #fund-ops" of "Alpha Capital" needing "Needs reconnecting"
    And the health page does not list "Salesforce · beta"

  # X2 — Error case: a firm's company admin can't open it
  @integration_stubs @rack_test
  Scenario: X2 Company admin
    When I open the Integrations health page myself
    Then I am denied access

  # X3 — Error case: support signed in as a client can't open it
  @integration_stubs @rack_test
  Scenario: X3 Support signed in as a client
    When CapHive support signed in as me opens the Integrations health page
    Then the health page is refused
