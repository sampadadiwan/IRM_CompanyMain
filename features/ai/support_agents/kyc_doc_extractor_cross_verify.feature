Feature: KYC Doc Extractor Cross-Document Verification
  As a fund operations admin
  I want the doc extractor agent to cross-verify extracted values against a second document
  So that data mismatches between documents are caught before KYC approval

  # Cross-verification extracts the same field from two different documents and compares
  # the values. Configured per extraction rule via cross_verify_doc and cross_verify_prompt.
  # Uses normalize_for_comparison (strip, downcase, collapse spaces) for comparison.

  Background:
    Given there is a user "" for an entity "entity_type=Investment Fund"
    And there is an existing investor "investor_name=Test Investor"
    And the entity has an active employee
    And there is an InvestorKyc record for the investor
    And the KYC doc extractor agent is enabled for the entity

  # ── H1: Cross-verify match → "verified" status ─────────────────────────
  Scenario: Matching values across two documents produce verified status
    Given the extractor has a rule for "PAN Card" extracting "PAN" with cross-verify against "CML"
    And the KYC has an uploaded document labeled "PAN Card"
    And the KYC has an uploaded document labeled "CML"
    And the LLM will extract "ABCDE1234F" for "PAN" from "PAN Card"
    And the LLM will extract "ABCDE1234F" for "PAN" from "CML"
    When I run the KYC doc extractor agent
    Then the extraction results for "PAN" should have status "verified"
    And the extraction results for "PAN" should have cross_verify_doc "CML"

  # ── H2: Cross-verify mismatch → "mismatch" status ──────────────────────
  Scenario: Mismatched values across two documents produce mismatch status
    Given the extractor has a rule for "PAN Card" extracting "PAN" with cross-verify against "CML"
    And the KYC has an uploaded document labeled "PAN Card"
    And the KYC has an uploaded document labeled "CML"
    And the LLM will extract "ABCDE1234F" for "PAN" from "PAN Card"
    And the LLM will extract "XYZAB5678G" for "PAN" from "CML"
    When I run the KYC doc extractor agent
    Then the extraction results for "PAN" should have status "mismatch"
    And the extraction results for "PAN" should have cross_verify_value "XYZAB5678G"

  # ── H3: Normalisation handles whitespace and case differences ──────────
  Scenario: Values that differ only in case and whitespace are treated as matching
    Given the extractor has a rule for "PAN Card" extracting "PAN" with cross-verify against "CML"
    And the KYC has an uploaded document labeled "PAN Card"
    And the KYC has an uploaded document labeled "CML"
    And the LLM will extract "ABCDE 1234F" for "PAN" from "PAN Card"
    And the LLM will extract "abcde1234f" for "PAN" from "CML"
    When I run the KYC doc extractor agent
    Then the extraction results for "PAN" should have status "verified"

  # ── E1: Cross-verify document not uploaded → graceful skip ─────────────
  Scenario: Missing cross-verify document skips verification without error
    Given the extractor has a rule for "PAN Card" extracting "PAN" with cross-verify against "CML"
    And the KYC has an uploaded document labeled "PAN Card"
    And the KYC does not have a document labeled "CML"
    And the LLM will extract "ABCDE1234F" for "PAN" from "PAN Card"
    When I run the KYC doc extractor agent
    Then the extraction results for "PAN" should have status "extracted"
    And the PAN field should still be populated with "ABCDE1234F"

  # ── E2: LLM error during cross-verify → field still extracted ──────────
  Scenario: LLM failure during cross-verification does not block extraction
    Given the extractor has a rule for "PAN Card" extracting "PAN" with cross-verify against "CML"
    And the KYC has an uploaded document labeled "PAN Card"
    And the KYC has an uploaded document labeled "CML"
    And the LLM will extract "ABCDE1234F" for "PAN" from "PAN Card"
    And the LLM will raise an error when extracting from "CML"
    When I run the KYC doc extractor agent
    Then the extraction results for "PAN" should have status "extracted"
    And the PAN field should still be populated with "ABCDE1234F"

  # ── E3: Re-extraction replaces previous results ────────────────────────
  Scenario: Running extraction again replaces previous extraction results
    Given the extractor has a rule for "PAN Card" extracting "PAN" with cross-verify against "CML"
    And the KYC has an uploaded document labeled "PAN Card"
    And the KYC has an uploaded document labeled "CML"
    And the KYC already has extraction results from a previous run
    And the LLM will extract "NEWPAN999X" for "PAN" from "PAN Card"
    And the LLM will extract "NEWPAN999X" for "PAN" from "CML"
    When I run the KYC doc extractor agent
    Then the extraction results should contain only results from the latest run
    And the extraction results for "PAN" should have primary_value "NEWPAN999X"

  # ── H4: Partial match — values substantially same but with minor differences ─
  Scenario: Partially matching values produce partial_match status with reason
    Given the extractor has a rule for "Address Proof" extracting "address" with cross-verify against "CML"
    And the KYC has an uploaded document labeled "Address Proof"
    And the KYC has an uploaded document labeled "CML"
    And the LLM will extract "123 MG Road, Mumbai 400001" for "address" from "Address Proof"
    And the LLM will extract "123 MG Road, Mumbai" for "address" from "CML"
    And the LLM comparison will return "partial_match" with reason "address matches but pincode missing from CML"
    When I run the KYC doc extractor agent
    Then the extraction results for "address" should have status "partial_match"
    And the extraction results for "address" should have match_reason "address matches but pincode missing from CML"

  # ── H5: Multi-document cross-verify — worst-of status wins ─────────────
  Scenario: Same field cross-verified against two documents uses worst-of status
    Given the extractor has a rule for "PAN Card" extracting "PAN" with cross-verify against "CML"
    And the extractor has a rule for "PAN Card" extracting "PAN" with cross-verify against "AI Certificate"
    And the KYC has an uploaded document labeled "PAN Card"
    And the KYC has an uploaded document labeled "CML"
    And the KYC has an uploaded document labeled "AI Certificate"
    And the LLM will extract "ABCDE1234F" for "PAN" from "PAN Card"
    And the LLM will extract "ABCDE1234F" for "PAN" from "CML"
    And the LLM will extract "XYZAB5678G" for "PAN" from "AI Certificate"
    When I run the KYC doc extractor agent
    Then the extraction results for "PAN" should have status "mismatch"
    And the extraction results for "PAN" should have cross_verifications with 2 entries
    And the extraction results for "PAN" cross_verifications should include "CML" with status "verified"
    And the extraction results for "PAN" cross_verifications should include "AI Certificate" with status "mismatch"

  # ── E4: Rule without cross-verify → "extracted" status ─────────────────
  Scenario: Extraction rule with no cross-verify config produces extracted status
    Given the extractor has a rule for "PAN Card" extracting "PAN" without cross-verify
    And the KYC has an uploaded document labeled "PAN Card"
    And the LLM will extract "ABCDE1234F" for "PAN" from "PAN Card"
    When I run the KYC doc extractor agent
    Then the extraction results for "PAN" should have status "extracted"
    And the extraction results for "PAN" should not have a cross_verify_doc
