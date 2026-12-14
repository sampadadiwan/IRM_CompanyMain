@integrations
Feature: Dynamics 365 — figures out, won opportunities in, matches
  The real Dynamics 365 connector, run against the simulated Dataverse; sign-in against Microsoft's real hosts is
  stubbed. Worked examples: openspec/changes/crm-connectors-hubspot-dynamics/business-rules.md § 3

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared
    And my entity has a simulated Dynamics 365 connection

  # H8 — Happy path: connecting a real org by its URL (Microsoft's sign-in stubbed)
  @integration_stubs @rack_test
  Scenario: H8 Connect with an org URL
    When I connect Dynamics 365 with the org URL "https://beta.crm4.dynamics.com"
    Then the connection "Dynamics 365 · beta.crm4.dynamics.com" is "connected"
    And the sign-in asked Microsoft for a token for "https://beta.crm4.dynamics.com" only

  # H9 — Happy path: a payment updates that commitment's row, linked to the LP's account
  @integration_stubs @rack_test
  Scenario: H9 Payment updates the row
    Given all showcase LPs are matched to their Dynamics 365 accounts
    And Showcase Fund I has an approved call with a remittance per LP
    When "Showcase LP 01"'s remittance becomes Paid
    Then Dynamics 365 holds a commitment record for "Showcase LP 01" with CapHive's current figures
    And that record is linked to "Showcase LP 01"'s Dynamics 365 account
    And the newest Dynamics 365 delivery is "Delivered" with 1 sent

  # H10 — Happy path: a call approval updates every matched LP in one UpsertMultiple
  @integration_stubs @rack_test
  Scenario: H10 Call approved, one request
    Given all showcase LPs are matched to their Dynamics 365 accounts
    When a call on Showcase Fund I is approved
    Then the newest Dynamics 365 delivery is "Delivered" with 20 sent
    And Dynamics 365 received 1 figures request

  # H11 — Happy path: a won opportunity is fetched into the review list with its account and owner
  @integration_stubs @rack_test
  Scenario: H11 Won opportunity fetched
    Given the Dynamics 365 deal "Zeta — Fund II" is won
    When I click Sync now on the Dynamics 365 connection
    Then the Dynamics 365 review list holds "Zeta — Fund II" for "Zeta Capital" with amount 20000000, close date "2026-12-15" and owner "Anika Rao"

  # H12 — Happy path: suggestions by exact name, saved when confirmed
  @integration_stubs @rack_test
  Scenario: H12 Suggest by name
    When I suggest matches on the Dynamics 365 connection
    And I confirm the Dynamics 365 suggestions
    Then 20 showcase LPs are matched on the Dynamics 365 connection

  # E9 — Edge case: unchanged figures aren't sent again
  @integration_stubs @rack_test
  Scenario: E9 Unchanged not sent
    Given all showcase LPs are matched to their Dynamics 365 accounts
    And all Dynamics 365 figures were sent
    When I click "Send all figures" on the Dynamics 365 connection
    Then the newest Dynamics 365 delivery is "Delivered" with 0 sent and 20 skipped

  # E10 — Edge case: an expired access token is renewed once; Entra's new refresh token is kept
  @integration_stubs @rack_test
  Scenario: E10 Token renewed, rotated
    Given all showcase LPs are matched to their Dynamics 365 accounts
    And the Dynamics 365 refresh token is noted
    And the Dynamics 365 access token has expired
    When I click "Send all figures" on the Dynamics 365 connection
    Then the newest Dynamics 365 delivery is "Delivered" with 20 sent
    And Dynamics 365's token endpoint was called 1 time
    And the new Dynamics 365 refresh token is stored

  # E11 — Edge case: Dataverse's throttling answer is retried after Retry-After
  @integration_stubs @rack_test
  Scenario: E11 Throttled, retried
    Given all showcase LPs are matched to their Dynamics 365 accounts
    And the simulated Dynamics 365 answers "rate_limited" on the next call
    When I click "Send all figures" on the Dynamics 365 connection
    Then the newest Dynamics 365 delivery is "Delivered" after 2 attempts

  # E12 — Edge case: result pages are followed (@odata.nextLink)
  @integration_stubs @rack_test
  Scenario: E12 Pages followed
    Given 120 Dynamics 365 deals are won
    When a Dynamics 365 pass runs
    Then the newest Dynamics 365 pass is "Completed" with read 120
    And Dynamics 365 received 2 deal queries

  # E13 — Edge case: an open opportunity is ignored
  @integration_stubs @rack_test
  Scenario: E13 Open ignored
    Given the Dynamics 365 deal "Zeta — Fund II" is still open
    When a Dynamics 365 pass runs
    Then the newest Dynamics 365 pass is "Completed" with read 0
    And the Dynamics 365 review list is empty

  # X8 — Error case: renewal refused → Needs reconnecting, one alert
  @integration_stubs @rack_test
  Scenario: X8 Renewal refused
    Given all showcase LPs are matched to their Dynamics 365 accounts
    And the simulated Dynamics 365 answers "refused" on every call
    When I click "Send all figures" on the Dynamics 365 connection
    Then the newest Dynamics 365 delivery is "Failed" with detail "Dynamics 365 refused CapHive's access"
    And the Dynamics 365 connection is "needs_reconnect" with 1 alert to Meera

  # X9 — Error case: the CapHive commitment table isn't installed in the org
  @integration_stubs @rack_test
  Scenario: X9 Table not installed
    Given all showcase LPs are matched to their Dynamics 365 accounts
    And the Dynamics 365 system doesn't have the CapHive commitment object
    When I click "Send all figures" on the Dynamics 365 connection
    Then the newest Dynamics 365 delivery is "Failed" with detail "Install the CapHive commitment table in Dynamics 365 first"
    And the Dynamics 365 connection is "connected"

  # X10 — Error case: a column rejected by Dataverse
  @integration_stubs @rack_test
  Scenario: X10 Column rejected
    Given all showcase LPs are matched to their Dynamics 365 accounts
    And the simulated Dynamics 365 rejects field "cap_paid" on the next call
    When I click "Send all figures" on the Dynamics 365 connection
    Then the newest Dynamics 365 delivery is "Failed" with detail "Dynamics 365 rejected column cap_paid"

  # X11 — Error case: the matched account must go to a lookup to account
  @integration_stubs @rack_test
  Scenario: X11 Lookup must be to account
    When I save a Dynamics 365 mapping with "Account (matched)" in "cap_note"
    Then the Dynamics 365 mapping isn't saved and the answer says "cap_note is a text field; Account (matched) needs a lookup to Account"
