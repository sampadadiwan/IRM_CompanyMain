# funds/capital-commitment-concurrent-updates Specification

## Purpose
Defines how a capital commitment behaves when several users or background processes update it, or
records linked to it, at the same time: document generation, eSignature actions and provider notices,
document uploads, and fund-unit transfers.

## Requirements

### Requirement: Commitment updates do not fail because of an earlier concurrent update
The system SHALL save an update to a capital commitment, including recording that one of its documents
changed, even when another user or process updated the same commitment after this one loaded it. The
system MUST NOT reject such an update with a stale-record or conflict error.

#### Scenario: Document uploaded to a commitment that changed after it was loaded
- **WHEN** a commitment is loaded, then updated by another process, and a document is then saved against the commitment as it was first loaded
- **THEN** the document is saved and the commitment's last-updated time moves forward

#### Scenario: Fund ratios calculated for a commitment that changed during the calculation
- **WHEN** fund ratios are calculated for a single commitment, and the commitment is updated by another process before the calculation finishes
- **THEN** the calculation completes, the user is notified of completion, and no error is raised

#### Scenario: Unrelated fields saved concurrently
- **WHEN** two processes load the same commitment and each saves a different field
- **THEN** both saves succeed and both fields hold the values saved

### Requirement: Document generation succeeds when the commitment changes during the run
Generating a document that is saved to a commitment (from a commitment template, or an investor
statement generated at the Investing Entity level from a commitment) SHALL succeed when the commitment,
or a document on it, was changed by another user or process after the run started. Replacing the commitment's previously
generated, unsigned and unapproved document of the same name SHALL keep working as today.

#### Scenario: Same template generated twice at once
- **WHEN** generation of a template for a commitment is started, and a second generation of the same template for the same commitment saves its document before the first one reaches its save step
- **THEN** the first generation also completes, replacing the second's document
- **AND** the user receives a success notification for each run and no error email
- **AND** the commitment has exactly one unsigned document with that template's generated name

#### Scenario: Commitment updated while a generation run is in progress
- **WHEN** a commitment is updated by another process after a generation run loaded it and before the run saves its document
- **THEN** the run completes without a stale-record error and the generated document is attached to the commitment

#### Scenario: Investing Entity statement saved to a commitment that changed during generation
- **WHEN** an investor statement is generated at the Investing Entity level from a commitment, and that commitment is updated by another process after the run loaded it and before the statement is saved to it
- **THEN** the run completes without a stale-record error and the statement is attached to the commitment
- **AND** the user receives no error email

### Requirement: Cancelling eSignatures succeeds when the provider's notice arrives at the same time
When a user cancels the eSignatures on a commitment document and the provider's recall notice for the
same request is processed while the user's request is still running, the system SHALL complete the
user's cancellation and SHALL show the cancellation success message.

#### Scenario: Recall notice processed first
- **WHEN** the user cancels eSignatures on a commitment document, and the provider's recall notice for that request updates the document and the commitment before the user's request saves its own changes
- **THEN** the user sees "Document's eSignature(s) was cancelled"
- **AND** the document's eSign status is "cancelled" and every signer's status is "cancelled"
- **AND** no error report is raised

### Requirement: Fund-unit transfers on the same folio run one at a time
Two fund-unit transfers out of the same commitment SHALL be applied one after the other; the later
transfer SHALL be validated against the units remaining after the earlier one. The system MUST NOT show
"Another transfer is in progress for this commitment. Please try again."

#### Scenario: Transfer while the commitment was changed by unrelated activity
- **WHEN** a commitment is updated by another process (for example a document is attached) after the transfer screen was loaded, and the user submits a valid transfer
- **THEN** the transfer completes with "Units transferred successfully"

#### Scenario: Second transfer exceeds the units left by the first
- **WHEN** a transfer has used units from a folio, and a second transfer from the same folio asks for more units than remain
- **THEN** the second transfer is refused with the existing insufficient-units validation message and no units are moved
