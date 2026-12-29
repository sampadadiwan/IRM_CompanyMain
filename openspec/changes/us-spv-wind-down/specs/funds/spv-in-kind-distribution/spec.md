# Spec Delta

## Purpose

Pays out a US SPV in shares instead of cash, with the same fees and carry working.

## ADDED Requirements

### Requirement: Shares are split using the carry working
The system SHALL value the shares at the price entered, run the SPV fees and carry working on that value, and convert each net amount to whole shares. The manager's part SHALL be rounded down. Left-over shares SHALL go one each to the investors with the largest fractions. The shares handed out SHALL equal the shares entered.

#### Scenario: Even split
- **WHEN** 100,000 shares at $50 are distributed with $2,000,000 paid in and 20% carry
- **THEN** investors get 88,000 shares and the manager 12,000

#### Scenario: Left-over shares
- **WHEN** the split does not give whole shares
- **THEN** the total is still exact and no one differs by a full share

#### Scenario: Part of the holding
- **WHEN** fewer shares than held are entered
- **THEN** only those leave the holding

#### Scenario: Bad input
- **WHEN** shares exceed the holding, are not whole, or the price or its source is missing
- **THEN** the problem is named and nothing is created

### Requirement: The holding goes down with the payout
Creating the payout SHALL record a sale of those shares at the price entered, linked to the distribution. Deleting the unapproved distribution SHALL remove both.

#### Scenario: Created
- **WHEN** a user confirms a clean preview
- **THEN** one unapproved distribution and one linked sale exist

#### Scenario: Deleted
- **WHEN** the unapproved distribution is deleted
- **THEN** the shares are back in the holding

#### Scenario: Linked sale protected
- **WHEN** someone edits or deletes the linked sale directly
- **THEN** it is refused

### Requirement: No cash moves
Payments of a share payout SHALL be left out of bank files, and SHALL show the shares and value to staff and to that investor. The usual "distribution paid" email SHALL not be sent; a share notice SHALL be sent once when staff choose to tell investors.

#### Scenario: Bank file
- **WHEN** a bank file is prepared for a share payout
- **THEN** every payment is left out with the reason

#### Scenario: Investors told
- **WHEN** the payout is completed and staff click Tell investors twice
- **THEN** each contact gets one email naming their shares

#### Scenario: Refused users (in-kind)
- **WHEN** an investor, staff without the right, another firm, or a closed SPV is involved
- **THEN** creation is refused
