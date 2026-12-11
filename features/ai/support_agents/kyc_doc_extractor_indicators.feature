@kyc_indicators
Feature: KYC Doc Extractor Inline Field Indicators
  As a fund operations admin
  I want to see verification status badges next to form fields after extraction
  So that I can quickly identify mismatches and stale documents

  # After extraction runs, the KYC form renders inline badges next to fields that have
  # extraction results. Badge colour: green (verified), yellow (stale/warning), red (mismatch).
  # A summary banner at the top shows counts of total, mismatches, and warnings.

  Background:
    Given there is a user "" for an entity "entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an existing investor "investor_name=Test Investor"
    And the entity has an active employee
    And there is an InvestorKyc record for the investor
    And the KYC doc extractor agent is enabled for the entity

  # ── H1: Verified field shows green badge ────────────────────────────────
  @rack_test
  Scenario: Cross-verified field shows Verified badge on the form
    Given the KYC has extraction results with PAN status "verified"
    When I visit the KYC edit page as the fund admin
    Then the "PAN" field should have a "verified" extraction indicator

  # ── H2: Mismatch field shows red badge ─────────────────────────────────
  @rack_test
  Scenario: Mismatched field shows Mismatch badge on the form
    Given the KYC has extraction results with PAN status "mismatch"
    When I visit the KYC edit page as the fund admin
    Then the "PAN" field should have a "mismatch" extraction indicator

  # ── H3: Stale document shows warning badge ─────────────────────────────
  @rack_test
  Scenario: Field from a stale document shows Stale Doc badge
    Given the KYC has extraction results with PAN freshness_status "stale"
    When I visit the KYC edit page as the fund admin
    Then the "PAN" field should have a "stale" extraction indicator

  # ── H4: Extracted-only field shows info badge ──────────────────────────
  @rack_test
  Scenario: Field extracted without cross-verify shows Extracted badge
    Given the KYC has extraction results with PAN status "extracted"
    When I visit the KYC edit page as the fund admin
    Then the "PAN" field should have a "extracted" extraction indicator

  # ── H5: Summary banner shows counts ────────────────────────────────────
  @rack_test
  Scenario: Summary banner shows extraction counts when doc_first_done
    Given the KYC has extraction results with 5 total and 1 mismatch and 1 stale
    When I visit the KYC edit page with doc_first_done param
    Then I should see the extraction summary banner
    And the extraction banner should show "1" mismatch count

  # ── H6: All-clear summary banner ───────────────────────────────────────
  @rack_test
  Scenario: Summary banner shows success when no mismatches or warnings
    Given the KYC has extraction results with 3 verified and 0 issues
    When I visit the KYC edit page with doc_first_done param
    Then I should see the success extraction summary banner

  # ── E1: No extraction results → no indicators ─────────────────────────
  @rack_test
  Scenario: Form without extraction results shows no indicator badges
    Given the KYC has no extraction results
    When I visit the KYC edit page as the fund admin
    Then I should not see any extraction indicator badges

  # ── E2: No extraction results → no summary banner ─────────────────────
  @rack_test
  Scenario: Summary banner not shown when no extraction results exist
    Given the KYC has no extraction results
    When I visit the KYC edit page with doc_first_done param
    Then I should not see the extraction summary banner
