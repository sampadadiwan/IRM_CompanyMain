@ckyc-http @kyc
Feature: CKYC 1.0 robustness

  Background:
    Given an entity with a fund and an investor exists

  @ckyc @kra
  Scenario: Mobile kept across a KRA retry
    Given CKYC and KRA are enabled for the entity with a valid FI code
    And Digio's CKYC service is faked
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And KRA returns the found record only for date of birth "16/08/1985"
    When I navigate to the new individual KYC page
    And I fill in kyc "phone" with "98200 12345"
    And I submit the KYC lookup with PAN "ABCDE1234F" and date of birth "01/01/1995"
    Then I should see the message "but the date of birth doesn't match"
    When I change the date of birth on the KRA step to "16/08/1985"
    And I click the "Try again" button
    Then I should see the message "KRA record found"
    When I click the "Continue to CKYC" button
    Then the OTP screen names the mobile "••••••2345"
    And Digio's CKYC get_otp was sent the mobile "9820012345"

  @ckyc
  Scenario: Back then Next
    Given CKYC is enabled for the entity with a valid FI code
    And Digio's CKYC service is faked
    When I navigate to the new individual KYC page
    And I fill in kyc "PAN" with "ABCDE1234F"
    And I fill in kyc "phone" with "9820012345"
    And I click the "Next" button
    Then I should be on the OTP entry page
    When I go back in the browser
    And I fill in kyc "PAN" with "ABCDE1234F"
    And I fill in kyc "phone" with "9820012345"
    And I click the "Next" button
    Then the OTP screen names the mobile "••••••2345"
    And the investor has 1 KYC with PAN "ABCDE1234F"
    And Digio was asked for 1 new OTP

  @ckyc @kra
  Scenario: Mobile not in addresses
    Given CKYC and KRA are enabled for the entity with a valid FI code
    And Digio's CKYC service is faked
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And KRA returns the found record
    And request paths are recorded
    When I navigate to the new individual KYC page
    And I fill in kyc "phone" with "9820012345"
    And I submit the KYC lookup with PAN "ABCDE1234F" and date of birth "16/08/1985"
    Then I should see the message "KRA record found"
    When I click the "Continue to CKYC" button
    Then I should be on the OTP entry page
    And no recorded request path contains "9820012345"

  @ckyc
  Scenario: Double-click on Next and Submit
    Given CKYC is enabled for the entity with a valid FI code
    And Digio's CKYC service is faked
    When I navigate to the new individual KYC page
    And I fill in kyc "PAN" with "ABCDE1234S"
    And I fill in kyc "phone" with "9820012345"
    Then the "Next" button is guarded against a second submit
    When I double-click the "Next" button
    Then I should be on the OTP entry page
    And the investor has 1 KYC with PAN "ABCDE1234S"
    And Digio was asked for 1 search
    And the "Submit" button is guarded against a second submit
    When I double-click Submit with the OTP "474746"
    Then the fetch succeeds
    And Digio was asked for 1 download

  @security
  Scenario: Development scrub replaces CKYC phone digits
    Given there is a user "first_name=Vikram" for an entity "name=Scrub Firm;entity_type=Investment Fund"
    And an individual KYC row with CKYC phone "9820012345"
    When the development PII scrub runs
    Then the CKYC row phone is no longer "9820012345" and is 10 digits
