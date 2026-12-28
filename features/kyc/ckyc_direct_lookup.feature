@ckyc-http @kyc
Feature: CKYC 1.0 lookup direct to CERSAI

  A fund user looks up an investor in CKYC: a PAN search, an OTP to the registered mobile and the download, each
  signed with the fund's key and sent to CERSAI. CERSAI is faked at its real addresses.
  Rules and worked examples: openspec/changes/archive/2026-12-24-ckyc-direct-cersai-1-3/business-rules.md § 2 and § 3

  Background:
    Given an entity with a fund and an investor exists
    And CKYC is enabled for the entity with a valid FI code
    And CERSAI's CKYC service is faked
    And the investor has an unverified KYC with PAN "ABCDE1234F"

  @ckyc @kra
  Scenario: H6 One record found, from the KRA step
    Given CKYC and KRA are enabled for the entity with a valid FI code
    When I start a CKYC fetch with mobile "98200 12345"
    Then the page shows "An OTP has been sent by CKYC to the investor's registered mobile ••••••2345"

  @ckyc
  Scenario: H7 The search and the OTP request go to CERSAI's live addresses
    When I start a CKYC fetch with mobile "9820012345"
    Then I should be on the OTP entry page
    And CERSAI was called at exactly:
      | https://www.ckycindia.in/Search/ckycverificationservice/verify   |
      | https://www.ckycindia.in/Search/ckycverificationservice/download |

  @ckyc
  Scenario: H8 The OTP is requested for the record's reference id with the mobile
    When I start a CKYC fetch with mobile "9820012345"
    Then I should be on the OTP entry page
    And CERSAI was asked for an OTP for the record "INHELN17011111"
    And the OTP request's auth factor was "03" "9820012345"

  @ckyc
  Scenario: H9 Right OTP
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And I download the CKYC data with OTP "482913"
    Then the fetch succeeds
    And the page shows "CKYC Data found for PAN: ABCDE1234F"
    And the CKYC data for PAN "ABCDE1234F" is shown for the KYC

  @ckyc
  Scenario: H10 The downloaded record is compared with the KYC
    Given CERSAI's record for the OTP has:
      | FNAME      | RAHUL        |
      | MNAME      | K            |
      | LNAME      | MEHTA        |
      | DOB        | 16-08-1985   |
      | PERM_LINE1 | 12 Lake View |
      | PERM_LINE2 | Andheri      |
      | PERM_CITY  | Mumbai       |
      | PERM_STATE | MH           |
      | PERM_PIN   | 400053       |
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And I download the CKYC data with OTP "482913"
    Then the fetch succeeds
    And the CKYC data for PAN "ABCDE1234F" is shown for the KYC
    And the downloaded CKYC record has name "Rahul K Mehta" and date of birth "1985-08-16"
    And the downloaded CKYC record's permanent address includes "12 Lake View, Andheri, Mumbai"
    And the downloaded CKYC record's permanent address includes "Maharashtra"
    And the downloaded CKYC record's permanent address includes "400053"

  @ckyc
  Scenario: H11 Several records are offered before any OTP
    Given CERSAI's search finds two records with photos
    When I start a CKYC fetch with mobile "9820012345"
    Then I should see the message "Choose the investor's CKYC record"
    And the CKYC records offered are "INHELN17011111" and "INHELN22222222"
    And the page shows "Father / spouse: Mr Anil Kumar"
    And the page shows "Age 34"
    And the page shows "CKYC no. ••••1111"
    And the page shows "CKYC no. ••••2222"
    And the page shows "KYC on 24-05-2024"
    And each offered CKYC record shows its photo
    And the CKYC registry was asked for 0 OTPs

  @ckyc
  Scenario: H12 The picked record gets the OTP
    Given CERSAI's CKYC search finds "INHELN17011111" and "INHELN22222222"
    When I start a CKYC fetch with mobile "9820012345"
    And I choose the CKYC record "INHELN22222222"
    And I click the "Send OTP to this record" button
    Then I should be on the OTP entry page
    And CERSAI was asked for an OTP for the record "INHELN22222222"

  @ckyc
  Scenario: H13 CERSAI refuses the fund's set-up
    Given the entity is named "Acme Capital"
    And CERSAI's CKYC search answers "The given IP does not match with the institution's registered IP."
    When I start a CKYC fetch with mobile "9820012345"
    Then the fetch fails with "CKYC isn't working for this fund right now because of its CKYC setup. CapHive support has been told. Continue with KRA data if you have it, or fill the KYC by hand. (Registry said: The given IP does not match with the institution's registered IP.)"
    And ops got 1 "CKYC setup refused for Acme Capital" email
    And the setup refused email does not mention "ABCDE1234F"

  @ckyc
  Scenario: H14 Resend
    Given CERSAI answers a resend with 1 attempt left
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And 2 minutes pass since the last OTP
    And I ask for another OTP
    Then I should see the message "The OTP was sent again to ••••••2345."
    And the CKYC data has 1 OTPs left

  @ckyc
  Scenario: H15 A full lookup makes three calls
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And I download the CKYC data with OTP "482913"
    Then the fetch succeeds
    And CERSAI was called at exactly:
      | https://www.ckycindia.in/Search/ckycverificationservice/verify      |
      | https://www.ckycindia.in/Search/ckycverificationservice/download    |
      | https://www.ckycindia.in/Search/ckycverificationservice/ValidateOTP |

  @ckyc
  Scenario: H16 The call log has no secrets
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And I download the CKYC data with OTP "482913"
    Then the fetch succeeds
    And the CKYC data's call log has 3 requests and 3 answers
    And the CKYC call log names the steps "search, send_otp, download"
    And the CKYC call log holds no key, signature, encrypted payload or OTP "482913"

  @ckyc
  Scenario: The server log has each request and answer, without the OTP
    Given the server log is captured
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And I download the CKYC data with OTP "482913"
    Then the fetch succeeds
    And the server log has the CERSAI exchange for the steps "search, send_otp, download"
    And the server log's CERSAI lines include "ABCDE1234F"
    And the server log's CERSAI lines do not include "482913"

  Scenario: The server log leaves out photos, however CERSAI wraps them
    Given the server log is captured
    Then a CERSAI answer with a photo is logged without the photo, whichever way the photo is wrapped

  @ckyc
  Scenario: A request number from the browser can't download one investor's record onto another
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And the OTP is posted for another KYC of the fund with the first KYC's request number
    Then I should see the message "This OTP session has ended. Please request a new OTP."
    And CERSAI was not asked to validate any OTP
    And the other KYC has no CKYC record

  @ckyc
  Scenario: H17 A company is downloaded with its date of incorporation
    Given the investor has a company KYC "Lakeview Traders" with PAN "AAACL1234K" incorporated on "14/06/2011"
    And CERSAI answers the company download with the record "Lakeview Traders"
    When I open the CKYC step of that KYC
    Then I should see the message "CKYC Data found for PAN: AAACL1234K"
    And CERSAI was asked for the company record "INHELN17011111" with the date of incorporation "14-06-2011"

  Scenario: A company's partners and tax details are saved with its record
    Given the investor has a company KYC "Lakeview Traders" with PAN "AAACL1234K" incorporated on "14/06/2011"
    And CERSAI answers the company download with a partner and tax details
    When I open the CKYC step of that KYC
    Then I should see the message "CKYC Data found for PAN: AAACL1234K"
    And the saved CKYC record has the company's GST number, country of incorporation and business start date
    And the saved CKYC record has the partner with their PAN, date of birth and address
    And the KYC data page's record table shows the partner without their photo

  @ckyc
  Scenario: The call log keeps the answer without the record's files
    Given the investor has a company KYC "Lakeview Traders" with PAN "AAACL1234K" incorporated on "14/06/2011"
    And CERSAI answers the company download with a partner and tax details
    When I open the CKYC step of that KYC
    Then I should see the message "CKYC Data found for PAN: AAACL1234K"
    And the saved CKYC record has its document and the partner's photo
    And the call log has the download's answer without the document or the partner's photo

  Scenario: E10 Request numbers never repeat
    Given the date is "2026-12-16 10:00"
    When 2 searches and 3 OTP requests are sent for the fund
    And the date becomes "2026-12-17 10:00"
    And 1 searches and 0 OTP requests are sent for the fund
    Then the requests to CERSAI carried the numbers "00000001, 00000002, 00000003, 00000004, 00000005, 00000006"

  @ckyc
  Scenario: E11 The OTP is validated under its download's number
    Given the fund's last CERSAI request number is 40
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And I download the CKYC data with OTP "482913"
    Then the fetch succeeds
    And the requests to CERSAI carried the numbers "00000041, 00000042, 00000042"

  @ckyc
  Scenario: E12 A resend keeps its download's number
    Given the fund's last CERSAI request number is 40
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And 2 minutes pass since the last OTP
    And I ask for another OTP
    Then I should see the message "The OTP was sent again to ••••••2345."
    And CERSAI was asked to resend the OTP under the OTP request's number
    And the fund's last CERSAI request number is still 42

  Scenario: E13 Funds count separately
    Given the fund's last CERSAI request number is 5
    And "Beta Ventures" has a direct "live" CKYC connection with key "fund-test" that is "Connected"
    When "Beta Ventures" sends a search
    Then the requests to CERSAI carried the numbers "00000001"
    And the fund's last CERSAI request number is still 5

  Scenario: E14 The counter wraps after 8 digits
    Given the fund's last CERSAI request number is 99999999
    When 1 searches and 0 OTP requests are sent for the fund
    Then the requests to CERSAI carried the numbers "00000001"

  @ckyc
  Scenario: E15 An unsigned error only chooses the message
    Given CERSAI answers the search unsigned with "The given IP does not match with the institution's registered IP."
    When I start a CKYC fetch with mobile "9820012345"
    Then the fetch fails with "CKYC isn't working for this fund right now because of its CKYC setup."
    And the page shows "(Registry said: The given IP does not match with the institution's registered IP.)"
    And the CKYC data has no record and no reference id

  @ckyc
  Scenario: E16 No mobile line on the choice of records
    Given CERSAI's CKYC search finds "INHELN17011111" and "INHELN22222222"
    When I start a CKYC fetch with mobile "9820012345"
    Then I should see the message "Choose the investor's CKYC record"
    And I should not see the text "No mobile on record"
    And I should not see the text "Mobile ••••"

  @ckyc
  Scenario: E17 Two records send no OTP
    Given CERSAI's CKYC search finds "INHELN17011111" and "INHELN22222222"
    When I start a CKYC fetch with mobile "9820012345"
    Then I should see the message "Choose the investor's CKYC record"
    And the CKYC data status is "Multiple Found"
    And CERSAI was asked for 0 new OTPs

  @ckyc
  Scenario: E18 The mobile is sent as 10 digits
    When I start a CKYC fetch with mobile "+91 98200 12345"
    Then I should be on the OTP entry page
    And CERSAI was sent the mobile "9820012345"

  @ckyc
  Scenario: E19 State and country codes
    Given CERSAI's record for the OTP has:
      | PERM_STATE     | MH |
      | PERM_COUNTRY   | IN |
      | CORRES_STATE   | ZZ |
      | CORRES_COUNTRY | AE |
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And I download the CKYC data with OTP "482913"
    Then the fetch succeeds
    And the downloaded CKYC record's "perm_address_state" is "Maharashtra"
    And the downloaded CKYC record's "perm_address_country" is "India"
    And the downloaded CKYC record's "curr_address_state" is "ZZ"
    And the downloaded CKYC record's "curr_address_country" is "AE"

  @ckyc
  Scenario: E20 A resend that is too soon
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And I ask for another OTP
    Then I should see the message "An OTP was sent a moment ago. Please wait"
    And CERSAI was asked for 0 resends

  @ckyc
  Scenario: E21 A fourth OTP
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And 3 OTPs have been sent in the last 30 minutes
    And I ask for another OTP
    Then I should see the message "Too many OTP requests for this PAN."
    And CERSAI was asked for 0 resends
    And CERSAI was asked for 1 new OTP

  @ckyc
  Scenario: E22 A refresh on the OTP screen
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And 1 minutes pass since the last OTP
    And I open the CKYC step of the KYC again
    Then I should see the message "An OTP was already sent to ••••••2345. Enter it below, or use Resend OTP."
    And CERSAI was asked for 1 search
    And CERSAI was asked for 1 new OTP

  @ckyc
  Scenario: E23 A download resets the OTP allowance
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And 2 minutes pass since the last OTP
    And I ask for another OTP
    And I should see the message "The OTP was sent again"
    And I download the CKYC data with OTP "482913"
    Then the fetch succeeds
    And the CKYC data has 3 OTPs left

  Scenario: E24 One alert a day
    Given CERSAI's CKYC search answers "Please configure your IP address."
    And the date is "2026-12-16 10:00"
    When the CKYC search of the KYC runs
    Then ops got 1 "CKYC setup refused" email
    When the date becomes "2026-12-16 15:00"
    And the CKYC search of the KYC runs
    Then ops got 1 "CKYC setup refused" email
    When the date becomes "2026-12-17 09:00"
    And the CKYC search of the KYC runs
    Then ops got 2 "CKYC setup refused" emails

  Scenario: E25 A set-up refusal leaves the connection Connected
    Given CERSAI's CKYC search answers "Please configure your IP address."
    When the CKYC search of the KYC runs
    Then the fund's CKYC connection still has status "connected"

  @ckyc
  Scenario: E26 With KRA off, Next goes to the OTP
    When I start a CKYC fetch with mobile "9820012345"
    Then I should be on the OTP entry page
    And the KYC has no KRA data

  @ckyc
  Scenario: E27 No usable connection
    Given the fund's CKYC connection is "not_tested"
    When I start a CKYC fetch with mobile "9820012345"
    Then the fetch fails with "CKYC isn't set up for this fund yet."
    And CERSAI was not called

  @ckyc
  Scenario: E28 The record's photo is shown
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And I download the CKYC data with OTP "482913"
    Then the fetch succeeds
    And the CKYC data page shows the record's photo

  @ckyc
  Scenario: A PAN card in CERSAI's record is never attached to the KYC
    Given CERSAI's record for the OTP has a PAN card image
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And I download the CKYC data with OTP "482913"
    Then the fetch succeeds
    And selecting the downloaded CKYC data does not attach the PAN card to the KYC

  @ckyc
  Scenario: E29 A company with several records
    Given CERSAI's CKYC search finds "INHELN11111111" and "INHELN22222222"
    And the investor has a company KYC "Lakeview Traders" with PAN "AAACL1234K" incorporated on "14/06/2011"
    And CERSAI answers the company download with the record "Lakeview Traders"
    When I open the CKYC step of that KYC
    And I choose the CKYC record "INHELN22222222"
    And I click the "Use this record" button
    Then I should see the message "CKYC Data found for PAN: AAACL1234K"
    And CERSAI was asked for the company record "INHELN22222222" with the date of incorporation "14-06-2011"

  @ckyc
  Scenario: X14 Not in the registry
    Given CERSAI's CKYC search answers "No records found"
    When I start a CKYC fetch with mobile "9820012345"
    Then the fetch fails with "No CKYC record was found for PAN ABCDE1234F. Continue with KRA data if you have it, or fill the KYC by hand."
    And the CKYC data status is "Not Found"

  @ckyc
  Scenario Outline: <id> The OTP request is refused: <case>
    Given CERSAI's CKYC OTP request answers "<answer>"
    When I start a CKYC fetch with mobile "9820012345"
    Then the fetch fails with "<message>"
    And there is no OTP to enter

    Examples:
      | id  | case                      | answer                                                                                                  | message                                                       |
      | X15 | not the registered mobile | Authentication Failed: Mobile number entered does not match with the CKYC Reference ID INHELN17011111   | ••••••2345 isn't the mobile registered with CKYC              |
      | X16 | no mobile on the record   | Download failed. Mobile number is not registered in the KYC record. Please download using bulk file methods | This CKYC record has no mobile number, so CKYC can't send an OTP. |

  @ckyc
  Scenario: X17 Wrong OTP
    Given CERSAI's CKYC download answers "Invalid OTP entered. Remaining attempts:2"
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And I download the CKYC data with OTP "111111"
    Then the fetch fails with "That OTP is not correct (2 attempts left). Please check it with the investor and try again."
    And the OTP screen is still shown

  @ckyc
  Scenario: X18 Too many wrong OTPs
    Given CERSAI's CKYC download answers "Download failed as OTP validation was unsuccessful"
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And I download the CKYC data with OTP "111111"
    Then the fetch fails with "That OTP was entered wrongly too many times, so CKYC cancelled it. Fetch CKYC data again to get a new OTP."
    And the CKYC data has no pending OTP

  @ckyc
  Scenario: X19 Expired OTP
    Given CERSAI's CKYC download answers "OTP has expired"
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And I download the CKYC data with OTP "111111"
    Then the fetch fails with "This OTP has expired. Use Resend OTP to get a new one."

  @ckyc
  Scenario: X20 Resends used up
    Given CERSAI's CKYC resend answers "Download failed. Number of attempts to resend OTP exceeded 3"
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And 2 minutes pass since the last OTP
    And I ask for another OTP
    Then the fetch fails with "CKYC won't resend this OTP again. Fetch CKYC data again to get a new OTP."
    And the CKYC data has no pending OTP

  @ckyc
  Scenario: X21 CERSAI's own 90 second rule
    Given CERSAI's CKYC resend answers "Resend OTP will be enabled after 90s from first request"
    When I start a CKYC fetch with mobile "9820012345"
    And I should be on the OTP entry page
    And 2 minutes pass since the last OTP
    And I ask for another OTP
    Then the fetch fails with "An OTP was sent a moment ago. Please wait 90 seconds before requesting another."
    And the CKYC data has 2 OTPs left

  @ckyc
  Scenario: X22 A record that was not in the search
    Given CERSAI's CKYC search finds "INHELN17011111" and "INHELN22222222"
    When I start a CKYC fetch with mobile "9820012345"
    And I should see the message "Choose the investor's CKYC record"
    And I choose the CKYC record "INHELN99999999" for the KYC
    Then I should see the message "Please choose one of the CKYC records found for this PAN."
    And CERSAI was asked for 0 new OTPs

  @ckyc
  Scenario: X23 The company's date of incorporation doesn't match
    Given CERSAI's CKYC company download answers "Date of birth does not match with the given CKYC Reference ID"
    And the investor has a company KYC "Lakeview Traders" with PAN "AAACL1234K" incorporated on "14/06/2011"
    When I open the CKYC step of that KYC
    Then I should see the message "The date of incorporation doesn't match CKYC's record for PAN AAACL1234K."
    And the page shows "(Registry said: Date of birth does not match with the given CKYC Reference ID)"

  @ckyc
  Scenario: X24 A company without a date of incorporation
    Given the investor has a company KYC "Lakeview Traders" with PAN "AAACL1234K"
    And that company KYC has no date of incorporation
    When I open the CKYC step of that KYC
    Then I should see the message "Add the date of incorporation to the KYC first: CKYC checks it instead of sending an OTP for a company or other entity."
    And CERSAI was not called

  @ckyc
  Scenario: X25 CERSAI refuses the fund's signature in a lookup
    Given CERSAI's CKYC search answers "Digital signature cannot be verified"
    When I start a CKYC fetch with mobile "9820012345"
    Then the fetch fails with "CKYC isn't working for this fund right now because of its CKYC setup."
    And I should not see the text "isn't the mobile registered"
    And I should not see the text "No CKYC record was found"
    And ops got 1 "CKYC setup refused" email

  @ckyc
  Scenario: X26 CERSAI times out
    Given the CKYC registry search answers with a timeout
    When I start a CKYC fetch with mobile "9820012345"
    Then the fetch fails with "The CKYC registry isn't responding right now. Please try again in a few minutes, or continue without it."

  @ckyc
  Scenario Outline: <id> An answer that can't be trusted: <case>
    Given CERSAI answers the search with a record <how>
    When I start a CKYC fetch with mobile "9820012345"
    Then the fetch fails with "The CKYC registry isn't responding right now. Please try again in a few minutes, or continue without it."
    And the CKYC data has no record and no reference id
    And CERSAI was asked for 0 new OTPs

    Examples:
      | id  | case                        | how                      |
      | X27 | signed by someone else      | signed by someone else   |
      | X29 | not signed at all           | without a signature      |
      | X30 | encrypted for another fund  | encrypted to another key |

  Scenario: E42 Search step query budget
    Given the fund has 20 other KYCs
    # A form type's first lookup also creates its four CKYC / KRA status fields, once; the budget is for every later one
    And the KYC's form already has the CKYC and KRA status fields
    And CERSAI's CKYC search finds "INHELN17011111" and "INHELN22222222"
    When the CKYC search of the KYC runs, counting queries
    Then the search step ran at most 13 database queries
    And the CKYC data status is "Multiple Found"
