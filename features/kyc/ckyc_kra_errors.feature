@ckyc-http @kyc
Feature: CKYC and KRA - edge and error cases

  What the user sees and what is stored when a registry says no, is down, or the inputs change.
  KRA's Digio call is faked inside KycVerify and CKYC's calls at CERSAI's addresses, so parsing, timeouts
  and request/response logging run for real.
  See docs/modules/investors/ckyc_kra_explained.md, section 10.

  Background:
    Given an entity with a fund and an investor exists
    And CKYC and KRA are enabled for the entity with a valid FI code
    And the investor has an unverified KYC with PAN "ABCDE1234F"

  # ---- Registry down / KRA answers ---------------------------------------------------------

  @kra
  Scenario Outline: KRA failures are explained in plain words
    Given the KRA registry answers <answer>
    When I fetch KRA data for the KYC
    Then the fetch fails with "<message>"
    And the KRA data status is "<status>"
    And no exception text is shown to the user

    Examples:
      | answer                                            | message                                                | status      |
      | with a timeout                                    | The KRA registry isn't responding right now            | Unavailable |
      | with HTTP 502                                     | The KRA registry isn't responding right now            | Unavailable |
      | with a non-JSON body                              | The KRA registry isn't responding right now            | Unavailable |
      | with HTTP 500 and the message "Upstream busy"     | The KRA registry returned an error                     | Unavailable |
      | with HTTP 500 and the message "Upstream busy"     | (KRA said: Upstream busy)                              | Unavailable |
      | that the KYC is "On Hold" with code "005"         | its status is On Hold, code 005                        | Failed      |
      | with the error "Date of birth does not match"     | but the date of birth doesn't match                    | Failed      |
      | with the error "Record not found"                 | No KRA record was found for PAN ABCDE1234F             | Failed      |

  @kra
  Scenario: A KRA record with the validated code counts even without the success text
    Given the KRA registry answers that the KYC is "Validated" with code "007"
    When I fetch KRA data for the KYC
    Then the fetch succeeds

  # ---- CKYC answers ------------------------------------------------------------------------

  @ckyc
  Scenario: The registered-mobile mismatch is explained
    Given the CKYC registry rejects the OTP request with "Download failed. Auth Factor does not match that registered in the KYC record"
    When I start a CKYC fetch with mobile "+91 98200 12345"
    Then the fetch fails with "••••••2345 isn't the mobile registered with CKYC"

  # Digio's real answer to a mobile CKYC doesn't hold (staging, KYC 2058): success, a request id, and "Download failed"
  # in the message. It used to open the OTP screen ("An OTP has been sent") under an alert saying the number is wrong
  @ckyc
  Scenario: A wrong mobile is not taken for an OTP sent
    Given the CKYC registry answers the OTP request with success but "Download failed. Mobile number does not match that registered in the KYC record"
    When I start a CKYC fetch with mobile "+91 98200 12345"
    Then the fetch fails with "••••••2345 isn't the mobile registered with CKYC"
    And there is no OTP to enter
    When I click on "Re-fetch CKYC Data"
    Then the CKYC data form shows this KYC and no list of KYCs
    When I fill in kyc data "phone" with "9820088888"
    And I click the "Save" button
    Then the fetch fails with "••••••8888 isn't the mobile registered with CKYC"
    And the CKYC data form shows this KYC and no list of KYCs

  @ckyc
  Scenario: A PAN corrected on the CKYC data form becomes the KYC's PAN
    Given CKYC holds only the mobile "9820012345" for the PAN
    When I start a CKYC fetch with mobile "+91 98200 88888"
    Then the fetch fails with "••••••8888 isn't the mobile registered with CKYC"
    When I click on "Re-fetch CKYC Data"
    And I fill in kyc data "PAN" with "ABCPQ1234Z"
    And I fill in kyc data "phone" with "9820012345"
    And I click the "Save" button
    And I download the CKYC data with OTP "111111"
    Then the CKYC data for PAN "ABCPQ1234Z" is shown for the KYC

  @ckyc
  Scenario Outline: A failed CKYC download is explained
    Given a CKYC fetch has sent an OTP to "9820012345"
    And the CKYC registry rejects the download with "<error>"
    When I download the CKYC data with OTP "111111"
    Then the fetch fails with "<message>"

    Examples:
      | error                                     | message                                   |
      | Invalid OTP entered. Remaining attempts:2 | That OTP is not correct (2 attempts left) |
      | OTP expired                               | This OTP has expired                      |

  # @ckyc-v2
  # @ckyc
  # Scenario Outline: A failed CKYC download is explained
  #   Given a CKYC fetch has sent an OTP to the investor
  #   And the CKYC registry rejects the download with "<error>"
  #   When I download the CKYC data with OTP "111111"
  #   Then the fetch fails with "<message>"
  #
  #   Examples:
  #     | error        | message                          |
  #     | Invalid OTP  | That OTP is not correct          |
  #     | OTP expired  | This OTP has expired             |

  # ---- OTP limits (E7) ---------------------------------------------------------------------

  @ckyc
  Scenario: OTPs are limited on the server, not just by the page timer
    Given a CKYC fetch has sent an OTP to "9820012345"
    When I ask for another OTP
    Then the fetch fails with "Please wait"
    When 2 minutes pass since the last OTP
    And I ask for another OTP
    Then the fetch succeeds
    When 2 minutes pass since the last OTP
    And I ask for another OTP
    Then the fetch succeeds
    When 2 minutes pass since the last OTP
    And I ask for another OTP
    Then the fetch fails with "Too many OTP requests"
    And the CKYC registry was asked for 3 OTPs
    When 31 minutes pass since the last OTP
    And I ask for another OTP
    Then the fetch succeeds

  # @ckyc-v2
  # @ckyc
  # Scenario: OTPs are limited on the server, not just by the page timer
  #   Given a CKYC fetch has sent an OTP to the investor
  #   When I ask for another OTP
  #   Then the fetch fails with "Please wait"
  #   When 2 minutes pass since the last OTP
  #   And I ask for another OTP
  #   Then the fetch succeeds
  #   When 2 minutes pass since the last OTP
  #   And I ask for another OTP
  #   Then the fetch succeeds
  #   When 2 minutes pass since the last OTP
  #   And I ask for another OTP
  #   Then the fetch fails with "Too many OTP requests"
  #   And the CKYC registry was asked for 3 OTPs
  #   When 31 minutes pass since the last OTP
  #   And I ask for another OTP
  #   Then the fetch succeeds

  @ckyc
  Scenario: A successful download resets the OTP allowance
    Given a CKYC fetch has sent an OTP to "9820012345"
    When I download the CKYC data with OTP "123456"
    Then the fetch succeeds
    And the CKYC data has 3 OTPs left

  # @ckyc-v2
  # @ckyc
  # Scenario: A successful download resets the OTP allowance
  #   Given a CKYC fetch has sent an OTP to the investor
  #   When I download the CKYC data with OTP "123456"
  #   Then the fetch succeeds
  #   And the CKYC data has 3 OTPs left

  # ---- Inputs that change (E3, E4, E5) -----------------------------------------------------

  @kra
  Scenario: Correcting the date of birth reuses the KRA row and asks KRA again
    Given KRA data was fetched for the KYC
    When the KRA data's date of birth is corrected
    Then the KYC still has 1 KRA data row
    And the KRA data has the new date of birth
    And the KRA registry was called 2 times

  @ckyc
  Scenario: Changing the PAN on CKYC data forgets the old CKYC number
    Given CKYC data was downloaded for the KYC
    When the CKYC data's PAN is changed to "ZZZZZ9999Z"
    Then the CKYC data has no CKYC number and no answer

  @kra
  Scenario: A PAN typed in lower case is stored in capitals
    When a KYC is saved with PAN " abcde1234g "
    Then that KYC's PAN is "ABCDE1234G"

  @kra
  Scenario: A row that fails validation is never sent to the registry
    Given the KRA registry answers that the KYC is "Validated" with code "007"
    And the KYC has the stored PAN "NOT-A-PAN"
    When I open the KRA step of the KYC
    Then the fetch fails with "The KRA check could not be started"
    And the KRA registry was not called

  # ---- Screens -----------------------------------------------------------------------------

  @ckyc
  Scenario: A wrong OTP keeps the user on the OTP screen
    Given the CKYC registry rejects the download with "Invalid OTP entered. Remaining attempts:2"
    When I navigate to the new individual KYC page
    And I fill in kyc "PAN" with "ABCDE1234H"
    And I fill in kyc "birth_date" with "01/01/1994"
    And I fill in kyc "phone" with "1234567890"
    And I click the "Next" button
    Then I should be on the "KRA result" page
    When I click the "Continue to CKYC" button
    Then I should be on the OTP entry page
    When I enter a valid OTP
    Then I should see the message "That OTP is not correct"
    And I should still be on the OTP screen
    And the CKYC registry was asked for 1 OTP

  # @ckyc-v2
  # @ckyc
  # Scenario: A wrong OTP keeps the user on the OTP screen
  #   Given the CKYC registry rejects the download with "Invalid OTP"
  #   When I navigate to the new individual KYC page
  #   And I fill in kyc "PAN" with "ABCDE1234H"
  #   And I fill in kyc "birth_date" with "01/01/1994"
  #   And I click the "Next" button
  #   Then I should be on the "KRA result" page
  #   When I click the "Continue to CKYC" button
  #   Then I should be on the OTP entry page
  #   When I enter a valid OTP
  #   Then I should see the message "That OTP is not correct"
  #   And I should still be on the OTP screen
  #   And the CKYC registry was asked for 1 OTP

  @kra
  Scenario: Registry data can't be selected into a verified KYC
    Given the KYC has successful CKYC and KRA data
    And the KYC is verified
    When I open the CKYC and KRA comparison for the KYC
    Then I should see the message "This KYC is verified"
    And I should not see a "Select KRA Data" button
    And I should not see a "Select CKYC Data" button

  # ---- Step 3: flow fixes (E1, E2, E6) -----------------------------------------------------

  @ckyc
  Scenario: A mobile number that isn't 10 digits is caught before the KYC is saved
    When I navigate to the new individual KYC page
    And I fill in kyc "PAN" with "ABCDE1234J"
    And I fill in kyc "phone" with "123 456 789"
    And I click the "Next" button
    Then I should see the message "Mobile number must be a 10-digit mobile number"
    And no KYC with PAN "ABCDE1234J" was saved

  @kra
  Scenario: Refreshing the KRA result does not ask KRA again
    Given the KRA registry answers that the KYC is "Validated" with code "007"
    When I navigate to the new individual KYC page
    And I fill in kyc "PAN" with "ABCDE1234K"
    And I fill in kyc "birth_date" with "01/01/1994"
    And I click the "Next" button
    Then I should be on the "KRA result" page
    When I reload the page
    Then I should see the message "KRA Data found"
    And the KRA registry was called 1 time

  @ckyc
  Scenario: Refreshing the OTP screen does not send another OTP
    Given the CKYC registry rejects the download with "Invalid OTP entered. Remaining attempts:2"
    When I navigate to the new individual KYC page
    And I fill in kyc "PAN" with "ABCDE1234L"
    And I fill in kyc "birth_date" with "01/01/1994"
    And I fill in kyc "phone" with "1234567890"
    And I click the "Next" button
    And I click the "Continue to CKYC" button
    Then I should be on the OTP entry page
    When I reload the page
    Then I should see the message "An OTP was already sent"
    And I should still be on the OTP screen
    And the CKYC registry was asked for 1 OTP

  # @ckyc-v2
  # @ckyc
  # Scenario: Refreshing the OTP screen does not send another OTP
  #   Given the CKYC registry rejects the download with "Invalid OTP"
  #   When I navigate to the new individual KYC page
  #   And I fill in kyc "PAN" with "ABCDE1234L"
  #   And I fill in kyc "birth_date" with "01/01/1994"
  #   And I click the "Next" button
  #   And I click the "Continue to CKYC" button
  #   Then I should be on the OTP entry page
  #   When I reload the page
  #   Then I should see the message "An OTP was already sent"
  #   And I should still be on the OTP screen
  #   And the CKYC registry was asked for 1 OTP

  @investor @ckyc @kra
  Scenario: An investor who skips CKYC/KRA is shown the lookup form again on the next visit
    And the investor has a verified user with KYC permissions
    And I send a KYC request to the investor
    Given I log out
    When I log in as the investor user
    And I follow the KYC link from the email
    Then I should be on the KYC edit page for fetching ckyc/kra data
    When I fill in kyc "PAN" with "ABCDE1234M"
    And I click the "Continue without CKYC/KRA" button
    Then I should be on the Investor KYC edit page
    When I open the edit page of the KYC sent to the investor
    Then I should be on the KYC edit page for fetching ckyc/kra data
