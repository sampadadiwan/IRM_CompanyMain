# compliance/assistant-lookups Specification

## Purpose
Lets the Support Assistant, Jarvis and connected AI apps answer questions about compliance with the same rows, names and dates as the screens, without being able to change anything.

## ADDED Requirements

### Requirement: Read-only compliance lookups
Assistants SHALL be able to look up register items, one item in detail, checks with room left, duties and requests. No lookup SHALL change, approve or explain anything. An unknown filter SHALL be refused with the valid names.

#### Scenario: Open and explained are separate
- **WHEN** there are 2 open items and 1 Explained and an assistant asks what is open
- **THEN** 2 items are returned, each with its fix-by date and a link

#### Scenario: Failing names
- **WHEN** an assistant asks about one item
- **THEN** it gets each failing name, how far short it is, and which are new

#### Scenario: Room left
- **WHEN** an assistant asks which checks are close to a limit
- **THEN** it gets Growth Fund II with "₹2.50 cr left"

#### Scenario: Same rows as the screens
- **WHEN** an assistant asks for duties or requests
- **THEN** it gets the rows that user sees on the screens

#### Scenario: Unknown filters are refused
- **WHEN** a lookup is filtered by an unknown name
- **THEN** it is refused with the valid names and returns no rows

### Requirement: Honest answers
A lookup SHALL give the date of the run its results come from and say when they are out of date. A fund with no pack SHALL be reported as not monitored. No lookup SHALL say that a fund is compliant.

#### Scenario: Never says compliant
- **WHEN** a fund has no pack
- **THEN** the answer is "Not monitored"

#### Scenario: Results carry their date
- **WHEN** the last run was three days ago
- **THEN** the run date is returned and marked out of date

#### Scenario: Ontology matches the app
- **WHEN** the drift check runs
- **THEN** every field and value described exists

### Requirement: Lookup access
A lookup SHALL need compliance access and SHALL return only funds the user can see. Investors, investor advisors and other firms SHALL be refused.

#### Scenario: Same access as the screens
- **WHEN** a user without compliance access, an investor, or a user without access to the fund calls a lookup
- **THEN** the lookup is refused, or returns no rows for that fund
