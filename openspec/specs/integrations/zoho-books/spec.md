# integrations/zoho-books Specification

## Purpose

Connects a portfolio company's Zoho Books, in the right data centre, so its books become unapproved KPIs through the KPI import.

## Requirements

### Requirement: Connect in any data centre
A company admin SHALL be able to connect a portfolio company's Zoho Books organisation directly, or send its founder a connect link; the token request SHALL go to the accounts server Zoho names on the callback and the API to the domain the token answer names, each accepted only from Zoho's own hosts; when the sign-in sees several organisations one SHALL be chosen.

#### Scenario: Founder chooses among two
- **WHEN** the founder allows Zoho Books seeing two organisations and picks one
- **THEN** the company has a Zoho Books connection to that organisation

#### Scenario: Forged sign-in server
- **WHEN** the callback names a sign-in server that isn't Zoho's
- **THEN** the sign-in is refused before any token call

### Requirement: Monthly figures
Each day the system SHALL read the chart of accounts and, for each of the last three closed months, the profit and loss and the month-end balance sheet, and send the mapped KPIs through the KPI import as unapproved KPIs; unchanged figures SHALL NOT be sent.

#### Scenario: Unchanged skipped
- **WHEN** nothing changed since the last fetch
- **THEN** no new import is created and the pass counts 12 skipped

### Requirement: Sign-in kept
An expired session SHALL be renewed once (Zoho keeps the refresh token); a refused renewal, including Zoho's HTTP 200 error answer, SHALL move the connection to Needs reconnecting.

#### Scenario: Renewal refused
- **WHEN** the refresh token no longer works
- **THEN** the pass fails with "Zoho Books refused CapHive's access"
