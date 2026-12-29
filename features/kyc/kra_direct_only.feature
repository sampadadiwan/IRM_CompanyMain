@kyc @kra-http
Feature: KRA is looked up only with the fund's own CVL connection

  Worked examples: openspec/changes/archive/2026-12-24-remove-kra-digio/design.md#worked-examples

  Background:
    Given an entity with a fund and an investor exists
    And only KRA is enabled for the entity
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And KRA lookups run for real
    And any KRA request to Digio is recorded

  # H1 — Happy path: a connected fund is looked up at CVL
  @rack_test
  Scenario: H1 A connected fund is looked up at CVL
    Given the fund has a tested KRA connection
    And CVL holds the record with status "007"
    When I open the KRA step for the KYC
    Then the KRA answer is validated as "Validated" for "Rahul K Mehta"
    And CVL was asked for the record at "CVLKRA" with date "16/08/1985"
    And no KRA request went to Digio

  # H2 — Happy path: KRA is switched on with nothing else to fill in, and the admin form has no provider field
  @rack_test
  Scenario: H2 Switching KRA on needs no service provider
    Given KRA is off for the entity and it has no FI code, KRA service provider or KRA connection
    Then KRA can be switched on for the entity
    And the admin form for the entity has no KRA service provider field

  # E1 — Edge case: a connection that is not tested, or whose test failed, is not used and nothing stands in for it
  @rack_test
  Scenario: E1 A connection that is Not tested or Failed
    Given the fund has a tested KRA connection
    Then a KRA lookup is refused as not set up while the fund's connection is "Not tested"
    And a KRA lookup is refused as not set up while the fund's connection is "Failed"

  # E2 — Edge case: a Connected connection with no server is not used
  @rack_test
  Scenario: E2 A connection without a Server IP
    Given the fund has a tested KRA connection
    And the fund's KRA connection has no server
    Then a KRA lookup is refused as not set up

  # E3 — Edge case: a UAT login is never used in production
  @rack_test
  Scenario: E3 A UAT connection in production
    Given the fund has a tested KRA connection
    And the fund's KRA connection is for UAT and UAT is allowed
    Then a KRA lookup in production is refused as not set up

  # E4 — Edge case: a record fetched through Digio in the past still fills a KYC
  @rack_test
  Scenario: E4 A record fetched through Digio earlier is still usable
    Given the KYC has name "Rahul Mehta", permanent address "" and correspondence address ""
    And the KYC has a KRA record fetched through Digio 60 days ago
    When I open the CKYC and KRA comparison for the KYC
    And I click the "Use selected" button
    Then I should see the message "Investor kyc was successfully updated"
    And the KYC's addresses are KRA's
    And neither CVL nor Digio was asked

  # E5 — Edge case: an answer still inside its reuse window is shown, whatever happened to the connection since
  @rack_test
  Scenario: E5 A fresh answer is shown after the connection stops being usable
    Given the fund has a tested KRA connection
    And CVL holds the record with status "007"
    When I open the KRA step for the KYC
    And the KRA answer is 5 minutes old
    And the fund's KRA connection is "Not tested"
    And I open the KRA step for the KYC
    Then I should see the message "KRA record found"
    And CVL was asked for 1 record

  # E6 — Edge case: a refusal is not stored, so connecting the fund is enough
  @rack_test
  Scenario: E6 The same KYC is looked up once the fund is connected
    Given the KYC was born on "05/03/1990"
    When I open the KRA step for the KYC
    Then I should see the message "KRA isn't set up for this fund yet."
    Given the fund has a tested KRA connection
    And CVL holds the record with status "007"
    When I open the KRA step for the KYC
    Then I should see the message "KRA record found"
    And CVL was asked for the record at "CVLKRA" with date "05/03/1990"

  # E7 — Edge case: PAN and bank verification are not KRA, and stay on Digio
  @rack_test
  Scenario: E7 PAN and bank verification still go to Digio
    Then verifying PAN "ABCDE1234F" calls Digio
    And verifying a bank account calls Digio

  # E8 — Edge case: a Registered record saved earlier is not announced as found when the lookup itself was refused
  @rack_test
  Scenario: E8 A refused lookup over a saved Registered record
    Given the KYC has a Registered KRA answer stored 7 hours ago
    When I open the KRA step for the KYC
    Then I should see the message "KRA isn't set up for this fund yet."
    And nothing on the page says "KRA record found, not validated"

  # X1 — Error case: no connection
  @rack_test
  Scenario: X1 A fund with no KRA connection
    When I open the KRA step for the KYC
    Then I should see the message "KRA isn't set up for this fund yet. Fill the KYC by hand, and ask CapHive support to connect the fund's KRA account."
    And there is no "Try again" button
    And the KRA row has no status and no answer
    And neither CVL nor Digio was asked

  # X2 — Error case: an API caller gets the same refusal
  @rack_test
  Scenario: X2 An API lookup for a fund with no KRA connection
    When an API caller requests a KRA lookup for the KYC
    Then the API answers 422 "kra_failed" mentioning "KRA isn't set up for this fund yet."
    And neither CVL nor Digio was asked

  # X3 — Error case: neither Re-fetch nor support's forced re-fetch gets past it, and the saved record keeps its age
  @rack_test
  Scenario: X3 Re-fetch and force re-fetch without a connection
    Given the logged-in user has the support role
    And the KYC has a KRA record fetched through Digio 60 days ago
    When I re-fetch the KRA data from its page
    Then I should see the message "KRA isn't set up for this fund yet."
    When I force a KRA re-fetch
    Then I should see the message "KRA isn't set up for this fund yet."
    And the saved KRA record is unchanged and still 60 days old
    When I open the KRA step for the KYC
    Then I should see the message "KRA isn't set up for this fund yet."
    And neither CVL nor Digio was asked
