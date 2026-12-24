@ckyc-http @kyc
Feature: CKYC 1.0 direct to CERSAI: how the request travels

  CERSAI answers only the IP a fund registered, so production sends through a proxy on the CKYC host. TLS still runs
  from the app to CERSAI. Rules and worked examples: openspec/changes/archive/2026-12-24-ckyc-direct-cersai-1-3/business-rules.md § 5

  Background:
    Given an entity with a fund and an investor exists
    And CKYC is enabled for the entity with a valid FI code
    And CERSAI's CKYC service is faked
    And the investor has an unverified KYC with PAN "ABCDE1234F"

  Scenario: E38 The request goes through the proxy
    Given the fund's CKYC server is "10.9.9.9"
    When the CKYC search of the KYC runs
    Then the CERSAI connection to "www.ckycindia.in" was opened through "10.9.9.9" port 8888
    And CERSAI was asked for 1 search

  Scenario: E39 TLS 1.3 only, with the certificate checked
    When the CERSAI connection for a live search is prepared
    Then it accepts nothing older than TLS 1.3 and verifies the server's certificate

  Scenario: E40 A timed-out search is not retried
    Given the CKYC registry search answers with a timeout
    When the CKYC search of the KYC runs
    Then CERSAI was asked for 1 search

  Scenario: X32 Test connection when CERSAI doesn't answer
    Given the CKYC registry search answers with a timeout
    When the connection test of the fund runs
    Then the fund's connection test failed with "CERSAI is not responding. Please try again later."

  @ckyc
  Scenario Outline: <id> A lookup when <case>
    Given CERSAI's search is answered with HTTP <status> and the body "<body>"
    When I start a CKYC fetch with mobile "9820012345"
    Then the fetch fails with "The CKYC registry isn't responding right now. Please try again in a few minutes, or continue without it."
    And the CKYC data status is "Unavailable"
    And no exception text is shown to the user

    Examples:
      | id  | case                         | status | body                                |
      | X33 | the proxy refuses it         | 403    | <html><body>Forbidden</body></html> |
      | X34 | CERSAI answers a 500         | 500    | Internal Server Error               |
      | X35 | the answer is not XML at all | 200    | OK                                  |
