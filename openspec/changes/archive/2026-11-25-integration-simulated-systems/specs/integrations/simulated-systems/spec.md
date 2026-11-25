# Spec Delta

## Purpose

Gives every simulated connection a persistent stand-in for the other product, which CapHive's real
connector code talks to through the same operations it uses for the real system, and which admins
and staff can inspect, change, break on purpose and reset.

## ADDED Requirements

### Requirement: Every simulated connection has its own simulated system
Creating a simulated connection SHALL create its simulated system and load the connector's starting
data. Records SHALL belong to exactly one simulated connection and SHALL never be visible to another.
Disconnecting a simulated connection SHALL keep its records until reset.

#### Scenario: Created with starting data
- **WHEN** Meera creates a simulated Slack connection for Alpha Capital
- **THEN** its simulated system exists and holds Slack's starting data (no messages)

#### Scenario: Records are separate per connection
- **WHEN** two simulated Slack connections exist for Alpha and a test message is sent on the first
- **THEN** the message appears only in the first connection's simulated system

#### Scenario: Kept after disconnect
- **WHEN** a simulated connection with 2 messages is removed
- **THEN** its console still lists the 2 messages

### Requirement: The real connector and API client run against a mock of the vendor's API
For a simulated connection the connector and its API client SHALL run unchanged and build the same
HTTP requests as for the real product. Those requests SHALL be answered in process by a mock of the
vendor's API that implements the endpoints CapHive calls with the vendor's request validation,
response formats, status codes, error payloads, rate-limit headers and paging. Endpoints the mock
does not implement SHALL answer the vendor's unknown-endpoint error. No request SHALL leave CapHive.

#### Scenario: Slack test message on a simulated connection
- **WHEN** Meera clicks Send test message on "Slack · #simulated (simulated)"
- **THEN** CapHive's Slack client posts the same webhook request it would send to Slack, the mock stores "CapHive is connected to this channel." in the simulated channel, the Activity shows a Delivered test message, Meera sees "Test message sent", and no request left CapHive

#### Scenario: A real connection never uses the simulated system
- **WHEN** a test message is sent on a real Slack connection
- **THEN** it is sent to Slack and no simulated record is created

### Requirement: Slack mock endpoints
The Slack mock SHALL implement `oauth.v2.access`, incoming webhooks and `auth.revoke` with Slack's
formats: a webhook posted to a URL not issued to the connection answers 404 `no_service`; a body
without text or blocks answers 400 `no_text`; text over 40,000 characters answers 400
`invalid_payload`; a used or unknown sign-in code answers `invalid_code`; a revoked or unknown token
answers `invalid_auth`; other slack.com methods answer `unknown_method`.

#### Scenario: Empty message
- **WHEN** CapHive's Slack client posts a webhook body with no text on a simulated connection
- **THEN** the mock answers 400 `no_text` and the client reports Slack rejected the message

#### Scenario: Revoked token
- **WHEN** a simulated connection is disconnected and a later call uses its old token
- **THEN** the mock answers `invalid_auth`

#### Scenario: Unknown method
- **WHEN** a request is made to a slack.com method the mock doesn't implement
- **THEN** the mock answers `{"ok":false,"error":"unknown_method"}`

### Requirement: Simulated sign-in
Creating or reconnecting a simulated connection SHALL show a CapHive copy of the vendor's
permission page, clearly marked Simulated and with no password field, offering the simulated
system's choices (Slack: its channels). Allow SHALL return to CapHive's normal sign-in callback with
a single-use code valid for 10 minutes; Cancel SHALL return with `error=access_denied`. The code
SHALL be exchanged through the mock's token endpoint by CapHive's real sign-in code.

#### Scenario: Allow
- **WHEN** Meera picks #simulated and clicks Allow on the simulated Slack permission page
- **THEN** a Connected simulated connection to #simulated is created through the normal callback

#### Scenario: Cancel
- **WHEN** Meera clicks Cancel on the simulated permission page
- **THEN** she sees "Connection cancelled. Nothing was saved."

#### Scenario: Code used twice
- **WHEN** a simulated sign-in code is exchanged a second time
- **THEN** the mock answers `invalid_code` and nothing is created

### Requirement: API call log
Every request a simulated connection makes SHALL be logged with method, URL, request headers and
body, status, response headers and body, duration and any fault applied. Tokens, client secrets,
sign-in codes and webhook secrets SHALL be masked. The console SHALL list the last 1,000 calls,
newest first, 25 per page.

#### Scenario: Call logged and masked
- **WHEN** a test message is sent on a simulated Slack connection
- **THEN** the API log shows the POST with status 200 and body `ok`, and the webhook URL's secret part is masked

### Requirement: Records follow the other product's rules
Each connector SHALL declare its record types and, per field, its type, whether it is required, its
maximum length and any allowed values. Every change to a simulated record, whether from CapHive's
connector or from the console, SHALL be checked against them and refused with the rule's message.
Fields not declared SHALL be refused. Records SHALL get ids in the vendor's format. A simulated system
SHALL hold at most 5,000 records, and a record at most 16 KB of field data.

#### Scenario: Required field missing
- **WHEN** a record is saved without a required field "Name"
- **THEN** it is refused with "Name is required."

#### Scenario: Too long
- **WHEN** a field longer than its maximum is saved
- **THEN** it is refused with "<Field> is too long (at most <n> characters)."

#### Scenario: Value not allowed
- **WHEN** a field with allowed values gets another value
- **THEN** it is refused with "<Field> must be one of: <values>."

#### Scenario: Undeclared field
- **WHEN** a change includes a field the record type does not declare
- **THEN** it is refused and nothing is saved

#### Scenario: Full
- **WHEN** a record is added to a simulated system that holds 5,000 records
- **THEN** it is refused with "This simulated system is full (5,000 records). Reset it or delete records."

#### Scenario: Vendor-format ids
- **WHEN** a Slack message is stored
- **THEN** its id has Slack's message timestamp format (digits, a dot, six digits)

### Requirement: Console to inspect and change a simulated system
The Simulators page SHALL offer, for each simulated connection the user may simulate for, a console
with one tab per record type (newest first, 25 per page) and a Faults tab. Users SHALL be able to add,
edit and delete records through forms built from the record rules. Changes from the console SHALL
record who made them and when. The console SHALL never open for a real connection.

#### Scenario: Console lists records
- **WHEN** Meera opens the console of a simulated Slack connection with 3 messages
- **THEN** the Messages tab lists the 3 messages newest first

#### Scenario: Add a record
- **WHEN** Meera adds a message "Hello from the console" in the console
- **THEN** it is stored, listed, and marked as added from the console by Meera

#### Scenario: Edit and delete
- **WHEN** Meera edits a record's text and then deletes it
- **THEN** she sees "Record saved" and then "Record deleted", and the record is gone from the list

#### Scenario: Not for real connections
- **WHEN** a console is requested for a real connection's id
- **THEN** the request is refused

#### Scenario: Not for another firm
- **WHEN** Alpha's company admin requests the console of Beta's simulated connection
- **THEN** the request is refused

### Requirement: Faults make the next call fail like the real product
Users SHALL be able to set one fault per simulated connection: Access refused, Too many requests,
Temporarily down, or Field rejected (naming a field), applying to the next call only or to every call
until cleared. A call SHALL fail with the error the real product returns for that case, so the
connector handles it exactly as it would for real. A next-call fault SHALL be used up by the first
call. The console SHALL show the active fault.

#### Scenario: Access refused, next call
- **WHEN** Meera sets "Access refused" for the next call and sends a test message
- **THEN** she sees "Slack refused the message: CapHive's access was removed. Reconnect to fix this.", the connection becomes Needs reconnecting with one alert, and the fault is used up

#### Scenario: Every call until cleared
- **WHEN** "Temporarily down" is set for every call and two test messages are sent
- **THEN** both fail as temporarily unavailable, and the console shows "Fault on: temporarily down (every call)" until Meera clicks Clear fault

#### Scenario: Too many requests
- **WHEN** "Too many requests" is set and a test message is sent
- **THEN** the call fails as rate limited with a wait time

#### Scenario: Field rejected
- **WHEN** "Field rejected: text" is set and a test message is sent
- **THEN** the message is not stored and the Activity shows "Slack rejected the message", while the connection stays Connected

### Requirement: Reset to starting data
Reset SHALL ask for confirmation, then delete the simulated system's records, reload the connector's
starting data and clear any fault.

#### Scenario: Reset
- **WHEN** Meera confirms Reset on a simulated system with 4 messages and a fault set
- **THEN** it holds only the starting data, no fault is set, and she sees "Reset to starting data"

### Requirement: Mock caller plays the vendor for calls into CapHive
For vendors that call CapHive, the framework SHALL provide a mock caller that builds the vendor's
request, signs it exactly as the vendor does, and sends it in process through CapHive's full
request stack to CapHive's real endpoint, so CapHive's own checks run unchanged. Each call SHALL be
recorded in the API call log as inbound. The mock caller SHALL NOT send anything outside the
in-process application.

#### Scenario: Signs like Slack
- **WHEN** the Slack mock caller signs Slack's documented example request with the documented signing secret and timestamp
- **THEN** the signature equals Slack's documented example signature

#### Scenario: Only CapHive
- **WHEN** the mock caller is asked to deliver to any address outside the in-process application
- **THEN** it refuses and nothing is sent

### Requirement: Contract checks per mock
Each mock SHALL declare contract checks: real API requests with the expected status and response
shape (keys and types). They SHALL run against the mock in the test suite, and against the vendor's
sandbox only when sandbox credentials are configured. Every endpoint a connector's client calls
SHALL be covered by at least one contract check.

#### Scenario: Checks pass on the mock
- **WHEN** the Slack contract checks run without sandbox credentials
- **THEN** they run against the mock and pass, and the sandbox run is reported as skipped

#### Scenario: Every mock declares checks
- **WHEN** the catalogue is checked
- **THEN** every connector with a mock has record rules, starting data and contract checks covering each endpoint its client calls
