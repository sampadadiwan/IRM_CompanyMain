# Spec Delta

## Purpose

Helps the fund see trouble early, decide what to do with a second person, and measure income, collection and loss.

## ADDED Requirements

### Requirement: Covenants are tested on their dates
The system SHALL list covenant tests as they fall due and mark each result as pass, early warning, breach or can't be tested, using the limit that applied on the test date.

#### Scenario: Early warning
- **WHEN** a result is within the limit but past the warning level
- **THEN** it shows how much room is left and joins the attention list

#### Scenario: Cannot be tested
- **WHEN** the figure is missing, out of date or not trusted
- **THEN** the result is Can't be tested, never a pass

#### Scenario: Result corrected
- **WHEN** a recorded result is corrected
- **THEN** the new result counts and the old one stays on record

#### Scenario: Covenant passed
- **WHEN** a result within the limit is recorded
- **THEN** it is a pass and the next test date is set

#### Scenario: Covenant breached
- **WHEN** a result outside the limit is recorded
- **THEN** the loan joins the watchlist with a date to fix it by, and is not put in default

#### Scenario: Breach waived
- **WHEN** an approver accepts a waiver with a reason
- **THEN** the breach shows as waived until the waiver's end date and the failed result is kept

#### Scenario: Test missed
- **WHEN** a test date passes with no result
- **THEN** it is listed as missing, never as a pass

### Requirement: Promises that are not figures are tracked
The system SHALL track promises to send a document by a date, and promises a person must confirm.

#### Scenario: Document promise
- **WHEN** a promised document falls due
- **THEN** it is asked for, and counts as met only when a person accepts the document

#### Scenario: Confirmed promise
- **WHEN** a promise needs a yes or no, such as no new borrowing
- **THEN** a person records the answer with evidence

### Requirement: Status changes are decided by people
The system SHALL suggest credit status changes with the reason, and SHALL require approval by a second person for default, non-accrual and restructuring.

#### Scenario: Default suggested
- **WHEN** a loan reaches the fund's non-accrual point
- **THEN** the change is suggested, not made

#### Scenario: Non-accrual approved
- **WHEN** a second person approves it
- **THEN** interest stops counting as income from that date and unpaid accrued interest is reversed

#### Scenario: Suggestion withdrawn
- **WHEN** the borrower pays before a decision
- **THEN** the suggestion disappears

#### Scenario: Return to performing
- **WHEN** all overdue amounts are paid and an approver agrees
- **THEN** interest counts as income again

### Requirement: Value reductions and write-offs are approved
The system SHALL record the reason, expected recovery and approval for each value reduction or write-off.

#### Scenario: Value reduced
- **WHEN** a reduction is approved
- **THEN** the holding shows the lower value from that date

#### Scenario: Loan written off
- **WHEN** a write-off is approved
- **THEN** principal lost and any later recovery are recorded separately

### Requirement: Loan ratios use loans only
The system SHALL work out loan ratios from loans only, show how each was reached, and show n/a when there is nothing to measure.

#### Scenario: Ratios calculated
- **WHEN** ratios are generated for a date
- **THEN** each has its value, parts and a plain-words explanation

#### Scenario: Nothing to measure
- **WHEN** a ratio has no base
- **THEN** it shows n/a, never zero
