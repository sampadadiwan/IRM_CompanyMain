@integrations
Feature: Activity — every exchange with another system
  Worked examples: openspec/changes/integration-connections/business-rules.md § 3
  (pull passes — H8, H9, E13–E18, E20, E21, X8–X10 — arrive with the first pull connector, M2)

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has a Slack connection to "#fund-ops"

  # H7 — Happy path: 25 entries a page, newest first
  @integration_stubs @rack_test
  Scenario: H7 Activity list
    Given the connection has 30 activity entries, the newest at "10:42"
    When I open the Activity tab of "Slack · #fund-ops"
    Then I see 25 activity rows, the first at "10:42"
    And the activity columns are "Time, Event, Result, Detail, Actions"
    When I open the next activity page
    Then I see 5 activity rows

  # E19 — Edge case: a lost queue hand-off is delivered once by the sweep
  @integration_stubs @rack_test
  Scenario: E19 Queue hand-off lost
    Given Slack accepts webhook messages
    And a "capital_call.approved" delivery has been Queued for 15 minutes
    When the integrations sweep runs twice
    Then that delivery is "Delivered"
    And Slack accepted the message once

  # X11 — Error case: a failed entry explains why in plain words
  @integration_stubs @rack_test
  Scenario: X11 Failed entry explains why
    Given Slack answers the webhook with 403 "invalid_token"
    And a "capital_call.approved" delivery is Queued
    When the delivery runs
    And I open the Activity tab of "Slack · #fund-ops"
    Then I should see "Slack refused CapHive's access"
    And I should not see "invalid_token"
