@kyc
Feature: CKYC and KRA - per-field review and step indicator

  The compare screen lets the user pick each field (name, permanent and correspondence address) from
  the KYC as it is, KRA or CKYC, and copies only what was picked. The lookup screens show where the user
  is in the flow. See docs/modules/investors/ckyc_kra_explained.md, section 10 (U1, U4, U8).

  Background:
    Given an entity with a fund and an investor exists
    And CKYC and KRA are enabled for the entity with a valid FI code
    And the investor has an unverified KYC with PAN "ABCDE1234F"

  @ckyc @kra
  Scenario: Picking each field from a different source copies only those values
    Given the KYC has name "Old Name", permanent address "1 Old Road" and correspondence address "2 Old Lane"
    And the KYC has KRA data with name "KRA NAME", permanent address "10 KRA ROAD" and correspondence address "11 KRA LANE"
    And the KYC has CKYC data with name "CKYC NAME", permanent address "20 CKYC Road" and correspondence address "21 CKYC Lane"
    When I open the CKYC and KRA comparison for the KYC
    Then the field review offers "Current KYC", "KRA" and "CKYC"
    When I pick "kra" for "full_name" in the field review
    And I pick "ckyc" for "address" in the field review
    And I pick "current" for "corr_address" in the field review
    And I click the "Use selected" button
    Then I should see the message "Investor kyc was successfully updated"
    And the KYC's name is "Kra Name"
    And the KYC's permanent address is "20 CKYC Road"
    And the KYC's correspondence address is "2 Old Lane"

  @ckyc @kra
  Scenario: Empty KYC fields default to the CKYC values
    Given the KYC has name "", permanent address "" and correspondence address ""
    And the KYC has KRA data with name "KRA NAME", permanent address "10 KRA ROAD" and correspondence address "11 KRA LANE"
    And the KYC has CKYC data with name "CKYC NAME", permanent address "20 CKYC Road" and correspondence address "21 CKYC Lane"
    When I open the CKYC and KRA comparison for the KYC
    And I click the "Use selected" button
    Then the KYC's name is "Ckyc Name"
    And the KYC's permanent address is "20 CKYC Road"
    And the KYC's correspondence address is "21 CKYC Lane"

  @ckyc @kra
  Scenario: The whole-source buttons still copy everything from one source
    Given the KYC has name "Old Name", permanent address "1 Old Road" and correspondence address "2 Old Lane"
    And the KYC has KRA data with name "KRA NAME", permanent address "10 KRA ROAD" and correspondence address "11 KRA LANE"
    And the KYC has CKYC data with name "CKYC NAME", permanent address "20 CKYC Road" and correspondence address "21 CKYC Lane"
    When I open the CKYC and KRA comparison for the KYC
    And I click the "Select KRA Data" button
    Then I should see the message "Investor kyc was successfully updated"
    And the KYC's name is "Kra Name"
    And the KYC's permanent address is "10 KRA ROAD"
    And the KYC's correspondence address is "11 KRA LANE"

  @ckyc @kra
  Scenario: The lookup screens show where the user is
    When I navigate to the new individual KYC page
    Then the lookup steps show "Details" as the current step
    And the lookup steps include "KRA", "CKYC (OTP)", "Review" and "Complete KYC"
    Given the KYC has KRA data with name "KRA NAME", permanent address "10 KRA ROAD" and correspondence address "11 KRA LANE"
    When I open the CKYC and KRA comparison for the KYC
    Then the lookup steps show "Review" as the current step

  @kra
  Scenario: A non-individual KYC asks for the date of incorporation
    When I navigate to the new non-individual KYC page
    Then I should see the message "Date of incorporation"

  @ckyc @kra
  Scenario: The registries' email and phone are kept in custom fields named by their source
    Given the KYC has name "Old Name", permanent address "1 Old Road" and correspondence address "2 Old Lane"
    And the KYC has KRA data with name "KRA NAME", permanent address "10 KRA ROAD" and correspondence address "11 KRA LANE"
    And the KYC has CKYC data with name "CKYC NAME", permanent address "20 CKYC Road" and correspondence address "21 CKYC Lane"
    When I open the CKYC and KRA comparison for the KYC
    Then I should see the message "KRA Email: kra@example.com"
    When I click the "Use selected" button
    Then the KYC's custom field "kra_email" is "kra@example.com"
    And the KYC's custom field "kra_phone" is "9811111111"
    And the KYC's custom field "ckyc_email" is "ckyc@example.com"
    And the KYC's custom field "ckyc_phone" is "9822222222"
    And the KYC's form type has a custom field labelled "KRA Email"
    And the KYC's form type has a custom field labelled "CKYC Phone"

  @kra
  Scenario: Select KRA Data keeps only KRA's email and phone
    Given the KYC has KRA data with name "KRA NAME", permanent address "10 KRA ROAD" and correspondence address "11 KRA LANE"
    And the KYC has CKYC data with name "CKYC NAME", permanent address "20 CKYC Road" and correspondence address "21 CKYC Lane"
    When I open the CKYC and KRA comparison for the KYC
    And I click the "Select KRA Data" button
    Then I should see the message "Investor kyc was successfully updated"
    And the KYC's custom field "kra_email" is "kra@example.com"
    And the KYC's custom field "ckyc_email" is ""
