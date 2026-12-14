@integrations
Feature: Xero — the daily fetch through the KPI import
  The last three closed months, totalled per mapped KPI, go through the existing KPI import as one sheet.
  Worked examples: openspec/changes/xero-connector/business-rules.md § 3

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And today is Nov 20, 2026
    And my entity has portfolio companies "Rhea Tech"
    And "Rhea Tech" has KPIs "Revenue, COGS, Operating expenses, Cash"
    And "Rhea Tech" has a simulated Xero connection with the shared amounts
    And a Xero fetch ran
    And the Xero accounts are mapped by suggestion

  # H7 — Happy path: three closed months, one import
  @integration_stubs @rack_test
  Scenario: H7 Three closed months
    When a Xero fetch runs
    Then one KPI import "Xero · Rhea Tech · Aug–Oct 2026" of 12 rows for "Rhea Tech" by Meera
    And "Rhea Tech" has monthly reports "Aug 2026, Sep 2026, Oct 2026" with 4 unapproved KPIs each
    And the connection has 2 pass "Completed" with read 3, written 12, skipped 0, failed 0
    And the newest pass links to its import on the Activity tab

  # H8 — Happy path: Cash is the bank's closing balance
  @integration_stubs @rack_test
  Scenario: H8 Cash from the balance sheet
    When a Xero fetch runs
    Then "Rhea Tech" has "Cash" for "Oct 2026" of 5800000 "unapproved"

  # E8 — Edge case: the current month is never read
  @integration_stubs @rack_test
  Scenario: E8 Current month not read
    When a Xero fetch runs
    Then "Rhea Tech" has no monthly report for "Nov 2026"

  # E9 — Edge case: an unapproved figure follows the books
  @integration_stubs @rack_test
  Scenario: E9 Unapproved updated
    Given a Xero fetch ran
    And the accountant changes "Oct 2026" Sales to 1240000
    When a Xero fetch runs
    Then "Rhea Tech" has "Revenue" for "Oct 2026" of 1290000 "unapproved"
    And "Rhea Tech" has 1 unapproved "Revenue" for "Oct 2026"

  # E10 — Edge case: an approved figure stays; the new value waits beside it
  @integration_stubs @rack_test
  Scenario: E10 Approved changed
    Given a Xero fetch ran
    And the "Oct 2026" KPIs of "Rhea Tech" are approved
    And the accountant changes "Oct 2026" Sales to 1240000
    When a Xero fetch runs
    Then the newest KPI import "Xero · Rhea Tech · Oct 2026" has 1 row
    And "Rhea Tech" has "Revenue" for "Oct 2026" of 1240000 "approved"
    And "Rhea Tech" has "Revenue" for "Oct 2026" of 1290000 "unapproved"

  # E11 — Edge case: an earlier upload, not yet approved, is updated as a second upload would
  @integration_stubs @rack_test
  Scenario: E11 Earlier upload, unapproved
    Given "Rhea Tech" uploaded "Revenue" for "Oct 2026" of 1200000, not approved
    When a Xero fetch runs
    Then "Rhea Tech" has "Revenue" for "Oct 2026" of 1240000 "unapproved"
    And "Rhea Tech" has 1 unapproved "Revenue" for "Oct 2026"

  # E12 — Edge case: nothing changed, nothing imported
  @integration_stubs @rack_test
  Scenario: E12 Unchanged skipped
    Given a Xero fetch ran
    When a Xero fetch runs
    Then there is 1 Xero KPI import
    And the connection has 3 pass "Completed" with read 3, written 0, skipped 12, failed 0

  # E13 — Edge case: only mapped accounts become KPIs
  @integration_stubs @rack_test
  Scenario: E13 Unmapped not imported
    Given only the Revenue accounts are mapped
    When a Xero fetch runs
    Then the Xero KPIs of "Rhea Tech" are only "Revenue"

  # E14 — Edge case: an expired session renews once and stores the rotated renewal token
  @integration_stubs @rack_test
  Scenario: E14 Renewal stores the rotated token
    Given the Xero session has expired
    When a Xero fetch runs
    Then Xero's token endpoint was called 1 time since then
    And the Xero renewal token was rotated
    And the connection has 2 pass "Completed" with read 3, written 12, skipped 0, failed 0

  # E15 — Edge case: two renewals after the same failed call make one token call
  @integration_stubs @rack_test
  Scenario: E15 Two renewals at once
    Given the Xero session has expired
    When two jobs renew the Xero session after the same failed call
    Then Xero's token endpoint was called 1 time since then

  # E16 — Edge case: a low daily allowance skips the fetch
  @integration_stubs @rack_test
  Scenario: E16 Daily limit low
    Given Xero's daily allowance has 400 calls left
    When a Xero fetch runs
    Then the connection has 2 pass "Skipped" with detail "Xero API limit low (8% left)"

  # E17 — Edge case: a paused connection isn't fetched
  @integration_stubs @rack_test
  Scenario: E17 Paused not fetched
    Given the Xero connection is paused and its fetch is due
    When the integrations sweep runs
    Then the connection has 1 pass in all

  # X8 — Error case: access removed in Xero
  @integration_stubs @rack_test
  Scenario: X8 Access removed
    Given the simulated Xero answers "refused" on every call
    When a Xero fetch runs
    Then the connection has 2 pass "Failed" with detail "Xero refused CapHive's access"
    And the fetcher connection is "needs_reconnect" with 1 alert to Meera

  # X9 — Error case: the renewal token no longer works
  @integration_stubs @rack_test
  Scenario: X9 Renewal refused
    Given the Xero session has expired
    And the Xero renewal token has been revoked
    When a Xero fetch runs
    Then the connection has 2 pass "Failed" with detail "Xero refused CapHive's access"
    And the fetcher connection is "needs_reconnect" with 1 alert to Meera

  # X10 — Error case: rate limited once, retried
  @integration_stubs @rack_test
  Scenario: X10 Rate limited
    Given the simulated Xero answers "rate_limited" on the next call
    When a Xero fetch runs
    Then the connection has 2 pass "Completed" after 2 attempts

  # E19 — Edge case: a month fetched from Xero counts as reported for the portfolio company agent
  @integration_stubs @rack_test
  Scenario: E19 Xero month counts as reported
    Given a Portfolio Company Agent that checks monthly
    And a Xero fetch ran
    When the agent checks "Rhea Tech" for "Oct 2026"
    Then the agent reports "October 2026 KPIs submitted" for "Rhea Tech"
