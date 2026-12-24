@ckyc-http @kra-http @kyc
Feature: CKYC and KRA go through the client's own server
  CERSAI and CVL answer only the IP a client whitelisted. Each client has its own server, and its CKYC and KRA
  requests leave through that server and no other.
  Rules and worked examples: openspec/changes/archive/2026-12-24-ckyc-server-per-client/design.md

  Background:
    Given CVL is faked
    And CERSAI's CKYC service is faked
    And the CKYC app runs in the India region
    And a fund entity "Acme Capital" with FI code "IN13819"
    And a fund entity "Exponentia" with FI code "IN13820"

  # H1 — Happy path: CKYC connection saved
  @rack_test
  Scenario: H1 A CKYC connection is saved with the client's server
    Given a CapHive super user "Meera" is signed in
    When I save a direct CKYC connection for "Acme Capital" with server IP "10.0.1.150"
    Then "Acme Capital"'s CKYC connection is on server "10.0.1.150"
    And the page shows "10.0.1.150"

  # H2 — Happy path: KRA connection saved
  @rack_test
  Scenario: H2 A KRA connection is saved with the client's server
    Given "Acme Capital" has a CKYC connection on server "10.0.1.150" that is "Connected"
    And a CapHive super user "Meera" is signed in
    When I save a KRA connection for "Acme Capital" with server IP "10.0.1.150"
    Then "Acme Capital"'s KRA connection is on server "10.0.1.150"
    And "Acme Capital"'s CKYC connection has status "Connected"

  # H3 — Happy path: CKYC lookup goes through the client's server
  Scenario: H3 A CKYC search goes through the client's server
    Given "Acme Capital" has a CKYC connection on server "10.0.1.150" that is "Connected"
    And "Exponentia" has a CKYC connection on server "10.0.1.111" that is "Connected"
    When a CKYC search runs for "Acme Capital"
    Then every request to "www.ckycindia.in" was opened through "10.0.1.150" port 8888

  # H4 — Happy path: KRA lookup goes through the client's server
  Scenario: H4 A KRA lookup goes through the client's server
    Given "Acme Capital" has a KRA connection on server "10.0.1.150" that is "Connected"
    And "Exponentia" has a KRA connection on server "10.0.1.111" that is "Connected"
    When a KRA lookup runs for "Acme Capital"
    Then every request to "api.kracvl.com" was opened through "10.0.1.150" port 8888

  # H5 — Happy path: the CKYC connection test goes through the client's server
  Scenario: H5 Testing a CKYC connection goes through the client's server
    Given "Acme Capital" has a CKYC connection on server "10.0.1.150" that is "Not tested"
    When the CKYC connection of "Acme Capital" is tested
    Then every request to "www.ckycindia.in" was opened through "10.0.1.150" port 8888

  # H6 — Happy path: the KRA connection test goes through the client's server
  Scenario: H6 Testing a KRA connection goes through the client's server
    Given "Acme Capital" has a KRA connection on server "10.0.1.150" that is "Not tested"
    When the KRA connection of "Acme Capital" is tested
    Then every request to "api.kracvl.com" was opened through "10.0.1.150" port 8888
    And "Acme Capital"'s KRA connection has status "Connected"

  # E1 — Edge case: moving the server needs a new test
  @rack_test
  Scenario: E1 A tested connection moved to another server is not tested
    Given "Acme Capital" has a CKYC connection on server "10.0.1.150" that is "Connected"
    And a CapHive super user "Meera" is signed in
    When I change the server of "Acme Capital"'s CKYC connection to "10.0.1.162"
    Then "Acme Capital"'s CKYC connection is on server "10.0.1.162"
    And "Acme Capital"'s CKYC connection has status "Not tested"
    And a "ckyc_connection.changed" security event is recorded for "Acme Capital" with change "server"

  # E2 — Edge case: one edit moves both of the client's connections
  @rack_test
  Scenario Outline: E2 Moving one of a client's connections moves the other
    Given "Acme Capital" has a CKYC connection on server "10.0.1.150" that is "Connected"
    And "Acme Capital" has a KRA connection on server "10.0.1.150" that is "Connected"
    And a CapHive super user "Meera" is signed in
    When I change the server of "Acme Capital"'s <edited> connection to "10.0.1.162"
    Then "Acme Capital"'s CKYC connection is on server "10.0.1.162"
    And "Acme Capital"'s KRA connection is on server "10.0.1.162"
    And "Acme Capital"'s CKYC connection has status "Not tested"
    And "Acme Capital"'s KRA connection has status "Not tested"
    And a "<followed event>" security event is recorded for "Acme Capital" with change "server"
    And the move of "Acme Capital"'s <followed> connection from "10.0.1.150" to "10.0.1.162" is audited

    Examples:
      | edited | followed | followed event         |
      | CKYC   | KRA      | kra_connection.changed |
      | KRA    | CKYC     | ckyc_connection.changed |

  # E3 — Edge case: a save that doesn't touch the server
  @rack_test
  Scenario: E3 Saving a tested connection unchanged keeps it connected
    Given "Acme Capital" has a CKYC connection on server "10.0.1.150" that is "Connected"
    And "Exponentia" already shares server "10.0.1.150" from before this change
    And a CapHive super user "Meera" is signed in
    When I save "Acme Capital"'s CKYC connection without changing anything
    Then the page shows "successfully updated"
    And "Acme Capital"'s CKYC connection has status "Connected"

  # E4 — Edge case: existing connections get today's server at deploy
  Scenario: E4 Connections that exist at deploy are given today's server
    Given "Acme Capital" has a CKYC connection from before servers were recorded, that is "Connected"
    And "Acme Capital" has a KRA connection from before servers were recorded, that is "Failed"
    When the server backfill runs with the environment's proxy at "http://10.0.1.111:8888"
    Then "Acme Capital"'s CKYC connection is on server "10.0.1.111"
    And "Acme Capital"'s KRA connection is on server "10.0.1.111"
    And "Acme Capital"'s CKYC connection has status "Connected"
    And "Acme Capital"'s KRA connection has status "Failed"

  # E5 — Edge case: the old environment-wide setting decides nothing
  Scenario: E5 The environment's proxy setting is ignored
    Given the environment's proxy setting is "http://10.9.9.9:8888"
    And "Acme Capital" has a CKYC connection on server "10.0.1.150" that is "Connected"
    When a CKYC search runs for "Acme Capital"
    Then every request to "www.ckycindia.in" was opened through "10.0.1.150" port 8888

  # X1 — Error: CKYC without a server
  @rack_test
  Scenario: X1 A CKYC connection without a server IP is not saved
    Given a CapHive super user "Meera" is signed in
    When I save a direct CKYC connection for "Acme Capital" with server IP ""
    Then the page shows "Enter the client's server IP"
    And "Acme Capital" has no CKYC connection

  # X2 — Error: KRA without a server
  @rack_test
  Scenario: X2 A KRA connection without a server IP is not saved
    Given a CapHive super user "Meera" is signed in
    When I save a KRA connection for "Acme Capital" with server IP ""
    Then the page shows "Enter the client's server IP"
    And there are 0 KRA connections

  # X3 — Error: not a private IP
  @rack_test
  Scenario Outline: X3 A value that is not a private IP is refused
    Given a CapHive super user "Meera" is signed in
    When I save a direct CKYC connection for "Acme Capital" with server IP "<value>"
    Then the page shows "<message>"
    And "Acme Capital" has no CKYC connection

    Examples:
      | value           | message                                                               |
      | 13.207.139.133  | That looks like a public IP. Enter the server's private IP, like 10.0.x.x |
      | 169.254.169.254 | That looks like a public IP. Enter the server's private IP, like 10.0.x.x |
      | acme-server     | Enter an IP address, like 10.0.x.x                                  |
      | 10.0.1.999      | Enter an IP address, like 10.0.x.x                                  |

  # X4 — Error: another client's server
  @rack_test
  Scenario Outline: X4 Another client's server is refused
    Given "Exponentia" has a <theirs> connection on server "10.0.1.111" that is "Connected"
    And a CapHive super user "Meera" is signed in
    When I save a direct CKYC connection for "Acme Capital" with server IP "10.0.1.111"
    Then the page shows "This server belongs to another client"
    And "Acme Capital" has no CKYC connection

    Examples:
      | theirs |
      | CKYC   |
      | KRA    |

  # X5 — Error: the client's two connections must name one server
  @rack_test
  Scenario: X5 A new connection on a different server from the client's other one is refused
    Given "Acme Capital" has a CKYC connection on server "10.0.1.150" that is "Connected"
    And a CapHive super user "Meera" is signed in
    When I save a KRA connection for "Acme Capital" with server IP "10.0.1.151"
    Then the page shows "This client's CKYC connection uses 10.0.1.150"
    And there are 0 KRA connections
    And "Acme Capital"'s CKYC connection is on server "10.0.1.150"

  # X6 — Error: only CapHive super users set the server
  @rack_test
  Scenario: X6 A fund admin can't set or change a client's server
    Given "Acme Capital" has a KRA connection on server "10.0.1.150" that is "Connected"
    And a company admin of "Acme Capital" is signed in
    When they submit server IP "10.0.1.162" for "Acme Capital"'s connections
    Then "Acme Capital" has no CKYC connection
    And "Acme Capital"'s KRA connection is on server "10.0.1.150"
    And "Acme Capital"'s KRA connection has status "Connected"

  # X7 — Error: a CKYC connection with no server makes no call
  Scenario: X7 CKYC is not usable without a server
    Given "Acme Capital" has a CKYC connection on server "10.0.1.150" that is "Connected"
    And "Acme Capital"'s CKYC connection has lost its server
    When a CKYC search runs for "Acme Capital"
    Then the search is refused with "CKYC isn't set up for this fund yet."
    And no request left for "www.ckycindia.in"

  # X8 — Error: a KRA connection with no server makes no call, at CVL or through Digio
  Scenario: X8 KRA is not usable without a server
    Given "Acme Capital" has a KRA connection on server "10.0.1.150" that is "Connected"
    And "Acme Capital"'s KRA connection has lost its server
    When a KRA lookup runs for "Acme Capital"
    Then the KRA lookup is refused with "KRA isn't set up for this fund yet."
    And no request left for "api.kracvl.com"

  # X9 — Error: one client's server down is that client's outage only
  Scenario: X9 One client's server down leaves the other client working
    Given "Acme Capital" has a CKYC connection on server "10.0.1.150" that is "Connected"
    And "Exponentia" has a CKYC connection on server "10.0.1.111" that is "Connected"
    And the server "10.0.1.150" refuses connections
    When a CKYC search runs for "Acme Capital"
    Then the search fails because the registry is not responding
    When a CKYC search runs for "Exponentia"
    Then the search finds the investor's record
