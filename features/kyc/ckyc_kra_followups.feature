@ckyc-http @kyc
Feature: CKYC and KRA - several CKYC records, OTP request id, call log, investor rule

  Background:
    Given an entity with a fund and an investor exists

  @ckyc
  Scenario: When CKYC finds several records for the PAN the user picks one before the OTP is sent
    Given CKYC is enabled for the entity with a valid FI code
    And the CKYC registry finds the records "INHELN11111111" and "INHELN22222222" for the PAN
    When I navigate to the new individual KYC page
    And I fill in kyc "PAN" with "ABCDE1234H"
    And I fill in kyc "phone" with "9820012345"
    And I click the "Next" button
    Then I should see the message "Choose the investor's CKYC record"
    And the CKYC registry was asked for 0 OTPs
    When I choose the CKYC record "INHELN22222222"
    And I click the "Send OTP to this record" button
    Then I should be on the OTP entry page
    And the CKYC registry was asked for 1 OTP
    And the new KYC's CKYC number is "INHELN22222222"
    And the OTP form does not carry the request id in its address
    When I enter a valid OTP
    Then I should see the message "CKYC Data found"

  # @ckyc-v2
  # @ckyc
  # Scenario: When CKYC finds several records for the PAN the user picks one before the OTP is sent
  #   Given CKYC is enabled for the entity with a valid FI code
  #   And the CKYC registry finds the records "CK1111111111" and "CK2222222222" for the PAN "ABCDE1234H"
  #   When I navigate to the new individual KYC page
  #   And I fill in kyc "PAN" with "ABCDE1234H"
  #   And I click the "Next" button
  #   Then I should see the message "Choose the investor's CKYC record"
  #   And the CKYC registry was asked for 0 OTPs
  #   When I choose the CKYC record "CK2222222222"
  #   And I click the "Use this record" button
  #   Then I should be on the OTP entry page
  #   And the CKYC registry was asked for 1 OTP
  #   And the new KYC's CKYC number is "CK2222222222"
  #   And the OTP form does not carry the request id in its address
  #   When I enter a valid OTP
  #   Then I should see the message "CKYC Data found"

  @ckyc
  Scenario: Only a record from the search can be chosen
    Given CKYC is enabled for the entity with a valid FI code
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And the CKYC registry finds the records "INHELN11111111" and "INHELN22222222" for the PAN
    When I start a CKYC fetch with mobile "9820012345"
    Then the fetch fails with "CKYC has 2 records"
    When I choose the CKYC record "INHELN99999999" for the KYC
    Then the fetch fails with "Please choose one of the CKYC records"
    And the CKYC registry was asked for 0 OTPs

  # @ckyc-v2
  # @ckyc
  # Scenario: Only a record from the search can be chosen
  #   Given CKYC is enabled for the entity with a valid FI code
  #   And the investor has an unverified KYC with PAN "ABCDE1234F"
  #   And the CKYC registry finds the records "CK1111111111" and "CK2222222222" for the PAN "ABCDE1234F"
  #   When I start a CKYC fetch
  #   Then the fetch fails with "CKYC has 2 records"
  #   When I choose the CKYC record "INHELN99999999" for the KYC
  #   Then the fetch fails with "Please choose one of the CKYC records"
  #   And the CKYC registry was asked for 0 OTPs

  @ckyc
  Scenario: The registry call log is kept when something unexpected fails after the call
    Given CKYC is enabled for the entity with a valid FI code
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And a CKYC fetch has sent an OTP to "9820012345"
    And saving the OTP state will fail unexpectedly
    When 2 minutes pass since the last OTP
    And I ask for another OTP
    Then the fetch fails with "Something went wrong while contacting CKYC"
    And the CKYC data's call log has the OTP response and the error

  # @ckyc-v2
  # @ckyc
  # Scenario: The registry call log is kept when something unexpected fails after the call
  #   Given CKYC is enabled for the entity with a valid FI code
  #   And the investor has an unverified KYC with PAN "ABCDE1234F"
  #   And a CKYC fetch has sent an OTP to the investor
  #   And saving the OTP state will fail unexpectedly
  #   When 2 minutes pass since the last OTP
  #   And I ask for another OTP
  #   Then the fetch fails with "Something went wrong while contacting CKYC"
  #   And the CKYC data's call log has the OTP response and the error

  @kra
  Scenario: An investor can't replace a filled-in name with registry data, the fund's team can
    Given the investor has an unverified KYC with PAN "ABCDE1234F"
    And the KYC has name "Old Name", permanent address "1 Old Road" and correspondence address "2 Old Lane"
    Then registry data can't replace the KYC's details for an investor user
    And registry data can replace the KYC's details for the fund's team
