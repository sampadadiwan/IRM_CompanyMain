@kyc
Feature: Accepting the terms from an emailed link

  A new user opens the KYC link from the email without signing in. Accept on the Terms and Conditions popup records
  their acceptance and leaves them on the page, with whatever they had typed.

  Background:
    Given an entity with a fund and an investor exists
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And the KYC was sent to the investor by email
    And the investor is a new user who has not accepted the terms

  Scenario: Accept keeps the investor on the KYC page
    Given I log out
    When I open the full KYC form from the email link
    # Changing the password needs a sign-in, so its banner is not offered on a link page
    Then I should not see "Reset Password Now"
    When I type "Typed Before Accept" as the KYC's full name
    And I accept the terms in the popup
    Then the terms banner is gone and the acceptance is saved
    And the KYC's full name field still says "Typed Before Accept"
    And I am still on the email link

  Scenario: A link that stopped working while the page was open saves nothing
    Given I log out
    When I open the full KYC form from the email link
    And the investor's account is deactivated
    And I accept the terms in the popup
    Then I should see "This link has expired or is invalid"
    And the terms are still not accepted
    And I am still on the email link

  Scenario: A signed-in user stays on the page they were on
    Given I am signed in as the new investor
    When I open my KYC list
    Then I should see "Reset Password Now"
    When I accept the terms in the popup
    Then the terms banner is gone and the acceptance is saved
    And I am still on my KYC list
