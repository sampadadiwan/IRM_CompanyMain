# compliance/approvals Specification

## Purpose
Gives approvers one list of every compliance request waiting for a decision, shows what each decision would change, and makes sure nobody approves something out of date, unseen or their own.

## ADDED Requirements

### Requirement: One list of requests
Compliance SHALL have an Approvals section listing requests of all six kinds (explanation, limit change, switch off a check, remove a pack, classification, early version), oldest waiting first, with a tab for decided ones. Approvers SHALL see requests for funds they can see; editors SHALL see their own.

#### Scenario: Every kind is listed
- **WHEN** one request of each kind is waiting
- **THEN** Rahul sees six rows, oldest first

#### Scenario: Notice opens the request
- **WHEN** Rahul opens the notice about a request
- **THEN** that request opens

#### Scenario: Fund access applies
- **WHEN** a request belongs to a fund the user cannot see or to another firm, or the user is not an approver
- **THEN** it is not listed and a direct request to open or decide it is refused

### Requirement: Effect before the decision
A request SHALL show what it would change before it is decided, worked out from the latest stored results.

#### Scenario: Effect before deciding
- **WHEN** a limit change from 25% to 20% is opened and the latest figure is 24.07%
- **THEN** it says the fund would breach, "24.07% > 20.00%"; a classification change lists the checks that start and stop; with no result yet it says the effect is not known

### Requirement: Deciding a request
An approver SHALL approve or reject from the request. Rejecting SHALL need a reason, which the requester sees. A request SHALL be decided once. The requester SHALL NOT decide their own request unless they are the only eligible approver, and is then told it will be labelled self-approved.

#### Scenario: Approve from the list
- **WHEN** Rahul approves a limit change of 20%
- **THEN** the row leaves the list and 20% applies from the next run

#### Scenario: Reject needs a reason
- **WHEN** Rahul rejects a request
- **THEN** without a reason it is refused with "Say why you are rejecting this"; with one, nothing changes on the fund and Meera sees the reason

#### Scenario: Own request
- **WHEN** Meera opens a request she made
- **THEN** she sees who it waits for and no buttons, and a direct approval is refused; a sole approver may approve it, labelled Self-approved

#### Scenario: Decided once
- **WHEN** Approve is sent twice
- **THEN** it is applied once and the second says "Already decided"

### Requirement: Out-of-date requests
A request whose breach has closed, or whose pack was removed, SHALL be withdrawn with its reason and the requester told. An approval SHALL be refused when the failing names have changed since the approver opened the request.

#### Scenario: Request no longer needed
- **WHEN** the breach clears, or the pack is removed, while a request waits
- **THEN** the request is withdrawn as "No longer needed", and approving it from an old page changes nothing

#### Scenario: Approve what you saw
- **WHEN** a run adds Arun after Rahul opened the request
- **THEN** his approval is refused with "The names have changed. Look again"
