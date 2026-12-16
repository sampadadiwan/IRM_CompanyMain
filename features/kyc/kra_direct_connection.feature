@kra-http @kyc
Feature: KRA direct to CVL: a fund's connection and its test
  CapHive staff save the fund's own login at CVL KRA and test it with one login call.

  Background:
    Given CVL is faked
    And the CKYC app runs in the India region
    And a fund entity "Example Growth Fund I" with FI code "IN13819"

  # H1 — add and test
  @rack_test
  Scenario: H1 Support adds a connection and tests it
    Given a CapHive super user "Priya" is signed in
    When I add a KRA connection for "Example Growth Fund I"
    Then the KRA connection for "Example Growth Fund I" has status "Not tested"
    And a "kra_connection.changed" security event is recorded for "Example Growth Fund I" with change "created"
    When I test the KRA connection for "Example Growth Fund I"
    Then the KRA connection for "Example Growth Fund I" has status "Connected"
    And the page shows "Connected"
    And CVL was called only to log in, at "https://api.kracvl.com/int/api/GetToken"
    And the token from CVL is stored encrypted

  # E1 — second connection
  @rack_test
  Scenario: E1 A second connection for the fund is refused
    Given "Example Growth Fund I" has a KRA connection that is "Connected"
    And a CapHive super user "Priya" is signed in
    When I add a KRA connection for "Example Growth Fund I"
    Then the page shows "This entity already has a KRA connection"
    And there is 1 KRA connection

  # E2 — secrets stay hidden
  @rack_test
  Scenario: E2 Secrets are never shown back and a blank one keeps the saved value
    Given "Example Growth Fund I" has a KRA connection that is "Connected"
    And a CapHive super user "Priya" is signed in
    Then the KRA secrets are on none of the admin pages or audits of "Example Growth Fund I"'s connection
    And the KRA secrets are stored encrypted
    When I change only the POS code of "Example Growth Fund I"'s KRA connection to "POS0002"
    Then "Example Growth Fund I"'s KRA connection has POS code "POS0002" and its saved secrets
    When I test the KRA connection for "Example Growth Fund I"
    Then the CVL log lines name the step and hold none of the KRA secrets

  # E3 — credential edit resets
  @rack_test
  Scenario: E3 Changing the password needs a new test
    Given "Example Growth Fund I" has a KRA connection that is "Connected"
    And "Example Growth Fund I"'s KRA connection holds a token
    And a CapHive super user "Priya" is signed in
    When I change the password of "Example Growth Fund I"'s KRA connection
    Then the KRA connection for "Example Growth Fund I" has status "Not tested"
    And "Example Growth Fund I"'s KRA connection holds no token

  # E8 — bad encryption key
  @rack_test
  Scenario: E8 An encryption key of the wrong length is refused
    Given a CapHive super user "Priya" is signed in
    When I add a KRA connection for "Example Growth Fund I" with a 10-byte encryption key
    Then the page shows "isn't a usable key. Paste the AES key exactly as CVL sent it."
    And there are 0 KRA connections

  # X1 — not a super user
  @rack_test
  Scenario: X1 A fund admin can't open or change KRA connections
    Given "Example Growth Fund I" has a KRA connection that is "Failed"
    And a company admin of "Example Growth Fund I" is signed in
    Then every KRA connection page and action of "Example Growth Fund I" is refused
    And the KRA connection for "Example Growth Fund I" has status "Failed"
    And CVL was not called

  # X2 — IP not whitelisted
  @rack_test
  Scenario: X2 CVL refuses the IP
    Given "Example Growth Fund I" has a KRA connection that is "Not tested"
    And CVL refuses the login with "WEBERR-029"
    And a CapHive super user "Priya" is signed in
    When I test the KRA connection for "Example Growth Fund I"
    Then the KRA connection for "Example Growth Fund I" has status "Failed"
    And the KRA test message is "CVL doesn't accept CapHive's IP for this user. Add it to the user's whitelisted IPs on CVL's site."

  # X3 — login refused
  @rack_test
  Scenario: X3 CVL refuses the login
    Given "Example Growth Fund I" has a KRA connection that is "Not tested"
    And CVL refuses the login with "WEBERR-001"
    And a CapHive super user "Priya" is signed in
    When I test the KRA connection for "Example Growth Fund I"
    Then the KRA connection for "Example Growth Fund I" has status "Failed"
    And the KRA test message is "CVL refused the login. Check the username, POS code and password."

  # X4 — CVL down at test
  @rack_test
  Scenario: X4 CVL does not answer the test
    Given "Example Growth Fund I" has a KRA connection that is "Connected"
    And CVL does not answer the login
    And a CapHive super user "Priya" is signed in
    When I test the KRA connection for "Example Growth Fund I"
    Then the KRA connection for "Example Growth Fund I" has status "Failed"
    And the KRA test message is "CVL is not responding. Please try again later."
