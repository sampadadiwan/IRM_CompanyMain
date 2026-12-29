# Spec Delta

## Purpose

Works out fees, return of capital and carried interest for a US SPV payout, per investor, and creates an ordinary distribution from the result.

## ADDED Requirements

### Requirement: Payout is split per investor in a fixed order
For a US SPV the system SHALL take each investor's share by commitment, deduct the chosen fees, return what the investor paid in, and charge carry on the rest at the rate of the investor's unit class. Amounts SHALL count all earlier distributions of the SPV. Fees and carry SHALL be rounded to the cent per investor.

#### Scenario: Exit without fees
- **WHEN** $5,000,000 is paid out by an SPV with $2,000,000 paid in and 20% carry
- **THEN** investors get $4,400,000 and carry is $600,000

#### Scenario: Several payouts equal one
- **WHEN** the same total is paid out in two distributions
- **THEN** total carry per investor is the same as for one distribution

#### Scenario: No profit
- **WHEN** the payout does not exceed the money paid in
- **THEN** no carry is charged

#### Scenario: Zero-rate class
- **WHEN** an investor's unit class has 0% fees and carry
- **THEN** that investor receives their whole share

#### Scenario: Too much carry taken before
- **WHEN** later money paid in makes earlier carry higher than what is due
- **THEN** no carry is charged now and the excess is shown

### Requirement: Fees are charged only when chosen
The system SHALL charge the setup fee only when ticked, once per SPV, and the management fee only for the dates given, by days over 365 on the commitment. Periods already charged here SHALL be refused.

#### Scenario: Fees at exit
- **WHEN** a 1% setup fee and one year of a 2% management fee are chosen
- **THEN** both are deducted before money back and carry

#### Scenario: Fee charged twice
- **WHEN** the setup fee or an overlapping period was charged by an earlier distribution
- **THEN** creation is refused with the reason

### Requirement: Preview before creation
The system SHALL show the full working without saving anything, SHALL refuse creation while a problem is listed, and SHALL recalculate on creation and refuse when figures differ from the preview.

#### Scenario: Problem listed
- **WHEN** money is outstanding, fees exceed a share, rates are unusable, an earlier distribution is unfinished, or an input is invalid
- **THEN** the problem is named and Create is not offered or accepted

#### Scenario: Figures changed
- **WHEN** a payment is recorded between preview and creation
- **THEN** nothing is created and the new preview is shown

### Requirement: The result is an ordinary distribution
Creation SHALL produce one distribution with payments net of fees and carry, and keep a working that never changes. Approval SHALL be refused when payments no longer match it. Deleting the distribution SHALL remove its working and entries.

#### Scenario: Created
- **WHEN** a user confirms a clean preview
- **THEN** one unapproved distribution exists whose payments equal the preview

#### Scenario: Approval checks the working
- **WHEN** a payment was changed or an investor added after creation
- **THEN** approval is refused with the reason

#### Scenario: Locked parts
- **WHEN** a user changes its date or fee lines, deletes its entries, or deletes it while a later one exists
- **THEN** the change is refused

#### Scenario: Deleted
- **WHEN** the latest distribution is deleted
- **THEN** its working and entries are gone and the payout can be created again

### Requirement: Only US SPVs, only allowed staff
The system SHALL offer this only for US SPVs, to staff who may create distributions on that fund. All other funds and distributions SHALL behave as before.

#### Scenario: Refused users
- **WHEN** an investor, staff without the right, another firm's user, or anyone using an ordinary fund's address opens the page directly
- **THEN** access is refused

#### Scenario: Others unchanged
- **WHEN** a distribution is created on an ordinary fund, or through New Distribution on an SPV
- **THEN** no working is made and payments are as before
