@kyc @notification
Feature: Investor asks the fund to unlock their KYC
  "Updates Required" on a submitted or verified KYC opens a popup with a message the investor can edit.
  The fund gets the message in an email of its own (InvestorKycMailer#notify_kyc_change_requested).

  Background:
    Given there is a user "first_name=FundAdmin" for an entity "name=KycAskFund;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an existing investor "investor_name=KycAskInvestor" with "1" users
    And there is a KYC for the investor with submission_status "verified"
    And the email queue is cleared

  # Happy path: the message is filled in, and the KYC itself does not change
  Scenario: The investor sends the message the popup is filled in with
    Given I am logged in as the investor user
    When I open the Updates Required popup on the KYC page
    Then the KYC update message is "Please unlock my KYC so I can change some details."
    When I send the KYC update request
    Then the fund is emailed the KYC update request "Please unlock my KYC so I can change some details."
    And the KYC update request email is written to the fund and not to the investor
    And the KYC is still verified

  # Happy path: the investor's own words. Tags are removed: the in-app alert prints its message as HTML
  Scenario: The investor writes their own message
    Given I am logged in as the investor user
    When I open the Updates Required popup on the KYC page
    And I type the KYC update message "My <b>bank account</b> has changed"
    And I send the KYC update request
    Then the fund is emailed the KYC update request "My bbank account/b has changed"
    And the fund's in-app KYC update request has no HTML tags

  # Edge case: a cleared message
  Scenario: The investor clears the message
    Given I am logged in as the investor user
    When I open the Updates Required popup on the KYC page
    And I type the KYC update message ""
    And I send the KYC update request
    Then the fund is emailed the KYC update request "Please unlock my KYC so I can change some details."

  # Edge case: the firm's wording for the email to investors no longer replaces the investor's message
  Scenario: The firm has its own wording for the email it sends to investors
    Given there is a custom notification with placeholders for the KYC with subject "Please correct your KYC" and email_method "notify_updates_requested"
    And I am logged in as the investor user
    When I open the Updates Required popup on the KYC page
    And I type the KYC update message "My address has changed"
    And I send the KYC update request
    Then the fund is emailed the KYC update request "My address has changed"

  # The help icons speak to the investor, not to the fund
  Scenario: The help icons explain the KYC's status to the investor
    Given I am logged in as the investor user
    When I navigate to the KYC page
    And I point at the KYC page help icon for "KYC Status"
    Then the help says "The fund has checked and approved this KYC"
    When I point at the KYC page help icon for "Completed by Investor"
    Then the help says "Yes once you have filled in this KYC"
    When I point at the KYC page help icon for "KYC Verified"
    Then the help says "Yes once the fund has checked your details"
