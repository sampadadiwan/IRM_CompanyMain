@kyc
Feature: KYC Doc Extractor Field Indicators and Extraction Report
  As a fund admin I want to see extraction indicators next to form fields and
  a consolidated Extraction Report tab on the KYC show page, so I can quickly
  identify which fields were verified, mismatched, or stale

  Background:
    Given Im logged in as a user "" for an entity "name=IndicatorFund;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an existing investor "investor_name=IndicatorInvestor" with "1" users
    And the entity has kyc_doc_first_wizard enabled
    And there is a KycDocExtractorAgent configured for the entity

  # ─────────────────────────────────────────────────────────────────────────────
  # 1. Extraction Summary Banner
  # ─────────────────────────────────────────────────────────────────────────────

  @kyc_indicators @rack_test
  Scenario: Extraction summary banner shows after extraction
    Given there is a KYC for the investor with extraction results:
      | target_field | status    | primary_value | source_doc |
      | PAN          | verified  | ABCDE1234F    | PAN Card   |
      | full_name    | extracted | Acme Corp     | CML        |
      | address      | mismatch  | 123 MG Road   | Address Proof |
    When I visit the KYC edit page as the fund admin
    Then I should see "Extraction complete — review needed."
    And the extraction banner should show "1" verified count
    And the extraction banner should show "1" mismatch count

  @kyc_indicators @rack_test
  Scenario: No extraction banner when no extraction results exist
    Given there is a KYC for the investor without extraction results
    When I visit the KYC edit page as the fund admin
    Then I should not see "Extraction complete"

  # ─────────────────────────────────────────────────────────────────────────────
  # 2. Field-level indicators on KYC form
  # ─────────────────────────────────────────────────────────────────────────────

  @kyc_indicators @rack_test
  Scenario: Verified field shows green indicator badge
    Given there is a KYC for the investor with extraction results:
      | target_field | status   | primary_value | source_doc |
      | PAN          | verified | ABCDE1234F    | PAN Card   |
    When I visit the KYC edit page as the fund admin
    Then the "PAN" field should have a "verified" extraction indicator

  @kyc_indicators @rack_test
  Scenario: Mismatched field shows red indicator badge
    Given there is a KYC for the investor with extraction results:
      | target_field | status   | primary_value | source_doc    | cross_verify_doc | cross_verify_value |
      | PAN          | mismatch | ABCDE1234F    | PAN Card      | CML              | XYZAB5678G         |
    When I visit the KYC edit page as the fund admin
    Then the "PAN" field should have a "mismatch" extraction indicator

  @kyc_indicators @rack_test
  Scenario: Stale field shows warning indicator badge
    Given there is a KYC for the investor with extraction results:
      | target_field | status | primary_value | source_doc | freshness_months | max_age_months |
      | PAN          | stale  | ABCDE1234F    | PAN Card   | 23               | 6              |
    When I visit the KYC edit page as the fund admin
    Then the "PAN" field should have a "stale" extraction indicator

  # ─────────────────────────────────────────────────────────────────────────────
  # 3. Extraction Report Tab on KYC show page
  # ─────────────────────────────────────────────────────────────────────────────

  @kyc_indicators @rack_test
  Scenario: Extraction Report tab appears when extraction results exist
    Given there is a KYC for the investor with extraction results:
      | target_field | status    | primary_value | source_doc |
      | PAN          | verified  | ABCDE1234F    | PAN Card   |
      | full_name    | extracted | Acme Corp     | CML        |
    When I visit the KYC show page as the fund admin
    Then I should see an "Extraction Report" tab
    And the extraction report should show "1" verified badge count
    And the extraction report should show "1" extracted badge count

  @kyc_indicators @rack_test
  Scenario: Extraction Report tab is hidden when no extraction results
    Given there is a KYC for the investor without extraction results
    When I visit the KYC show page as the fund admin
    Then I should not see an "Extraction Report" tab

  @kyc_indicators @rack_test
  Scenario: Extraction Report tab is visible for the KYC's own investor
    Given there is a KYC for the investor with extraction results:
      | target_field | status   | primary_value | source_doc |
      | PAN          | verified | ABCDE1234F    | PAN Card   |
    When I visit the KYC show page as the investor
    Then I should see an "Extraction Report" tab

  # ─────────────────────────────────────────────────────────────────────────────
  # 4. Re-extract button
  # ─────────────────────────────────────────────────────────────────────────────

  @kyc_indicators @rack_test
  Scenario: Re-extract button is shown on unverified KYC with extraction results
    Given there is a KYC for the investor with extraction results:
      | target_field | status    | primary_value | source_doc |
      | PAN          | extracted | ABCDE1234F    | PAN Card   |
    And the investor KYC is not verified
    When I visit the KYC show page as the fund admin
    And I open the KYC Actions dropdown
    Then I should see "Re-extract from Documents" in the dropdown menu

  @kyc_indicators @rack_test
  Scenario: Re-extract button is hidden on verified KYC
    Given there is a KYC for the investor with extraction results:
      | target_field | status    | primary_value | source_doc |
      | PAN          | extracted | ABCDE1234F    | PAN Card   |
    And the investor KYC is verified
    When I visit the KYC show page as the fund admin
    And I open the KYC Actions dropdown
    Then I should not see "Re-extract from Documents" in the dropdown menu

  # ─────────────────────────────────────────────────────────────────────────────
  # 5. Extraction Report tab navigation (badge pills)
  # ─────────────────────────────────────────────────────────────────────────────

  @kyc_indicators
  Scenario: Clicking badge pills on Extraction Report toggles content sections
    Given there is a KYC for the investor with extraction results:
      | target_field | status    | primary_value | source_doc    |
      | PAN          | verified  | ABCDE1234F    | PAN Card      |
      | address      | mismatch  | 123 MG Road   | Address Proof |
    When I visit the KYC show page as the fund admin
    And I click the "Extraction Report" tab
    And I click the "Mismatches" badge pill
    Then I should see the mismatches detail card
    And I should not see the verified detail card
    When I click the "Verified" badge pill
    Then I should see the verified detail card
    And I should not see the mismatches detail card
