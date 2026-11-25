# Spec Delta

## ADDED Requirements

### Requirement: Connect
A company admin SHALL be able to connect a fund whose ledger is on to a Xero organisation, never while CapHive support is signed in for a real connection.

#### Scenario: Connect
- **WHEN** Meera connects Alpha Fund I to Xero from Ledger settings
- **THEN** a connection owned by the fund lists Xero's accounts as Not mapped

### Requirement: Mapping
Each Xero account SHALL be mapped to one of the fund's ledger accounts with one direction, or ignored; a ledger account SHALL NOT be both From Xero and To Xero on one connection, and clearing accounts SHALL NOT be mapped.

#### Scenario: Same account both ways
- **WHEN** an account already receiving from Xero is mapped To Xero
- **THEN** the mapping is refused with a message

### Requirement: From Xero
The system SHALL turn each closed month's movements of From Xero accounts into one balanced ledger journal awaiting approval by a second person.

#### Scenario: Monthly journal
- **WHEN** the sync runs after a month closes
- **THEN** one journal for that month waits for approval

### Requirement: Corrections
A changed month SHALL update a journal still awaiting approval, or add a correcting journal for the difference when it was approved.

#### Scenario: Correction after approval
- **WHEN** an approved month changes in Xero
- **THEN** a correction journal holds only the difference

### Requirement: To Xero
The system SHALL post one manual journal per closed month of approved To Xero movements, and only the difference afterwards, never editing Xero; a refused month SHALL fail alone.

#### Scenario: Monthly manual journal
- **WHEN** the sync runs after a month closes
- **THEN** Xero holds one posted manual journal for that month

### Requirement: No echo
Figures that came from Xero SHALL NOT be posted back, and posted figures SHALL NOT be read back as new.

#### Scenario: Both directions mapped
- **WHEN** the sync runs twice
- **THEN** no journal is duplicated in either system

### Requirement: Reconcile
The connection SHALL show, per month and mapped account, CapHive's amount, Xero's amount and the difference.

#### Scenario: Settled
- **WHEN** both sides are synced
- **THEN** every difference is zero
