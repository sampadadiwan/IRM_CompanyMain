# Spec Delta

## Purpose

Records each investing entity's country and US state as structured fields that state filings can rely on.

## ADDED Requirements

### Requirement: Country and state are structured fields
On US deployments the system SHALL record a country and, for the United States, a state on each KYC, and MUST reject values outside the published lists. Other deployments SHALL NOT show or require these fields.

#### Scenario: Save a US residence
- **WHEN** a KYC is saved with country United States and state New York
- **THEN** the member list shows New York for that member

#### Scenario: Non-US investor
- **WHEN** a KYC is saved with country Singapore
- **THEN** no state is required or stored

#### Scenario: Invalid state
- **WHEN** a request submits a state code that is not in the list
- **THEN** the save is refused

#### Scenario: Other deployments unchanged
- **WHEN** a user opens a KYC form on the India deployment
- **THEN** no country or state field is shown and saving works as before
