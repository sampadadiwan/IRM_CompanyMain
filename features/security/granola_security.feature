@integrations @security
Feature: Granola — who may connect it
  Only a company admin of the firm connects or reconnects the firm's Granola, and never while CapHive support is signed
  in as them.
  Worked examples: openspec/changes/granola-notes-sync/business-rules.md (X2, X6, X8, X13, X14)

  Background:
    Given Im logged in as a user "first_name=Raj;last_name=Menon" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And Granola accepts the key "grn_live_alpha_1a2b"

  # X2 — Error case: an employee who is not a company admin asks for the workspace directly
  @integration_stubs @rack_test
  Scenario: X2 Employee
    Given I am not a company admin
    When I post the Granola key "grn_live_alpha_1a2b" directly
    Then my entity has no integration connections
    And no request was made to Granola

  # X8 — Error case: support signed in as the admin
  @integration_stubs @rack_test
  Scenario: X8 Support signed in as the admin
    When CapHive support signed in as me posts the Granola key "grn_live_alpha_1a2b"
    Then support is told "Connections can't be made while CapHive support is signed in as you."
    And my entity has no integration connections
    And no request was made to Granola

  # X6 — Error case: an investor of another firm, and a meeting of another firm
  @integration_stubs @rack_test @granola
  Scenario: X6 Another firm's investor or meeting
    Given Alpha Capital has Granola connected
    And Granola has the meeting "Co-invest sync" with "jane@acmepension.com, mark@acmepension.com"
    When Granola syncs
    And Priya files "Co-invest sync" on Beta's investor directly
    Then they are told "Investor not found."
    And no note was imported
    When Olivia files "Co-invest sync" by its id
    Then they are turned away
    And no note was imported
    And the meeting "Co-invest sync" is "To review"

  # X13 — Error case: a company admin can't put another key in a partner's own connection
  @integration_stubs @rack_test @granola
  Scenario: X13 Admin replaces Raj's key
    Given Alpha Capital can use Granola
    And Raj has connected Granola too
    And Raj's connection needs reconnecting
    When Priya posts a new key to Raj's connection
    Then they are turned away
    And Raj's connection keeps his key

  # X14 — Error case: having a connection of one's own opens nobody else's
  @integration_stubs @rack_test @granola
  Scenario: X14 Raj opens other connections
    Given Alpha Capital can use Granola
    And Raj has connected Granola too
    And Alpha Capital has a Slack connection
    When Raj opens the page "/integration_connections/:slack"
    Then they are turned away
    When Raj opens the page "/integration_connections/:slack/activity"
    Then they are turned away
    When Raj opens the page "/integration_connections"
    Then they are turned away
    When Raj posts to the matches, mappings and review of his own connection
    Then each is refused and no investor name is shown
