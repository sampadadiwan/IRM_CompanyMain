@kyc @kra
Feature: CKYC/KRA from the KYC page's KYC Actions menu

  Investors (signed in or on the KYC email link) and fund staff can run the CKYC/KRA lookup again from the
  KYC page, and open the select page once the KYC has CKYC or KRA data.

  Background:
    Given an entity with a fund and an investor exists
    And only KRA is enabled for the entity
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And the investor has a verified user with KYC permissions
    And KRA returns the found record

  # Happy path: a signed-in investor whose KYC has no registry data can start the lookup from the KYC page
  Scenario: Investor fetches from KRA from the KYC page
    Given I log out
    And I log in as the investor user
    When I open the KYC's page
    Then the KYC Actions menu has "Fetch from KRA"
    And the KYC Actions menu has no "Select CKYC/KRA Data"
    When I select "Fetch from KRA" from the KYC actions menu
    Then I am on the lookup form for the same KYC

  # Happy path: with KRA data on the KYC, the investor opens the select page from the KYC page
  Scenario: Investor opens the select page from the KYC page
    Given the KYC has a KRA answer
    And I log out
    And I log in as the investor user
    When I open the KYC's page
    And I select "Select CKYC/KRA Data" from the KYC actions menu
    Then I see the field review with columns "Current KYC, KRA"

  # Happy path: from the email link, not signed in, both items keep the link
  Scenario: Investor on the email link uses the KYC Actions menu
    Given the KYC has a KRA answer
    And the KYC was sent to the investor by email
    And I log out
    When I open the KYC's page from the email link
    And I select "Fetch from KRA" from the KYC actions menu
    Then I am on the lookup form for the same KYC
    And I am still on the email link
    When I open the KYC's page from the email link
    And I select "Select CKYC/KRA Data" from the KYC actions menu
    Then I see the field review with columns "Current KYC, KRA"
    And I am still on the email link

  # Edge case: a submitted KYC can no longer be changed by the investor, so there is no menu
  Scenario: No KYC Actions menu for the investor on a submitted KYC
    Given the KYC was submitted by the investor
    And I log out
    And I log in as the investor user
    When I open the KYC's page
    Then the KYC page has no KYC Actions menu

  # Happy path: fund staff start the investor's lookup on an existing KYC from the KYC page
  Scenario: Fund staff fetch from KRA from the KYC page
    When I open the KYC's page
    Then the KYC Actions menu has no "Select CKYC/KRA Data"
    When I select "Fetch from KRA" from the KYC actions menu
    Then I am on the lookup form for the same KYC

  # Error case: "Continue without CKYC/KRA" with the PAN filled in moves on for this visit only and saves no CKYC
  # record, so the next visit offers the lookup again (it used to read as CKYC done: straight to the manual form)
  Scenario: A skipped lookup is offered again on the next visit
    Given CKYC and KRA are enabled for the entity with a valid FI code
    And I log out
    And I log in as the investor user
    When I open the KYC form
    And I click the "Continue without CKYC/KRA" button
    Then I should be on the Investor KYC edit page
    And the KYC has no CKYC record
    When I open the KYC form
    Then I am on the lookup form for the same KYC

  # Error case: a CKYC lookup left at the OTP downloaded nothing, so it is not CKYC done
  Scenario: A CKYC lookup left at the OTP is not done
    Given CKYC and KRA are enabled for the entity with a valid FI code
    And the investor left a CKYC lookup at the OTP two hours ago
    And I log out
    And I log in as the investor user
    When I open the KYC's page
    Then the KYC Actions menu has "Fetch from CKYC/KRA"
    And the KYC Actions menu has no "Select CKYC/KRA Data"
    When I open the KYC form
    Then I am on the lookup form for the same KYC

  # Error case: a KRA lookup that found nothing is not KRA done
  Scenario: A failed KRA lookup is not done
    Given KRA answers that the record is not found
    And the KYC has a KRA answer
    And I log out
    And I log in as the investor user
    When I open the KYC's page
    Then the KYC Actions menu has no "Select CKYC/KRA Data"
    When I open the KYC form
    Then I am on the lookup form for the same KYC
