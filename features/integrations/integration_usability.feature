@integrations
Feature: Integration usability — retry failed deliveries, filter Activity, clearer pages
  A failed delivery can be sent again (one, or all of the last 7 days); a webhook retry keeps its delivery id.
  Activity filters by result; fetch-only connectors show when they next sync; connections needing attention
  come first on the Integrations page. Worked examples: openspec/changes/integration-usability/business-rules.md

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And Alpha has the fund "Alpha Growth Fund I" with call "Q3 2026 Drawdown" of 250000000 INR due on "2026-12-15"
    And the fund has a distribution "Q3 2026 Income" of 42000000
    And my entity has a webhook endpoint "Northwind notices" at "https://hooks.northwind.example/caphive" subscribed to "capital_call.approved, capital_distribution.approved"

  # H1 — Happy path: retry one failed delivery; the same delivery id
  @integration_stubs @rack_test
  Scenario: H1 Retry one
    Given the endpoint answers 400 once, then 200
    And Raj approves the call
    When I click Retry on the newest failed entry
    Then the newest entry is a "Capital call approved" retry "Delivered"
    And the receiver saw the same delivery id twice

  # H2 — Happy path: retry every failed delivery at once
  @integration_stubs @rack_test
  Scenario: H2 Retry all
    Given the endpoint answers 400 2 times, then 200
    And Raj approves the call
    And Raj approves the distribution
    When I click Retry all failed
    Then "Northwind notices" has 2 delivered retries
    And there is no Retry all failed button

  # H3 — Happy path: filter Activity by result
  @integration_stubs @rack_test
  Scenario: H3 Filter
    Given the endpoint answers 200 once, then 400
    And Raj approves the call
    And Raj approves the distribution
    When I filter Activity by "Failed"
    Then Activity lists only "Failed" entries

  # E2 — Edge case: once a retry went through, the original has no Retry
  @integration_stubs @rack_test
  Scenario: E2 Already through
    Given the endpoint answers 400 once, then 200
    And Raj approves the call
    And I click Retry on the newest failed entry
    Then the original failed entry has no Retry button

  # E1 — Edge case: a connector that only fetches shows its next sync, not events
  @integration_stubs @rack_test
  Scenario: E1 Next sync card
    Given my entity has portfolio companies "Acme Robotics"
    And "Acme Robotics" has a simulated Xero connection
    Then the connection page shows a "Next sync" card and no "Events subscribed" card

  # H4 — Happy path: connections needing attention first, with their last error
  @integration_stubs @rack_test
  Scenario: H4 Needs attention first
    Given my entity has a Slack connection to "#alpha-ops"
    And the endpoint answers 410
    And Raj approves the call
    Then the first connection on the Integrations page is "Northwind notices" with "Webhook refused CapHive's access"

  # X1 — Error case: no retry while the connection is paused
  @security @integration_stubs @rack_test
  Scenario: X1 Paused
    Given the endpoint answers 400 once, then 200
    And Raj approves the call
    And that connection is "paused"
    When I post a retry of the newest failed entry directly
    Then nothing more reached the endpoint

  # H5 — Happy path: a webhook's Events tab shows the exact message for each event
  @integration_stubs @rack_test
  Scenario: H5 Example message
    When I open the Events tab of "Northwind notices"
    Then the example message for "capital_call.approved" shows "X-CapHive-Signature" and "\"type\": \"capital_call.approved\""
