# Spec Delta

## Purpose

Tracks what the fund itself owes and lets compliance checks read loans and borrowing.

## ADDED Requirements

### Requirement: The fund's borrowing is recorded
The system SHALL record each facility with its limit, draws, repayments and interest.

#### Scenario: Fund draws on a facility
- **WHEN** a draw within the limit is recorded
- **THEN** the drawn and available amounts update

#### Scenario: Facility limit exceeded
- **WHEN** a draw exceeds the limit
- **THEN** it is refused with the amount available

#### Scenario: Borrowing falls due
- **WHEN** a repayment date is near or past
- **THEN** it joins the attention list

### Requirement: Compliance can read loans
The system SHALL make loan, rating, borrower and fund borrowing figures available to compliance checks.

#### Scenario: Limit tested on loans
- **WHEN** a pack limits the share lent to one borrower
- **THEN** the check uses outstanding principal and shows its working

#### Scenario: Borrowing limit tested
- **WHEN** a pack limits how much or how long the fund borrows
- **THEN** the check uses recorded borrowing

#### Scenario: Loan data hidden without compliance access
- **WHEN** a user without compliance access opens such a result
- **THEN** the system refuses
