@kyc
Feature: A KYC cannot be Submitted or Verified while required details are missing (D-K)
  As fund staff
  I want Mark as Submitted, Verify, Bulk Verify and imports to refuse a KYC with required details missing
  So that a Submitted or Verified KYC always has the details payouts, documents and registries rely on

  # Design: docs/kyc_doc_extractor/extract_before_form_verify_on_save.md section 15 (D-K, decided 2026-12-12).
  # "Missing" means a blank required detail or a missing required document — never a format error in an old value (R5).

  Background:
    Given Im logged in as a user "first_name=FundAdmin" for an entity "name=CompleteFund;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an existing investor "investor_name=CompleteInvestor" with "1" users

  # DK-1 — Edge case: with the KYC doc extractor on, fund staff see Mark as Submitted greyed out with what is missing,
  # and a send forced past the page is refused by the server
  Scenario: Mark as Submitted is greyed out while required details are missing
    Given there is a KYC for the investor with submission_status "link_sent" and no mandatory fields filled in
    And the KYC doc extractor checks the PAN against the CML for the KYC
    When I open the KYC page as the fund admin
    Then the document check bar says "Complete the form first"
    And the Send To Fund button is disabled with the reason "Complete the form first — 9 required details are missing"
    When in the browser I post Mark as Submitted for the KYC anyway
    Then I should see "Complete the form first"
    And the investor kyc submission_status should be "link_sent"

  # DK-2 — Edge case: Verify is greyed out with what is missing; forced, the server refuses and the KYC page lists it;
  # once the details are filled in, Verify works
  Scenario: Verify is refused until the required details are filled in
    Given there is a KYC for the investor with submission_status "completed" and no mandatory fields filled in
    When I open the KYC page as the fund admin
    Then the Verify button is disabled with the reason "Complete the form first — 9 required details are missing: Address, Investing Entity"
    When in the browser I post Verify for the KYC anyway
    Then I should see "Complete the form first — 9 required details are missing"
    And the investor kyc submission_status should be "completed"
    Given the KYC's required details are filled in
    When I open the KYC page as the fund admin
    And I press the KYC's "Verify" button
    Then the investor kyc submission_status should be "verified"

  # DK-3 — Edge case: Bulk Verify verifies the complete KYC and leaves the incomplete one as it was, reporting it
  Scenario: Bulk Verify skips a KYC with required details missing
    Given there is a KYC for the investor with submission_status "completed"
    And there is a KYC for the investor with submission_status "completed" and no mandatory fields filled in
    When I filter the "investor_kycs" by "verified=false"
    And I trigger the bulk action for "Verify"
    Then I should see "with 1 errors"
    And the complete KYC is verified and the incomplete one is still "completed"

  # DK-4 — Edge case: an import row with Verified = Yes and a required detail missing saves the row's details but
  # leaves the KYC unverified, and the row says what is missing
  Scenario: An import row asking to verify an incomplete KYC saves it unverified
    When I import a new KYC row for the investor with Verified "Yes" and no bank details
    Then the KYC import row is saved with the warning "Not verified — required details missing: Bank name"
    And the imported KYC is not verified

  # DK-5 — Edge case: UnVerify is never blocked, even on a KYC verified before the rule with details missing
  Scenario: UnVerify works on an incomplete verified KYC
    Given there is a KYC for the investor with submission_status "verified" and no mandatory fields filled in
    When I open the KYC page as the fund admin
    And I press the KYC's "UnVerify" button
    Then the investor kyc submission_status should be "completed"

  # DK-6 — Edge case (Case B): the screen locks a Verified KYC, but an Update Only row assigns every column: a row that
  # would blank a required detail of a Verified KYC fails; the same row with the detail filled in imports
  Scenario: An Update Only row may not blank a Verified KYC's required detail
    Given there is a KYC for the investor with submission_status "verified"
    When I import an Update Only row for the KYC with the "Bank Name" cell blank
    Then the KYC import row fails with "KYC is Verified - this row would leave Bank name blank"
    And the KYC still has its bank name
    When I import an Update Only row for the KYC with the "Correspondence Address" cell blank
    Then the KYC import row succeeds
