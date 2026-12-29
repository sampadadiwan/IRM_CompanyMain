# Spec Delta

## Purpose

Matches money received to what each borrower owed, and shows shortfalls and days overdue the next morning.

## ADDED Requirements

### Requirement: Receipts settle dues
The system SHALL match a receipt to unpaid dues, oldest first, and SHALL let the user change the match before saving.

#### Scenario: Full payment
- **WHEN** a receipt covers a due
- **THEN** the due is settled with the number of days late

#### Scenario: Part payment
- **WHEN** a receipt is less than the due
- **THEN** the balance stays overdue from the original due date

#### Scenario: Several dues at once
- **WHEN** one receipt covers more than one due
- **THEN** the oldest due is settled first and the split is shown before saving

#### Scenario: More than is due
- **WHEN** a receipt exceeds all unpaid dues
- **THEN** the user chooses to keep the excess on account or treat it as early repayment

### Requirement: Tax withheld counts as paid
The system SHALL record cash and tax withheld separately and count both towards the due.

#### Scenario: Receipt net of tax
- **WHEN** part of a payment is withheld as tax
- **THEN** the due is settled in full and the tax is shown as a credit

### Requirement: Principal repayments reduce the holding
The system SHALL reduce outstanding principal and the holding when principal is received.

#### Scenario: Principal received
- **WHEN** a principal due is paid
- **THEN** outstanding principal and the holding fall and a fully repaid loan closes

### Requirement: Receipts can be reversed
The system SHALL correct a receipt by reversing it, keeping both on record.

#### Scenario: Receipt reversed
- **WHEN** a receipt is reversed with a reason
- **THEN** its dues reopen with their original dates and its income and holding entries are undone

#### Scenario: Invalid receipt refused
- **WHEN** a receipt has a future date, no amount or falls in a closed period
- **THEN** it is refused with the reason

### Requirement: Receipts can be uploaded together
The system SHALL accept a spreadsheet of receipts, match each as if typed, and refuse one already recorded.

#### Scenario: Receipts uploaded
- **WHEN** a file of receipts is uploaded
- **THEN** the matches are shown for checking before anything is saved

#### Scenario: Duplicate receipt refused
- **WHEN** a row has the same loan and bank reference as a recorded receipt
- **THEN** nothing is saved and the row is named

### Requirement: Income is shown apart from cash
The system SHALL show, for each loan and month, interest earned, cash received and the amount overdue, and how principal and interest receivable moved.

#### Scenario: Monthly income
- **WHEN** a loan pays less often than monthly
- **THEN** income appears in the months it was earned and cash in the month it arrived

#### Scenario: Balances roll forward
- **WHEN** a period is chosen
- **THEN** opening plus movements equals closing for principal and for interest receivable

### Requirement: One-off charges can be added
The system SHALL let staff add an amount owed that the terms don't schedule, with a type, due date and reason, and SHALL treat it like any other due.

#### Scenario: Charge added
- **WHEN** staff add a charge
- **THEN** it joins the loan's payments, marked as a charge, and changes no other payment

#### Scenario: Penal interest suggested
- **WHEN** a loan with a penal rate has late payments
- **THEN** the popup suggests the amount and shows the working, and staff can change it

#### Scenario: Charge cancelled
- **WHEN** an unpaid charge is cancelled with a reason
- **THEN** it is no longer owed and stays in History

#### Scenario: Charge refused
- **WHEN** a charge has no amount or reason, falls in a closed period, or is cancelled after money was matched to it
- **THEN** it is refused with the reason

### Requirement: Draws can be corrected
The system SHALL let staff who can change the loan correct or remove a draw with a reason, changing the draw, the holding, unpaid payments and the position together, and SHALL refuse once a later repayment is recorded.

#### Scenario: Draw corrected
- **WHEN** a draw's date or amount is corrected, or the draw is removed
- **THEN** the loan and the holding agree, and the old values and the reason stay in History

### Requirement: Actions explain themselves
The system SHALL say, before terms are changed or a loan is restructured, what will change, what will stay, who must approve, and which action to use instead when it is the wrong one.

#### Scenario: Popup explains the change
- **WHEN** staff choose to change terms or restructure a loan
- **THEN** the popup shows what changes and what stays before anything is saved

### Requirement: Overdue days are counted daily
The system SHALL count overdue days from the oldest unpaid due date and update them every day and after every receipt.

#### Scenario: Loan becomes overdue
- **WHEN** a due is unpaid after its date
- **THEN** the loan shows days and amount overdue the next morning

#### Scenario: Newer payment does not hide an old one
- **WHEN** a newer due is paid while an older one is not
- **THEN** days overdue still count from the older due

### Requirement: Staff are told once
The system SHALL send staff who follow loans one summary each morning when something needs them, and SHALL send nothing to borrowers or investors.

#### Scenario: Morning summary
- **WHEN** at least one item needs attention
- **THEN** each staff member tagged for fund operations or accounting gets one summary

#### Scenario: No summary when quiet
- **WHEN** nothing needs attention or the job runs twice
- **THEN** no email, or no second email, is sent
