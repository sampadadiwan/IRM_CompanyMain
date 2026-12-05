Feature: KYC Doc Extractor Inline Field Indicators
  As a fund operations admin
  I want to see verification status badges next to form fields after extraction
  So that I can quickly identify mismatches and stale documents

  # After extraction runs, the KYC form renders inline badges next to fields that have
  # extraction results. Badge colour: green (verified), yellow (stale/warning), red (mismatch).
  # A summary banner at the top shows counts of total, mismatches, and warnings.

  Background:
    Given there is a user "" for an entity "entity_type=Investment Fund"
    And there is an existing investor "investor_name=Test Investor"
    And the entity has an active employee
    And there is an InvestorKyc record for the investor
    And the KYC doc extractor agent is enabled for the entity

  # ── H1: Verified field shows green badge ────────────────────────────────
  Scenario: Cross-verified field shows Verified badge on the form
    Given the KYC has extraction results with PAN status "verified"
    When I visit the KYC edit form
    Then I should see a "Verified" badge next to the PAN field
    And the badge should have the success colour

  # ── H2: Mismatch field shows red badge ─────────────────────────────────
  Scenario: Mismatched field shows Mismatch badge on the form
    Given the KYC has extraction results with PAN status "mismatch"
    When I visit the KYC edit form
    Then I should see a "Mismatch" badge next to the PAN field
    And the badge should have the danger colour

  # ── H3: Stale document shows warning badge ─────────────────────────────
  Scenario: Field from a stale document shows Stale Doc badge
    Given the KYC has extraction results with PAN status "extracted" and freshness_status "stale"
    When I visit the KYC edit form
    Then I should see a "Stale Doc" badge next to the PAN field
    And the badge should have the warning colour

  # ── H4: Extracted-only field shows info badge ──────────────────────────
  Scenario: Field extracted without cross-verify shows Extracted badge
    Given the KYC has extraction results with PAN status "extracted"
    When I visit the KYC edit form
    Then I should see an "Extracted" badge next to the PAN field

  # ── H5: Summary banner shows counts ────────────────────────────────────
  Scenario: Summary banner shows extraction counts when doc_first_done
    Given the KYC has extraction results with 5 total, 1 mismatch, 1 stale
    When I visit the KYC edit form with doc_first_done param
    Then I should see the extraction summary banner
    And the banner should mention "1 mismatch"
    And the banner should mention "1 document"

  # ── H6: All-clear summary banner ───────────────────────────────────────
  Scenario: Summary banner shows success when no mismatches or warnings
    Given the KYC has extraction results with 3 verified and 0 issues
    When I visit the KYC edit form with doc_first_done param
    Then I should see the success extraction summary banner
    And the banner should mention "3 fields extracted successfully"

  # ── E1: No extraction results → no indicators ─────────────────────────
  Scenario: Form without extraction results shows no indicator badges
    Given the KYC has no extraction results
    When I visit the KYC edit form
    Then I should not see any extraction indicator badges

  # ── E2: No extraction results → no summary banner ─────────────────────
  Scenario: Summary banner not shown when no extraction results exist
    Given the KYC has no extraction results
    When I visit the KYC edit form with doc_first_done param
    Then I should see the default doc-first success banner
    And I should not see the extraction summary banner

  # ── E3: Badge tooltip shows details ────────────────────────────────────
  Scenario: Clicking a badge shows tooltip with extraction details
    Given the KYC has extraction results with PAN status "mismatch" and cross_verify_value "XYZAB5678G"
    When I visit the KYC edit form
    And I click the extraction badge for PAN
    Then I should see a tooltip showing the source document
    And the tooltip should show the cross-verify value "XYZAB5678G"
    And the tooltip should show the mismatch status
