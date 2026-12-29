# Spec Delta

## Purpose

Stops subscription documents of an ineligible US SPV member from being sent for signature.

## ADDED Requirements

### Requirement: No envelope for an ineligible member
For a commitment of a US SPV the system MUST refuse to send, resend or force-send any of its documents for e-signature unless the member is eligible, from the screen, a direct request, a bulk send and a background job.

#### Scenario: Eligible member
- **WHEN** an approver sends documents of an eligible member
- **THEN** they are sent for e-signature

#### Scenario: Button hidden
- **WHEN** an approver opens a document of a Blocked member
- **THEN** no send button is shown and the reason is

#### Scenario: Direct request refused
- **WHEN** a send, resend or force-send request is posted for a Blocked member's document
- **THEN** nothing is sent

#### Scenario: Bulk send skips
- **WHEN** a folder send includes a Blocked member's document
- **THEN** the others are sent and the skipped member is named

#### Scenario: Missing tax form warns only
- **WHEN** an otherwise eligible member has no tax form
- **THEN** documents can be sent and a warning is shown

#### Scenario: Expiry after sending
- **WHEN** evidence expires after documents were sent
- **THEN** the envelope is not cancelled and the member shows Blocked

#### Scenario: QP required
- **WHEN** a member of a 3(c)(7) SPV has no qualified purchaser basis
- **THEN** the member is Blocked

#### Scenario: No accredited basis
- **WHEN** an accepted declaration says none of the bases apply
- **THEN** the member is Blocked

#### Scenario: Disqualifying event pending
- **WHEN** a member with an accepted declaration submits a new one disclosing a disqualifying event
- **THEN** the member is Needs review and documents cannot be sent

#### Scenario: AML match
- **WHEN** a member has an uncleared AML match
- **THEN** the member is Needs review and documents cannot be sent

#### Scenario: Other funds unchanged
- **WHEN** documents of a commitment in an Indian fund are sent
- **THEN** they are sent as before
