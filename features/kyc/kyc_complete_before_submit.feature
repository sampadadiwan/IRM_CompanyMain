@kyc
Feature: Fund staff can Submit and Verify a KYC whatever required details are missing
  As fund staff
  I want Mark as Submitted, Verify, Bulk Verify and imports to work on a KYC with required details blank
  So that KYCs already in production can be verified without first back-filling every field

  # D-K (blocking a Submitted or Verified KYC while required details are missing) was withdrawn on 2026-12-16: it stopped
  # existing production KYCs being verified. Missing details are still listed on the KYC page, but never block.
  # Investors are not covered here: their Submit still runs full validation (kyc_send_to_fund.feature).

  Background:
    Given Im logged in as a user "first_name=FundAdmin" for an entity "name=CompleteFund;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an existing investor "investor_name=CompleteInvestor" with "1" users

  # DK-1 — Fund staff see Mark as Submitted enabled with required details missing, and its popup opens
  Scenario: Mark as Submitted works while required details are missing
    Given there is a KYC for the investor with submission_status "link_sent" and no mandatory fields filled in
    And the KYC doc extractor checks the PAN against the CML for the KYC
    When I open the KYC page as the fund admin
    Then the Send To Fund button is enabled
    When I open the send popup from the document check bar
    Then a "Mark as Submitted" popup is open

  # DK-2 — Verify is enabled with required details missing, and verifies
  Scenario: Verify works while required details are missing
    Given there is a KYC for the investor with submission_status "completed" and no mandatory fields filled in
    When I open the KYC page as the fund admin
    And I press the KYC's "Verify" button
    Then the investor kyc submission_status should be "verified"

  # DK-3 — Bulk Verify verifies the incomplete KYC along with the complete one
  Scenario: Bulk Verify verifies a KYC with required details missing
    Given there is a KYC for the investor with submission_status "completed"
    And there is a KYC for the investor with submission_status "completed" and no mandatory fields filled in
    When I filter the "investor_kycs" by "verified=false"
    And I trigger the bulk action for "Verify"
    Then every KYC of the investor is "verified"

  # DK-4 — an import row with Verified = Yes and a required detail missing verifies the KYC, with no warning
  Scenario: An import row asking to verify an incomplete KYC verifies it
    When I import a new KYC row for the investor with Verified "Yes" and no bank details
    Then the KYC import row succeeds
    And the imported KYC is verified

  # DK-5 — UnVerify works on a verified KYC with details missing
  Scenario: UnVerify works on an incomplete verified KYC
    Given there is a KYC for the investor with submission_status "verified" and no mandatory fields filled in
    When I open the KYC page as the fund admin
    And I press the KYC's "UnVerify" button
    Then the investor kyc submission_status should be "completed"

  # DK-6 — an Update Only row that leaves a required detail of a Verified KYC blank imports, and the KYC stays Verified
  Scenario: An Update Only row may blank a Verified KYC's required detail
    Given there is a KYC for the investor with submission_status "verified"
    When I import an Update Only row for the KYC with the "Bank Name" cell blank
    Then the KYC import row succeeds
    And the KYC is still verified
