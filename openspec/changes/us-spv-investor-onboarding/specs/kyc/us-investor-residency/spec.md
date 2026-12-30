# Spec Delta

## Purpose

Records each investing entity's country and US state as structured fields that state filings can rely on.

## ADDED Requirements

### Requirement: Country and state are structured fields
On every deployment the system SHALL ask for a country and, for the United States, a state only on the KYC of a member of a US SPV, and MUST reject values outside the published lists. The KYC of an investor who is in no US SPV SHALL NOT show or require these fields, even when the firm also runs a US SPV.

#### Scenario: Save a US residence
- **WHEN** a KYC is saved with country United States and state New York
- **THEN** the member list shows New York for that member

#### Scenario: Non-US investor
- **WHEN** a KYC is saved with country Singapore
- **THEN** no state is required or stored

#### Scenario: Invalid state
- **WHEN** a request submits a state code that is not in the list
- **THEN** the save is refused

#### Scenario: Ordinary funds unchanged
- **WHEN** a user opens the KYC form of an investor who is in no US SPV, on the US or the India deployment
- **THEN** no country or state field is shown and saving works as before
