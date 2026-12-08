@integrations
Feature: HubSpot — figures out, won deals in, matches
  The real HubSpot connector, run against the simulated HubSpot; sign-in against HubSpot's real hosts is stubbed.
  Worked examples: openspec/changes/crm-connectors-hubspot-dynamics/business-rules.md § 2

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared
    And my entity has a simulated HubSpot connection

  # H2 — Happy path: connecting a real portal (HubSpot's sign-in stubbed)
  @integration_stubs @rack_test
  Scenario: H2 Connect
    When I connect HubSpot and HubSpot grants portal 4417012
    Then the connection "HubSpot · Portal 4417012" is "connected"
    And a security event "integration.connected" is recorded

  # H3 — Happy path: a payment updates that commitment's record, associated with the LP's company
  @integration_stubs @rack_test
  Scenario: H3 Payment updates the record
    Given all showcase LPs are matched to their HubSpot accounts
    And Showcase Fund I has an approved call with a remittance per LP
    When "Showcase LP 01"'s remittance becomes Paid
    Then HubSpot holds a commitment record for "Showcase LP 01" with CapHive's current figures
    And that record is linked to "Showcase LP 01"'s HubSpot account
    And the newest HubSpot delivery is "Delivered" with 1 sent

  # H4 — Happy path: a call approval updates every matched LP in one request
  @integration_stubs @rack_test
  Scenario: H4 Call approved, one request
    Given all showcase LPs are matched to their HubSpot accounts
    When a call on Showcase Fund I is approved
    Then the newest HubSpot delivery is "Delivered" with 20 sent
    And HubSpot received 1 figures request

  # H5 — Happy path: Send all figures
  @integration_stubs @rack_test
  Scenario: H5 Send all figures
    Given all showcase LPs are matched to their HubSpot accounts
    When I click "Send all figures" on the HubSpot connection
    Then the newest HubSpot delivery is "Delivered" with 20 sent
    And every HubSpot commitment record links to its commitment on "alpha"

  # H6 — Happy path: a won deal is fetched into the review list with its company and owner
  @integration_stubs @rack_test
  Scenario: H6 Won deal fetched
    Given the HubSpot deal "Zeta — Fund II" is won
    When I click Sync now on the HubSpot connection
    Then the HubSpot review list holds "Zeta — Fund II" for "Zeta Capital" with amount 20000000, close date "2026-12-15" and owner "Anika Rao"

  # H7 — Happy path: suggestions by exact name, saved when confirmed
  @integration_stubs @rack_test
  Scenario: H7 Suggest by name
    When I suggest matches on the HubSpot connection
    And I confirm the HubSpot suggestions
    Then 20 showcase LPs are matched on the HubSpot connection

  # E2 — Edge case: unchanged figures aren't sent again
  @integration_stubs @rack_test
  Scenario: E2 Unchanged not sent
    Given all showcase LPs are matched to their HubSpot accounts
    And all HubSpot figures were sent
    When I click "Send all figures" on the HubSpot connection
    Then the newest HubSpot delivery is "Delivered" with 0 sent and 20 skipped

  # E3 — Edge case: an unmatched investor is counted, not sent
  @integration_stubs @rack_test
  Scenario: E3 Unmatched counted
    Given all showcase LPs but "Showcase LP 20" are matched to their HubSpot accounts
    When a call on Showcase Fund I is approved
    Then the newest HubSpot delivery is "Delivered" with 19 sent and detail "1 not matched"

  # E4 — Edge case: an expired access token is renewed once, unseen
  @integration_stubs @rack_test
  Scenario: E4 Token renewed
    Given all showcase LPs are matched to their HubSpot accounts
    And the HubSpot access token has expired
    When I click "Send all figures" on the HubSpot connection
    Then the newest HubSpot delivery is "Delivered" with 20 sent
    And HubSpot's token endpoint was called 1 time

  # E5 — Edge case: HubSpot's rate limit answer is retried
  @integration_stubs @rack_test
  Scenario: E5 Rate limited, retried
    Given all showcase LPs are matched to their HubSpot accounts
    And the simulated HubSpot answers "rate_limited" on the next call
    When I click "Send all figures" on the HubSpot connection
    Then the newest HubSpot delivery is "Delivered" after 2 attempts

  # E6 — Edge case: a deal that isn't won is ignored
  @integration_stubs @rack_test
  Scenario: E6 Not won ignored
    Given the HubSpot deal "Zeta — Fund II" is still open
    When a HubSpot pass runs
    Then the newest HubSpot pass is "Completed" with read 0
    And the HubSpot review list is empty

  # E7 — Edge case: search pages are followed
  @integration_stubs @rack_test
  Scenario: E7 Search pages followed
    Given 120 HubSpot deals are won
    When a HubSpot pass runs
    Then the newest HubSpot pass is "Completed" with read 120
    And HubSpot received 2 deal queries

  # E8 — Edge case: match by a tax id property, then by name
  @integration_stubs @rack_test
  Scenario: E8 Match by tax id
    Given showcase LPs 1 to 16 have their tax id in their HubSpot account's "pan"
    And the HubSpot match keys are tax id in "pan", then name
    When I suggest matches on the HubSpot connection
    Then 16 showcase LPs are suggested by "tax id" and 4 by "name"

  # X2 — Error case: renewal refused → Needs reconnecting, one alert
  @integration_stubs @rack_test
  Scenario: X2 Renewal refused
    Given all showcase LPs are matched to their HubSpot accounts
    And the simulated HubSpot answers "refused" on every call
    When I click "Send all figures" on the HubSpot connection
    Then the newest HubSpot delivery is "Failed" with detail "HubSpot refused CapHive's access"
    And the HubSpot connection is "needs_reconnect" with 1 alert to Meera

  # X3 — Error case: the CapHive commitment object hasn't been created in the portal
  @integration_stubs @rack_test
  Scenario: X3 Object not created
    Given all showcase LPs are matched to their HubSpot accounts
    And the HubSpot system doesn't have the CapHive commitment object
    When I click "Send all figures" on the HubSpot connection
    Then the newest HubSpot delivery is "Failed" with detail "Create the CapHive commitment object in HubSpot first"
    And the HubSpot connection is "connected"

  # X4 — Error case: a property rejected by HubSpot
  @integration_stubs @rack_test
  Scenario: X4 Property rejected
    Given all showcase LPs are matched to their HubSpot accounts
    And the simulated HubSpot rejects field "paid" on the next call
    When I click "Send all figures" on the HubSpot connection
    Then the newest HubSpot delivery is "Failed" with detail "HubSpot rejected property paid"

  # X5 — Error case: a figure mapped to a property of the wrong type is refused on save
  @integration_stubs @rack_test
  Scenario: X5 Wrong type refused
    When I save a HubSpot mapping with "Paid" in "caphive_note"
    Then the HubSpot mapping isn't saved and the answer says "caphive_note is a text field; Paid needs a number field"

  # X6 — Error case: the app lost a scope → Needs reconnecting
  @integration_stubs @rack_test
  Scenario: X6 Missing scopes
    Given the HubSpot portal hasn't granted every scope
    When a HubSpot pass runs
    Then the newest HubSpot pass is "Failed" with detail "HubSpot refused CapHive's access"
    And the HubSpot connection is "needs_reconnect"
