# integrations/account-mapping Specification

## Purpose

Maps a company's accounts in its books to CapHive KPIs once per connection, with suggestions, ignore and sums, so pulled figures land on the right KPIs.

## Requirements

### Requirement: Accounts are mapped by a person
The system SHALL list every account the other system reports for the connection with its latest amount, SHALL suggest targets by account type when a matching target exists, SHALL save mappings only when an admin confirms them, and SHALL let several accounts map to one target.

#### Scenario: Suggestions
- **WHEN** an admin clicks Suggest and the company has Revenue, COGS, Operating expenses and Cash KPIs
- **THEN** revenue accounts suggest Revenue, direct costs COGS, expenses Operating expenses, bank accounts Cash, none saved before Confirm

#### Scenario: Several accounts to one KPI
- **WHEN** Wages and Travel are both mapped to Operating expenses
- **THEN** Operating expenses is their sum

#### Scenario: Ignore
- **WHEN** an account is set to Ignore
- **THEN** its amounts are never imported and it isn't listed as Not mapped

#### Scenario: New account appears
- **WHEN** the books add an account that has no mapping
- **THEN** it is listed as Not mapped with its amount and its figures are not imported

### Requirement: Standard KPIs can be added
The system SHALL let an admin add the standard KPI set (Revenue, COGS, Gross profit, Operating expenses, Net profit, Cash) to a company that lacks them.

#### Scenario: Add standard KPIs
- **WHEN** a company has no KPIs and the admin clicks Add standard KPIs
- **THEN** the six KPIs exist for that company and Suggest can use them

### Requirement: Only admins map
The system SHALL allow mapping only to company admins of the connection's firm, including on direct requests.

#### Scenario: Employee posts a mapping
- **WHEN** an employee posts a mapping directly
- **THEN** it is refused and nothing changes
