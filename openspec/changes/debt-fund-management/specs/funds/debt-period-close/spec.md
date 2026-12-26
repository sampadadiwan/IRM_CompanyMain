# Spec Delta

## Purpose

Fixes each period's interest and loan values once, with an approver's sign-off, so ratios, statements and the ledger agree.

## ADDED Requirements

### Requirement: A close is prepared from a checklist
The system SHALL prepare a period's interest and values and list anything that blocks approval.

#### Scenario: Close prepared
- **WHEN** all loans have values and rates
- **THEN** interest per loan and the proposed journal are shown

#### Scenario: Close blocked
- **WHEN** a loan has no value for the period or a rate is missing
- **THEN** the close can't be approved and each blocker links to its fix

### Requirement: Approval fixes the figures
The system SHALL save each loan's interest, principal and value when a user with the Approver role approves, and SHALL refuse later changes dated in that period.

#### Scenario: Close approved
- **WHEN** a user with the Approver role approves
- **THEN** the figures are saved, the period is locked and reports use them

#### Scenario: Close reopened
- **WHEN** a person asks to reopen the latest close with a reason and an approver agrees
- **THEN** its journal is reversed and the period accepts changes again

### Requirement: Loan entries reach the ledger once
The system SHALL propose balanced ledger journals for interest, receipts, tax, discount and write-offs, without counting any amount twice.

#### Scenario: Journal balances
- **WHEN** a close is approved on a fund that uses the ledger
- **THEN** one balanced journal is created and approved with it

#### Scenario: No double count on repayment
- **WHEN** a loan bought at a discount or carrying PIK is valued or repaid
- **THEN** income already recognised is not booked again as an unrealised or realised gain

#### Scenario: Ledger not in use
- **WHEN** the fund does not use the ledger
- **THEN** the close works and no journal is created

### Requirement: Fund value includes accrued loan interest
The system SHALL include saved accrued interest in fund value and return ratios, and nothing for funds without loans.

#### Scenario: Fund value includes interest
- **WHEN** ratios are generated for a closed period
- **THEN** accrued loan interest is included once

### Requirement: Figures can be exported
The system SHALL export expected, latest and received amounts, income and exceptions by month, quarter or year.

#### Scenario: Loan report exported
- **WHEN** staff export a period
- **THEN** totals equal the screens for the same dates

### Requirement: Interest can be distributed
The system SHALL offer the interest received and not yet distributed when a distribution is prepared from loans.

#### Scenario: Interest distribution prepared
- **WHEN** staff choose to distribute loan interest
- **THEN** a draft distribution is filled with cash interest received since the last one
