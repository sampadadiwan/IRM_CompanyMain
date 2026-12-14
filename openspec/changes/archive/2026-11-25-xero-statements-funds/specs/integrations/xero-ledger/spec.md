# Spec Delta

## ADDED Requirements

### Requirement: Statements mode
A company admin SHALL be able to connect a fund whose ledger is off but whose financial statements are set up to a Xero organisation; the connection SHALL be in statements mode, fixed for its life (kept on reconnect), and a fund whose ledger is on SHALL keep connecting in ledger mode with unchanged behaviour.

#### Scenario: Connect from Statements
- **WHEN** Meera connects Alpha AIF I (ledger off) from Financial statements › Statements
- **THEN** the connection is in statements mode and its Mapping tab says so

#### Scenario: Neither ledger nor statements
- **WHEN** a fund with neither is connected directly
- **THEN** the request is refused

### Requirement: Mapping to rules
In statements mode each Xero account SHALL be mapped to one of the fund's mapping rules that sends entries to a statement account, with one direction, or ignored; a rule SHALL NOT be both From Xero and To Xero on one connection; the balancing rule and the Xero clearing account SHALL NOT be mapped; another fund's or an Excluded rule SHALL be refused.

#### Scenario: Same rule both ways
- **WHEN** a rule already receiving from Xero is mapped To Xero
- **THEN** the mapping is refused with a message

### Requirement: From Xero as account entries
The system SHALL turn each closed month's movement of the From Xero accounts into fund-level account entries under the mapped rule's entry type and name (the Xero account's name for an any-name rule), dated the month end, created through the AccountEntry model, optionally balanced by one entry under the balancing rule.

#### Scenario: Monthly entries
- **WHEN** the sync runs after a month closes
- **THEN** the month's entries exist and the statements show Xero's figures through the rules

### Requirement: Idempotent corrections
A changed month SHALL update exactly the entries the connection wrote for it (in place), adding or removing lines, and SHALL NOT change any entry it did not write.

#### Scenario: Corrected month
- **WHEN** a synced month changes in Xero
- **THEN** the same entries carry the new figures and other entries are untouched

### Requirement: Never twice
A month SHALL be refused, alone, when entries not written by the connection already feed a mapped rule that month, when the entry key is reported as a running total, or when it falls inside locked statements and would change.

#### Scenario: Would count twice
- **WHEN** people already entered the rule's figures for the month
- **THEN** the month fails with a message and no Xero entry is written for it

### Requirement: To Xero from rule totals
The system SHALL post, per closed month, one manual journal of the To Xero rules' totals as the statements compute them (running totals as the month's change, flipped accounts in their natural sign), and only the difference afterwards.

#### Scenario: Running total
- **WHEN** a To Xero rule's entries are running totals
- **THEN** the journal carries the month's change

### Requirement: Mode switch
A statements-mode connection SHALL sync nothing once the fund's ledger is on, and SHALL say to disconnect and connect again from the Ledger tab.

#### Scenario: Ledger switched on later
- **WHEN** the sync runs after the ledger is switched on
- **THEN** it fails with that message and writes nothing

### Requirement: Reconcile by rule
In statements mode the Reconcile tab SHALL show per month and mapped rule CapHive's figure, Xero's figure and the difference.

#### Scenario: Settled
- **WHEN** both sides are synced
- **THEN** every difference is zero
