# KYC Doc Extractor Field Indicators — Spec (delta)

> This spec adds to the existing `kyc/doc-extractor-field-indicators` capability.

## MODIFIED Requirements

### Requirement: A report entry credits only an uploaded document

When the cross-verify stub creates an entry for a field with no prior result:
- If the rule's document is uploaded and its field is not hidden → credit that document (as today).
- If the rule's document is not uploaded or its field is hidden → set source to "Manual".

#### Scenario: XV result with document not uploaded

Given a field is filled manually with no document uploaded and an XV result exists
When the verify run completes
Then the entry source is "Manual" and the XV status is preserved

#### Scenario: XV result with document uploaded

Given a field is filled and the rule's document is uploaded with an XV result
When the verify run completes
Then the entry source is the document name and the XV status is preserved

#### Scenario: XV result with document field hidden

Given a field is filled and the rule's document field is hidden by a condition with an XV result
When the verify run completes
Then the entry source is "Manual"
