# Spec Delta

## Purpose

Lets a firm hold a special purpose vehicle as a fund of type SPV with a market and the facts that later rules depend on.

## ADDED Requirements

### Requirement: SPV is a fund of type SPV
The system SHALL represent an SPV as a fund whose vehicle type is SPV and whose market is US or unset, and SHALL NOT keep a separate SPV record in place of the fund.

#### Scenario: SPV appears as a fund and as an SPV
- **WHEN** an SPV has been created
- **THEN** it appears in the funds list and in the SPVs list

#### Scenario: SPV details are shown
- **WHEN** a permitted user opens an SPV
- **THEN** structure, state, exemptions, investor cap, target company and a masked EIN are shown

### Requirement: Other funds are unchanged
The system SHALL behave exactly as before for funds that have no vehicle type.

#### Scenario: Ordinary fund shows nothing new
- **WHEN** a user opens a fund with no vehicle type
- **THEN** no SPV card, SPV action or SPV wording is shown

#### Scenario: Vehicle type cannot be set by request
- **WHEN** a fund create or update request includes a vehicle type or market
- **THEN** the values are ignored

### Requirement: SPV features are switched on per firm
The system SHALL offer SPV screens and actions only to firms with the SPV feature on.

#### Scenario: Feature off
- **WHEN** a user of a firm without the feature requests any SPV page or action
- **THEN** access is refused and no SPV menu item or button is shown

### Requirement: SPV data is private to its firm
The system SHALL refuse SPV pages and actions to other firms, to investors and to users who are not allowed to see or create funds.

#### Scenario: Other firm is refused
- **WHEN** a user of another firm requests an SPV page or action directly
- **THEN** access is refused and nothing changes

#### Scenario: Investor is refused the SPV screens
- **WHEN** an investor requests the SPVs list, templates or preview
- **THEN** access is refused

#### Scenario: Employee cannot create
- **WHEN** an employee who is not a company admin tries to create or undo an SPV
- **THEN** the action is refused
