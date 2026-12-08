@integrations
Feature: Scheduled fetch — passes for connectors that read from another system
  Proven with the Test fetcher (a stand-in connector in test support).
  Worked examples: openspec/changes/salesforce-connector/business-rules.md § 1

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has investors "Rhea Family Trust, Nadia Holdings"
    And my entity has a Test fetcher connection

  # H1 — Happy path: a due connection is fetched by the sweep
  @integration_stubs @rack_test
  Scenario: H1 Due connection fetched
    Given the test fetcher returns 3 records
    And the connection's last pass started 61 minutes ago
    When the integrations sweep runs
    Then the connection has 1 pass "Completed" with read 3, written 3, skipped 0, failed 0

  # H2 — Happy path: a match is made once, then updated
  @integration_stubs @rack_test
  Scenario: H2 Match created then reused
    Given the test fetcher returns "C-1" for "Rhea Family Trust" named "Rhea"
    When a pass runs
    And the test fetcher returns "C-1" for "Rhea Family Trust" named "Rhea F. Trust"
    And a pass runs
    Then "C-1" is matched to "Rhea Family Trust" with origin "external"
    And the newest pass counts written 1

  # E1 — Edge case: not yet due
  @integration_stubs @rack_test
  Scenario: E1 Not yet due
    Given the connection's last pass started 31 minutes ago
    When the integrations sweep runs
    Then the connection has no passes

  # E2 — Edge case: unhealthy connections are skipped
  @integration_stubs @rack_test
  Scenario: E2 Unhealthy skipped
    Given Test fetcher connections that are "paused", "needs_reconnect" and "disconnected", all due
    When the integrations sweep runs
    Then none of them has a pass

  # E3 — Edge case: Sync now while a pass is running
  @integration_stubs @rack_test
  Scenario: E3 Sync now while running
    Given a pass is running
    When I click Sync now on the connection
    Then the connection has 1 pass "Skipped" with detail "Already running"

  # E4 — Edge case: a claim older than 30 minutes is abandoned
  @integration_stubs @rack_test
  Scenario: E4 Abandoned fetch
    Given a pass claimed the connection 31 minutes ago and never finished
    And the test fetcher returns 1 record
    When I click Sync now on the connection
    Then the connection has 1 pass "Completed" with read 1, written 1, skipped 0, failed 0

  # E5 — Edge case: an unchanged record is skipped
  @integration_stubs @rack_test
  Scenario: E5 Unchanged skipped
    Given the test fetcher returns "C-1" for "Rhea Family Trust" named "Rhea"
    And a pass ran
    When a pass runs
    Then the newest pass counts skipped 1 and written 0

  # E6 — Edge case: CapHive's own records aren't read back
  @integration_stubs @rack_test
  Scenario: E6 Ours not read back
    Given "C-9" is a record CapHive created for "Rhea Family Trust"
    And the test fetcher returns "C-9" for "Rhea Family Trust" named "Rhea"
    When a pass runs
    Then the newest pass counts skipped 1 and written 0

  # E7 — Edge case: a temporary failure, then success, on one entry
  @integration_stubs @rack_test
  Scenario: E7 Temporary failure then success
    Given the test fetcher fails once with a server error
    And the test fetcher returns 1 record
    When a pass runs
    Then the connection has 1 pass "Completed" after 2 attempts

  # E8 — Edge case: firms with Integrations off are skipped by the sweep
  @integration_stubs @rack_test
  Scenario: E8 Feature-off firm skipped
    Given the connection's last pass started 61 minutes ago
    And the entity has integrations switched off
    When the integrations sweep runs
    Then the connection has no passes

  # E25 — Edge case: an unexpected error ends the entry, without retries
  @integration_stubs @rack_test
  Scenario: E25 Unexpected error ends the entry
    Given the test fetcher raises an unexpected error
    When a pass runs
    Then the connection has 1 pass "Failed" with detail "Something went wrong. CapHive has been told."
    And the newest pass made 1 attempt
    And the connection is not claimed
    And the fetcher connection is "connected" with its first failure time set

  # E26 — Edge case: an entry left Running by a killed worker is failed by the sweep
  @integration_stubs @rack_test
  Scenario: E26 Abandoned entry failed by the sweep
    Given a delivery entry has been Running with no progress for 3 hours
    When the integrations sweep runs
    Then that entry is "Failed" with detail "Something went wrong. CapHive has been told."

  # X1 — Error case: retries exhausted
  @integration_stubs @rack_test
  Scenario: X1 Retries exhausted
    Given the test fetcher always fails with a server error
    When a pass runs
    Then the connection has 1 pass "Failed" with detail "Test fetcher was unavailable"
    And the fetcher connection is "connected" with its first failure time set

  # X2 — Error case: access refused — no retry, Needs reconnecting, one alert
  @integration_stubs @rack_test
  Scenario: X2 Access refused
    Given the test fetcher refuses access
    When a pass runs
    Then the connection has 1 pass "Failed" with detail "Test fetcher refused CapHive's access"
    And the newest pass made 1 attempt
    And the fetcher connection is "needs_reconnect" with 1 alert to Meera

  # X3 — Error case: an external id already matched to another investor
  @integration_stubs @rack_test
  Scenario: X3 External id already matched
    Given the test fetcher returns "C-1" for "Rhea Family Trust" named "Rhea"
    And a pass ran
    When the test fetcher returns "C-1" for "Nadia Holdings" named "Nadia"
    And a pass runs
    Then the newest pass counts failed 1 with detail "C-1 is already matched to another record"
    And "C-1" is matched to "Rhea Family Trust" with origin "external"
