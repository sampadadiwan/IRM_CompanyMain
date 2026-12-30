# Spec Delta

## Purpose

Guides a US SPV from exit to a closed, read-only record, and dates its final tax year.

## ADDED Requirements

### Requirement: Wind-down has a checklist
An authorised person SHALL be able to start the wind-down of a US SPV with a decision date. The system SHALL then show ten items, work out six from its own records each time, and let a person confirm the other four. An item that stops being true SHALL return to open.

#### Scenario: Started
- **WHEN** a company admin starts the wind-down
- **THEN** the checklist appears and a state cancellation filing is created

#### Scenario: Worked out by the system
- **WHEN** the SPV holds no shares and every payout is approved and completed
- **THEN** those items show as done without anyone confirming them

#### Scenario: Confirmed by a person
- **WHEN** a person confirms an item, or marks it not needed with a reason
- **THEN** the person, date and note are shown, and it can be undone

#### Scenario: Item reopens
- **WHEN** a new unpaid distribution is added while winding down
- **THEN** the final distribution item is open again

#### Scenario: Item does not apply
- **WHEN** the SPV never had an investment, a commitment or a first sale
- **THEN** the items that depend on them show as not needed with the reason

#### Scenario: Cancelled
- **WHEN** a company admin cancels a wind-down
- **THEN** the SPV is active again and its open cancellation filing is marked not required

### Requirement: Final tax year is dated from the day the SPV ended
When the end of the final tax year is entered, the system SHALL create that year's Form 1065 and K-1 tasks at once, due the 15th day of the third month after the month it ended, and create no later tax year. The dates SHALL show as pending legal review until confirmed.

#### Scenario: Short final year
- **WHEN** the final tax year ends Apr 30, 2030
- **THEN** both tasks are due Jul 15, 2030 and no 2031 tasks are created

#### Scenario: Full final year
- **WHEN** the final tax year ends Dec 31
- **THEN** the tasks are due Mar 15 of the next year

#### Scenario: End date changed
- **WHEN** the date is corrected
- **THEN** open tasks are re-dated and filed ones are kept

### Requirement: Closing needs every item
The system SHALL close an SPV only when every item is done or not needed, checked again at that moment, and only for a company admin.

#### Scenario: Closed
- **WHEN** a company admin closes an SPV with nothing open
- **THEN** it is closed, dated, and each investor's contacts are told once

#### Scenario: Items open
- **WHEN** any item is open, or became open since the page was loaded
- **THEN** closing is refused and the item is named

### Requirement: Activity stops
While winding down the system SHALL refuse new commitments. When closed it SHALL refuse every new or changed fund record from screens, imports, the API and jobs, and send no filing or eligibility reminders. Reading and downloading SHALL keep working for everyone who had access.

#### Scenario: Winding down
- **WHEN** a commitment is added while winding down
- **THEN** it is refused, while distributions and tax documents still work

#### Scenario: Closed to changes
- **WHEN** a call, distribution, sale, import or edit is attempted on a closed SPV
- **THEN** it is refused with a message naming the SPV

#### Scenario: Closed but readable
- **WHEN** an investor opens a closed SPV
- **THEN** their statements, notices and tax documents open as before

#### Scenario: Reminders stop
- **WHEN** nightly jobs run
- **THEN** closed SPVs are skipped

#### Scenario: Shared records still update
- **WHEN** a company held earlier by a closed SPV is revalued for another fund
- **THEN** the revaluation succeeds

### Requirement: A closed SPV can be reopened
A company admin SHALL be able to reopen a closed SPV with a reason. It SHALL return to winding down with its checklist intact.

#### Scenario: Reopened
- **WHEN** an SPV is reopened to release a corrected K-1
- **THEN** the K-1 can be released and the SPV closed again

### Requirement: Closed SPVs are out of the way
The SPVs list SHALL show the stage and hide closed SPVs unless the filter asks for them.

#### Scenario: Filtered
- **WHEN** the list is opened without a filter
- **THEN** closed SPVs are not shown and the cards count only the rows shown

### Requirement: Only US SPVs, only allowed people
The system SHALL offer this only for US SPVs, to staff who may edit the SPV; starting, cancelling, closing and reopening SHALL need a company admin. Ordinary funds SHALL behave as before.

#### Scenario: Refused users
- **WHEN** an investor, view-only staff, another firm's user or a request for an ordinary fund reaches a wind-down address
- **THEN** access is refused and nothing changes

#### Scenario: Other funds unchanged
- **WHEN** ordinary funds and active SPVs are used
- **THEN** nothing is refused that was allowed before
