# integrations/quickbooks Specification

## Purpose

Connects a portfolio company's QuickBooks Online so its books become unapproved KPIs through the KPI import.

## Requirements

### Requirement: Connect
A company admin SHALL be able to connect a portfolio company's QuickBooks Online company directly, or send its founder a connect link; the company named on Intuit's callback (realmId) SHALL be accepted only as digits and only after a CompanyInfo call with the new token succeeds; a company already connected to another portfolio company of the firm SHALL be refused.

#### Scenario: Founder connects through a link
- **WHEN** the founder opens the link and allows QuickBooks
- **THEN** the company has a QuickBooks connection to that QuickBooks company and the link is used

#### Scenario: Realm the token can't see
- **WHEN** the callback names a realm Intuit refuses for the token
- **THEN** the sign-in is refused and nothing is saved

### Requirement: Monthly figures
Each day the system SHALL read the chart of accounts and the ProfitAndLoss and BalanceSheet reports by month for the last three closed months (never the current one), add up the mapped accounts per KPI (Bank accounts: month-end balance) and send them through the KPI import as unapproved KPIs; unchanged figures SHALL NOT be sent and approved figures SHALL NOT be changed.

#### Scenario: Three closed months
- **WHEN** a fetch runs after the accounts are mapped
- **THEN** one KPI import "QuickBooks Online · <company> · Aug–Oct 2026" carries 12 rows

### Requirement: Mapping suggestions
Suggest SHALL propose Revenue for Income and Other Income, COGS for Cost of Goods Sold, Operating expenses for Expense and Other Expense, and Cash for Bank accounts.

#### Scenario: Suggest and confirm
- **WHEN** an admin suggests and confirms
- **THEN** the six standard accounts are mapped to their KPIs

### Requirement: Sign-in kept
An expired session SHALL be renewed once and a rotated refresh token stored; refused access SHALL move the connection to Needs reconnecting with one alert; a 429 SHALL be retried.

#### Scenario: Access removed
- **WHEN** QuickBooks refuses every call
- **THEN** the pass fails with "QuickBooks Online refused CapHive's access" and the connection needs reconnecting
