# KYC Doc Extractor Field Indicators — Spec (delta)

> This spec adds to the existing `kyc/doc-extractor-field-indicators` capability.

## MODIFIED Requirements

### Requirement: XV stub and placeholder entries always source as "Manual"

When the XV stub or placeholder loop creates an entry for a field that was NOT in the extraction results, `primary_doc` is always `"Manual"` — the value was on the form (typed by hand, from CKYC, etc.), never extracted from a document.

#### Scenario: XV-only rule with document uploaded

Given a rule has a blank extraction prompt and an XV rule against Upload Tax ID
And Upload Tax ID is uploaded
And PAN is typed by hand
When the verify run completes
Then the entry source is "Manual" (not "Upload Tax ID")
And the XV status (verified/mismatch) is preserved

#### Scenario: XV-only rule with document not uploaded

Given a rule has an XV rule but the primary document is not uploaded
And the field is filled manually
When the verify run completes
Then the entry source is "Manual"
And the XV status is preserved

#### Scenario: Extraction + XV rule with document uploaded

Given a rule has an extraction prompt AND an XV rule
And the document is uploaded
When the extraction run completes
Then the entry source is the document name (extraction loop created it)
And the XV status is preserved

### Requirement: Extraction Report shows per-row source label

The report uses `value_source` to display the correct source per row.

#### Scenario: Extracted value in report

Given a field was extracted by the agent (`value_source == "document"`)
When viewing the Extraction Report
Then the Source column shows "Extracted from {document name}"

#### Scenario: Manually entered value in report

Given a field was entered manually (`value_source == "form"` or absent)
When viewing the Extraction Report
Then the Source column shows "Entered manually"

### Requirement: Field tooltip shows source from value_source

The popover tooltip uses `value_source` to show "Extracted from {doc}" or "Entered manually" instead of always showing the document name.

#### Scenario: Tooltip for manually entered field

Given a field was entered manually with an XV result
When hovering over the field's extraction badge
Then the tooltip Source row shows "Entered manually"

#### Scenario: Tooltip for extracted field

Given a field was extracted from a document
When hovering over the field's extraction badge
Then the tooltip Source row shows "Extracted from {document name}"

### Requirement: Invalid documents do not populate form values

When `validate_documents` is enabled and the LLM determines the uploaded document is invalid (`document_valid == false`), the agent must NOT write extracted values to the form fields. The validation result (Invalid Doc badge) is still stored and shown.

#### Scenario: Invalid document skips extraction

Given validate_documents is enabled
And a Cancelled Cheque upload slot has an "Account Payment Instruction" form uploaded
When extraction runs
Then the document is flagged as invalid
And no values from that document are written to Bank Name, Branch Name, etc.
And the "Invalid Doc" badge is shown on each field

#### Scenario: Valid document proceeds with extraction

Given validate_documents is enabled
And a valid Cancelled Cheque is uploaded
When extraction runs
Then values are extracted and written to the form as normal
