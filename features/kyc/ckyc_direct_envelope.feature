@ckyc-http @kyc
Feature: CKYC direct to CERSAI - sealing and opening
  Requests are encrypted to CERSAI and signed with the fund's key; answers are checked and decrypted.
  Rules and worked examples: openspec/changes/archive/2026-12-24-ckyc-direct-cersai-1-3/business-rules.md

  Scenario: H18 Golden signature
    When the fixed CERSAI search request is signed with the key "acme-test"
    Then its signature value is the one xmlsec1 produced
    And the signed request verifies with the certificate "acme-test"

  Scenario: H19 Our signature verifies
    Given CERSAI is faked
    When a sealed search for PAN "ABCDE1234F" signed with "acme-test" is posted to CERSAI
    Then CERSAI verified the request with the certificate "acme-test"
    And CERSAI's answer carries a record

  Scenario: H20 Envelope opens at CERSAI
    Given CERSAI is faked
    When a sealed search for PAN "ABCDE1234F" signed with "acme-test" is posted to CERSAI
    Then CERSAI read the PAN "ABCDE1234F" from the sealed details
    And the posted request does not contain "ABCDE1234F"

  Scenario: H21 Signed answer opened
    Given CERSAI is faked
    When a sealed search for PAN "ABCDE1234F" signed with "acme-test" is posted to CERSAI
    And CERSAI's answer is read with the key "acme-test"
    Then the answer is signed by CERSAI
    And the opened answer holds the record "INHELN17011111"

  Scenario: E30 Fresh session key
    Given CERSAI is faked
    When a sealed search for PAN "ABCDE1234F" signed with "acme-test" is posted to CERSAI
    And a sealed search for PAN "ABCDE1234F" signed with "acme-test" is posted to CERSAI
    Then the two requests carry different session keys and different sealed details

  Scenario: E31 Time in IST
    Given CERSAI is faked
    And the server clock reads "2026-12-16 06:09:58 UTC"
    When a sealed search for PAN "ABCDE1234F" signed with "acme-test" is posted to CERSAI
    Then CERSAI read the request time "16-12-2026 11:39:58" from the sealed details

  Scenario: E32 XML characters escaped
    Given CERSAI is faked
    When a sealed search for PAN "A&B <Traders>" signed with "acme-test" is posted to CERSAI
    Then CERSAI verified the request with the certificate "acme-test"
    And CERSAI read the PAN "A&B <Traders>" from the sealed details

  Scenario: E33 Change after signing
    Given CERSAI is faked
    When a sealed search is signed with "acme-test", changed by one space and posted to CERSAI
    Then CERSAI answers "Digital signature cannot be verified"
