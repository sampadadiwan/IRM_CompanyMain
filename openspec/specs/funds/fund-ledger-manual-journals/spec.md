# funds/fund-ledger-manual-journals Specification

## Purpose
Lets a ledger fund record transactions CapHive has no record of (opening balances, payments,
adjustments, reversals) as balanced manual journals that a second person must approve.

## Requirements

### Requirement: Journal content
A manual journal SHALL have a date, a kind (Opening balance, Payment, Adjustment, Reversal), a
description, at least two lines (an account of the fund and an amount in that account's natural
sign) and an optional attachment. The system SHALL refuse to save a journal whose lines, put
through assets = liabilities + capital, leave a difference of 0.01 or more.

#### Scenario: Unbalanced journal
- **WHEN** Meera enters Fee payable −4.72 and Bank −4.42
- **THEN** Save is refused with "Lines don't balance: difference 0.30"

#### Scenario: Balanced payment
- **WHEN** Meera enters Fee payable −4.72 and Bank −4.72 dated 10 Jun 2026
- **THEN** the journal is saved as a draft

#### Scenario: One line
- **WHEN** a journal has a single line
- **THEN** Save is refused with "A journal needs at least two lines"

### Requirement: Opening balance
Each ledger fund SHALL have at most one opening balance journal, dated the day before its go-live
date, carrying only balance-sheet accounts (asset, liability, capital) at that date; profit made
before go-live is carried in a capital account.

#### Scenario: Second opening balance
- **WHEN** an opening balance already exists and Meera creates another
- **THEN** the system refuses with "This fund already has an opening balance"

#### Scenario: P&L line in an opening balance
- **WHEN** the opening balance has a line on "Professional fees"
- **THEN** Save is refused with "An opening balance holds balance-sheet accounts only"

#### Scenario: Wrong date
- **WHEN** go-live is 1 Apr 2026 and the opening balance is dated 30 Mar 2026
- **THEN** the system refuses with "The opening balance must be dated 31 Mar 2026"

### Requirement: Two-person approval
Only a user with the approver role and update access to the fund who did not create or edit the
journal SHALL be able to approve or reject it. Editing an approved journal SHALL NOT be possible.
Rejecting SHALL require a reason and return the journal to draft.

#### Scenario: Preparer cannot approve
- **WHEN** Meera, who prepared journal #14, requests its approval directly
- **THEN** the request is refused with "You prepared this journal, so someone else must approve it"

#### Scenario: Approver approves
- **WHEN** Ravi approves journal #14
- **THEN** it shows "Approved by Ravi" with the date and its lines count in statements from then on

#### Scenario: Reject with reason
- **WHEN** Ravi rejects journal #15 with "Wrong bank account"
- **THEN** it returns to draft showing the reason and does not count in statements

### Requirement: Only approved journals count
Statements SHALL include the lines of approved journals only, on their journal date.

#### Scenario: Draft journal excluded
- **WHEN** journal #15 is a draft dated 20 Jun 2026 and Q1 FY27 is generated
- **THEN** its lines do not appear in any figure or drill-down

### Requirement: Reverse
Reversing an approved journal SHALL create a new draft Reversal journal with every line negated,
linked to the original, dated as chosen by the user; the original SHALL stay unchanged.

#### Scenario: Reverse a payment
- **WHEN** Ravi reverses approved journal #14 dated 10 Jun 2026, choosing 30 Jun 2026
- **THEN** a draft Reversal journal dated 30 Jun 2026 with Fee payable +4.72 and Bank +4.72 exists, linked to #14

### Requirement: Locked periods
Approving, rejecting or reversing a journal dated on or before the end date of a locked statement
set SHALL be refused until that set is unlocked, because ledger balances run from go-live and the
journal would change that set's figures.

#### Scenario: Approve into a locked quarter
- **WHEN** Q1 FY27 is locked and Ravi approves a journal dated 20 Jun 2026
- **THEN** the system refuses with "Q1 FY27 statements are locked. Unlock them first."

### Requirement: Attachments
A journal's page SHALL offer an Attachments panel for supporting documents (invoice, challan,
auditor's letter), uploaded and viewed through the existing documents flow, visible to users with read
access to the fund. A journal's attachments SHALL be at most 10 MB each, through a limit the document's
owner defines; documents of every other owner SHALL keep their current behaviour.

#### Scenario: Attachments panel
- **WHEN** Meera opens a saved journal
- **THEN** its page shows an Attachments panel where documents can be added

#### Scenario: Oversized attachment
- **WHEN** Meera attaches a 12 MB PDF to a journal
- **THEN** the upload is refused with "File can be up to 10 MB"

#### Scenario: Other owners unchanged
- **WHEN** a 12 MB PDF is uploaded to a fund's documents
- **THEN** it is not refused for its size

### Requirement: Journal notifications
The system SHALL notify (email and in-app) the fund's approvers tagged Fund accounting when a
journal is submitted for approval, and the preparer when it is approved or rejected. Investors
SHALL NOT be notified.

#### Scenario: Waiting for approval
- **WHEN** Meera saves journal #14 and clicks Submit for approval
- **THEN** Ravi (approver, Fund accounting) receives one email and one in-app alert naming the fund, journal and amount

#### Scenario: Rejected
- **WHEN** Ravi rejects journal #15
- **THEN** Meera receives one notification with the reason

### Requirement: Journal access
Viewing journals SHALL require read access to the fund; creating, editing a draft and submitting
SHALL require update access; all of it SHALL be limited to the user's own entity and funds with the
ledger available.

#### Scenario: Read-only user
- **WHEN** Priya opens Manual journals
- **THEN** she sees the list and attachments but no New, Edit, Approve or Reverse buttons
