Feature: CKYC proxy check

  CKYC lookups reach CERSAI through tinyproxy on the CKYC host. A job checks it every 5 minutes and tells CapHive
  operations when it is down and when it is back.

  Background:
    Given the CKYC proxy check is set up

  Scenario: Working proxy sends nothing
    When the CKYC proxy check runs 3 times
    Then ops got 0 "CKYC is unreachable" emails
    And ops got 0 "CKYC is reachable again" emails

  Scenario: One failed check is not an outage
    Given CERSAI can't be reached through the CKYC proxy
    When the CKYC proxy check runs 1 times
    Then ops got 0 "CKYC is unreachable" emails

  Scenario: Two failed checks in a row email ops
    Given CERSAI can't be reached through the CKYC proxy
    When the CKYC proxy check runs 2 times
    Then ops got 1 "CKYC is unreachable" emails

  Scenario: A long outage emails ops once
    Given CERSAI can't be reached through the CKYC proxy
    When the CKYC proxy check runs 6 times
    Then ops got 1 "CKYC is unreachable" emails

  Scenario: Ops are told when it is back
    Given CERSAI can't be reached through the CKYC proxy
    And the CKYC proxy check runs 2 times
    When CERSAI can be reached through the CKYC proxy
    And the CKYC proxy check runs 2 times
    Then ops got 1 "CKYC is reachable again" emails

  Scenario: Failures that are not in a row are not an outage
    Given CERSAI can't be reached through the CKYC proxy
    And the CKYC proxy check runs 1 times
    And CERSAI can be reached through the CKYC proxy
    And the CKYC proxy check runs 1 times
    And CERSAI can't be reached through the CKYC proxy
    When the CKYC proxy check runs 1 times
    Then ops got 0 "CKYC is unreachable" emails
    And ops got 0 "CKYC is reachable again" emails

  Scenario: No proxy configured, nothing is checked
    Given no CKYC proxy is configured
    When the CKYC proxy check runs 3 times
    Then no connection to CERSAI was tried
    And ops got 0 "CKYC is unreachable" emails
