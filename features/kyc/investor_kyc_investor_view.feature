@kyc @investor
Feature: An investor's own KYC - show page and form

  Background:
    Given an entity with a fund and an investor exists
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And the investor has a verified user with KYC permissions

  # Happy path: the stakeholder is the fund's record of the investor - fund users see it, the investor doesn't
  Scenario: Investor's KYC page has no stakeholder
    When I open the KYC's page
    Then the KYC page shows the stakeholder
    When I log out
    And I log in as the investor user
    And I open the KYC's page
    Then the KYC page has no stakeholder

  # Error case: a blank date of birth is caught on the form, not first on save
  @javascript
  Scenario: Investor leaving the date of birth blank is stopped on the form
    Given the KYC has no date of birth
    And I log out
    When I log in as the investor user
    And I open the KYC form and press Next
    Then the date of birth is marked as needed
