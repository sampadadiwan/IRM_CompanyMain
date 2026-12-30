# Spec Delta

## Purpose

Captures W-9 and W-8 tax forms with dates and expiry, using the KYC's single tax identification number.

## ADDED Requirements

### Requirement: Tax form record
The system SHALL record the form kind, signed date, expiry and signed file. A W-8 SHALL expire on 31 December of the third calendar year after signing; a W-9 SHALL NOT expire.

#### Scenario: Add a W-9
- **WHEN** an investor whose KYC holds a 9-digit tax ID adds a W-9 with the signed PDF
- **THEN** the card shows W-9 and the last 4 digits

#### Scenario: W-8 expiry
- **WHEN** a W-8BEN is signed on 10 March 2027
- **THEN** its expiry is 31 December 2030

#### Scenario: Bad tax ID
- **WHEN** a W-9 is added and the KYC's tax ID does not have 9 digits
- **THEN** the form is refused

### Requirement: The tax ID has one home
On the US site the tax ID MUST be held only in the KYC's own `PAN` column, as before, and MUST NOT be copied into the tax form record. The KYC's existing screens, exports, imports and JSON SHALL work as they did before US SPVs. New eligibility and tax screens SHALL show only its last 4 digits. A user MUST NOT see another investor's tax form.

#### Scenario: New screens show last 4
- **WHEN** a user views the eligibility card and tax form
- **THEN** only the last 4 digits of the tax ID appear

#### Scenario: Another investor refused
- **WHEN** an investor requests another investor's tax form
- **THEN** the request is refused

#### Scenario: JSON unchanged
- **WHEN** a KYC with a tax ID is read as JSON on the US site
- **THEN** the full number is there as `PAN`, as before

#### Scenario: Duplicate found
- **WHEN** an import or the onboarding wizard is given a tax ID already on a KYC of the firm
- **THEN** that KYC is found, however the number was punctuated

### Requirement: The tax ID replaces PAN on the US site only
On the US site KYC screens, exports and imports SHALL show "SSN / EIN / Tax ID" and MUST NOT show PAN. Every other site SHALL be unchanged and MUST NOT show the US field anywhere.

#### Scenario: US label
- **WHEN** a user opens a KYC form on the US site
- **THEN** the field is labelled "SSN / EIN / Tax ID" and there is no PAN field

#### Scenario: Imported tax ID
- **WHEN** a US KYC sheet with a tax ID, country and state is imported
- **THEN** they are saved on the KYC

#### Scenario: No trace elsewhere
- **WHEN** a user of the India site opens, saves and exports a KYC
- **THEN** PAN is shown as before and the US field appears nowhere

### Requirement: Existing US tax IDs are moved
An operator SHALL be able to move US tax IDs from PAN to the new field, previewing first. Running it again MUST change nothing.

#### Scenario: Move existing tax IDs
- **WHEN** the move runs for real after a preview
- **THEN** the tax ID is in the new field, PAN is blank, and a second run moves nothing
