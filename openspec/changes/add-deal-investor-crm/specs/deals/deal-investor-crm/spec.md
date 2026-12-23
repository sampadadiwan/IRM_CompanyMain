## ADDED Requirements

### Requirement: Next task in the deal grid
The deal grid SHALL show each investor's open task that is due first, with its due date, and SHALL NOT show one for a declined investor.

#### Scenario: Several open tasks
- **WHEN** an investor has a task 5 days late, one due in 9 days and one with no date
- **THEN** the late task is shown with "+2 more" and "5 days overdue"

### Requirement: Decline reason
The system SHALL ask for a reason when a user sets an investor to Declined in the grid or the edit form, and SHALL clear it when the investor leaves Declined.

#### Scenario: Declining in the grid
- **WHEN** the user picks Declined and gives the reason "Timing"
- **THEN** the investor is saved as Declined with that reason

#### Scenario: Cancelling
- **WHEN** the user cancels the reason
- **THEN** the previous status is kept

### Requirement: Bulk Nudge
Bulk Nudge SHALL show who will be emailed before sending, and SHALL send one separate email per investor who can be emailed.

#### Scenario: One investor cannot be emailed
- **WHEN** two investors are ticked and one has no user who can be emailed
- **THEN** that one is shown as skipped and only the other is emailed

### Requirement: Firm-only notes
The system SHALL NOT show the next task, decline reason or decline comment to the investor.

#### Scenario: Investor opens their own record
- **WHEN** an investor user opens the deal investor's data or audit trail
- **THEN** the decline reason is not included
