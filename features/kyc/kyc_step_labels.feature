@kyc
Feature: Renaming the KYC form's steps

  A company admin can give each step of a KYC form type its own name (Customize Forms -> the form type ->
  Step Labels). The names show in the step tabs at the top of the KYC form; blank ones keep the defaults
  (Identity, Address & Bank, Documents & Other, More details, Reporting Fields).

  Background:
    Given an entity with a fund and an investor exists
    And the investor has an unverified KYC with PAN "ABCDE1234F"

  Scenario: The default step names show until a step is renamed
    When I open the edit page of the KYC
    Then the KYC form step tabs read "Identity, Address & Bank, Documents & Other"

  Scenario: A renamed step shows its new name on the KYC form
    When I rename step "1" of the KYC's form type to "Investor details"
    Then step "1" of the KYC's form type is named "Investor details"
    When I open the edit page of the KYC
    Then the KYC form step tabs read "Investor details, Address & Bank, Documents & Other"

  Scenario: The Step Labels screen offers every KYC step with its default
    When I open the Step Labels screen of the KYC's form type
    Then the step label boxes show the defaults "Identity", "Address & Bank", "Documents & Other" and "Reporting Fields"

  Scenario: Step names are limited to known steps and 40 characters
    Then the KYC's form type rejects the step labels "x" => "Unknown step"
    And the KYC's form type rejects the step labels "2" => "a name that is much longer than forty characters"
