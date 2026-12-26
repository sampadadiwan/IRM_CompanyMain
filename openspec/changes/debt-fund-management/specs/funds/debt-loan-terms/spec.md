# Spec Delta

## Purpose

Lets a closed-ended fund record each loan's agreed terms, have them approved, and see the payment schedule they produce.

## ADDED Requirements

### Requirement: Loans are switched on per firm and per fund
The system SHALL offer loans only on closed-ended funds where both the firm's and the fund's switch are on, and SHALL keep loan data when a switch is turned off.

#### Scenario: Loans screen appears when switched on
- **WHEN** both switches are on and a staff user who can see the fund opens it
- **THEN** the Portfolio tab lists Investments, which is unchanged, and Loans

#### Scenario: Funds without loans are unchanged
- **WHEN** either switch is off
- **THEN** no loan screen, figure or link appears and existing figures are the same as before

#### Scenario: Open-ended funds are refused
- **WHEN** someone tries to switch loans on for an open-ended fund
- **THEN** the system refuses and says loans are for closed-ended funds

### Requirement: Terms are complete and valid
The system SHALL validate loan terms and name each problem in plain words before they can be submitted.

#### Scenario: Invalid terms are refused
- **WHEN** terms break a validation rule
- **THEN** they are not saved for approval and each problem is named

#### Scenario: Draft kept
- **WHEN** staff save unfinished terms as a draft
- **THEN** the draft is kept and Submit stays blocked until it is complete

### Requirement: The schedule follows from the terms
The system SHALL build every interest, principal, fee and PIK payment from the terms, with the same result every time.

#### Scenario: Fixed-rate bullet schedule
- **WHEN** a fixed-rate loan repaid at maturity is entered
- **THEN** each payment date and amount is listed and principal ends at zero

#### Scenario: Amortising schedule
- **WHEN** principal is repaid in parts
- **THEN** interest is charged on what remains and the last payment clears any rounding

#### Scenario: Interest added to principal
- **WHEN** a loan carries PIK interest
- **THEN** principal rises on each date and no cash is due for it

#### Scenario: Floating-rate schedule
- **WHEN** a loan has a benchmark, spread and floor
- **THEN** known periods use the recorded rate and later periods are marked as estimates

#### Scenario: Rate missing
- **WHEN** a period has started and its benchmark rate is not recorded
- **THEN** the payment is marked as waiting for the rate and the user is told which rate to add

#### Scenario: First schedule kept
- **WHEN** new terms change a loan's payments
- **THEN** the first approved schedule stays as Original and each payment shows original against latest

#### Scenario: Uploaded schedule
- **WHEN** a loan's payments are uploaded instead of built
- **THEN** they are shown for checking, become the schedule once approved, and the loan is marked as using an uploaded schedule

#### Scenario: Faulty file refused
- **WHEN** an uploaded file has a missing column, a bad date or amount, or principal that doesn't equal the loan amount
- **THEN** nothing is saved and every problem is listed with its row

### Requirement: Terms need approval
The system SHALL require a user with the Approver role to approve terms before they take effect, and SHALL let that user be the one who prepared them.

#### Scenario: Terms approved
- **WHEN** a user with the Approver role approves the terms, whoever prepared them
- **THEN** the version is locked and becomes active

#### Scenario: Approver role needed
- **WHEN** someone without the Approver role tries to approve, by button or direct request
- **THEN** the system refuses and says why

#### Scenario: Terms rejected
- **WHEN** an approver rejects with a reason
- **THEN** the terms return to draft and the preparer sees the reason

### Requirement: Loans can be in any currency
The system SHALL keep a loan's terms, dues and draws in the loan's own currency, and SHALL convert to the fund's currency with the rates the fund accepts, as for other holdings.

#### Scenario: Loan in another currency
- **WHEN** a loan's currency differs from the fund's
- **THEN** its amounts are shown in its own currency, and the holding, totals and value are in the fund's currency

### Requirement: Loans carry documents, tasks, notes and events
The system SHALL let staff keep documents, tasks, notes and calendar events on a loan, as on other records, and SHALL follow the same access rules.

#### Scenario: Activity on a loan
- **WHEN** staff add a document, task, note or event from the loan page
- **THEN** it appears on the loan and wherever that kind of item is already listed

#### Scenario: Activity refused
- **WHEN** someone who can't see the loan tries to add or open one
- **THEN** it is refused

### Requirement: Access follows the fund
The system SHALL show loans only to the firm's staff who can see the fund, and allow changes only to those who can edit it.

#### Scenario: Outsiders are refused
- **WHEN** an investor, advisor or another firm's user requests any loan screen or action
- **THEN** the system refuses

#### Scenario: Read-only staff
- **WHEN** staff without edit access open loans
- **THEN** they can read, and every change is refused

### Requirement: One loan per holding
The system SHALL link each loan to exactly one holding of the fund.

#### Scenario: One loan per holding
- **WHEN** a loan is added on an instrument the fund already holds
- **THEN** it is refused and the existing holding is linked

#### Scenario: Rows a loan made are view-only
- **WHEN** anyone tries to edit or delete, on the investment screens or by direct request, a purchase, sale or income row a loan made, or the loan's holding, or to record, import or convert a purchase or sale into that holding, split its units, delete its borrower or instrument, or merge its borrower away
- **THEN** the system refuses, and the page says which draw or receipt made it, why it is locked, and what to do on the loan instead, with a link

### Requirement: Changes create a new version
The system SHALL keep past dues and receipts when terms change and rebuild only what falls after the date the change applies from.

#### Scenario: Terms changed part-way
- **WHEN** a new version is approved from a later date
- **THEN** earlier dues stay, later dues are rebuilt and both versions can be compared

### Requirement: Draws are recorded against a loan
The system SHALL record each amount lent as a purchase of the holding and SHALL NOT let draws exceed the face value.

#### Scenario: Draw recorded
- **WHEN** money is lent within the limit
- **THEN** outstanding principal rises and interest starts from that date

#### Scenario: Draw refused
- **WHEN** a draw exceeds what remains, falls outside the loan's life, is in the future or comes before approval
- **THEN** it is refused and the message says what is allowed
