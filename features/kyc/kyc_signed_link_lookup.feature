@kyc
Feature: CKYC/KRA lookup from the KYC email link

  The investor opens the "Request updates" / KYC request email link and completes the CKYC/KRA lookup without
  signing in, as the person the link was sent to. A step may only touch the link's KYC.
  Worked examples: openspec/changes/kyc-signed-link-registry-lookup/design.md#worked-examples

  Background:
    Given an entity with a fund and an investor exists
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And the KYC's name is the investor's name and it has no addresses
    And the KYC was sent to the investor by email

  # H1 — Happy path: KRA lookup from the link, not signed in
  @kra
  Scenario: KRA from the email link
    Given only KRA is enabled for the entity
    And KRA returns the found record
    And I log out
    When I open the lookup form from the email link
    And I press Next on the lookup form
    Then I see the field review with columns "Current KYC, KRA"
    And every link on the page keeps the email link
    When I click the "Use selected" button
    Then I should see the message "Investor kyc was successfully updated"
    And the KYC's addresses are KRA's
    And I am still on the email link

  # H2 — Happy path: the link works for whoever is signed in on the browser (seen on staging: another fund's investor)
  @kra
  Scenario: KRA from the email link while signed in as someone else
    Given only KRA is enabled for the entity
    And KRA returns the found record
    And I am signed in as an investor of another firm
    When I open the lookup form from the email link
    And I press Next on the lookup form
    And I click the "Use selected" button
    Then I should see the message "Investor kyc was successfully updated"
    And the KYC's addresses are KRA's

  # H3 — Happy path: CKYC 1.0 OTP from the link, not signed in
  @ckyc-http @ckyc @kra
  Scenario: CKYC OTP from the email link
    Given CKYC and KRA are enabled for the entity with a valid FI code
    And KRA returns the found record
    And the CKYC registry has one record for the PAN
    And I log out
    When I open the lookup form from the email link
    And I fill in kyc "phone" with "9820012345"
    And I press Next on the lookup form
    Then every link on the page keeps the email link
    When I click the "Continue to CKYC" button
    Then I should be on the OTP entry page
    And every link on the page keeps the email link
    When I fill in the OTP "123456" and submit
    Then the KYC has CKYC data downloaded
    And every link on the page keeps the email link
    And I am still on the email link

  # The investor started CKYC from the link and left before entering the OTP; the fund's reminder link (the
  # same kind of link) opens the lookup again, and a new OTP downloads the record
  @ckyc-http @ckyc @kra
  Scenario: CKYC left at the OTP starts again from the reminder link
    Given CKYC and KRA are enabled for the entity with a valid FI code
    And KRA returns the found record
    And the CKYC registry has one record for the PAN
    And the investor left a CKYC lookup at the OTP two hours ago
    And I log out
    When I open the KYC form from the email link
    Then I am on the lookup form for the same KYC
    When I fill in kyc "phone" with "9820012345"
    And I press Next on the lookup form
    And I click the "Continue to CKYC" button
    Then I should be on the OTP entry page
    When I fill in the OTP "123456" and submit
    Then the KYC has CKYC data downloaded
    And I am still on the email link

  # A mobile CKYC doesn't hold sends no OTP. Re-fetch opens the CKYC data form from the link too, a wrong mobile
  # again keeps the investor on it, and the right one sends the OTP and downloads the record
  @ckyc-http @ckyc @kra
  Scenario: Wrong mobile corrected on the CKYC data form from the email link
    Given CKYC and KRA are enabled for the entity with a valid FI code
    And KRA returns the found record
    And CKYC holds only the mobile "9820012345" for the PAN
    And I log out
    When I open the lookup form from the email link
    And I fill in kyc "phone" with "9820099999"
    And I press Next on the lookup form
    And I click the "Continue to CKYC" button
    Then I should see the message "••••••9999 isn't the mobile registered with CKYC"
    And there is no OTP to enter
    When I click on "Re-fetch CKYC Data"
    Then the CKYC data form shows this KYC and no list of KYCs
    And every link on the page keeps the email link
    When I fill in kyc data "phone" with "9820088888"
    And I click the "Save & send OTP" button
    Then I should see the message "••••••8888 isn't the mobile registered with CKYC"
    And the CKYC data form shows this KYC and no list of KYCs
    When I fill in kyc data "phone" with "9820012345"
    And I click the "Save & send OTP" button
    Then I should be on the OTP entry page
    When I fill in the OTP "123456" and submit
    Then the KYC has CKYC data downloaded
    And I am still on the email link

  # X1 — Error case: a tampered or expired link opens no step
  Scenario: Bad link refused on a lookup step
    Given only KRA is enabled for the entity
    And I log out
    When I open the KRA step with a bad link
    Then I see the link refused page

  # X3 — Error case: the link opens only its own KYC's steps
  Scenario: Link used on another KYC's step
    Given only KRA is enabled for the entity
    And the fund has another investor's KYC
    And I log out
    When I open the other KYC's KRA step with the email link
    Then I see the link refused page

  # X5 — Error case: a submitted KYC can't be changed from the link
  Scenario: Submitted KYC refused on a lookup step
    Given only KRA is enabled for the entity
    And the KYC was submitted by the investor
    And I log out
    When I open the KRA step from the email link
    Then I should see the message "This KYC has already been submitted and cannot be edited."
