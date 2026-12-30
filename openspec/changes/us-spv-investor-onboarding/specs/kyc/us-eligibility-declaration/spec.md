# Spec Delta

## Purpose

Holds an investor's accredited investor and qualified purchaser answers, the evidence, the fund's decision and its expiry.

## ADDED Requirements

### Requirement: Investor declares eligibility
The system SHALL let an investor, or fund staff on their behalf, submit a declaration with an accredited basis, a qualified purchaser basis, a retirement-plan answer, a disqualifying-event answer and an evidence file. A new submission MUST NOT change an earlier one.

#### Scenario: Investor submits
- **WHEN** an investor submits a declaration with evidence
- **THEN** it is recorded as waiting for review

#### Scenario: Staff records for an investor
- **WHEN** a fund KYC approver records and accepts a declaration
- **THEN** the record shows that staff entered it and who accepted it

#### Scenario: Reuse across SPVs
- **WHEN** an investor with an accepted, unexpired declaration commits to another US SPV of the same firm with identical wording that takes earlier declarations
- **THEN** the member is eligible without new answers

### Requirement: Fund reviews the declaration
Only a user allowed to approve the KYC SHALL accept or reject a declaration. Acceptance SHALL set a valid-until date.

#### Scenario: Accept
- **WHEN** an approver accepts a pending declaration
- **THEN** it is accepted with a valid-until date as many months ahead as its SPV sets, 12 by default

#### Scenario: Reject after acceptance
- **WHEN** an approver rejects a newer declaration of a member who had an accepted one
- **THEN** the member is Blocked with the rejection note

#### Scenario: Investor cannot accept
- **WHEN** an investor requests acceptance of their own declaration
- **THEN** the request is refused

#### Scenario: Other firm refused
- **WHEN** a user of another firm requests a declaration
- **THEN** the request is refused

### Requirement: Declarations expire
A declaration SHALL be valid through its valid-until date and not after. Fund staff SHALL be alerted once, 30 days before.

#### Scenario: Valid on the last day
- **WHEN** the valid-until date is today
- **THEN** the member is still eligible

#### Scenario: Expired
- **WHEN** the valid-until date was yesterday
- **THEN** the member is Blocked with the expiry date

#### Scenario: One expiry alert
- **WHEN** the nightly check runs twice within 30 days of expiry
- **THEN** fund compliance staff receive one alert
