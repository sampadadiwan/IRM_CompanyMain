@ckyc-http @kyc
Feature: CKYC 1.0 lookup by PAN, mobile and OTP

  The live CKYC: Digio's v1.3 API, asked with the PAN, an OTP sent to the investor's registered mobile.
  Rules and worked examples: openspec/changes/restore-ckyc-1-0/business-rules.md

  Background:
    Given an entity with a fund and an investor exists

  @ckyc
  Scenario: KRA off
    Given CKYC is enabled for the entity with a valid FI code
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    When a CKYC fetch has sent an OTP to "9820012345"
    Then the OTP screen names the mobile "••••••2345"
    And the KYC has no KRA data

  @ckyc @kra
  Scenario: Formatted number accepted
    Given CKYC and KRA are enabled for the entity with a valid FI code
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    When a CKYC fetch has sent an OTP to "+91 98200 12345"
    Then the CKYC data's mobile is "9820012345"

  @ckyc @kra
  Scenario: No mobile at the CKYC step
    Given CKYC and KRA are enabled for the entity with a valid FI code
    And the CKYC registry has one record for the PAN
    When I navigate to the new individual KYC page
    And I fill in kyc "PAN" with "ABCDE1234F"
    And I fill in kyc "birth_date" with "01/01/1994"
    And I click the "Next" button
    Then I should be on the "KRA result" page
    And the "Continue to CKYC" button should be disabled
    And I should see a "Use selected" button
    When I open the CKYC step of the new KYC without a mobile
    Then I should see the message "A 10-digit mobile number is needed to send the CKYC OTP."
    And the CKYC registry was searched 0 times
    And the CKYC registry was asked for 0 OTPs

  @kra
  Scenario: Field hidden when CKYC is off
    Given KRA is enabled for the entity
    When I navigate to the new individual KYC page
    Then the new KYC form has no mobile number field

  @ckyc
  Scenario: Field shown when CKYC is on
    Given CKYC is enabled for the entity with a valid FI code
    When I navigate to the new individual KYC page
    Then the new KYC form has a mobile number field

  @ckyc @kra
  Scenario: Call log kept
    Given CKYC and KRA are enabled for the entity with a valid FI code
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And a CKYC fetch has sent an OTP to "9820012345"
    When I download the CKYC data with OTP "123456"
    Then the fetch succeeds
    And the CKYC data's call log has 3 requests and 3 answers

  @ckyc
  Scenario: Not in the registry
    Given CKYC is enabled for the entity with a valid FI code
    And the investor has an unverified KYC with PAN "ZZZZZ9999Z"
    And the CKYC registry has no record for the PAN
    When I start a CKYC fetch with mobile "9820012345"
    Then the fetch fails with "No CKYC record was found for PAN ZZZZZ9999Z. Continue with KRA data if you have it, or fill the KYC by hand."
    And the CKYC registry was asked for 0 OTPs

  @ckyc
  Scenario Outline: Registry not responding
    Given CKYC is enabled for the entity with a valid FI code
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And the CKYC registry search answers <answer>
    When I start a CKYC fetch with mobile "9820012345"
    Then the fetch fails with "The CKYC registry isn't responding right now"
    And the CKYC data status is "Unavailable"
    And no exception text is shown to the user

    Examples:
      | answer         |
      | with a timeout |
      | with HTTP 502  |

  @ckyc
  Scenario: Row prepared by 2.0
    Given CKYC is enabled for the entity with a valid FI code
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And the KYC has CKYC data left by CKYC 2.0
    And the CKYC registry has one record for the PAN
    When I fetch that CKYC data again with mobile "98200 12345"
    Then I should be on the OTP entry page
    And the OTP screen names the mobile "••••••2345"
    And the CKYC data is on CKYC 1.0
    And I should not see the text "CKYC has moved to a new service"

  @ckyc
  Scenario: New CKYC data for another PAN
    Given CKYC is enabled for the entity with a valid FI code
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    When I add new CKYC data for the KYC with PAN "ABCDE1234A" and mobile "1234567890"
    Then I should be on the OTP entry page
    And the CKYC data is on CKYC 1.0
    When I enter a valid OTP
    Then I should be on the KYC data show page
    And I should not see the text "Fetched from CKYC 1.0"

  @ckyc
  Scenario: Sample requests
    Given CKYC is enabled for the entity with the FI code "IN13819"
    And Digio's CKYC service is faked
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    When I start a CKYC fetch with mobile "9820012345"
    Then I should be on the OTP entry page
    And Digio's CKYC search was asked with:
      """
      {"customer_id": "KYC-<kyc>", "fi_code": "IN13819", "id_values": [{"id_no": "ABCDE1234F", "id_type": "PAN"}]}
      """
    And Digio's CKYC get_otp was asked with:
      """
      {"customer_id": "KYC-<kyc>", "fi_code": "IN13819", "ckyc_id": "INHELN17011111", "customer_type": "INDIVIDUAL",
       "auth_values": [{"auth_factor_type": "MOBILE_NO", "auth_factor_value": "9820012345"}]}
      """

  @ckyc
  Scenario: Download read
    Given CKYC is enabled for the entity with the FI code "IN13819"
    And Digio's CKYC service is faked
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And I start a CKYC fetch with mobile "9820012345"
    When I download the CKYC data with OTP "474746"
    Then the fetch succeeds
    And the CKYC data status is "Success"
    And the page shows "Ravi Kumar"
    And the page shows "Mumbai"
    And Digio's CKYC download was asked with:
      """
      {"customer_id": "KYC-<kyc>", "fi_code": "IN13819", "otp": "474746", "request_id": "RQTQR89WVNH5RAHY", "validate": "Y"}
      """
    And the CKYC data page shows the record's photo

  @ckyc
  Scenario: Resend
    Given CKYC is enabled for the entity with the FI code "IN13819"
    And Digio's CKYC service is faked
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And I start a CKYC fetch with mobile "9820012345"
    And 2 minutes pass since the last OTP
    When I ask for another OTP
    Then I should see the message "The OTP was sent again to ••••••2345."
    And Digio's CKYC resend was asked with:
      """
      {"customer_id": "KYC-<kyc>", "fi_code": "IN13819", "otp": "", "request_id": "RQTQR89WVNH5RAHY", "validate": "Y"}
      """
    And Digio was asked for 1 new OTP
    And the CKYC data has 1 OTPs left

  @ckyc
  Scenario: Choose screen
    Given CKYC is enabled for the entity with a valid FI code
    And Digio's CKYC service is faked
    And Digio's CKYC search finds "INHELN11111111" with mobile "XXXXXX6045" and "INHELN22222222" with mobile "XXXXXX2345"
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    When I start a CKYC fetch with mobile "9820012345"
    Then I should see the message "Choose the investor's CKYC record"
    And the page shows "CKYC no. ••••1111"
    And the page shows "Mobile ••••6045"
    And the page shows "Mobile ••••2345"
    And the CKYC records offered are "INHELN11111111" and "INHELN22222222"
    When I choose the CKYC record "INHELN22222222"
    And I click the "Send OTP to this record" button
    Then I should be on the OTP entry page
    And Digio's CKYC get_otp asked for the record "INHELN22222222"

  @ckyc
  Scenario: No mobile on the record
    Given CKYC is enabled for the entity with a valid FI code
    And Digio's CKYC service is faked
    And Digio's CKYC get_otp answers "Download failed. Mobile number is not registered in the KYC record. Please download using bulk file methods"
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    When I start a CKYC fetch with mobile "9820012345"
    Then the fetch fails with "This CKYC record has no mobile number, so CKYC can't send an OTP."
    And the CKYC data status is "Send OTP Failed"

  @ckyc
  Scenario: Attempts left
    Given CKYC is enabled for the entity with a valid FI code
    And Digio's CKYC service is faked
    And Digio's CKYC download answers "Invalid OTP entered. Remaining attempts:2"
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And I start a CKYC fetch with mobile "9820012345"
    When I download the CKYC data with OTP "111111"
    Then the fetch fails with "That OTP is not correct (2 attempts left)."
    And the OTP screen is still shown

  @ckyc
  Scenario: OTP cancelled
    Given CKYC is enabled for the entity with a valid FI code
    And Digio's CKYC service is faked
    And Digio's CKYC download answers "Download failed as OTP validation was unsuccessful"
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And I start a CKYC fetch with mobile "9820012345"
    When I download the CKYC data with OTP "111111"
    Then the fetch fails with "That OTP was entered wrongly too many times, so CKYC cancelled it."
    And the CKYC data has no pending OTP
    And the CKYC data has 2 OTPs left
    When 2 minutes pass since the last OTP
    And I ask for another OTP
    Then Digio was asked for 2 new OTPs
    And Digio was asked for 0 resends

  @ckyc
  Scenario: Resends used up
    Given CKYC is enabled for the entity with a valid FI code
    And Digio's CKYC service is faked
    And Digio's CKYC resend answers "Download failed. Number of attempts to resend OTP exceeded 3"
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And I start a CKYC fetch with mobile "9820012345"
    And 2 minutes pass since the last OTP
    When I ask for another OTP
    Then the fetch fails with "CKYC won't resend this OTP again."
    And the CKYC data has no pending OTP

  @ckyc
  Scenario: Digio's own 90 s rule
    Given CKYC is enabled for the entity with a valid FI code
    And Digio's CKYC service is faked
    And Digio's CKYC resend answers "Resend OTP will be enabled after 90s from first request"
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And I start a CKYC fetch with mobile "9820012345"
    And 2 minutes pass since the last OTP
    When I ask for another OTP
    Then the fetch fails with "An OTP was sent a moment ago. Please wait 90 seconds before requesting another."
    And the CKYC data has 2 OTPs left

  @ckyc
  Scenario: Company KYC downloaded with its date of incorporation
    Given CKYC is enabled for the entity with the FI code "IN13819"
    And Digio's CKYC service is faked
    And the investor has a company KYC "Kumar Traders Pvt Ltd" with PAN "AAACK1234F" incorporated on "24/03/1987"
    And Digio's CKYC get_otp answers with the company's record "Kumar Traders Pvt Ltd"
    When I open the CKYC step of that KYC
    Then I should see the message "CKYC Data found for PAN: AAACK1234F"
    And the CKYC data status is "Success"
    And Digio's CKYC get_otp was asked with:
      """
      {"customer_id": "KYC-<kyc>", "fi_code": "IN13819", "ckyc_id": "INHELN17011111", "customer_type": "LEGAL_ENTITY",
       "auth_values": [{"auth_factor_type": "DOI", "auth_factor_value": "24-03-1987"}]}
      """
    And Digio was asked for 0 downloads

  @ckyc
  Scenario: Company KYC with the wrong date of incorporation
    Given CKYC is enabled for the entity with a valid FI code
    And Digio's CKYC service is faked
    And Digio's CKYC get_otp answers "Download failed. Auth Factor does not match that registered in the KYC record"
    And the investor has a company KYC "Kumar Traders Pvt Ltd" with PAN "AAACK1234F" incorporated on "24/03/1987"
    When I open the CKYC step of that KYC
    Then I should see the message "The date of incorporation doesn't match CKYC's record for PAN AAACK1234F."
    And the CKYC data status is "Failed"

  @ckyc
  Scenario: Company KYC without a date of incorporation
    Given CKYC is enabled for the entity with a valid FI code
    And Digio's CKYC service is faked
    And the investor has a company KYC "Kumar Traders Pvt Ltd" with PAN "AAACK1234F"
    And that company KYC has no date of incorporation
    When I open the CKYC step of that KYC
    Then I should see the message "Add the date of incorporation to the KYC first"
    And Digio's CKYC service was not called

  @ckyc
  Scenario: Company KYC with several CKYC records
    Given CKYC is enabled for the entity with a valid FI code
    And Digio's CKYC service is faked
    And Digio's CKYC search finds "INHELN11111111" with mobile "" and "INHELN22222222" with mobile ""
    And the investor has a company KYC "Kumar Traders Pvt Ltd" with PAN "AAACK1234F" incorporated on "24/03/1987"
    And Digio's CKYC get_otp answers with the company's record "Kumar Traders Pvt Ltd"
    When I open the CKYC step of that KYC
    Then I should see the message "Pick the one that belongs to this company"
    When I choose the CKYC record "INHELN22222222"
    And I click the "Use this record" button
    Then I should see the message "CKYC Data found for PAN: AAACK1234F"
    And Digio's CKYC get_otp asked for the record "INHELN22222222"

  @ckyc
  Scenario: The company lookup form asks for the date of incorporation, not a mobile
    Given CKYC is enabled for the entity with a valid FI code
    When I navigate to the new non-individual KYC page
    Then the new non-individual KYC form asks for the date of incorporation and no mobile

  @ckyc
  Scenario: Fund's own CKYC service
    Given CKYC is enabled for the entity with a valid FI code
    And Digio's CKYC service is faked
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    When the CKYC registry is searched for the KYC
    Then Digio's CKYC search went to "http://ckyc-test.test:1431/digio-ckyc/v4/client/kyc/ckyc/search" with the fund's API login

  @ckyc
  Scenario Outline: No usable CKYC connection
    Given CKYC is enabled for the entity with a valid FI code
    And Digio's CKYC service is faked
    And the fund's CKYC connection is "<state>"
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    When I start a CKYC fetch with mobile "9820012345"
    Then the fetch fails with "CKYC isn't set up for this fund yet."
    And Digio's CKYC service was not called

    Examples:
      | state      |
      | missing    |
      | not_tested |
      | failed     |

  @ckyc
  Scenario: Search refused
    Given CKYC is enabled for the entity with a valid FI code
    And Digio's CKYC service is faked
    And Digio's CKYC search answers HTTP 400 "Provided Id no's is invalid"
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    When I start a CKYC fetch with mobile "9820012345"
    Then the fetch fails with "No CKYC record was found for PAN ABCDE1234F. Continue with KRA data if you have it, or fill the KYC by hand. (Registry said: Provided Id no's is invalid)"
    And the CKYC data status is "Not Found"

  @ckyc
  Scenario: Download only
    Given CKYC is enabled for the entity with a valid FI code
    And Digio's CKYC service is faked
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And I start a CKYC fetch with mobile "9820012345"
    And 2 minutes pass since the last OTP
    And I ask for another OTP
    When I download the CKYC data with OTP "474746"
    Then the fetch succeeds
    And Digio was called only at its CKYC search, get_otp and download addresses

  @ckyc
  Scenario: 2.0 answer kept
    Given CKYC is enabled for the entity with a valid FI code
    And Digio's CKYC service is faked
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And the KYC has a CKYC 2.0 download for "Sourav Kumar"
    When I open the KYC's CKYC data page
    Then the page shows "Sourav Kumar"
    When I fetch that CKYC data again with mobile "9820012345"
    And I download the CKYC data with OTP "474746"
    Then the fetch succeeds
    When I open the KYC's CKYC data page
    Then the page shows "Ravi Kumar"
