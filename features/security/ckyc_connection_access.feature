@ckyc-http @security
Feature: Who can see and change a fund's CKYC connection

  A connection holds the key that signs as the fund at CERSAI, so only CapHive super users reach it.
  Rules and worked examples: openspec/changes/archive/2026-12-24-ckyc-direct-cersai-1-3/business-rules.md § 6

  Background:
    Given CERSAI is faked
    And the CKYC app runs in the India region
    And a fund entity "Acme Capital" with FI code "IN13819"
    And "Acme Capital" has a direct "uat" CKYC connection with key "acme-test" that is "Not tested"

  Scenario: X36 A fund's admin is refused
    Given "Anil" is an admin of "Acme Capital"
    When Anil opens Admin, CKYC connections
    Then the CKYC admin request was refused
    When Anil posts Test connection for "Acme Capital" by its address
    Then the CKYC admin request was refused
    And CERSAI was not called
    And the CKYC connection for "Acme Capital" has status "Not tested"

  Scenario: X37 A lookup uses only its own fund's key and counter
    Given a fund entity "Beta Ventures" with FI code "IN13820"
    And "Beta Ventures" has a direct "live" CKYC connection with key "fund-test" that is "Connected"
    And "Acme Capital"'s CKYC connection is live and Connected
    When a KYC of "Acme Capital" is searched in CKYC
    Then every request to CERSAI was signed with "acme-test" for FI code "IN13819"
    And "Acme Capital"'s CKYC connection has used request numbers
    And "Beta Ventures"'s CKYC connection has used no request numbers

  Scenario: X38 Protected fields cannot be set from a request
    Given a fund entity "Beta Ventures" with FI code "IN13820"
    And the CapHive super user "Priya" has a session
    When Priya sends an update of "Acme Capital"'s CKYC connection that also sets its status, counter, alert date and fund
    Then "Acme Capital"'s CKYC connection has status "not_tested", request number 0 and no setup alert date
    And "Beta Ventures" has no CKYC connection

  Scenario: X39 The signing key is never logged
    Given the CapHive super user "Priya" has a session
    When Priya replaces the signing key of "Acme Capital" with "fund-test" while the request log is captured
    Then the CKYC connection for "Acme Capital" is signed with "fund-test"
    And the captured request log shows the key as filtered

  Scenario: X40 Support signed in as a client is refused
    Given "Meera" is an admin of "Acme Capital"
    And CapHive support is signed in as Meera
    When support opens Admin, CKYC connections as Meera
    Then the CKYC admin request was refused
