# Spec Delta

## Purpose

Lets any connector that reads from another system fetch changes on a schedule or on demand, one fetch at a time per connection, with retries, matched records and an explained Activity entry.

## ADDED Requirements

### Requirement: Due connections are fetched on a schedule
The system SHALL start a fetch for every connection whose connector reads from another system, that is Connected or Sync failing, belongs to a firm with Integrations on, and whose last fetch started longer ago than the connector's interval.

#### Scenario: Due connection
- **WHEN** a connection's last fetch was 61 minutes ago and its interval is 60 minutes
- **THEN** one fetch runs and Activity shows it Completed with its read, written, skipped and failed counts

#### Scenario: Not yet due
- **WHEN** a connection's last fetch was 31 minutes ago
- **THEN** no fetch starts

#### Scenario: Unhealthy connections are skipped
- **WHEN** a due connection is Paused, Needs reconnecting or Disconnected
- **THEN** no fetch starts for it

### Requirement: One fetch at a time per connection
The system SHALL run at most one fetch per connection at a time, and SHALL treat a fetch that started more than 30 minutes ago without finishing as abandoned.

#### Scenario: Sync now while a fetch is running
- **WHEN** an admin clicks Sync now while a fetch is running
- **THEN** a Skipped entry "Already running" is recorded and the running fetch is unaffected

#### Scenario: Abandoned fetch
- **WHEN** a fetch started 31 minutes ago never finished and an admin clicks Sync now
- **THEN** a new fetch runs and completes

### Requirement: Temporary failures are retried; refusals are not
The system SHALL retry a fetch that failed temporarily with growing waits for about 30 minutes, then record it Failed in plain words; a refusal of access SHALL NOT be retried and SHALL move the connection to Needs reconnecting with one alert.

#### Scenario: Temporary failure then success
- **WHEN** a fetch fails once with a server error and then succeeds
- **THEN** one Activity entry is Completed with 2 attempts

#### Scenario: Retries exhausted
- **WHEN** every attempt fails with a server error
- **THEN** the entry is Failed "<System> was unavailable" and the connection stays Connected with its first-failure time set

#### Scenario: Access refused
- **WHEN** the other system refuses CapHive's access during a fetch
- **THEN** the entry is Failed "<System> refused CapHive's access", there is no retry, and the connection is Needs reconnecting with one alert

### Requirement: Matched records prevent duplicates and echoes
The system SHALL remember which CapHive record each fetched external record became, SHALL update rather than duplicate on later fetches, SHALL skip unchanged records and records CapHive itself created, and SHALL keep matches separate per firm.

#### Scenario: Second fetch updates instead of duplicating
- **WHEN** the same external record is fetched twice, the second time changed
- **THEN** one match exists and the second fetch counts it written

#### Scenario: Unchanged record is skipped
- **WHEN** an external record is fetched with exactly the data last seen
- **THEN** it is counted skipped

#### Scenario: CapHive's own records are not read back
- **WHEN** a fetch returns a record CapHive created in the other system
- **THEN** it is counted skipped and nothing is imported

#### Scenario: External id already matched to another record
- **WHEN** a fetched record claims an external id already matched to a different CapHive record
- **THEN** no second match is made and it is counted failed with "<id> is already matched to another record"

#### Scenario: Matches belong to one firm
- **WHEN** another firm has a match for the same external id
- **THEN** this firm's fetch does not see it and makes its own
