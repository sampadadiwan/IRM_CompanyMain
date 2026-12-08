@integrations @security
Feature: Microsoft Teams channels — privacy and access
  A Teams Workflows address carries its own signature, so it is a secret: kept encrypted, never shown, masked
  in the simulator's API log. Only a company admin of the firm, not CapHive support signed in as them, adds a channel.
  Worked examples: openspec/changes/teams-alerts/business-rules.md (X4–X7)

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on

  # X4 — Error case: an employee who is not a company admin can't add a channel
  @security @integration_stubs @rack_test
  Scenario: X4 Employee
    Given I am not a company admin
    When I post the Add Teams channel form directly with "#fund-ops"
    Then my entity has 0 Teams channels

  # X5 — Error case: support signed in as the admin can't add a channel
  @security @integration_stubs @rack_test
  Scenario: X5 Support signed in as the admin
    When CapHive support signed in as me adds the Teams channel "#fund-ops"
    Then support is told "Webhook endpoints can't be added while CapHive support is signed in as you."
    And my entity has 0 Teams channels

  # X6 — Error case: the address's signature never reaches a log
  @security @integration_stubs @rack_test
  Scenario: X6 Signature masked in the API log
    Given my entity has a simulated Teams channel
    When I send a test message on the endpoint
    Then the simulated API log shows the address with "sig=%5Bmasked%5D" and not its signature

  # X7 — Error case: no investor data in a card unless switched on
  @security @integration_stubs @rack_test
  Scenario: X7 No investor data by default
    Given Alpha has the fund "Alpha Growth Fund I" with call "Q3 2026 Drawdown" of 250000000 INR due on "2026-12-15"
    And the call has 20 remittances, 13 of them paid, and Rhea Family Trust's 12500000 is pending
    And my entity has a Teams channel "#fund-ops" subscribed to "capital_remittance.paid"
    And Teams accepts the channel's messages
    When Rhea's remittance becomes Paid
    Then Teams received the card text "Investor payment received in full on Q3 2026 Drawdown (Alpha Growth Fund I): 14 of 20 investors paid."
    And the endpoint received 1 request
