# Spec Delta

## Purpose

Keeps checked bank details for a US SPV and its target company, records the approved wire between them with proof, and links the SPV to the purchase it paid for. It does not move money.

## ADDED Requirements

### Requirement: Bank details are confirmed by a second person
For a US SPV the system SHALL keep the SPV's own bank details and the target company's. Details SHALL be usable only after a different person with the Approver role confirms them and states they were checked by phone. Account numbers SHALL be stored encrypted and shown as the last 4 digits, except to the person checking them and for an approved wire; each such view SHALL be recorded.

#### Scenario: Details confirmed
- **WHEN** one person enters valid details and another confirms them
- **THEN** they are in use, with both names and the date shown

#### Scenario: Maker cannot confirm
- **WHEN** the person who entered the details tries to confirm them
- **THEN** it is refused, whatever the firm's maker–checker setting

#### Scenario: Invalid details
- **WHEN** the routing number fails its check digit or the account number is malformed
- **THEN** nothing is saved and the reason is shown

### Requirement: Changing bank details never alters the ones in use
A change SHALL be a new entry. The confirmed entry SHALL stay in use until the new one is confirmed. While a change waits, no wire using those details SHALL be prepared or approved.

#### Scenario: Change confirmed
- **WHEN** a waiting change is confirmed
- **THEN** it replaces the old entry and the firm's admins are told

#### Scenario: Change rejected
- **WHEN** a waiting change is rejected with a reason
- **THEN** the old details stay in use and wires are allowed again

#### Scenario: Wire blocked by a change
- **WHEN** details change after a wire was prepared
- **THEN** approval and viewing the full numbers are refused

### Requirement: The SPV is linked to its target company
A user who can edit the SPV SHALL be able to link it to one portfolio company of the same firm. The link SHALL NOT change while a wire that is not cancelled or sent back exists.

#### Scenario: Company linked
- **WHEN** a portfolio company is chosen
- **THEN** the SPV page links to it

#### Scenario: Company locked
- **WHEN** a live wire exists
- **THEN** changing the company is refused

### Requirement: A wire is approved before it is sent
A wire SHALL go from the SPV's confirmed account to the company's confirmed account and SHALL need approval by someone other than its preparer. It SHALL NOT be edited. The system SHALL warn when its amount exceeds the money left.

#### Scenario: Wire approved
- **WHEN** another approver approves a wire
- **THEN** it is ready to send and the preparer is told

#### Scenario: Wire not allowed
- **WHEN** details are missing, the amount is not above 0, or the preparer tries to approve
- **THEN** it is refused with the reason

#### Scenario: More than the money left
- **WHEN** the amount is above the money left
- **THEN** both people see a warning and may continue

#### Scenario: Wire cancelled
- **WHEN** a wire that was not sent is cancelled with a reason
- **THEN** it stops counting and stays in the list

### Requirement: Sending and arrival are recorded with proof
The system SHALL NOT send money. It SHALL record the sent date, bank reference and the bank's receipt, then the arrival, or that the bank sent the money back.

#### Scenario: Sent and received
- **WHEN** the reference and receipt are entered, then the arrival
- **THEN** the wire shows both, with who recorded them

#### Scenario: Sent back
- **WHEN** a sent wire is marked as sent back
- **THEN** it stops counting and a new wire can be prepared

#### Scenario: Incomplete proof
- **WHEN** the reference, a valid receipt or a valid date is missing
- **THEN** nothing is saved and the reason is shown

### Requirement: The wire is linked to the purchase it paid for
A sent or received wire SHALL be linkable to a purchase of the same SPV and company. Several wires MAY share one purchase. A difference in amount SHALL be shown.

#### Scenario: Purchase linked
- **WHEN** a matching purchase is linked
- **THEN** the wire and the SPV screen show it

#### Scenario: Several wires for one purchase
- **WHEN** two wires are linked to one purchase
- **THEN** their total is compared with the purchase

#### Scenario: Purchase does not fit
- **WHEN** the purchase is a sale, or of another SPV or company
- **THEN** linking is refused

### Requirement: Call notices can print the confirmed account
A call notice of a US SPV SHALL be able to print the SPV's confirmed bank details. A notice that asks for them SHALL NOT be generated when none are confirmed.

#### Scenario: Notice prints details
- **WHEN** the template has the bank fields and details are confirmed
- **THEN** the notice shows them

#### Scenario: Notice without confirmed details
- **WHEN** the template has the bank fields and no details are confirmed
- **THEN** the notice is not generated and the reason is reported

### Requirement: Access is limited and other funds are unchanged
Only staff who can see the US SPV SHALL see these records, and only those who can edit it SHALL act. Support signed in as a client SHALL NOT confirm, approve or view full numbers. Funds that are not US SPVs SHALL behave as before.

#### Scenario: Not allowed
- **WHEN** an investor, another firm, a read-only user or a support session tries a direct request
- **THEN** it is refused

#### Scenario: Others unchanged
- **WHEN** a fund is not a US SPV
- **THEN** it has no such screen and its notices are as before

#### Scenario: Undo blocked
- **WHEN** a wire was approved or sent
- **THEN** undoing the SPV's creation is refused
