# Spec Delta

## Purpose

Inline field-level indicators on the KYC form — renders verification status badges (verified, warning, mismatch) next to each extracted field so the RM can see at a glance which values need manual review.

## ADDED Requirements

### Requirement: Field indicator rendering on KYC form
After extraction has run on a KYC, the edit form SHALL render an inline indicator badge next to each field that has an extraction result. The indicator SHALL be one of three types: 🟢 Verified (green badge), 🟡 Warning (amber badge), or 🔴 Mismatch (red badge). Fields without extraction results (manually filled or not configured for extraction) SHALL show no indicator.

#### Scenario: Verified field indicator
- **WHEN** the KYC form renders a field whose extraction result has status "verified" or "extracted" and freshness_status is "fresh" or absent
- **THEN** a green "Verified" badge SHALL appear immediately after the field input
- **AND** the badge text SHALL read "Verified" for cross-verified fields or "Extracted" for single-source fields

#### Scenario: Mismatch field indicator
- **WHEN** the KYC form renders a field whose extraction result has status "mismatch"
- **THEN** a red "Mismatch" badge SHALL appear immediately after the field input
- **AND** the badge SHALL take visual priority over any freshness warning on the same field

#### Scenario: Warning field indicator from stale document
- **WHEN** the KYC form renders a field whose extraction result has freshness_status "stale"
- **AND** the field's cross-verify status is NOT "mismatch"
- **THEN** an amber "Warning" badge SHALL appear immediately after the field input

#### Scenario: No extraction results exist
- **WHEN** the KYC form renders for a KYC that has never had extraction run
- **THEN** no indicator badges SHALL appear on any field
- **AND** the form SHALL look exactly as it does today

### Requirement: Indicator tooltip with details
Clicking or hovering over a field indicator badge SHALL show a tooltip or popover with detailed information about the extraction and verification result for that field. The tooltip SHALL include the source document name, extracted value, and — for cross-verified fields — the cross-verify document name and its extracted value. For stale documents, the tooltip SHALL include the document age and the configured limit.

#### Scenario: Tooltip for verified cross-verified field
- **WHEN** the RM clicks the green "Verified" badge next to the PAN field
- **THEN** a tooltip SHALL appear showing: "PAN Card: ABCDE1234F — matches CML: ABCDE1234F"

#### Scenario: Tooltip for mismatched field
- **WHEN** the RM clicks the red "Mismatch" badge next to the PAN field
- **THEN** a tooltip SHALL appear showing: "PAN Card: ABCDE1234F — does not match CML: XYZAB5678G. Check both documents and correct the value."

#### Scenario: Tooltip for stale document warning
- **WHEN** the RM clicks the amber "Warning" badge next to a field extracted from a stale document
- **THEN** a tooltip SHALL appear showing: "Board Resolution is 14 months old (limit: 6 months). Consider requesting an updated document."

### Requirement: Extraction summary banner
When extraction results exist for a KYC, the KYC edit form SHALL show a summary banner above the form fields. The banner SHALL display counts of: total fields extracted, fields verified, fields with warnings, and fields with mismatches. The banner SHALL NOT appear when no extraction has run.

#### Scenario: Banner with mixed results
- **WHEN** the KYC form loads with extraction results showing 8 extracted fields, 6 verified, 1 warning, 1 mismatch
- **THEN** a banner SHALL appear above the form: "✅ 8 fields extracted · 🔴 1 mismatch · 🟡 1 warning"

#### Scenario: Banner with all verified
- **WHEN** the KYC form loads with extraction results showing 5 extracted fields, all verified, no warnings or mismatches
- **THEN** a banner SHALL appear above the form: "✅ 5 fields extracted — all verified"

#### Scenario: No extraction results
- **WHEN** the KYC form loads for a KYC with no extraction results
- **THEN** no summary banner SHALL appear

### Requirement: Indicators on custom fields
Field indicators SHALL appear on both standard fields (database columns on InvestorKyc) and custom fields (FormCustomFields stored in json_fields). The indicator lookup SHALL match by target_field name from the extraction result, regardless of whether the field is a standard column or a custom field.

#### Scenario: Custom field shows indicator
- **WHEN** an extraction rule targets a custom field "swift_code" and extraction runs successfully
- **THEN** the custom field input on the KYC form SHALL show a green "Extracted" badge, identical in appearance to standard field indicators

#### Scenario: Standard field shows indicator
- **WHEN** an extraction rule targets the standard "PAN" column and extraction runs with cross-verification matching
- **THEN** the PAN field input on the KYC form SHALL show a green "Verified" badge

### Requirement: Indicators are advisory only
Field indicators SHALL NOT prevent the RM from editing any field value or submitting the KYC form. All indicators are informational. When the RM edits a field that has an indicator, the indicator SHALL remain visible but the tooltip SHALL note "Value was manually edited after extraction."

#### Scenario: RM edits a mismatched field
- **WHEN** the PAN field shows a red "Mismatch" badge and the RM changes the PAN value
- **THEN** the red badge SHALL remain visible
- **AND** the tooltip SHALL add a note: "Value was manually edited after extraction"
- **AND** the form SHALL allow submission without restriction

#### Scenario: RM submits with mismatches present
- **WHEN** the KYC form has one or more fields with red "Mismatch" badges
- **AND** the RM clicks Submit
- **THEN** the form SHALL submit normally without blocking or additional confirmation
