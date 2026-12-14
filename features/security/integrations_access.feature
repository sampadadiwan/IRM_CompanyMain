@integrations @security
Feature: Integration connections — access and isolation
  Only company admins of a firm with Integrations on manage its connections; other firms, employees,
  and CapHive support signed in as a client (for new grants) are refused, including direct requests.
  Worked examples: openspec/changes/integration-connections/business-rules.md § 2 (and E11, E35, X18)

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"

  # X3 — Error case: a firm with neither Integrations nor market data is refused
  @security @integration_stubs @rack_test
  Scenario: X3 Feature off
    When I open the Integrations page
    Then I am denied access
    When I post to "/integrations/slack/connect"
    Then my entity has 0 Slack connections
    And no sign-in was started

  # X4 — Error case: an employee who is not a company admin is refused
  @security @integration_stubs @rack_test
  Scenario: X4 Employee without admin role
    Given the entity has integrations switched on
    And my entity has a Slack connection to "#fund-ops"
    And I am not a company admin
    When I open the Integrations page
    Then I am denied access
    When I post to "/integration_connections/:id/pause"
    Then the connection "Slack · #fund-ops" is "connected"

  # X5 — Error case: another firm's connection is neither shown nor changed
  @security @integration_stubs @rack_test
  Scenario: X5 Other firm's admin
    Given the entity has integrations switched on
    And there is another tenant "Beta Partners" with a fund "Beta Fund"
    And the other tenant "Beta Partners" has a Slack connection to "#beta-ops"
    When I visit the other tenant's connection page
    Then I am denied access
    When I post to "/integration_connections/:id/pause"
    Then the other tenant's connection is still "connected"

  # X6 — Error case: support signed in as the client can't connect
  @security @integration_stubs @rack_test
  Scenario: X6 Support connects as client
    Given the entity has integrations switched on
    When CapHive support signed in as me tries to connect Slack
    Then support is told "Connections can't be made while CapHive support is signed in as you."
    And no sign-in was started
    And my entity has 0 Slack connections

  # X7 — Error case: an unknown system key is not found
  @security @integration_stubs @rack_test
  Scenario: X7 Unknown system
    Given the entity has integrations switched on
    When I post to "/integrations/acme/connect"
    Then the response is not found
    And my entity has 0 Slack connections

  # E11 — Edge case: support signed in as the client may still pause
  @security @integration_stubs @rack_test
  Scenario: E11 Support may pause
    Given the entity has integrations switched on
    And my entity has a Slack connection to "#fund-ops"
    When CapHive support signed in as me pauses the connection
    Then the connection "Slack · #fund-ops" is "paused"

  # E35 — Edge case: a connection's owner must be in the same firm
  @security @integration_stubs @rack_test
  Scenario: E35 Owner from another firm
    Given the entity has integrations switched on
    And there is another tenant "Beta Partners" with a fund "Beta Fund"
    Then a connection for my entity owned by the fund "Beta Fund" is refused

  # X18 — Error case: another firm's market data runs never show on my page
  @security @integration_stubs @rack_test
  Scenario: X18 Other firm's feed runs
    Given the entity has "enable_market_rates" switched on
    And Market Data settings select FX provider "ecb" and price providers ""
    And the "ecb" "fx" feed ran on "2026-11-19" with status "ok", 14 loaded and 0 missing
    And there is another tenant "Beta Partners" with a fund "Beta Fund"
    And for tenant "Beta Partners" the "ecb" "fx" feed ran on "2026-11-20" with status "failed"
    When I open the Integrations page
    Then the feed "ECB · FX rates" shows "Healthy"
    And the page does not show "Failed"

  # X13 — Error case: another firm's connection never receives this firm's events
  @security @integration_stubs @rack_test
  Scenario: X13 Other firm's connection
    Given the entity has integrations switched on
    And there is another tenant "Beta Partners" with a fund "Beta Fund"
    And Alpha has the fund "Alpha Growth Fund I" with call "Q3 2026 Drawdown" of 250000000 INR due on "2026-12-15"
    And Slack accepts webhook messages
    And the other tenant "Beta Partners" has a Slack connection to "#beta-ops"
    And that connection is subscribed to "capital_call.approved"
    When Raj approves the call
    Then "Slack · #beta-ops" has no activity

  # X17 — Error case: support signed in as Meera cannot switch investor details on
  @security @integration_stubs @rack_test
  Scenario: X17 Support cannot switch on investor details
    Given the entity has integrations switched on
    And my entity has a Slack connection to "#fund-ops"
    When CapHive support signed in as me switches investor details on for "Slack · #fund-ops"
    Then support is told "Investor details can't be switched on while CapHive support is signed in as you."
    And investor details are off for "Slack · #fund-ops"
    And the investor details switch is disabled for support on "Slack · #fund-ops"
