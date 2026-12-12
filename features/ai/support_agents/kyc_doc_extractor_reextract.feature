Feature: KYC Doc Extractor Re-extract Robustness
  As a fund operations admin
  I want re-extraction to handle edge cases correctly
  So that badges, validation, and cross-verify results persist across form saves and re-extractions

  # Covers: form save preservation, blank_only stub entries, standalone validation
  # for skipped documents, validation propagation to stubs, and multi-doc XV on re-extract.

  Background:
    Given there is a user "" for an entity "entity_type=Investment Fund"
    And there is an existing investor "investor_name=Test Investor"
    And the entity has an active employee
    And there is an InvestorKyc record for the investor
    And the KYC doc extractor agent is enabled for the entity

  # ── R1: Form save preserves extraction_results ──────────────────────────
  Scenario: Saving the KYC form does not wipe extraction_results
    Given the KYC has extraction_results with status "verified" for field "PAN"
    And the KYC field "PAN" already has value "ABCDE1234F"
    When the fund admin saves the KYC form with updated fields
    Then the extraction_results for "PAN" should still exist
    And the extraction_results for "PAN" should have status "verified"

  # ── R2: Blank_only re-extract creates stub entries for all configured fields
  Scenario: Re-extract in blank_only mode creates stubs for fields with existing values
    Given the extractor has a rule for "PAN Card" extracting "PAN" without cross-verify
    And the extractor has a rule for "CML" extracting "full_name" without cross-verify
    And the KYC has a stubbed document labeled "PAN Card"
    And the KYC has a stubbed document labeled "CML"
    And the KYC field "PAN" already has value "ABCDE1234F"
    And the KYC field "full_name" already has value "Acme Corp"
    And the KycDocExtractorAgent overwrite_mode is "blank_only"
    When I run the KYC doc extractor agent
    Then the extraction_results should have an entry for "PAN" with status "extracted"
    And the extraction_results should have an entry for "full_name" with status "extracted"
    And the extraction_results entry for "PAN" should have primary_value "ABCDE1234F"

  # ── R3: Blank_only re-extract preserves XV results on stubs ──────────────
  Scenario: Re-extract in blank_only mode preserves cross-verify results on stub entries
    Given the extractor has a rule for "PAN Card" extracting "PAN" with cross-verify against "CML"
    And the KYC has a stubbed document labeled "PAN Card"
    And the KYC has a stubbed document labeled "CML"
    And the KYC field "PAN" already has value "ABCDE1234F"
    And the KycDocExtractorAgent overwrite_mode is "blank_only"
    And the LLM will extract "ABCDE1234F" for "PAN" from "CML"
    When I run the KYC doc extractor agent
    Then the extraction_results for "PAN" should have status "verified"
    And the extraction_results for "PAN" should have cross_verify_doc "CML"

  # ── R4: Standalone validation for skipped documents on re-extract ───────
  Scenario: Re-extract validates skipped documents when validate_documents is enabled
    Given the extractor has a rule for "Upload Tax ID" extracting "PAN" without cross-verify
    And the KYC has a stubbed document labeled "Upload Tax ID"
    And the KYC field "PAN" already has value "ABCDE1234F"
    And the KycDocExtractorAgent overwrite_mode is "blank_only"
    And the agent has validate_documents enabled
    And the LLM validation will return invalid for "Upload Tax ID" with note "This is an AI Certificate, not a Tax ID"
    When I run the KYC doc extractor agent
    Then the extraction_results for "PAN" should have status "invalid_doc"
    And the extraction_results for "PAN" should have validation_note "This is an AI Certificate, not a Tax ID"

  # ── R5: Validation propagates to stub entries for the same document ─────
  Scenario: Validation results propagate to all stub entries for the same document
    Given the extractor has a rule for "PAN Card" extracting "PAN" without cross-verify
    And the extractor has a rule for "PAN Card" extracting "father_name" without cross-verify
    And the KYC has a stubbed document labeled "PAN Card"
    And the KYC field "PAN" already has value "ABCDE1234F"
    And the KYC field "father_name" already has value "John Doe"
    And the KycDocExtractorAgent overwrite_mode is "blank_only"
    And the agent has validate_documents enabled
    And the LLM validation will return invalid for "PAN Card" with note "Document is a cancelled cheque, not PAN card"
    When I run the KYC doc extractor agent
    Then the extraction_results for "PAN" should have status "invalid_doc"
    And the extraction_results for "father_name" should have status "invalid_doc"

  # ── R6: Multi-doc XV with worst-of on re-extract stubs ──────────────────
  Scenario: Re-extract with multi-doc XV uses worst-of status on stub entries
    Given the extractor has a rule for "PAN Card" extracting "PAN" with cross-verify against "CML"
    And the extractor has a rule for "PAN Card" extracting "PAN" with cross-verify against "AI Certificate"
    And the KYC has a stubbed document labeled "PAN Card"
    And the KYC has a stubbed document labeled "CML"
    And the KYC has a stubbed document labeled "AI Certificate"
    And the KYC field "PAN" already has value "ABCDE1234F"
    And the KycDocExtractorAgent overwrite_mode is "blank_only"
    And the LLM will extract "ABCDE1234F" for "PAN" from "CML"
    And the LLM will extract "XYZAB5678G" for "PAN" from "AI Certificate"
    When I run the KYC doc extractor agent
    Then the extraction_results for "PAN" should have status "mismatch"
    And the extraction_results for "PAN" should have cross_verifications with 2 entries

  # ── R7: a wrong document is replaced — its value is read again and the flag clears ──
  Scenario: Replacing a wrong document re-reads the value that came from it
    Given the extractor has a rule for "Address Proof" extracting "address" without cross-verify
    And the KYC has a stubbed document labeled "Address Proof"
    And the KYC field "address" is blank
    And the KycDocExtractorAgent overwrite_mode is "blank_only"
    And the agent has validate_documents enabled
    And the LLM will extract "1 Wrong Street" for "address" from "Address Proof"
    And the LLM validation will return invalid for "Address Proof" with note "This is a bank statement"
    When I run the KYC doc extractor agent
    Then the extraction_results for "address" should have status "invalid_doc"
    Given the LLM validation will return valid for "Address Proof"
    And the LLM will extract "2 Right Road" for "address" from "Address Proof"
    When I run the KYC doc extractor agent
    Then the extraction_results for "address" should have status "extracted"
    And the KYC field "address" is set to "2 Right Road"

  # ── R8: Edge case — a value a person corrected in between is theirs: never overwritten ──
  Scenario: Replacing a wrong document keeps a value corrected by hand
    Given the extractor has a rule for "Address Proof" extracting "address" without cross-verify
    And the KYC has a stubbed document labeled "Address Proof"
    And the KYC field "address" is blank
    And the KycDocExtractorAgent overwrite_mode is "blank_only"
    And the agent has validate_documents enabled
    And the LLM will extract "1 Wrong Street" for "address" from "Address Proof"
    And the LLM validation will return invalid for "Address Proof" with note "This is a bank statement"
    When I run the KYC doc extractor agent
    Given the KYC field "address" already has value "3 Typed Lane"
    And the LLM validation will return valid for "Address Proof"
    And the LLM will extract "2 Right Road" for "address" from "Address Proof"
    When I run the KYC doc extractor agent
    Then the KYC field "address" remains "3 Typed Lane"
    And the extraction_results for "address" should have status "extracted"
    And the extraction_results entry for "address" should have primary_value "3 Typed Lane"

  # ── R9: results about whole documents are kept one per document ──
  Scenario: Two wrong documents without extraction rules are both reported
    Given the extractor has a rule for "PAN Card" extracting "PAN" without cross-verify
    And the KYC has a stubbed document labeled "Photo"
    And the KYC has a stubbed document labeled "Board Resolution"
    And the agent has validate_documents enabled
    And the LLM validation will return invalid for "Photo" with note "This is an invoice"
    And the LLM validation will return invalid for "Board Resolution" with note "This is a photo"
    When I run the KYC doc extractor agent
    Then the extraction_results should list "Photo, Board Resolution" as invalid documents
