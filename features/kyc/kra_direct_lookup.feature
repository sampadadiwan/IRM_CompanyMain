@kyc @kra-http
Feature: KRA direct to CVL: looking up an investor
  A fund with a tested CVL login is looked up at CVL with the KYC's PAN and date of birth. Every other fund stays on Digio.

  Background:
    Given an entity with a fund and an investor exists
    And only KRA is enabled for the entity
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And the fund has a tested KRA connection
    And Digio's KRA fetch is being counted

  # H2 — CVL-held record
  @rack_test
  Scenario: H2 A record held by CVL, with its calls saved for support only
    Given CVL holds the record with status "007"
    And CVL's inquiry names the PAN holder "INQUIRY ONLY NAME"
    When I open the KRA step for the KYC
    Then CVL was asked who holds PAN "ABCDE1234F"
    And CVL was asked for the record at "CVLKRA" with date "16/08/1985"
    And Digio's KRA fetch was not called
    And the KRA answer is validated as "Validated" for "Rahul K Mehta"
    And the KRA call log holds the inquiry naming "INQUIRY ONLY NAME" and the fetch, and no login or secret
    And the KRA data page in debug mode shows none of the call log
    And the KRA data as JSON has none of the call log
    And the investor sees none of the call log in debug mode or as JSON
    And support sees both CVL calls in debug mode and as JSON

  # H3 — NDML-held record
  @rack_test
  Scenario: H3 A record held by NDML
    Given CVL holds the record with status "107"
    When I open the KRA step for the KYC
    Then CVL was asked for the record at "NDML" with date "16/08/1985"
    And the KRA answer is validated as "Validated (held by NDML)" for "Rahul K Mehta"

  # H4 — review and apply
  @rack_test
  Scenario: H4 A CVL answer is reviewed and applied like a Digio one
    Given the KYC has name "Rahul Mehta", permanent address "" and correspondence address ""
    And CVL holds the record with status "007"
    When I open the KRA step for the KYC
    Then I see the field review with columns "Current KYC, KRA"
    When I click the "Use selected" button
    Then I should see the message "Investor kyc was successfully updated"
    And the KYC name is still "Rahul Mehta"
    And the KYC's addresses are CVL's "12 Lake View, Andheri, Mumbai, Maharashtra, India - 400053"

  # H5 — one login a day
  @rack_test
  Scenario: H5 Two lookups share one login
    Given CVL holds the record with status "007"
    When I open the KRA step for the KYC
    And I look up KRA for another KYC with PAN "ABCDE1234G"
    Then CVL was asked for a token 1 time
    And CVL was asked for 2 records

  # E4 — not tested or failed
  @rack_test
  Scenario: E4 A connection that is not Connected leaves the fund on Digio
    Given another fund has a tested KRA connection
    Then a KRA lookup goes to Digio while the fund's connection is "Not tested"
    And a KRA lookup goes to Digio while the fund's connection is "Failed"
    And CVL was not called

  # E5 — UAT in production
  @rack_test
  Scenario: E5 A UAT connection is never used in production
    Given the fund's KRA connection is for UAT and UAT is allowed
    And CVL holds the record with status "007"
    Then a KRA lookup in production goes to Digio
    And CVL was not called

  # E6 — no service provider
  @rack_test
  Scenario: E6 A connected fund needs no KRA service provider
    Given the fund has no KRA service provider
    And CVL holds the record with status "007"
    When I open the KRA step for the KYC
    Then the KRA answer is validated as "Validated" for "Rahul K Mehta"
    And KRA can be switched on for the fund without a service provider

  # E7 — token revoked
  @rack_test
  Scenario: E7 A token CVL no longer takes is renewed once
    Given the fund's KRA connection holds the token "stale-token"
    And CVL holds the record with status "007"
    And CVL rejects the next inquiry's token
    When I open the KRA step for the KYC
    Then CVL was asked for a token 1 time
    And the inquiries carried the tokens "stale-token" and then the new one
    And the KRA answer is validated as "Validated" for "Rahul K Mehta"

  # E9 — company
  @rack_test
  Scenario: E9 A company is looked up with its date of incorporation
    Given the KYC is a company incorporated on "14/06/2011"
    And CVL holds the record with status "307"
    When I open the KRA step for the KYC
    Then CVL was asked for the record at "CAMS" with date "14/06/2011"

  # E10 — unknown state code
  @rack_test
  Scenario: E10 A state code we have no name for is shown as CVL sent it
    Given CVL holds the record with status "007" and permanent state code "099"
    When I open the KRA step for the KYC
    Then the KRA permanent address is "12 Lake View, Andheri, Mumbai, 099, India - 400053"

  # E11 — reuse
  @rack_test
  Scenario: E11 A validated answer is shown again without calling CVL
    Given CVL holds the record with status "007"
    When I open the KRA step for the KYC
    And the KRA answer is 5 minutes old
    And I open the KRA step for the KYC
    Then CVL was asked for 1 record
    And I see the field review with columns "Current KYC, KRA"

  # X5 — nothing usable
  @rack_test
  Scenario: X5 No record, an invalid PAN, a wrong date of birth and a record on hold are each explained
    Then a KRA lookup where CVL reports status "005" shows "No KRA record was found for PAN ABCDE1234F"
    And CVL was asked for 0 records
    And a KRA lookup where CVL reports status "999" shows "KRA says PAN ABCDE1234F isn't a valid PAN"
    And CVL was asked for 0 records
    And a KRA lookup where CVL holds status "103" shows "KRA has a record for PAN ABCDE1234F, but its status is On Hold (held by NDML), code 103"
    And nothing from the KRA answer can be copied to the KYC
    And a KRA lookup where CVL refuses the fetch with "WEBERR-012" shows "KRA found PAN ABCDE1234F, but the date of birth doesn't match"
    And support sees the request, the inquiry answer and CVL's "WEBERR-012" in debug mode
    And re-opening the KRA step shows "KRA found PAN ABCDE1234F, but the date of birth doesn't match" without calling CVL

  # X6 — wrong person's record
  @rack_test
  Scenario: X6 A record for another PAN is neither shown nor kept
    Given CVL answers the fetch with the record of PAN "ZZZZZ9999Z"
    When I open the KRA step for the KYC
    Then I should see the message "The KRA registry isn't responding right now"
    And nothing of the record for PAN "ZZZZZ9999Z" is stored

  # X7 — account refused twice
  @rack_test
  Scenario: X7 A refusal of the fund's account is explained and emailed to support once a day
    Given CVL refuses the fetch with "WEBERR-013"
    When I open the KRA step for the KYC
    Then I should see the message "KRA isn't working for this fund right now because of its KRA account. CapHive support has been told."
    And the KRA answer is recorded as "Not Configured"
    When I open the KRA step for the KYC
    Then I should see the message "KRA isn't working for this fund right now because of its KRA account. CapHive support has been told."
    And CVL was asked for 2 records
    And support was emailed once about "WEBERR-013", with nothing about the investor
    And the KRA data page explains "Not Configured" as a problem with the fund's KRA account

  # X8 — garbage or silence
  @rack_test
  Scenario: X8 An unreadable answer and a time-out both say the registry isn't responding
    Then a KRA lookup where CVL answers junk shows "The KRA registry isn't responding right now. Please try again in a few minutes, or continue without it."
    And a KRA lookup where CVL times out shows "The KRA registry isn't responding right now. Please try again in a few minutes, or continue without it."
    And the KRA call log ends with a time-out at "GetPanStatus"
