# Spec Delta

## Purpose

Document freshness checking during extraction — validates each uploaded document's age against a configurable limit and flags stale documents before the KYC form is pre-filled.

## ADDED Requirements

### Requirement: Freshness rule configuration
Each extraction rule in the KYC Doc Extractor agent's config SHALL optionally accept a freshness check definition: a Check Freshness toggle and a Max Age Months value (positive integer, minimum 1). When the freshness toggle is off or absent, the rule SHALL skip freshness checking for that document. Multiple rules sharing the same document label SHALL share the same freshness outcome — the agent SHALL check each document's freshness once, not per-rule.

#### Scenario: Admin enables freshness check for a rule
- **WHEN** the admin checks the Freshness toggle on an extraction rule for "Board Resolution"
- **THEN** the config UI SHALL reveal a Max Age Months numeric input
- **AND** the admin enters 6
- **AND** on save, the rule's JSON SHALL include `check_freshness: true` and `max_age_months: 6`

#### Scenario: Admin saves rule without freshness check
- **WHEN** the admin leaves the Freshness toggle off for an extraction rule
- **THEN** the rule's JSON SHALL NOT include `check_freshness` or `max_age_months`
- **AND** no freshness check SHALL run for that document during extraction

### Requirement: Freshness check execution during extraction
When the agent runs extraction and a rule has freshness checking enabled, the agent SHALL determine the document's date by asking the LLM to extract the issue/certification date from the document content. The agent SHALL compare the extracted date against today's date minus the configured max_age_months. If the document is older than the limit, all fields extracted from that document SHALL have their extraction result marked with `freshness_status: "stale"` and `document_age_months` and `max_age_months`. If the document is within the limit, freshness_status SHALL be "fresh".

#### Scenario: Document within age limit
- **WHEN** extraction runs for a Board Resolution rule with max_age_months=6
- **AND** the Board Resolution's extracted date is 3 months ago
- **THEN** extraction results for fields from this document SHALL record freshness_status "fresh" and document_age_months 3

#### Scenario: Document exceeds age limit
- **WHEN** extraction runs for a Board Resolution rule with max_age_months=6
- **AND** the Board Resolution's extracted date is 14 months ago
- **THEN** extraction results for fields from this document SHALL record freshness_status "stale", document_age_months 14, and max_age_months 6
- **AND** the extracted values SHALL still be written to the KYC fields (freshness is advisory, not blocking)

#### Scenario: Document date cannot be determined
- **WHEN** the LLM cannot extract a date from the uploaded document
- **THEN** extraction results for fields from this document SHALL record freshness_status "unknown" and freshness_note "Could not determine document date — using upload date"
- **AND** the agent SHALL fall back to the document's upload timestamp for the age comparison

### Requirement: Freshness results included in extraction results
Freshness outcomes SHALL be stored alongside extraction results in the same `extraction_results` json_fields key. Each field result that has a freshness-checked source document SHALL include `freshness_status`, `document_age_months`, and `max_age_months`. The freshness check SHALL run independently of cross-verification — a field can have both a cross-verify result and a freshness result.

#### Scenario: Field has both cross-verification and freshness
- **WHEN** a PAN rule has cross-verify="CML" and check_freshness=true with max_age_months=12
- **AND** both documents are uploaded and PAN matches, but the PAN Card is 15 months old
- **THEN** the extraction result for PAN SHALL record status "verified" (cross-verify passed) AND freshness_status "stale" with document_age_months 15
