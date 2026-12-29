@integrations @smoke
Feature: Integration connections — connect, health and actions
  Settings › Integrations: connecting a system by signing in to it, the connection's health and the
  admin actions on it, shown with Slack (the first connector). Slack's API is stubbed; nothing leaves
  the test.
  Worked examples: openspec/changes/integration-connections/business-rules.md § 1

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on

  # H1 — Happy path: the page lists Slack and the other built systems (connectable)
  @integration_stubs @rack_test
  Scenario: H1 Integrations page
    When I open the Integrations page
    Then the Slack card shows "Set up your Slack app"
    And I see the "dynamics" system with a Connect button
    And I see the "hubspot" system with a Connect button
    And I see the "salesforce" system with a Connect button
    And I should see "No connections yet. Connect a system from Available systems to get started."
    And the Integrations tabs are "Available systems, Connections" with "Available systems" open

  # H2 — Happy path: signing in to Slack creates a Connected connection, recorded as a security event
  @integration_stubs @rack_test
  Scenario: H2 Connect Slack
    When I connect Slack and Slack grants channel "#fund-ops"
    Then I should see "Slack connected to #fund-ops"
    And the connection "Slack · #fund-ops" is "connected"
    And the connection "Slack · #fund-ops" shows workspace "Alpha Capital" and was connected by me
    And a security event "integration.connected" is recorded

  # H3 — Happy path: a second sign-in makes a second, independent connection
  @integration_stubs @rack_test
  Scenario: H3 Second Slack connection
    Given my entity has a Slack connection to "#fund-ops"
    When I connect Slack and Slack grants channel "#deals"
    Then my entity has 2 Slack connections
    And the connection "Slack · #deals" is "connected"

  # H4 — Happy path: pause stops everything without calling Slack; resume restores it
  @integration_stubs @rack_test
  Scenario: H4 Pause and resume
    Given my entity has a Slack connection to "#fund-ops"
    When I pause the connection
    Then the connection "Slack · #fund-ops" is "paused"
    And I should see "Nothing is sent or fetched while paused."
    And no request was made to Slack
    When I resume the connection
    Then the connection "Slack · #fund-ops" is "connected"
    And I should see "Slack (#fund-ops) resumed"

  # H5 — Happy path: disconnect revokes at Slack, wipes the stored access, keeps history
  @integration_stubs @rack_test
  Scenario: H5 Disconnect
    Given my entity has a Slack connection to "#fund-ops"
    And the connection is subscribed to "capital_call.approved" and has 3 activity entries
    And Slack accepts revoke requests
    When I disconnect the connection
    Then Slack was asked to revoke token "xoxb-existing"
    And the connection's stored access is deleted and it has 3 activity entries
    And I should see "Slack (#fund-ops) disconnected. Its activity history is kept."
    And a security event "integration.disconnected" is recorded

  # H6 — Happy path: reconnect keeps the same connection, its events and its history
  @integration_stubs @rack_test
  Scenario: H6 Reconnect keeps configuration
    Given my entity has a Slack connection to "#fund-ops" that is "needs_reconnect"
    And the connection is subscribed to "capital_call.approved, capital_remittance.paid" and has 4 activity entries
    When I reconnect it and Slack grants token "xoxb-test-2"
    Then the same connection is connected with token "xoxb-test-2", 2 subscribed events and 5 activity entries
    And a security event "integration.reconnected" is recorded

  # E1 — Edge case: cancelled on Slack's page; nothing saved
  @integration_stubs @rack_test
  Scenario: E1 Cancel on Slack
    When I start connecting Slack
    And Slack returns "access_denied" for my sign-in
    Then I should see "Connection cancelled. Nothing was saved."
    And my entity has 0 Slack connections

  # E2 — Edge case: the return link is older than 10 minutes; Slack's token endpoint is never called
  @integration_stubs @rack_test
  Scenario: E2 State older than 10 minutes
    When I start connecting Slack
    And I return from Slack 11 minutes later
    Then I should see "That connection link has expired or isn't yours. Please click Connect again."
    And my entity has 0 Slack connections
    And no request was made to Slack's token endpoint

  # E3 — Edge case: the same return link opened twice makes one connection
  @integration_stubs @rack_test
  Scenario: E3 State replayed
    When I start connecting Slack
    And I return from Slack
    And I open the same Slack return link again
    Then I should see "That connection link has expired or isn't yours. Please click Connect again."
    And my entity has 1 Slack connection

  # E4 — Edge case: a sign-in started by another admin can't be finished by me
  @integration_stubs @rack_test
  Scenario: E4 State started by another admin
    Given there is another company admin "Kiran" in my entity
    When I return from Slack with a sign-in started by "Kiran"
    Then I should see "That connection link has expired or isn't yours. Please click Connect again."
    And my entity has 0 Slack connections

  # E5 — Edge case: a failed revoke at Slack never blocks the disconnect
  @integration_stubs @rack_test
  Scenario: E5 Revoke fails at Slack
    Given my entity has a Slack connection to "#fund-ops"
    And Slack answers revoke requests with status 500
    When I disconnect the connection
    Then the connection's stored access is deleted and it has 0 activity entries
    And I should see "Slack (#fund-ops) disconnected. Its activity history is kept."

  # E6 — Edge case: repeated refusals alert once per transition
  @integration_stubs @rack_test
  Scenario: E6 Alert once per transition
    Given there is another company admin "Kiran" in my entity
    And my entity has a Slack connection to "#fund-ops"
    When Slack refuses CapHive's access 4 times with "no_service"
    Then the connection "Slack · #fund-ops" is "needs_reconnect"
    And "Meera" and "Kiran" each get 1 "needs_reconnect" alert

  # E7 — Edge case: 24 hours without success → Sync failing, one alert
  @integration_stubs @rack_test
  Scenario: E7 Sync failing after 24 hours
    Given there is another company admin "Kiran" in my entity
    And my entity has a Slack connection to "#fund-ops"
    When the connection's first failure was 25 hours ago and the 24-hour check runs twice
    Then the connection "Slack · #fund-ops" is "sync_failing"
    And "Meera" and "Kiran" each get 1 "sync_failing" alert

  # E8 — Edge case: recovering from Sync failing sends nothing
  @integration_stubs @rack_test
  Scenario: E8 Recovery is silent
    Given my entity has a Slack connection to "#fund-ops" that is "sync_failing"
    When the connection succeeds again
    Then the connection "Slack · #fund-ops" is "connected"
    And no integration alert is sent

  # E9 — Edge case (slack-firm-owned-app X5): no region Slack keys; until the firm sets up its own app the card
  # offers that, and a direct Connect is refused
  @integration_stubs @rack_test
  Scenario: E9 Slack before the firm's app is set up
    Given Slack is not configured for this region
    When I open the Integrations page
    Then the Slack card shows "Set up your Slack app"
    And the Slack card does not show "Not set up in this region"
    When I post to "/integrations/slack/connect"
    Then I should see "Set up your Slack app first: Integrations › Slack › Set up."
    And my entity has 0 Slack connections
    And no sign-in was started

  # E50 — Edge case: an unconfigured connector with a simulator offers a simulated connection instead
  @integration_stubs @rack_test
  Scenario: E50 Try a simulated connection from the card
    Given Slack is not configured for this region
    When I open the Integrations page
    And I click "Try a simulated connection" on the "slack" card
    Then I see the simulated Slack permission page without a password field

  # E10 — Edge case: connecting again after a disconnect makes a new connection
  @integration_stubs @rack_test
  Scenario: E10 Connect again after Disconnect
    Given my entity has a Slack connection to "#fund-ops" that is "disconnected"
    When I connect Slack and Slack grants channel "#fund-ops"
    Then my entity has 1 Slack connection
    And there are 2 Slack connections named "Slack · #fund-ops", one disconnected

  # E34 — Edge case: Slack accepts only the firm as owner
  @integration_stubs @rack_test
  Scenario: E34 Owner kind not accepted
    Given there is a fund "name=Alpha Growth Fund I" for the entity
    Then a Slack connection owned by the fund "Alpha Growth Fund I" is refused

  # X1 — Error case: Slack rejects the sign-in code
  @integration_stubs @rack_test
  Scenario: X1 Token exchange refused
    When I start connecting Slack
    And Slack rejects the sign-in code with "invalid_code"
    Then I should see "Slack didn't accept the sign-in. Please click Connect again."
    And my entity has 0 Slack connections

  # X2 — Error case: access refused → Needs reconnecting, banner and alert wording
  @integration_stubs @rack_test
  Scenario: X2 Needs reconnecting alert wording
    Given my entity has a Slack connection to "#fund-ops"
    When Slack refuses CapHive's access 1 time with "no_service"
    And I open the connection "Slack · #fund-ops"
    Then I should see "Slack refused CapHive's access on"
    And I should see "Reconnect to resume."
    And the alert reads "Alpha Capital's Slack connection needs to be reconnected"
