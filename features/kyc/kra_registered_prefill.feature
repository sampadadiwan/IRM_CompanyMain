@kyc @kra-http
Feature: KRA records that are Registered can fill a KYC, marked as not validated

  Worked examples: openspec/changes/kra-registered-prefill/design.md#worked-examples

  Background:
    Given an entity with a fund and an investor exists
    And only KRA is enabled for the entity
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And the fund has a tested KRA connection
    And KRA lookups run for real

  # H1 — Happy path: a record NDML holds as Registered is shown with the badge and fills the KYC
  @rack_test
  Scenario: H1 A Registered record held by NDML is reviewed and applied
    Given the KYC has name "Rahul Mehta", permanent address "" and correspondence address ""
    And CVL holds a record with status "102"
    When I open the KRA step for the KYC
    Then I should see the message "KRA record found, not validated"
    And I should see the message "KRA has a record for PAN ABCDE1234F, but it is Registered (held by NDML), not Validated. You can use its details to fill the KYC. Check them with the investor, who may have to complete their KYC again for this fund."
    And the KRA field review marks the KRA column "Registered, not validated"
    And there is no "Try again" button
    When I click the "Use selected" button
    Then I should see the message "Investor kyc was successfully updated"
    And the KYC name is still "Rahul Mehta"
    And the KYC's addresses are CVL's "12 Lake View, Andheri, Mumbai, Maharashtra, India - 400053"

  # H2 — Happy path: beside a CKYC record, only the KRA column is marked
  @rack_test
  Scenario: H2 The review screen marks the KRA column and not the CKYC one
    Given CKYC and KRA are enabled for the entity with a valid FI code
    And the KYC has a Registered KRA answer stored 2 days ago
    And the KYC has CKYC data with name "CKYC NAME", permanent address "20 CKYC Road" and correspondence address "21 CKYC Lane"
    When I open the CKYC and KRA comparison for the KYC
    Then the KRA field review marks the KRA column "Registered, not validated"
    And the CKYC column of the field review is not marked

  # H3 — Happy path: a record fetched before this behaviour existed needs no new lookup
  @rack_test
  Scenario: H3 A Registered answer stored before the change is shown without calling CVL
    Given the KYC has a Registered KRA answer stored 2 days ago
    When I open the KRA data page
    Then the KRA status badge reads "Registered, not validated"
    And I should see the message "Registered (held by NDML)"
    And I should see the message "Rahul K Mehta"
    And I should see the message "12 Lake View, Andheri, Mumbai, Maharashtra, India - 400053"
    When I open the CKYC and KRA comparison for the KYC
    Then the KRA field review marks the KRA column "Registered, not validated"
    And CVL was not called

  # H4 — Happy path: an API caller still reads a Registered record as not validated
  @rack_test
  Scenario: H4 An API lookup that finds a Registered record answers as failed
    Given CVL holds a record with status "102"
    When an API caller requests a KRA lookup for the KYC
    Then the API answers 422 "kra_failed" mentioning "it is Registered (held by NDML), not Validated"

  # E1 — Edge case: CVL holds the record itself
  @rack_test
  Scenario: E1 A Registered record held by CVL
    Given CVL holds a record with status "002"
    When I open the KRA step for the KYC
    Then I should see the message "but it is Registered, not Validated"
    And the KRA field review marks the KRA column "Registered, not validated"

  # E2 — Edge case: no other state, and no record fetched through Digio, becomes usable
  @rack_test
  Scenario: E2 Records in any other state stay hidden
    Then a KRA record with status "101" offers nothing to copy
    And a KRA record with status "103" offers nothing to copy
    And a KRA record with status "104" offers nothing to copy
    And a KRA record with status "106" offers nothing to copy
    And a stored Digio KRA record with code "002" offers nothing to copy

  # E3 — Edge case: the reuse window holds, and a Validated record is not marked
  @rack_test
  Scenario: E3 A Registered answer is shown again without a call, and a Validated one has no badge
    Given CVL holds a record with status "102"
    When I open the KRA step for the KYC
    And the KRA answer is 5 minutes old
    And I open the KRA step for the KYC
    Then CVL was asked for 1 record
    And I should see the message "KRA record found, not validated"
    Given CVL holds a record with status "107"
    When I look up KRA for another KYC with PAN "ABCDE1234G"
    Then I should see the message "KRA record found"
    And nothing on the page says "not validated"

  # E4 — Edge case: the fill lock applies to a Registered record, on screen and by a direct request
  @kra @investor
  Scenario: E4 An investor can't replace their filled-in details with a Registered record
    Given the investor has a verified user with KYC permissions
    And the KYC has name "Old Name", permanent address "1 Old Road" and correspondence address "2 Old Lane"
    And the KYC has a Registered KRA answer stored 5 minutes ago
    And I log out
    When I log in as the investor user
    And I open the KRA step for the KYC
    Then the "Use selected" button is disabled
    When the investor sends Use selected for KRA directly
    Then I should see the message "already filled in"
    And the KYC's name and addresses are unchanged

  # E5 — Edge case: CKYC registration details take nothing from a record that isn't validated
  @rack_test
  Scenario: E5 CKYC registration details are not filled from a Registered record
    Given the KYC has a Registered KRA answer stored 2 days ago
    Then the KYC's CKYC registration details take nothing from KRA

  # X1 — Error case: the answer is logged by status, not as an unknown error, and without the PAN
  @rack_test
  Scenario: X1 A Registered answer is logged with its status and code
    Given CVL holds a record with status "102"
    And the KRA log lines are being collected
    When I open the KRA step for the KYC
    Then the KRA log names status "Registered (held by NDML)" and code "102", without "Unknown error" or the PAN

  # X2 — Error case: a re-fetch that can't reach CVL is not announced as a record found
  @rack_test
  Scenario: X2 A re-fetch that times out says the registry isn't responding
    Given the KYC has a Registered KRA answer stored 7 hours ago
    And CVL does not answer the inquiry
    When I open the KRA step for the KYC
    Then I should see the message "The KRA registry isn't responding right now"
    And nothing on the page says "KRA record found, not validated"
