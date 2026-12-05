# Spec Delta

## Purpose

Cross-document verification for the KYC Doc Extractor agent — compares the same field value extracted from two different uploaded documents and surfaces mismatches to the RM before form submission.

## ADDED Requirements

### Requirement: Cross-verification rule configuration
Each extraction rule in the KYC Doc Extractor agent's config SHALL optionally accept a cross-verification definition: a Cross-Verify Document Label (the label of a second uploaded document) and a Cross-Verify Prompt (the LLM prompt to extract the same field from that second document). When the cross-verify toggle is off or absent, the rule SHALL behave as extraction-only with no cross-verification step. The cross-verify document label SHALL reference a document label that exists as an upload field on the KYC form; it need NOT have its own extraction rule.

#### Scenario: Admin enables cross-verification for a rule
- **WHEN** the admin checks the Cross-Verify toggle on an extraction rule for PAN with primary document "PAN Card"
- **THEN** the config UI SHALL reveal two additional fields: Cross-Verify Document Label and Cross-Verify Prompt
- **AND** the admin fills in "CML" as the cross-verify document and "Extract the PAN number from this document" as the prompt
- **AND** on save, the rule's JSON SHALL include `cross_verify_doc: "CML"` and `cross_verify_prompt: "Extract the PAN number from this document"`

#### Scenario: Admin saves rule without cross-verification
- **WHEN** the admin leaves the Cross-Verify toggle off for an extraction rule
- **THEN** the rule's JSON SHALL NOT include `cross_verify_doc` or `cross_verify_prompt`
- **AND** extraction SHALL run as before with no cross-verification step

### Requirement: Cross-verification execution during extraction
When the agent runs extraction and a rule has cross-verification configured, the agent SHALL extract the field value from the primary document AND from the cross-verify document, then compare the two values (case-insensitive, whitespace-trimmed). The comparison result (match or mismatch) SHALL be stored in the extraction results alongside both extracted values and their source document labels.

#### Scenario: Both documents uploaded, values match
- **WHEN** extraction runs for a PAN rule with primary="PAN Card" and cross-verify="CML"
- **AND** PAN Card yields "ABCDE1234F" and CML yields "ABCDE1234F"
- **THEN** the extraction result for PAN SHALL record status "verified", primary_value "ABCDE1234F", cross_verify_value "ABCDE1234F", and cross_verify_doc "CML"
- **AND** the field value written to the KYC SHALL be "ABCDE1234F"

#### Scenario: Both documents uploaded, values differ
- **WHEN** extraction runs for a PAN rule with primary="PAN Card" and cross-verify="CML"
- **AND** PAN Card yields "ABCDE1234F" and CML yields "XYZAB5678G"
- **THEN** the extraction result for PAN SHALL record status "mismatch", primary_value "ABCDE1234F", cross_verify_value "XYZAB5678G", and cross_verify_doc "CML"
- **AND** the field value written to the KYC SHALL be the primary document's value "ABCDE1234F"

#### Scenario: Cross-verify document not uploaded
- **WHEN** extraction runs for a PAN rule with cross-verify="CML" but no document labelled "CML" is uploaded on the KYC
- **THEN** extraction SHALL proceed from the primary document only
- **AND** the extraction result for PAN SHALL record status "extracted" (no cross-verification attempted), with cross_verify_doc "CML" and cross_verify_value null
- **AND** no error or warning SHALL be shown for the missing cross-verify document

#### Scenario: Primary document not uploaded
- **WHEN** extraction runs for a PAN rule with primary="PAN Card" but no PAN Card is uploaded
- **THEN** extraction SHALL skip that rule entirely (as today)
- **AND** no extraction result SHALL be recorded for PAN

### Requirement: Cross-verification result storage
Cross-verification results SHALL be stored in the InvestorKyc's json_fields under the key `extraction_results`. Each field's result SHALL include: `target_field`, `status` (one of "extracted", "verified", "mismatch"), `primary_doc`, `primary_value`, `cross_verify_doc` (if configured), `cross_verify_value` (if extracted), and `extracted_at` timestamp. Re-running extraction SHALL replace previous results entirely.

#### Scenario: Results persist across page loads
- **WHEN** extraction completes and writes results to `extraction_results`
- **AND** the RM navigates away and returns to the KYC form
- **THEN** the stored extraction results SHALL still be available for rendering field indicators

#### Scenario: Re-extraction replaces previous results
- **WHEN** the RM replaces a document and re-runs extraction
- **THEN** the entire `extraction_results` key SHALL be replaced with new results
- **AND** no stale results from the previous extraction SHALL remain
