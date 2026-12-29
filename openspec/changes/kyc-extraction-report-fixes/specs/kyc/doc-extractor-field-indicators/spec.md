# KYC Doc Extractor Field Indicators — Spec (delta)

> This spec adds to the existing `kyc/doc-extractor-field-indicators` capability.

## MODIFIED Requirements

### Requirement: XV stub and placeholder entries always source as "Manual"

When the XV stub or placeholder loop creates an entry for a field that was NOT in the extraction results, `primary_doc` is always `"Pre-filled"` — the value was on the form (typed by hand, from CKYC, FM pre-fill, etc.), never extracted from a document.

#### Scenario: XV-only rule with document uploaded

Given a rule has a blank extraction prompt and an XV rule against Upload Tax ID
And Upload Tax ID is uploaded
And PAN is typed by hand
When the verify run completes
Then the entry source is "Pre-filled" (not "Upload Tax ID")
And the XV status (verified/mismatch) is preserved

#### Scenario: XV-only rule with document not uploaded

Given a rule has an XV rule but the primary document is not uploaded
And the field is pre-filled on the form
When the verify run completes
Then the entry source is "Pre-filled"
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

Given a field was pre-filled on the form (`value_source == "form"` or absent)
When viewing the Extraction Report
Then the Source column shows "Pre-filled"

### Requirement: Field tooltip shows source from value_source

The popover tooltip uses `value_source` to show "Extracted from {doc}" or "Entered manually" instead of always showing the document name.

#### Scenario: Tooltip for pre-filled field

Given a field was pre-filled on the form with an XV result
When hovering over the field's extraction badge
Then the tooltip Source row shows "Pre-filled"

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

#### Scenario: Invalid doc skip still registers fields for the extraction report

Given validate_documents is enabled
And a document is flagged as invalid
When extraction skips writing values
Then each field from that document is still registered in `extracted_data`
And `store_extraction_results` creates entries with status "invalid_doc"
And the "Invalid Doc" badge appears on each field

#### Scenario: Invalid doc replaced with valid doc, user typed a value in between

Given a document was invalid on the first run (field left blank)
And the user typed a value into the field after the first run
And the document is replaced with a valid one
When re-extraction runs
Then the user's typed value is preserved (not overwritten)
And the field shows status "extracted" with the user's value
And `value_source` is "form" (the value is theirs)

### Requirement: XV loop does not create phantom entries when XV document is not uploaded

When the cross-verification document (e.g. CML) has no uploaded file, the XV loop must NOT push any result into `per_field_xvs`. Previously, a nil-value result was pushed, triggering the XV stub to create noise entries.

#### Scenario: XV document not uploaded — no phantom entries

Given a rule has XV against CML
And CML is not uploaded
And the field value was typed by hand
When extraction or verify runs
Then no XV result is created for fields under that XV rule
And no "Entered manually" noise row appears in the Extracted tab

#### Scenario: XV document uploaded — XV proceeds normally

Given a rule has XV against CML
And CML is uploaded with a valid file
When extraction or verify runs
Then XV results are created normally for each field
And the XV stub creates entries only for fields not already in extraction results

### Requirement: `value_source` UI checks use correct constant

The Ruby constant `VALUE_READ` is `"document"`. All UI checks (ERB template and JS tooltip) must compare against `"document"`, not `"read"`.

#### Scenario: Extracted field shows correct source after constant fix

Given a field was extracted by the agent (value_source stored as "document")
When viewing the tooltip or Extraction Report
Then the source shows "Extracted from {document name}" (not "Pre-filled")

### Requirement: No inline badge for non-extracted fields

The inline badge next to form fields is shown ONLY for fields actually extracted from a document (`value_source == "document"`). Fields with `value_source == "form"` (pre-filled from CKYC, manual entry, FM pre-fill, etc.) show NO badge at all — not "Pre-filled", not "Extracted".

#### Scenario: Cross-verify-only field shows no badge

Given a rule has a blank extraction prompt (XV-only)
And the field value is pre-filled on the form (typed, CKYC, FM pre-fill)
When the verify run completes
Then no inline badge is shown on the form field
And the extraction report Source column shows "—" (dash)

#### Scenario: Extracted field still shows Extracted badge

Given a rule has an extraction prompt
And the agent extracted a value from the document
When the extraction run completes
Then the field badge shows "Extracted" (blue, bg-info)
And the tooltip Source shows "Extracted from {document name}"

### Requirement: Extraction prompt output must match form field options

When an extraction rule targets a dropdown/select field, the prompt must instruct the LLM to return values that match the field's option set. Mismatched values cause the `compared` loop to overwrite `value_source` to `"form"`.

#### Scenario: Nominee count dropdown

Given a nominee count field with options ["", "1", "2", "3"]
When the extraction prompt is configured
Then it must instruct the LLM to return "" (empty string) for no nominees (not "0")
