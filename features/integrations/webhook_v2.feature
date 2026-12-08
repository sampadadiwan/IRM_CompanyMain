@integrations
Feature: Event connections — funds, replay and the message sent
  A Slack, Teams or webhook connection can be limited to some of the firm's funds. A webhook's events of a date range
  can be sent again (replayed) with their delivery ids and an X-CapHive-Replay header. Activity shows the message each
  entry sent, without its signature. Real addresses are stubbed.
  Worked examples: openspec/changes/webhook-out-v2/business-rules.md

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And Alpha has the fund "Alpha Growth Fund I" with call "Q3 2026 Drawdown" of 250000000 INR due on "2026-12-15"
    And Alpha also has the fund "Alpha Credit Fund"
    And my entity has a webhook endpoint "Northwind notices" at "https://hooks.northwind.example/caphive" subscribed to "capital_call.approved"
    And the endpoint answers 200

  # H1 — Happy path: limited to another fund, nothing is sent; limited to this fund, it is
  @integration_stubs @rack_test
  Scenario: H1 Only these funds
    When I limit "Northwind notices" to the funds "Alpha Credit Fund"
    Then I should see "Events saved"
    When Raj approves the call
    Then the endpoint received nothing
    And "Northwind notices" has no Activity entries
    When I limit "Northwind notices" to the funds "Alpha Growth Fund I"
    And the call is approved again
    Then the endpoint received 1 request

  # X1 — Error case: "Only these funds" with none chosen, or another firm's fund, is refused
  @integration_stubs @rack_test
  Scenario: X1 No fund chosen
    When I limit "Northwind notices" to the funds ""
    Then I should see "Choose at least one fund, or All funds."
    And "Northwind notices" sends for every fund
    Given there is another tenant "Beta Partners" with a fund "Beta Fund"
    When I post a fund limit of "Northwind notices" to Beta's fund directly
    Then "Northwind notices" sends for every fund

  # H2 — Happy path: replay today's events — same delivery id, marked as a replay
  @integration_stubs @rack_test
  Scenario: H2 Replay a date range
    Given Raj approves the call
    When I replay the events of "Northwind notices" from today to today
    Then I should see "Replaying 1 event"
    And the endpoint received 2 requests
    And both requests carried the same delivery id and the second has X-CapHive-Replay "1"
    And the Activity of "Northwind notices" shows a "Replay" entry "Delivered"

  # E1 — Edge case: nothing in the range
  @integration_stubs @rack_test
  Scenario: E1 Nothing to replay
    When I replay the events of "Northwind notices" from today to today
    Then I should see "No events between"
    And the endpoint received nothing

  # E2 — Edge case: at most 92 days at a time; the start before the end
  @integration_stubs @rack_test
  Scenario: E2 Range limits
    When I replay the events of "Northwind notices" from "2026-01-01" to "2026-11-25"
    Then I should see "Replay at most 92 days at a time."
    When I replay the events of "Northwind notices" from "2026-11-25" to "2026-11-01"
    Then I should see "The start date is after the end date."

  # H3 — Happy path: Activity shows the JSON that was sent, never the signature
  @integration_stubs @rack_test
  Scenario: H3 The message sent
    Given Raj approves the call
    When I open the Activity of "Northwind notices"
    Then the entry's Message shows "\"type\": \"capital_call.approved\"" and "Q3 2026 Drawdown"
    And the Activity page doesn't show the signing secret

  # H4 — Happy path: a Teams channel's Activity shows the card's sentence; Teams can be limited to funds too
  @integration_stubs @rack_test
  Scenario: H4 Teams message and funds
    Given my entity has a Teams channel "#fund-ops" subscribed to "capital_call.approved"
    And Teams accepts the channel's messages
    When Raj approves the call
    And I open the Activity of "#fund-ops"
    Then the entry's Message shows "Capital call Q3 2026 Drawdown approved for Alpha Growth Fund I" and "INR 25,00,00,000"
    And the Events tab of "#fund-ops" offers the funds "Alpha Credit Fund, Alpha Growth Fund I"

  # X2 — Error case: an employee can't replay
  @integration_stubs @rack_test
  Scenario: X2 Employee replays
    Given Raj approves the call
    And I am not a company admin
    When I post a replay of "Northwind notices" for today directly
    Then the endpoint received 1 request
