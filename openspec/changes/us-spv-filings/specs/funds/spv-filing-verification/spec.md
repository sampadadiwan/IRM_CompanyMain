# Spec Delta

## Purpose

Checks a US SPV's Form D against the SEC's public EDGAR record and reports differences, without submitting anything.

## ADDED Requirements

### Requirement: Verification against the public record
The system SHALL mark a Form D or amendment Verified only when it finds a filing of that type under the SPV's CIK on the SEC's public record and no material field differs. No user input SHALL set Verified.

#### Scenario: Verified
- **WHEN** the filed Form D matches
- **THEN** the filing shows Verified with the time checked

#### Scenario: Filed by someone else
- **WHEN** an open Form D has a CIK and a matching filing appears publicly
- **THEN** the filing records its accession number and filed date and is checked

#### Scenario: Not found
- **WHEN** the accession number is not on the record
- **THEN** the filing stays as it was and says it was not found

#### Scenario: SEC unavailable
- **WHEN** the SEC cannot be reached, limits requests, or returns unreadable data
- **THEN** no status changes and the user is told

#### Scenario: No CIK
- **WHEN** the SPV has no CIK
- **THEN** no request is made and the screen asks for it

#### Scenario: State filings
- **WHEN** the filing is a state notice
- **THEN** no verification is offered

### Requirement: Field comparison
The system SHALL compare issuer name, federal exemption, Company Act exemption, first sale date, total offering amount (more than 10 percent apart) and non-accredited investor count (above 35) as material, and SHALL show total investors, amount sold and lateness as information only.

#### Scenario: Material difference
- **WHEN** a material field differs
- **THEN** the filing shows Differs with both values and advises asking counsel

#### Scenario: Information only
- **WHEN** only the investor count or amount sold differs
- **THEN** the filing stays Verified and the values are shown

### Requirement: Check history and re-checks
Each successful check SHALL be kept and never edited. The system SHALL re-check monthly, and SHALL notify internal users once when a filing turns to Differs.

#### Scenario: Later difference
- **WHEN** a monthly check finds a new material difference
- **THEN** the status becomes Differs, the earlier check stays in history and one alert is sent

#### Scenario: Cross-firm access
- **WHEN** another firm's user requests a check or its history
- **THEN** it is refused
