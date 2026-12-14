# integrations/events Specification

## Purpose

The business events connectors subscribe to, how each is delivered, retried, replayed and filtered by fund, and what a delivery's message contains.

## Requirements

### Requirement: Published event catalogue
The system SHALL announce only events from a fixed catalogue: "Capital call approved", "Investor
payment received in full" and "Distribution approved". A connection SHALL be able to subscribe
only to events in the catalogue that its connector supports.

#### Scenario: Events listed for a connection
- **WHEN** a company admin opens a Slack connection's Events tab
- **THEN** the three events are listed with a description and a toggle, all off for a new connection

#### Scenario: Unknown event submitted
- **WHEN** a request tries to subscribe a connection to an event name not in the catalogue
- **THEN** the unknown name is ignored and only catalogue events are saved

### Requirement: Events fire once per transition, after the change is saved
"Capital call approved" SHALL fire when a capital call changes from not approved to approved;
"Investor payment received in full" when a capital remittance's status changes to Paid;
"Distribution approved" when a capital distribution changes from not approved to approved. Each
SHALL fire only after the change is committed, and SHALL NOT fire again when the record is
saved without that transition.

#### Scenario: Call approved
- **WHEN** a capital call is approved
- **THEN** "Capital call approved" fires once for it

#### Scenario: Approved call edited
- **WHEN** an already approved capital call is edited and saved
- **THEN** no event fires

#### Scenario: Change rolled back
- **WHEN** the save that would approve a call is rolled back
- **THEN** no event fires

#### Scenario: Remittance becomes Paid
- **WHEN** a remittance's status changes from Pending to Paid
- **THEN** "Investor payment received in full" fires once for it

#### Scenario: Remittance Paid then reversed then Paid again
- **WHEN** a Paid remittance becomes Pending after a payment is deleted and later becomes Paid again
- **THEN** the event fires again on the second change to Paid

### Requirement: Events reach only subscribed, healthy connections of the same firm
An event SHALL be delivered only to connections of the record's entity that are subscribed to
it and are Connected or Sync failing, in entities with Integrations switched on. Paused
connections SHALL get a Skipped activity entry. Needs reconnecting and Disconnected connections
SHALL get nothing.

#### Scenario: Two subscribed connections
- **WHEN** "Capital call approved" fires and two Connected connections of the entity are subscribed
- **THEN** each gets exactly one delivery

#### Scenario: Other firm's connection
- **WHEN** an event fires for Alpha Capital's call
- **THEN** no connection of any other entity receives it

#### Scenario: No subscribers
- **WHEN** an event fires and no connection of the entity is subscribed
- **THEN** nothing is queued or recorded

### Requirement: Announcing events never affects the business action
Announcing an event SHALL NOT slow, block or fail the action that caused it. If the background
queue is unavailable, the business action SHALL still succeed.

#### Scenario: Queue unavailable at approval
- **WHEN** a capital call is approved while the background queue cannot accept work
- **THEN** the approval succeeds, the delivery stays Queued, and the next sweep delivers it

### Requirement: Event payloads carry no investor personal data
The shared event payload handed to every subscribed connector SHALL identify the fund and the
call or distribution, with fund-level figures, record ids and a link to the record in CapHive,
and SHALL NOT include investor names, contact details, bank details, tax ids, or per-investor
amounts. A connector that sends investor data (a CRM, or Slack with investor details switched
on) SHALL load the data it sends itself, scoped to the connection's entity, limited to the fields
that connector declares, and never through the shared payload.

#### Scenario: Payment received payload
- **WHEN** "Investor payment received in full" fires for Rhea Family Trust's remittance
- **THEN** the payload names the call and fund and the count of paid remittances, and not "Rhea Family Trust" or its amount

### Requirement: Fund filter
A Slack, Teams or webhook connection SHALL be limitable to some of the firm's own funds; events of other funds SHALL NOT be sent.

### Requirement: Replay
A company admin SHALL be able to send the events of a date range (≤ 92 days, ≤ 500 events) again; a webhook replay SHALL keep the delivery id and carry X-CapHive-Replay: 1.

### Requirement: Message view
Each event entry in Activity SHALL show the message sent, never a signature or secret.
