@integrations @notification
Feature: Zoho Books — a portfolio company's books into KPIs
  Connected per portfolio company, by the founder through a link or by an admin, in whichever Zoho data centre the
  company uses; organisations are chosen after sign-in, as with Xero. A daily fetch of the last three closed months
  goes through the KPI import. Run against the simulated Zoho Books (Zoho's real hosts stubbed in ZB2).
  Worked examples: openspec/changes/accounting-connectors/business-rules.md § 3

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And today is Nov 20, 2026
    And my entity has portfolio companies "Rhea Tech, Orbit Labs"

  # ZB1 — Happy path: the founder connects through a link and picks one of two organisations
  @integration_stubs @rack_test
  Scenario: ZB1 Founder connects and chooses
    When I send a simulated "Zoho Books" connect link for "Rhea Tech" to "kiran@rheatech.in"
    Then "kiran@rheatech.in" receives one email with a connect link
    When the founder opens the link and allows "Zoho Books" with "Two organisations (to try choosing)"
    And the founder picks "Simulated Zoho holdings"
    Then the founder sees "Rhea Tech's Zoho Books is connected. You can close this page."
    And "Rhea Tech" has a "Zoho Books" connection to "Simulated Zoho holdings", connected via the link
    And the link is used

  # ZB2 — Happy path: an admin in the US data centre connects directly; tokens and API go to that data centre
  @integration_stubs @rack_test
  Scenario: ZB2 Admin connects in another data centre
    When I connect Zoho Books for "Rhea Tech" myself through "https://accounts.zoho.com" and Zoho grants the organisation "Rhea Tech Inc"
    Then "Rhea Tech" has a "Zoho Books" connection to "Rhea Tech Inc", connected by Meera
    And the "Zoho Books" connection reads from "https://www.zohoapis.com"

  # ZB3 — Happy path: suggestions by Zoho account type, then three closed months through one import
  @integration_stubs @rack_test
  Scenario: ZB3 Three closed months
    Given "Rhea Tech" has KPIs "Revenue, COGS, Operating expenses, Cash"
    And "Rhea Tech" has a simulated "Zoho Books" connection with the shared amounts
    And a "Zoho Books" fetch ran
    When I open the Mapping tab of the "Zoho Books" connection
    And I click Suggest on the Mapping tab
    Then 6 "Zoho Books" accounts are suggested
    When I confirm the mapping suggestions
    Then the "Zoho Books" accounts are mapped:
      | 4000 | Revenue            |
      | 4100 | Revenue            |
      | 5000 | COGS               |
      | 6000 | Operating expenses |
      | 6100 | Operating expenses |
      | 1000 | Cash               |
    When a "Zoho Books" fetch runs
    Then the newest "Zoho Books" KPI import is "Zoho Books · Rhea Tech · Aug–Oct 2026" with 12 rows
    And "Rhea Tech" has monthly reports "Aug 2026, Sep 2026, Oct 2026" with 4 unapproved KPIs each
    And "Rhea Tech" has "Revenue" for "Oct 2026" of 1240000 "unapproved"
    And "Rhea Tech" has "Operating expenses" for "Oct 2026" of 365000 "unapproved"
    And "Rhea Tech" has "Cash" for "Oct 2026" of 5800000 "unapproved"
    And the connection has 2 pass "Completed" with read 3, written 12, skipped 0, failed 0

  # ZB4 — Edge case: nothing changed, nothing imported
  @integration_stubs @rack_test
  Scenario: ZB4 Unchanged skipped
    Given "Rhea Tech" has KPIs "Revenue, COGS, Operating expenses, Cash"
    And "Rhea Tech" has a simulated "Zoho Books" connection with the shared amounts
    And a "Zoho Books" fetch ran
    And the "Zoho Books" accounts are mapped by suggestion
    And a "Zoho Books" fetch ran
    When a "Zoho Books" fetch runs
    Then there is 1 "Zoho Books" KPI import
    And the connection has 3 pass "Completed" with read 3, written 0, skipped 12, failed 0

  # ZB5 — Edge case: the session renews once; Zoho keeps the refresh token
  @integration_stubs @rack_test
  Scenario: ZB5 Renewal keeps the refresh token
    Given "Rhea Tech" has a simulated "Zoho Books" connection
    And the "Zoho Books" session has expired
    When a "Zoho Books" fetch runs
    Then the "Zoho Books" token endpoint was called 1 time since then
    And the "Zoho Books" renewal token was kept
    And the connection has 1 pass "Completed" with read 3, written 0, skipped 0, failed 0

  # ZB6 — Error case: the renewal token no longer works (Zoho answers HTTP 200 with an error)
  @integration_stubs @rack_test
  Scenario: ZB6 Renewal refused
    Given "Rhea Tech" has a simulated "Zoho Books" connection
    And the "Zoho Books" session has expired
    And the "Zoho Books" renewal token has been revoked
    When a "Zoho Books" fetch runs
    Then the connection has 1 pass "Failed" with detail "Zoho Books refused CapHive's access"
    And the fetcher connection is "needs_reconnect" with 1 alert to Meera

  # ZB7 — Error case: too many requests once, retried
  @integration_stubs @rack_test
  Scenario: ZB7 Rate limited
    Given "Rhea Tech" has a simulated "Zoho Books" connection
    And the simulated "Zoho Books" answers "rate_limited" on the next call
    When a "Zoho Books" fetch runs
    Then the connection has 1 pass "Completed" after 2 attempts

  # ZB8 — Error case: the organisation is already connected to another portfolio company of the firm
  @integration_stubs @rack_test
  Scenario: ZB8 Organisation already connected
    Given "Orbit Labs" has a simulated "Zoho Books" connection
    And a simulated "Zoho Books" connect link was sent for "Rhea Tech" to "kiran@rheatech.in"
    When the founder opens the link and allows "Zoho Books" with "One organisation"
    Then the founder sees "That Zoho Books organisation is already connected to Orbit Labs."
    And "Rhea Tech" has no "Zoho Books" connection

  # ZB9 — Edge case: report groups are walked to the accounts; group totals aren't added twice
  @integration_stubs @rack_test
  Scenario: ZB9 Nested report groups
    When a Zoho Books profit and loss with groups "Gross Profit › Operating Income" holding accounts of 700 and 300 is parsed
    Then the parser finds 2 accounts totalling 1000
