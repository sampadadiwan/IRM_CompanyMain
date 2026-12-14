@kyc
Feature: KYC form checks custom field rules for fund users
  A fund user's KYC saves without full validation, so a partial KYC can be saved and completed later. The values
  that are filled in are still checked against their custom field rules: on Next and Save in the browser, and by
  the server (InvestorKycAction#save). "Required" is not checked for fund users.

  Background:
    Given Im logged in as a user "first_name=KycRulesAdmin" for an entity "name=KycRulesFund;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an existing investor "investor_name=KycRulesInvestor" with "1" users

  # KYC-X1 — Edge case: a bad PAN on step 1 is flagged on Next, and the wizard stays on step 1
  Scenario: Next refuses a custom field value that breaks its format
    Given the KYC form has a "Investor Pan" custom field on step "one" with validation_rules "format=pan"
    And there is a KYC for the investor using that form
    When I visit the investor kyc edit form
    And I type "abcde1234f" into the KYC custom field "investor_pan"
    And I press Next on the KYC form
    Then the KYC custom field "investor_pan" shows "Investor Pan is not a valid pan"
    And the KYC form is still on step 1

  # KYC-X2 — Edge case: a bad PAN on the last step is flagged on Save, and nothing is saved
  Scenario: Save refuses a custom field value that breaks its format
    Given the KYC form has a "Investor Pan" custom field on step "end" with validation_rules "format=pan"
    And there is a KYC for the investor using that form
    When I visit the investor kyc edit form
    And I go to the last step of the KYC form
    And I type "abcde1234f" into the KYC custom field "investor_pan"
    And I press Save on the KYC form
    Then the KYC custom field "investor_pan" shows "Investor Pan is not a valid pan"
    And the KYC custom field "investor_pan" was not saved

  # KYC-X3 — Edge case: with the browser checks out of the way, the server refuses the value and says why
  Scenario: The server refuses a fund user's KYC with a custom field value that breaks its format
    Given the KYC form has a "Investor Pan" custom field on step "end" with validation_rules "format=pan"
    And there is a KYC for the investor using that form
    When I visit the investor kyc edit form
    And I go to the last step of the KYC form
    And I type "abcde1234f" into the KYC custom field "investor_pan"
    And I press Save on the KYC form without the browser checks
    Then the KYC form shows the error "Investor Pan is not a valid pan"
    And the KYC custom field "investor_pan" was not saved

  # KYC-H1 — Happy path: a good PAN saves, with a required custom field left empty (a partial KYC)
  Scenario: A fund user saves a partial KYC whose filled-in custom fields are valid
    Given the KYC form has a "Investor Pan" custom field on step "end" with validation_rules "format=pan"
    And the KYC form has a required "Tax Residency" custom field on step "end"
    And there is a KYC for the investor using that form
    When I visit the investor kyc edit form
    And I go to the last step of the KYC form
    And I type "ABCDE1234F" into the KYC custom field "investor_pan"
    And I press Save on the KYC form
    Then the KYC custom field "investor_pan" was saved as "ABCDE1234F"
