Feature: CKYC and KRA server check

  Each client's CKYC and KRA requests leave through tinyproxy on the client's own server. A job checks every server
  every 5 minutes and tells CapHive operations which client is down, and when it is back.
  Rules and worked examples: openspec/changes/archive/2026-12-24-ckyc-server-per-client/design.md

  Background:
    Given the CKYC app runs in the India region
    And the CKYC server check is set up
    And a fund entity "Acme Capital" with FI code "IN13819"
    And a fund entity "Exponentia" with FI code "IN13820"
    And "Acme Capital" has a CKYC connection on server "10.0.1.150" that is "Connected"
    And "Exponentia" has a CKYC connection on server "10.0.1.111" that is "Connected"

  # H7 — Happy path: every server answers
  Scenario: H7 Working servers send nothing
    When the CKYC server check runs 3 times
    Then ops got 0 "CKYC and KRA are" emails

  # E6 — Edge case: one failed check
  Scenario: E6 One failed check is not an outage
    Given CERSAI can't be reached through server "10.0.1.150"
    When the CKYC server check runs 1 times
    Then ops got 0 "CKYC and KRA are" emails

  # E7 — Edge case: a long outage
  Scenario: E7 A long outage emails ops once
    Given CERSAI can't be reached through server "10.0.1.150"
    When the CKYC server check runs 6 times
    Then ops got 1 "CKYC and KRA are unreachable" emails

  # E8 — Edge case: the server comes back
  Scenario: E8 Ops are told when a client's server is back
    Given CERSAI can't be reached through server "10.0.1.150"
    And the CKYC server check runs 2 times
    When CERSAI can be reached through server "10.0.1.150"
    And the CKYC server check runs 2 times
    Then ops got 1 "CKYC and KRA are reachable again for Acme Capital" emails
    And ops got 0 "CKYC and KRA are reachable again for Exponentia" emails

  # E9 — Edge case: a client's two connections are one server
  Scenario: E9 A server on both of a client's connections is checked once
    Given "Acme Capital" has a KRA connection on server "10.0.1.150" that is "Connected"
    When the CKYC server check runs 1 times
    Then server "10.0.1.150" was checked 1 time

  # E10 — Edge case: failures that are not in a row
  Scenario: E10 Failures that are not in a row are not an outage
    Given CERSAI can't be reached through server "10.0.1.150"
    And the CKYC server check runs 1 times
    And CERSAI can be reached through server "10.0.1.150"
    And the CKYC server check runs 1 times
    And CERSAI can't be reached through server "10.0.1.150"
    When the CKYC server check runs 1 times
    Then ops got 0 "CKYC and KRA are" emails

  # X10 — Error: the email names the client whose server is down
  Scenario: X10 A server down emails ops with the client and the server
    Given CERSAI can't be reached through server "10.0.1.150"
    When the CKYC server check runs 2 times
    Then ops got 1 "CKYC and KRA are unreachable for Acme Capital" emails
    And the "CKYC and KRA are unreachable for Acme Capital" email says "10.0.1.150"
    And ops got 0 "CKYC and KRA are unreachable for Exponentia" emails
