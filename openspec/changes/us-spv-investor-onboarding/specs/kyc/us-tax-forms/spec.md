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
The tax ID MUST be held only on the KYC and MUST NOT be copied into the tax form record. New eligibility and tax screens SHALL show only its last 4 digits. A user MUST NOT see another investor's tax form.

#### Scenario: New screens show last 4
- **WHEN** a user views the eligibility card and tax form
- **THEN** only the last 4 digits of the tax ID appear

#### Scenario: Another investor refused
- **WHEN** an investor requests another investor's tax form
- **THEN** the request is refused

### Requirement: The tax ID field is labelled by market
The KYC tax ID field SHALL remain, labelled from the locale: "SSN / EIN / Tax ID" for US English, unchanged elsewhere.

#### Scenario: US label
- **WHEN** a user opens a KYC form on the US site
- **THEN** the field is labelled "SSN / EIN / Tax ID"
