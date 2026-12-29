# Spec Delta

## Purpose

Creates the yearly federal and state tax tasks of a US SPV with traceable due dates, inside the existing filings tracker.

## ADDED Requirements

### Requirement: Yearly tasks are generated
The system SHALL create the tax tasks of a US SPV for the tax year that has just ended, from the year of its confirmed first sale until its last tax year. Running generation again MUST NOT create duplicates or change a completed task.

#### Scenario: Tasks for the ended year
- **WHEN** a new calendar year starts for a US SPV with a confirmed first sale
- **THEN** its tasks for the ended year exist with due dates and sources

#### Scenario: No past backlog
- **WHEN** the feature starts for an SPV whose first sale was several years ago
- **THEN** only the last ended year is generated

#### Scenario: Foreign member
- **WHEN** an investor of the SPV resides outside the US
- **THEN** the foreign-partner tasks are added and marked as needing the accountant's decision

#### Scenario: Last tax year
- **WHEN** the last tax year of an SPV is set
- **THEN** no task is created for later years

#### Scenario: Securities refresh
- **WHEN** Form D and state filings are refreshed or the offering is closed
- **THEN** tax tasks are unchanged

### Requirement: Dates come from reviewed rules
The system SHALL date tasks from tax rules that hold a source and a review date, with a firm's rule taking priority over the default. A task whose rule has not been reviewed SHALL show "Pending legal review".

#### Scenario: Unreviewed rule
- **WHEN** a task is dated from a rule with no review recorded
- **THEN** the task shows "Pending legal review" and the source

#### Scenario: Weekend
- **WHEN** a due date falls on a weekend or US federal holiday and the rule moves such dates
- **THEN** the task is due the next business day

### Requirement: Extension
The system SHALL let an editor record a filed extension on or before the original due date, and SHALL then move the return and K-1 due dates while keeping the original date.

#### Scenario: Extension recorded
- **WHEN** an extension is recorded for the partnership return
- **THEN** the return and K-1 tasks move by the rule's extension period and show the original date

#### Scenario: Late extension
- **WHEN** the extension date is after the original due date
- **THEN** it is refused

### Requirement: Closing tasks
The system SHALL close a task with proof or as not required with a reason. The K-1 task SHALL close by itself when every expected investor's K-1 is delivered, and reopen if one stops being delivered.

#### Scenario: All delivered
- **WHEN** the last expected K-1 is delivered
- **THEN** the K-1 task closes with that date

#### Scenario: Reopened
- **WHEN** a delivered K-1 is withdrawn
- **THEN** the K-1 task is open again

### Requirement: Added tasks
The system SHALL let an editor add a tax task the rules do not cover, with a name, tax year and due date.

#### Scenario: State return added
- **WHEN** an editor adds a state return the accountant asked for
- **THEN** it is tracked and reminded like the others
