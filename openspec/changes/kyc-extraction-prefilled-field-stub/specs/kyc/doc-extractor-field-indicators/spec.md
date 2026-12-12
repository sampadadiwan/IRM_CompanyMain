# Spec Delta

## Purpose

Shows, next to each KYC form field and in the Extraction Report, where the field's value came from and how it was checked against the uploaded documents.

## ADDED Requirements

### Requirement: A report entry names only a document the KYC has
When a field has an extraction rule but the agent did not read it (the field already had a value), the system SHALL add a report entry for that field only if the rule's document is uploaded on the KYC and its upload field is not hidden by a form condition. Otherwise the field SHALL get no new report entry and no badge from that rule. Entries already saved on the KYC SHALL be left unchanged.

#### Scenario: Rule's document not uploaded
- **WHEN** the Correspondence Address rule reads from "Upload Correspondence Address Proof", no file is uploaded for it, and the Correspondence address already has a value
- **AND** extraction or the check on Save runs on a KYC with no saved entry for Correspondence address
- **THEN** the Correspondence address shows no badge
- **AND** the Extraction Report has no row for Correspondence address

#### Scenario: Rule's upload field hidden by a condition
- **WHEN** a field's rule reads from a document whose upload field is hidden by the form's condition
- **AND** the field already has a value
- **THEN** the field gets no badge from that rule

#### Scenario: Rule's document uploaded and field already filled
- **WHEN** the rule's document is uploaded and the field already has a value
- **THEN** the field gets a report entry naming that document, as today

#### Scenario: Value read by the agent
- **WHEN** the field is blank, the rule's document is uploaded and the agent reads a value from it
- **THEN** the field shows the badge "Extracted" and the report names that document as the source
