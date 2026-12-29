# Spec Delta

## Purpose

Gives fund staff one place to see what needs doing, who has paid and what is at risk, and to act without leaving the page.

## ADDED Requirements

### Requirement: Overview leads with what needs attention
The system SHALL show one list of items needing action, most urgent first, each with its reason, amount and one main action.

#### Scenario: Attention list ordered
- **WHEN** several items need action
- **THEN** they are ordered by urgency and each row has one main action

#### Scenario: Nothing needs attention
- **WHEN** no item needs action
- **THEN** the page says so and shows the next due date

### Requirement: Cards match the lists behind them
The system SHALL show summary cards whose figures equal the total of the rows they open, with a tooltip explaining each.

#### Scenario: Card opens its rows
- **WHEN** a card is clicked
- **THEN** the list opens filtered to the rows that add up to the card

### Requirement: Lists open on what matters
The system SHALL open Dues on overdue items and Loan book on active loans, with other rows behind a filter.

#### Scenario: Dues opens on overdue
- **WHEN** Dues is opened
- **THEN** overdue dues are shown oldest first, with filters for due soon, paid and all

#### Scenario: Loan book lists each loan once
- **WHEN** Loan book is opened
- **THEN** each active loan is one row with its status, next due and days overdue

### Requirement: The loan page shows expected and actual together
The system SHALL show each due with the receipts that settled it in one list.

#### Scenario: Payments in one list
- **WHEN** a loan page is opened
- **THEN** each due shows its status, receipts and days late, and the page says what is next

### Requirement: Row actions update in place
The system SHALL update the row, cards and attention list after an action without reloading the page.

#### Scenario: Receipt recorded from the list
- **WHEN** a receipt is recorded from a row
- **THEN** the row, cards and list change in place

### Requirement: Screens stay fast
The system SHALL open each loan screen with a fixed number of database queries, whatever the number of loans.

#### Scenario: Many loans
- **WHEN** a fund has 60 loans
- **THEN** each screen stays within its query budget
