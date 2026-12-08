@integrations
Feature: Instant sync — the CRM tells CapHive to fetch now
  A company admin turns on Instant sync for a CRM connection and gets a push address and a token, shown once. The
  CRM's own automation posts to it when something changes, and CapHive fetches within a minute. The push is only a
  nudge: its body is never read. A burst of pushes is one or two fetches.
  Worked examples: openspec/changes/integration-instant-sync/business-rules.md

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has a simulated "salesforce" connection

  # H1 — Happy path: Turn on shows the address, the token once and the CRM's steps
  @integration_stubs @rack_test
  Scenario: H1 Turn on
    When I turn on Instant sync
    Then I see the push address and a token starting "chpush_"
    And I see the steps "Create a named credential, Create a Flow, Add an HTTP callout"
    When I open the Instant sync tab again
    Then the token is no longer shown

  # H2 — Happy path: a push fetches at once
  @integration_stubs @rack_test
  Scenario: H2 Push
    Given Instant sync is on
    When the CRM pushes with the token
    Then the push is answered 202 "syncing"
    And the connection has 1 "Sync (instant)" entry "Completed"
    And the Instant sync tab says "1 push"

  # E1 — Edge case: a burst of pushes is one fetch now and one a minute later
  @integration_stubs @rack_test
  Scenario: E1 Burst
    Given Instant sync is on
    When the CRM pushes 5 times within a minute
    Then 1 fetch was started at once and 1 a minute later

  # E2 — Edge case: Authorization: Bearer works too
  @integration_stubs @rack_test
  Scenario: E2 Bearer token
    Given Instant sync is on
    When the CRM pushes with the token as a Bearer token
    Then the push is answered 202 "syncing"

  # E3 — Edge case: paused — accepted, nothing fetched
  @integration_stubs @rack_test
  Scenario: E3 Paused
    Given Instant sync is on
    And that connection is "paused"
    When the CRM pushes with the token
    Then the push is answered 409 "not_syncing"
    And the connection has 0 "Sync (instant)" entries

  # E4 — Edge case: a new token replaces the old one
  @integration_stubs @rack_test
  Scenario: E4 New token
    Given Instant sync is on
    When I issue a new Instant sync token
    And the CRM pushes with the old token
    Then the push is answered 401
    When the CRM pushes with the token
    Then the push is answered 202 "syncing"

  # H3 — Happy path: Turn off — pushes are refused, the hourly sync carries on
  @integration_stubs @rack_test
  Scenario: H3 Turn off
    Given Instant sync is on
    When I turn off Instant sync
    And the CRM pushes with the old token
    Then the push is answered 401

  # E5 — Edge case: only CRMs that can push have the tab
  @integration_stubs @rack_test
  Scenario: E5 No tab for Slack
    Given my entity has a simulated "slack" connection
    When I open that connection
    Then there is no Instant sync tab
