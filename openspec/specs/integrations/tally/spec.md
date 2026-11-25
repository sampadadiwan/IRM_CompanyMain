# integrations/tally Specification

## Purpose

Brings a portfolio company's Tally books in from an uploaded XML export, as unapproved KPIs through the KPI import.

## Requirements

### Requirement: Connect by name
A company admin SHALL be able to connect a portfolio company's Tally company by its name in Tally (case and spacing ignored), or send the founder a link that opens an upload page; a company already connected to another portfolio company of the firm SHALL be refused.

#### Scenario: Admin connects by name
- **WHEN** an admin names the company "Rhea Tech Pvt Ltd"
- **THEN** the portfolio company has a Tally connection to it and the connection page offers the export upload

### Requirement: Export upload
The system SHALL accept Tally's XML (Data Interchange) export — Masters and Day Book, at most 3 files of 20 MB each — on the connection page or the founder's link, refuse an export of another company, a file that isn't Tally's XML, an export without ledgers or vouchers, or one with a DTD; and turn each accepted upload into one pass through the Mapping tab and the KPI import.

#### Scenario: Another company's export
- **WHEN** an admin uploads an export naming a different company
- **THEN** it is refused with "This export is for <X>, not <Y>" and nothing is read

### Requirement: Reading the export
Ledger types SHALL be Tally's primary groups; cancelled and optional vouchers SHALL be left out; income credits and expense debits SHALL read as positive figures; balance-sheet ledgers SHALL be month-end balances from the opening balance; only closed months (at most 12) SHALL be sent.

#### Scenario: Export details
- **WHEN** an export with cancelled, optional, invoice-mode and foreign-currency vouchers is read
- **THEN** only the real vouchers count, in base currency, with the nested group resolved

### Requirement: No schedule
Tally connections SHALL NOT be fetched on a schedule; Sync now SHALL apply the latest upload again, and be Skipped when nothing was uploaded.

#### Scenario: Nothing uploaded
- **WHEN** Sync now runs with no upload
- **THEN** the pass is Skipped "No Tally export uploaded yet"
