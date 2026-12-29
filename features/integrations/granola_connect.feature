@integrations
Feature: Granola — connecting the firm's workspace with an API key
  A company admin pastes the firm's Granola key in Settings › Integrations. Granola checks it before anything is saved.
  One way: CapHive only reads from Granola. Granola's API is stubbed; no request leaves the test.
  Worked examples: openspec/changes/granola-notes-sync/business-rules.md § 1

  Background:
    Given Im logged in as a user "first_name=Priya;last_name=Nair" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And Granola accepts the key "grn_live_alpha_1a2b"

  # H7 — Happy path: connect from the card; the connection is listed and shown in Integrations, the key only as its last 4
  @integration_stubs
  Scenario: H7 Connect the workspace
    When I open the Integrations page
    And I click "Connect" on the "granola" card
    And I paste the Granola key "grn_live_alpha_1a2b"
    Then I should see "Granola connected"
    And I should see "grn_••••1a2b"
    And the page does not show "grn_live_alpha_1a2b"
    And the connection "Granola · Workspace" is "connected"
    And Granola's first sync was queued
    And a security event "integration.connected" is recorded
    And the Granola key is stored only in the encrypted credentials
    And the Integrations page lists the connection "Granola · Workspace"

  # H9 — Happy path: reconnect with a new key keeps the connection and its history
  @integration_stubs
  Scenario: H9 Reconnect with a new key
    Given my entity has a Granola connection that needs reconnecting with 2 activity entries
    And Granola accepts the key "grn_live_alpha_9z8y"
    When I open the connection "Granola · Workspace"
    And I click Reconnect and paste the Granola key "grn_live_alpha_9z8y"
    Then I should see "Granola reconnected"
    And I should see "grn_••••9z8y"
    And the same Granola connection is connected with its 2 earlier activity entries
    And a security event "integration.reconnected" is recorded

  # E11 — Edge case: disconnecting erases the key and keeps the history
  @integration_stubs @rack_test
  Scenario: E11 Disconnect keeps the history
    Given my entity has a Granola connection with 2 activity entries
    When I open the connection "Granola · Workspace"
    And I disconnect the connection
    Then the connection's stored access is deleted and it has 2 activity entries

  # E12 — Edge case: connecting and disconnecting only ever reads from Granola
  @integration_stubs @rack_test
  Scenario: E12 One way
    When I open the Granola form
    And I paste the Granola key "grn_live_alpha_1a2b"
    And I disconnect the Granola connection
    Then every request to Granola was a read

  # E22 — Edge case: a firm without Granola can still try a simulated connection from the card
  @integration_stubs @rack_test
  Scenario: E22 Try a simulated connection
    Given "granola" is switched off for my firm
    When I open the Integrations page
    And I click "Try a simulated connection" on the "granola" card
    Then I should see "Simulated Granola connected"
    And a simulated connection "Granola · Workspace (simulated)" is connected and badged Simulated
    And no request was made to Granola

  # X1 — Error case: a key Granola doesn't know, and one that isn't a Granola key at all
  @integration_stubs @rack_test
  Scenario Outline: X1 Key rejected
    Given Granola rejects the key "grn_bad_key"
    When I open the Granola form
    And I paste the Granola key "<key>"
    Then I should see "Granola rejected this API key. Check it and try again."
    And the page does not show "<key>"
    And my entity has no integration connections

    Examples:
      | key         |
      | grn_bad_key |
      | xoxb-other  |

  # X3 — Error case: one live workspace connection per firm
  @integration_stubs @rack_test
  Scenario: X3 Second workspace connection
    Given my entity has a Granola connection with 0 activity entries
    When I open the Granola form
    And I paste the Granola key "grn_live_alpha_1a2b"
    Then I should see "Granola is already connected. Reconnect or disconnect it first."
    And my entity has 1 Granola connection
    And no request was made to Granola

  # X9 — Error case: Granola is off for the firm
  @integration_stubs @rack_test
  Scenario: X9 Granola off for the firm
    Given "granola" is switched off for my firm
    When I post the Granola key "grn_live_alpha_1a2b" directly
    Then I am sent back with "Granola isn't enabled for your firm."
    And my entity has no integration connections
    And no request was made to Granola
