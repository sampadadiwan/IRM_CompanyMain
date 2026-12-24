@ckyc-http @kyc
Feature: CKYC 1.0 direct to CERSAI: a fund's connection and its test

  CapHive staff add the fund's signing key and certificate, and test the connection with one PAN search signed with
  that key. Rules and worked examples: openspec/changes/archive/2026-12-24-ckyc-direct-cersai-1-3/business-rules.md § 1

  Background:
    Given CERSAI is faked
    And the CKYC app runs in the India region
    And a fund entity "Acme Capital" with FI code "IN13819"

  @rack_test
  Scenario: H1 Create a connection
    Given a CapHive super user "Priya" is signed in
    When I add a direct CKYC connection for "Acme Capital" with key "acme-test" and certificate "acme-test"
    Then the CKYC connection for "Acme Capital" has status "Not tested"
    And the CKYC connection for "Acme Capital" is signed with "acme-test"
    When I open the CKYC connection for "Acme Capital"
    Then the page shows "••••••••"

  @rack_test
  Scenario: H2 UAT test passes on "No records found"
    Given "Acme Capital" has a direct "uat" CKYC connection with key "acme-test" that is "Not tested"
    And CERSAI answers searches with "No records found"
    And a CapHive super user "Priya" is signed in
    When I test the CKYC connection for "Acme Capital"
    Then the CKYC connection for "Acme Capital" has status "Connected"
    And the connection test time is recorded
    And CERSAI was called only at "https://testbed.ckycindia.in/Search/ckycverificationservice/verify"

  @rack_test
  Scenario: H3 Live test passes on a record
    Given "Acme Capital" has a direct "live" CKYC connection with key "acme-test" that is "Not tested"
    And CERSAI answers searches with one record
    And a CapHive super user "Priya" is signed in
    When I test the CKYC connection for "Acme Capital"
    Then the CKYC connection for "Acme Capital" has status "Connected"
    And CERSAI was called only at "https://www.ckycindia.in/Search/ckycverificationservice/verify"

  @rack_test
  Scenario: H4 Replacing the key and certificate
    Given "Acme Capital" has a direct "uat" CKYC connection with key "acme-test" that is "Connected"
    And a CapHive super user "Priya" is signed in
    When I replace the signing key and certificate of "Acme Capital" with "fund-test"
    Then the CKYC connection for "Acme Capital" has status "Not tested"
    And the CKYC connection for "Acme Capital" is signed with "fund-test"
    And a "ckyc_connection.changed" security event is recorded for "Acme Capital" with change "signing_key"

  @rack_test
  Scenario: H5 A blank key on edit keeps it
    Given "Acme Capital" has a direct "uat" CKYC connection with key "acme-test" that is "Connected"
    And a CapHive super user "Priya" is signed in
    When I save the CKYC connection for "Acme Capital" with the signing key left blank
    Then the CKYC connection for "Acme Capital" is signed with "acme-test"
    When I test the CKYC connection for "Acme Capital"
    Then the CKYC connection for "Acme Capital" has status "Connected"
    And CERSAI verified the request with the certificate "acme-test"

  @rack_test
  Scenario: H6 Only the fields direct CKYC uses are shown
    Given "Acme Capital" has a direct "uat" CKYC connection with key "acme-test" that is "Connected"
    And a CapHive super user "Priya" is signed in
    Then the CKYC connection pages for "Acme Capital" show none of the Digio or unused fields

  @rack_test
  Scenario: E1 The key is never shown back
    Given "Acme Capital" has a direct "uat" CKYC connection with key "acme-test" that is "Connected"
    And a CapHive super user "Priya" is signed in
    Then the key "acme-test" is on none of the admin pages, JSON or audits of "Acme Capital"'s connection
    And the CKYC connection form for "Acme Capital" asks for a replacement key and has no consumer secret field

  @rack_test
  Scenario: E2 Switching environment needs a new test
    Given "Acme Capital" has a direct "uat" CKYC connection with key "acme-test" that is "Connected"
    And a CapHive super user "Priya" is signed in
    When I switch the CKYC connection for "Acme Capital" to "live"
    Then the CKYC connection for "Acme Capital" has status "Not tested"

  @rack_test
  Scenario: E3 The old Digio service address is not called
    Given "Acme Capital" has a direct "uat" CKYC connection with key "acme-test" that is "Not tested"
    And "Acme Capital"'s CKYC connection still holds a Digio service address and login
    And a CapHive super user "Priya" is signed in
    When I test the CKYC connection for "Acme Capital"
    Then the CKYC connection for "Acme Capital" has status "Connected"
    And CERSAI was called only at "https://testbed.ckycindia.in/Search/ckycverificationservice/verify"

  @rack_test
  Scenario: E4 A key pasted with Windows line endings
    Given a CapHive super user "Priya" is signed in
    When I add a direct CKYC connection for "Acme Capital" with key "acme-test with Windows line endings" and certificate "acme-test"
    Then the CKYC connection for "Acme Capital" is signed with "acme-test"
    When I test the CKYC connection for "Acme Capital"
    Then the CKYC connection for "Acme Capital" has status "Connected"

  @rack_test
  Scenario: E5 Each test takes the next request number
    Given "Acme Capital" has a direct "uat" CKYC connection with key "acme-test" that is "Not tested"
    And a CapHive super user "Priya" is signed in
    When I test the CKYC connection for "Acme Capital"
    And I test the CKYC connection for "Acme Capital"
    Then the requests to CERSAI carried the numbers "00000001, 00000002"

  @rack_test
  Scenario: E6 The test runs before CKYC is enabled
    Given "Acme Capital" has a direct "uat" CKYC connection with key "acme-test" that is "Not tested"
    And CKYC is off for "Acme Capital"
    And a CapHive super user "Priya" is signed in
    When I test the CKYC connection for "Acme Capital"
    Then the CKYC connection for "Acme Capital" has status "Connected"

  Scenario: E7 The development scrub empties the key
    Given "Acme Capital" has a direct "uat" CKYC connection with key "acme-test" that is "Connected"
    When the development PII scrub runs
    Then "Acme Capital"'s CKYC connection has no signing key and keeps its certificate

  @rack_test
  Scenario: E8 A fund name with HTML is shown as text
    Given a fund entity "<b>Acme</b>" with FI code "IN13820"
    And "<b>Acme</b>" has a direct "uat" CKYC connection with key "acme-test" that is "Not tested"
    And a CapHive super user "Priya" is signed in
    When I open the CKYC connection for "<b>Acme</b>"
    Then the page shows the text "<b>Acme</b>" and not its markup

  @ckyc
  Scenario: E9 A connection from before, without a key
    Given an entity with a fund and an investor exists
    And CKYC is enabled for the entity with a valid FI code
    And the entity's CKYC connection has no signing key
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    When I start a CKYC fetch with mobile "9820012345"
    Then the fetch fails with "CKYC isn't set up for this fund yet."
    And CERSAI was not called
    And the CKYC connection page of the entity says the signing key is not added

  @rack_test
  Scenario: X1 Key and certificate don't match
    Given a CapHive super user "Priya" is signed in
    When I add a direct CKYC connection for "Acme Capital" with key "stray-test" and certificate "acme-test"
    Then the page shows "The signing key does not match the signing certificate"
    And "Acme Capital" has no CKYC connection

  @rack_test
  Scenario: X2 No key
    Given a CapHive super user "Priya" is signed in
    When I add a direct CKYC connection for "Acme Capital" with key "none" and certificate "acme-test"
    Then the page shows "A CKYC connection needs the fund's signing key and certificate"
    And "Acme Capital" has no CKYC connection

  @rack_test
  Scenario: X3 No certificate
    Given a CapHive super user "Priya" is signed in
    When I add a direct CKYC connection for "Acme Capital" with key "acme-test" and certificate "none"
    Then the page shows "A CKYC connection needs the fund's signing key and certificate"
    And "Acme Capital" has no CKYC connection

  @rack_test
  Scenario: X4 A key that needs a passphrase
    Given a CapHive super user "Priya" is signed in
    When I add a direct CKYC connection for "Acme Capital" with key "acme-test behind a passphrase" and certificate "acme-test"
    Then the page shows "The signing key could not be read"
    And "Acme Capital" has no CKYC connection

  @rack_test
  Scenario: X5 An expired certificate
    Given a CapHive super user "Priya" is signed in
    When I add a direct CKYC connection for "Acme Capital" with key "acme-test" and certificate "acme-test, expired"
    Then the page shows "The signing certificate has expired"
    And "Acme Capital" has no CKYC connection

  @rack_test
  Scenario: X6 A fund without an FI code
    Given a fund entity "Beta Ventures" without an FI code
    And a CapHive super user "Priya" is signed in
    When I add a direct CKYC connection for "Beta Ventures" with key "acme-test" and certificate "acme-test"
    Then the page shows "Set the entity's FI code first"
    And "Beta Ventures" has no CKYC connection

  @rack_test
  Scenario: X7 A second connection is refused
    Given "Acme Capital" has a direct "uat" CKYC connection with key "acme-test" that is "Connected"
    And a CapHive super user "Priya" is signed in
    When I add a direct CKYC connection for "Acme Capital" with key "fund-test" and certificate "fund-test"
    Then the page shows "This entity already has a CKYC connection"

  @rack_test
  Scenario Outline: <id> Test connection when CERSAI answers "<answer>"
    Given "Acme Capital" has a direct "uat" CKYC connection with key "acme-test" that is "Not tested"
    And CERSAI answers searches with "<answer>"
    And a CapHive super user "Priya" is signed in
    When I test the CKYC connection for "Acme Capital"
    Then the CKYC connection for "Acme Capital" has status "Failed"
    And the connection test message is "<message>"

    Examples:
      | id  | answer                                                             | message                                                                                                                                                                                              |
      | X8  | Please configure your IP address.                                  | CERSAI doesn't accept CapHive's IP for this fund yet. The fund's CKYC admins must register it on the CKYC portal and approve it. [Please configure your IP address.]                                 |
      | X9  | The given IP does not match with the institution's registered IP.  | CERSAI doesn't accept CapHive's IP for this fund yet. The fund's CKYC admins must register it on the CKYC portal and approve it. [The given IP does not match with the institution's registered IP.] |
      | X10 | Digital signature cannot be verified                               | CERSAI couldn't verify the fund's signature. Check that the certificate approved on the CKYC portal is the one on this connection. [Digital signature cannot be verified]                            |
      | X11 | Public key not available in the server. Please upload key          | CERSAI couldn't verify the fund's signature. Check that the certificate approved on the CKYC portal is the one on this connection. [Public key not available in the server. Please upload key]       |
      | X12 | Institution does not exists                                        | CERSAI doesn't recognise the fund's FI code [Institution does not exists]                                                                                                                            |
      | X13 | Time difference should be less than 5 minutes                      | CERSAI refused the request time. CapHive's server clock needs checking.                                                                                                                              |

  @rack_test
  Scenario: X28 Test connection when the answer is not from CERSAI
    Given "Acme Capital" has a direct "uat" CKYC connection with key "acme-test" that is "Not tested"
    And CERSAI answers searches with a record signed by someone else
    And a CapHive super user "Priya" is signed in
    When I test the CKYC connection for "Acme Capital"
    Then the CKYC connection for "Acme Capital" has status "Failed"
    And the connection test message is "The answer could not be verified as coming from CERSAI"

  Scenario: E41 Test connection query budget
    Given "Acme Capital" has a direct "uat" CKYC connection with key "acme-test" that is "Not tested"
    And 3 other funds have CKYC connections
    When the connection test of "Acme Capital" runs
    Then it ran at most 8 database queries
    And the CKYC connection for "Acme Capital" has status "Connected"
