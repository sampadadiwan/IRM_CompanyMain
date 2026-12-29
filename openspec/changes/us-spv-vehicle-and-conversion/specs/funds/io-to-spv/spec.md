# Spec Delta

## Purpose

Turns an investment opportunity with approved, allocated expressions of interest into an SPV with commitments, previewed first and reversible while no money has been received.

## ADDED Requirements

### Requirement: Preview before creating
The system SHALL show every investor, commitment amount, account number, KYC state, blocker and warning before creating anything, and the preview SHALL write nothing.

#### Scenario: Preview lists allocations
- **WHEN** an admin previews an allocated opportunity
- **THEN** one row per approved EOI with an allocation above zero is shown with the total

#### Scenario: Preview writes nothing
- **WHEN** the preview is opened any number of times
- **THEN** no fund, commitment, investor or conversion is created

#### Scenario: Excluded expressions of interest
- **WHEN** an EOI is unapproved or has no allocation
- **THEN** it creates no commitment and is listed as excluded

### Requirement: Blockers stop creation
The system SHALL refuse creation while allocations are unlocked, nothing is allocated, the SPV name is taken, the investor cap is exceeded, an investor cannot be identified, or an SPV already exists for the opportunity.

#### Scenario: Allocations not locked
- **WHEN** allocations are not locked
- **THEN** creation is refused with that reason

#### Scenario: Nothing allocated
- **WHEN** no approved EOI has an allocation
- **THEN** creation is refused

#### Scenario: Investor cap exceeded
- **WHEN** distinct investors exceed the cap
- **THEN** creation is refused and the investors over the limit are named

#### Scenario: Investor cannot be identified
- **WHEN** a relationship manager's EOI has no investor record
- **THEN** creation is refused and the EOI is named

#### Scenario: Blocker appears after preview
- **WHEN** a blocker arises between preview and confirm
- **THEN** nothing is created and the reason is shown

### Requirement: Confirm creates the SPV and commitments
The system SHALL create the SPV, one commitment per included EOI with amount equal to its allocation, the chosen commitment date, the default unit class and the next account number, all or nothing.

#### Scenario: Successful creation
- **WHEN** an admin confirms a preview with no blockers
- **THEN** the SPV, commitments, account numbers and investor access exist and the admin is told

#### Scenario: Existing investor and KYC reused
- **WHEN** an EOI already has an investor or KYC
- **THEN** it is used and not duplicated

#### Scenario: No KYC yet
- **WHEN** an investor has no KYC
- **THEN** the commitment is created without one and no KYC or email is created

#### Scenario: Warnings do not block
- **WHEN** the preview has only warnings
- **THEN** creation is allowed

#### Scenario: Failure saves nothing
- **WHEN** any record cannot be saved
- **THEN** no SPV or commitment remains and the reason is shown

#### Scenario: Commitment date editable later
- **WHEN** an admin edits a created commitment
- **THEN** its commitment date can be changed

#### Scenario: Investors told once what to do next
- **WHEN** an SPV is created, or a member is added to an SPV directly
- **THEN** each investor's contacts are told once, in the app and by email, with a link to their KYC

### Requirement: Creation is idempotent
The system SHALL create at most one SPV per opportunity while it is not undone.

#### Scenario: Repeated confirm
- **WHEN** confirm is submitted twice or the background work runs twice
- **THEN** one SPV and one set of commitments exist

### Requirement: Opportunity is frozen while its SPV exists
The system SHALL refuse adding, editing, approving, unapproving, deleting or allocating EOIs, re-running allocation, unlocking allocations and deleting the opportunity while its SPV exists.

#### Scenario: Frozen actions are refused
- **WHEN** any of those actions is requested
- **THEN** it is refused with the reason

#### Scenario: Deleted SPV unfreezes
- **WHEN** the SPV fund has been deleted
- **THEN** the opportunity is no longer frozen

### Requirement: Creation can be undone before money
The system SHALL let a company admin remove the SPV and its commitments while no money has been received, nobody has signed a document of the SPV, and no units, ledger entries, distributions or hand-added commitments exist.

#### Scenario: Undo
- **WHEN** an admin undoes an SPV with none of those
- **THEN** the SPV and commitments are removed, investors and KYCs remain, and the opportunity can be edited again

#### Scenario: Undo refused after money
- **WHEN** any payment has been received
- **THEN** undo is refused and nothing changes

#### Scenario: Undo refused after signature
- **WHEN** at least one signer has signed a document of the SPV, its commitments, calls or remittances
- **THEN** undo is refused with the reason and nothing changes

#### Scenario: Undo refused for other records
- **WHEN** units, ledger entries, distributions or hand-added commitments exist
- **THEN** undo is refused and nothing changes

#### Scenario: Create again after undo
- **WHEN** an admin creates an SPV after an undo
- **THEN** a new SPV is created reusing the same investors
