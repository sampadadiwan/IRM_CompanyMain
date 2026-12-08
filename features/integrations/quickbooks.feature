@integrations @notification
Feature: QuickBooks Online — a portfolio company's books into KPIs
  Connected per portfolio company, by the founder through a link or by an admin; Intuit names the company (realmId)
  on the callback. A daily fetch of the last three closed months goes through the KPI import, exactly as Xero's.
  Run against the simulated QuickBooks (Intuit's real hosts stubbed in QB2).
  Worked examples: openspec/changes/accounting-connectors/business-rules.md § 2

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And today is Nov 20, 2026
    And my entity has portfolio companies "Rhea Tech, Orbit Labs"

  # QB1 — Happy path: the founder connects through a link; Intuit's consent names the company
  @integration_stubs @rack_test
  Scenario: QB1 Founder connects through a link
    When I send a simulated "QuickBooks" connect link for "Rhea Tech" to "kiran@rheatech.in"
    Then "kiran@rheatech.in" receives one email with a connect link
    When the founder opens the link and allows "QuickBooks" with "Simulated QuickBooks company"
    Then the founder sees "Rhea Tech's QuickBooks Online is connected. You can close this page."
    And "Rhea Tech" has a "QuickBooks" connection to "Simulated QuickBooks company", connected via the link
    And the link is used

  # QB2 — Happy path: an admin connects directly (Intuit's real hosts stubbed); the company is checked before saving
  @integration_stubs @rack_test
  Scenario: QB2 Admin connects directly
    When I connect QuickBooks for "Rhea Tech" myself and Intuit grants realm "9130349584835216" named "Rhea Tech Pvt Ltd"
    Then "Rhea Tech" has a "QuickBooks" connection to "Rhea Tech Pvt Ltd", connected by Meera
    And the "QuickBooks" connection reads from "quickbooks.api.intuit.com"

  # QB3 — Happy path: suggestions by QuickBooks account type, then three closed months through one import
  @integration_stubs @rack_test
  Scenario: QB3 Three closed months
    Given "Rhea Tech" has KPIs "Revenue, COGS, Operating expenses, Cash"
    And "Rhea Tech" has a simulated "QuickBooks" connection with the shared amounts
    And a "QuickBooks" fetch ran
    When I open the Mapping tab of the "QuickBooks" connection
    And I click Suggest on the Mapping tab
    Then 6 "QuickBooks" accounts are suggested
    When I confirm the mapping suggestions
    Then the "QuickBooks" accounts are mapped:
      | 4000 | Revenue            |
      | 4100 | Revenue            |
      | 5000 | COGS               |
      | 6000 | Operating expenses |
      | 6100 | Operating expenses |
      | 1000 | Cash               |
    When a "QuickBooks" fetch runs
    Then the newest "QuickBooks" KPI import is "QuickBooks Online · Rhea Tech · Aug–Oct 2026" with 12 rows
    And "Rhea Tech" has monthly reports "Aug 2026, Sep 2026, Oct 2026" with 4 unapproved KPIs each
    And "Rhea Tech" has "Revenue" for "Oct 2026" of 1240000 "unapproved"
    And "Rhea Tech" has "Cash" for "Oct 2026" of 5800000 "unapproved"
    And "Rhea Tech" has no monthly report for "Nov 2026"
    And the connection has 2 pass "Completed" with read 3, written 12, skipped 0, failed 0

  # QB4 — Edge case: an approved month changed in QuickBooks waits beside it, unapproved; unchanged months aren't sent
  @integration_stubs @rack_test
  Scenario: QB4 Correction after approval
    Given "Rhea Tech" has KPIs "Revenue, COGS, Operating expenses, Cash"
    And "Rhea Tech" has a simulated "QuickBooks" connection with the shared amounts
    And a "QuickBooks" fetch ran
    And the "QuickBooks" accounts are mapped by suggestion
    And a "QuickBooks" fetch ran
    And the "Oct 2026" KPIs of "Rhea Tech" are approved
    And the "QuickBooks" accountant changes "Oct 2026" Sales to 1240000
    When a "QuickBooks" fetch runs
    Then the newest "QuickBooks" KPI import is "QuickBooks Online · Rhea Tech · Oct 2026" with 1 rows
    And "Rhea Tech" has "Revenue" for "Oct 2026" of 1240000 "approved"
    And "Rhea Tech" has "Revenue" for "Oct 2026" of 1290000 "unapproved"

  # QB5 — Edge case: the one-hour session renews once; Intuit's rotated refresh token is stored
  @integration_stubs @rack_test
  Scenario: QB5 Renewal stores the rotated token
    Given "Rhea Tech" has a simulated "QuickBooks" connection
    And the "QuickBooks" session has expired
    When a "QuickBooks" fetch runs
    Then the "QuickBooks" token endpoint was called 1 time since then
    And the "QuickBooks" renewal token was rotated
    And the connection has 1 pass "Completed" with read 3, written 0, skipped 0, failed 0

  # QB6 — Edge case: a sub-account and its parent's own postings are separate accounts; report totals aren't added twice
  @integration_stubs @rack_test
  Scenario: QB6 Nested report rows
    When a QuickBooks profit and loss with a parent account, a sub-account and section totals is parsed
    Then account "10" has 700 and account "11" has 300 for "Oct 2026" and nothing else is counted

  # QB7 — Error case: access removed in QuickBooks
  @integration_stubs @rack_test
  Scenario: QB7 Access removed
    Given "Rhea Tech" has a simulated "QuickBooks" connection
    And the simulated "QuickBooks" answers "refused" on every call
    When a "QuickBooks" fetch runs
    Then the connection has 1 pass "Failed" with detail "QuickBooks Online refused CapHive's access"
    And the fetcher connection is "needs_reconnect" with 1 alert to Meera

  # QB8 — Error case: throttled once (HTTP 429), retried
  @integration_stubs @rack_test
  Scenario: QB8 Throttled
    Given "Rhea Tech" has a simulated "QuickBooks" connection
    And the simulated "QuickBooks" answers "rate_limited" on the next call
    When a "QuickBooks" fetch runs
    Then the connection has 1 pass "Completed" after 2 attempts

  # QB9 — Error case: the company is already connected to another portfolio company of the firm
  @integration_stubs @rack_test
  Scenario: QB9 Company already connected
    Given "Orbit Labs" has a simulated "QuickBooks" connection
    And a simulated "QuickBooks" connect link was sent for "Rhea Tech" to "kiran@rheatech.in"
    When the founder opens the link and allows "QuickBooks" with "Simulated QuickBooks company"
    Then the founder sees "That QuickBooks company is already connected to Orbit Labs."
    And "Rhea Tech" has no "QuickBooks" connection

  # QB10 — Edge case: cancelled at Intuit; nothing saved and the link still works
  @integration_stubs @rack_test
  Scenario: QB10 Cancelled at Intuit
    Given a simulated "QuickBooks" connect link was sent for "Rhea Tech" to "kiran@rheatech.in"
    When the founder opens the link and cancels at "QuickBooks"
    Then the founder sees "Connection cancelled. Nothing was saved."
    And "Rhea Tech" has no "QuickBooks" connection
    And the link can still be used
