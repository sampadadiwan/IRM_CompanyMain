@kyc @notification
Feature: Fund re-opens a KYC the investor asked to change
  The investor's request shows on the KYC page until the fund acts on it. Re-open KYC unverifies the KYC and opens it for
  the investor in one step; UnVerify still only unverifies.

  Background:
    Given there is a user "first_name=FundAdmin;email=reopen_admin@example.com" for an entity "name=KycReopenFund;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an existing investor "investor_name=KycReopenInvestor" with "1" users
    And there is a KYC for the investor with submission_status "verified"
    And the email queue is cleared

  # Happy path, both sides: ask → alert → re-open → the investor can edit
  Scenario: The fund re-opens a verified KYC from the investor's request
    Given I am logged in as the investor user
    And I open the Updates Required popup on the KYC page
    And I type the KYC update message "My bank account has changed"
    And I send the KYC update request
    Then the KYC update request says "Waiting for KycReopenFund to re-open this KYC"
    When I log out
    And I log in with email "reopen_admin@example.com"
    And I navigate to the KYC page
    Then the KYC update request says "has asked to update this KYC"
    And the KYC update request says "My bank account has changed"
    When I re-open the KYC from the investor's request with message "Open again, please change the bank account"
    Then the KYC is open for the investor with an email
    And the investor is emailed "Open again, please change the bank account" with a link to the form
    And the KYC page shows no update request
    When I log out
    And I log in as the KYC's investor
    Then the investor can open the KYC form

  # Edge case: the firm's wording for "please correct your KYC" (Request Updates) must not be used when re-opening
  Scenario: The firm has its own wording for Request Updates
    Given there is a custom notification with placeholders for the KYC with subject "need fatca details" and email_method "notify_updates_requested"
    And the investor asked for changes to the KYC with "Please unlock"
    And I log in with email "reopen_admin@example.com"
    And I navigate to the KYC page
    When I re-open the KYC from the investor's request with message "Go ahead and change your address"
    Then the KYC is open for the investor with an email
    And the investor is emailed "Go ahead and change your address" with a link to the form
    And no email has the subject "need fatca details"

  # Edge case: Request Updates with the firm's own wording: what the fund typed is added below it
  Scenario: Request Updates keeps the fund's message when the firm has its own wording
    Given the KYC's submission_status is "draft_saved"
    And there is a custom notification with placeholders for the KYC with subject "need fatca details" and email_method "notify_updates_requested"
    And I log in with email "reopen_admin@example.com"
    And I navigate to the KYC page
    When I send Request Updates with message "Please upload a clearer PAN card"
    Then the "need fatca details" email to the investor has the firm's wording and "Please upload a clearer PAN card"

  # Edge case: the firm's own wording for the re-open email has no place for the message: it is added below
  Scenario: The firm has its own wording for the re-open email
    Given there is a custom notification with placeholders for the KYC with subject "KYC is open for changes" and email_method "notify_kyc_reopened"
    And the investor asked for changes to the KYC with "Please unlock"
    And I log in with email "reopen_admin@example.com"
    And I navigate to the KYC page
    When I re-open the KYC from the investor's request with message "Go ahead and change your address"
    Then the investor is emailed "Go ahead and change your address" with a link to the form

  # Edge case: no request was made; a submitted KYC has no verification to remove
  Scenario: The fund re-opens a submitted KYC on its own
    Given the KYC's submission_status is "completed"
    And I log in with email "reopen_admin@example.com"
    When I navigate to the KYC page
    Then there is no Request Updates button
    When I open the Re-open KYC popup
    Then the Re-open KYC popup does not say "Verification is removed"
    When I confirm Re-open KYC
    Then the KYC is open for the investor with an email

  # Edge case: the tick removed — nobody is emailed, and the KYC is a draft
  Scenario: The fund re-opens a verified KYC without telling the investor
    Given the investor asked for changes to the KYC with "Please unlock"
    And I log in with email "reopen_admin@example.com"
    When I navigate to the KYC page
    And I open the Re-open KYC popup
    And I untick the email to the investor
    And I confirm Re-open KYC
    Then the KYC is open for the investor without an email
    And the KYC page shows no update request

  # Edge case: an older verified KYC whose submission_status was never filled in
  Scenario: The request on an older verified KYC shows and can be acted on
    Given the KYC was verified before submission_status existed
    And I am logged in as the investor user
    When I open the Updates Required popup on the KYC page
    And I send the KYC update request
    Then the KYC update request says "Waiting for KycReopenFund to re-open this KYC"
    When I log out
    And I log in with email "reopen_admin@example.com"
    And I navigate to the KYC page
    Then the KYC update request says "Please unlock my KYC so I can change some details."
    And the KYC page shows the status "Verified"
    When I open the Re-open KYC popup
    And I untick the email to the investor
    And I confirm Re-open KYC
    Then the KYC is open for the investor without an email

  # Error case: UnVerify needs a KYC approver, so re-opening a verified KYC does too
  Scenario: Staff who are not KYC approvers can't re-open a verified KYC
    Given there is a user "email=reopen_staff@example.com" for the entity "name=KycReopenFund"
    And the user "reopen_staff@example.com" has role "employee"
    And the user "reopen_staff@example.com" has extended permission "investor_kyc_update"
    And the investor asked for changes to the KYC with "Please unlock"
    And I log in with email "reopen_staff@example.com"
    When I navigate to the KYC page
    Then the KYC update request says "A KYC approver must re-open it."
    And there is no Re-open KYC button

  # Only those who can re-open the KYC are emailed: one email for the approver, none for staff who can just see it
  Scenario: The request is emailed only to those who can re-open the KYC
    Given there is a user "email=reopen_reader@example.com" for the entity "name=KycReopenFund"
    And the user "reopen_reader@example.com" has role "employee"
    And the user "reopen_reader@example.com" has extended permission "investor_kyc_read"
    And there is a user "email=reopen_updater@example.com" for the entity "name=KycReopenFund"
    And the user "reopen_updater@example.com" has role "employee"
    And the user "reopen_updater@example.com" has extended permission "investor_kyc_update"
    And the email queue is cleared
    And I am logged in as the investor user
    When I open the Updates Required popup on the KYC page
    And I send the KYC update request
    Then the KYC update request is emailed only to "reopen_admin@example.com"

  # Edge case: nobody at the fund can re-open it, so everyone who can see it is told
  Scenario: The request is emailed to those who can see the KYC when nobody can re-open it
    Given the user "reopen_admin@example.com" can only read KYCs
    And the email queue is cleared
    And I am logged in as the investor user
    When I open the Updates Required popup on the KYC page
    And I send the KYC update request
    Then the KYC update request is emailed only to "reopen_admin@example.com"

  # Edge case: the request is dismissed, or staff save the KYC while it waits
  Scenario: The fund dismisses the request
    Given the investor asked for changes to the KYC with "Please unlock"
    And I log in with email "reopen_admin@example.com"
    When I navigate to the KYC page
    And I dismiss the KYC update request
    Then the KYC page shows no update request
    And the KYC is still verified

  # UnVerify on its own: says what happens, and leaves the KYC locked for the investor
  Scenario: UnVerify explains itself and only unverifies
    Given I log in with email "reopen_admin@example.com"
    When I navigate to the KYC page
    And I click UnVerify on the KYC page
    Then the UnVerify popup says "The investor still can't edit it"
    When I click on Proceed in the UnVerify popup
    Then the KYC should not be verified
    And the investor kyc submission_status should be "completed"
