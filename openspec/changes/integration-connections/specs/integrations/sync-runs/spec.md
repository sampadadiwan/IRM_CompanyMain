# Spec Delta

## Purpose

Records every exchange between CapHive and a connected system as an activity entry, runs
scheduled passes one at a time per connection, and remembers which CapHive record matches which
record in the other system, so that connectors update instead of duplicating.

## ADDED Requirements

### Requirement: Every exchange is recorded as an activity entry
The system SHALL record one activity entry for every event delivery, test message and scheduled
or manual pass, with time, kind, event (when there is one), result (Queued, Running, Delivered,
Failed, Skipped), counts of records read, written, skipped and failed, and a plain-words reason
on failure or skip. Activity entries SHALL be kept after Disconnect and SHALL never be edited
after they finish.

#### Scenario: Activity list
- **WHEN** a company admin opens a connection's Activity tab
- **THEN** entries are listed newest first, 25 per page, with Time, Event, Result and Detail

#### Scenario: Failed entry explains why
- **WHEN** a delivery fails because the other system refused access
- **THEN** its entry shows Failed with "Slack refused CapHive's access"

### Requirement: Queued work is never lost silently
Work announced for a connection SHALL be recorded as Queued before it is handed to the
background queue. Entries still Queued after 10 minutes SHALL be handed to the queue again.

#### Scenario: Queue hand-off lost
- **WHEN** a delivery entry has been Queued for more than 10 minutes
- **THEN** the next sweep queues it again and it is delivered once

### Requirement: One pass at a time per connection
Scheduled and manual passes SHALL run at most one at a time per connection. A pass that has run
for more than 30 minutes SHALL be treated as abandoned and a new pass MAY start.

#### Scenario: Sync now while a pass is running
- **WHEN** a pass is requested while another pass for the same connection is running
- **THEN** the second pass is recorded as Skipped (already running) and does nothing

#### Scenario: Abandoned pass
- **WHEN** a pass started more than 30 minutes ago never finished
- **THEN** the next requested pass runs

### Requirement: Scheduled passes for connectors that fetch data
For connectors that fetch data on a schedule, the system SHALL start a pass for each Connected
or Sync failing connection when its connector's interval has elapsed since the last pass.
Paused, Needs reconnecting and Disconnected connections SHALL be skipped.

#### Scenario: Due connection
- **WHEN** the scheduler runs and a fetching connection's last pass is older than its interval
- **THEN** a pass is started and recorded

#### Scenario: Not yet due
- **WHEN** the scheduler runs and the last pass is within the interval
- **THEN** no pass is started

### Requirement: Transient failures are retried; refusals are not
A delivery or pass that fails for a transient reason (timeout, server error, rate limit) SHALL
be retried with back-off for up to about 30 minutes, then recorded as Failed. A refusal of access
SHALL NOT be retried and SHALL move the connection to Needs reconnecting.

#### Scenario: Rate limited, then delivered
- **WHEN** the other system answers "too many requests" once and then accepts
- **THEN** the entry ends Delivered and the message is delivered exactly once

#### Scenario: Retries exhausted
- **WHEN** every retry over about 30 minutes fails with a server error
- **THEN** the entry ends Failed with "Slack was unavailable" and the connection's failure start time is kept

### Requirement: Matched records between CapHive and another system
The system SHALL remember, per connection, which CapHive record corresponds to which record in
the other system, with when it was last exchanged, a fingerprint of what was last exchanged,
and whether CapHive created the other record or found it there. A CapHive record SHALL match at
most one record per connection and kind, and an external record at most one CapHive record.

#### Scenario: Second exchange updates instead of duplicating
- **WHEN** a connector exchanges a CapHive record that already has a match on that connection
- **THEN** the existing match is used and no second match is created

#### Scenario: Unchanged record is skipped
- **WHEN** a connector exchanges a record whose fingerprint equals the last exchanged fingerprint
- **THEN** the exchange is skipped and counted as skipped

#### Scenario: CapHive's own writes are not read back as new
- **WHEN** a fetching pass finds an external record that CapHive itself created on that connection
- **THEN** it is not imported as a new CapHive record

#### Scenario: Matches belong to one firm
- **WHEN** a connector looks up a match
- **THEN** only matches on that connection, within its entity, are considered
