# kyc/kra-connection Specification

## Purpose
Holds a fund's own CVL KRA login so that its KRA lookups can go to CVL directly, and lets CapHive support add,
test and replace that login without ever seeing the saved secrets again.

## Requirements

### Requirement: One KRA connection per fund, managed by CapHive support
The system SHALL let a CapHive super user create, view, edit and delete at most one KRA connection per fund entity,
holding username, POS code, password, API key, encryption key and environment (Live or UAT). No other user SHALL be
able to open or change a KRA connection, including by a direct request.

#### Scenario: Support adds a connection
- **WHEN** a super user saves a KRA connection for a fund with all fields filled
- **THEN** it is stored with status "Not tested"

#### Scenario: Second connection refused
- **WHEN** a super user saves a second KRA connection for the same fund
- **THEN** it is refused

#### Scenario: Fund user refused
- **WHEN** a fund admin who is not a super user requests the KRA connections page or posts to it
- **THEN** the request is refused and nothing is changed

#### Scenario: Unusable encryption key refused
- **WHEN** a super user saves an encryption key that does not decode to 16, 24 or 32 bytes
- **THEN** it is refused with a message on the encryption key field

### Requirement: Secrets are stored encrypted and never shown
Password, API key, encryption key and any CVL login token SHALL be encrypted at rest and SHALL NOT appear in any
page, form value, serialised output, audit entry or log line. Leaving a secret blank on edit SHALL keep the saved one.

#### Scenario: Secrets not shown back
- **WHEN** a super user opens a saved connection's show or edit page
- **THEN** none of the saved secret values is in the page

#### Scenario: Blank keeps the saved secret
- **WHEN** a super user edits the POS code and leaves the password blank
- **THEN** the saved password is unchanged

### Requirement: Connection test
Test connection SHALL log in to CVL with the connection's details and record the outcome, the time and, on failure,
the cause. It SHALL NOT look up any PAN. Changing any credential or the environment SHALL reset the status to
"Not tested".

#### Scenario: Login accepted
- **WHEN** a super user clicks Test connection and CVL returns a token
- **THEN** the status is "Connected"

#### Scenario: IP not whitelisted
- **WHEN** CVL answers the test with WEBERR-029
- **THEN** the status is "Failed" and the message says CapHive's IP is not whitelisted on the fund's CVL user

#### Scenario: Login refused
- **WHEN** CVL answers the test with WEBERR-001
- **THEN** the status is "Failed" and the message says to check the username, POS code and password, or whether the password expired

#### Scenario: CVL unreachable
- **WHEN** the test times out
- **THEN** the status is "Failed" with "CVL is not responding. Please try again later."

#### Scenario: Editing a credential resets the status
- **WHEN** a super user changes the password of a Connected connection
- **THEN** its status is "Not tested" and its saved login token is discarded

### Requirement: Only a Connected connection is used for lookups
A fund's KRA lookups SHALL run only while the fund has a KRA connection whose status is "Connected", which has a
Server IP, and whose environment is Live (or UAT where UAT is explicitly allowed outside production), in the India
region. In every other case no lookup SHALL be made.

#### Scenario: Connected fund
- **WHEN** a lookup runs for a fund with a Connected Live connection
- **THEN** CVL is called

#### Scenario: Untested or failed connection
- **WHEN** a lookup runs for a fund whose connection is "Not tested" or "Failed"
- **THEN** CVL is not called

#### Scenario: UAT connection in production
- **WHEN** a lookup runs in production for a fund whose Connected connection is UAT
- **THEN** CVL is not called

#### Scenario: Connection without a server
- **WHEN** a lookup runs for a fund whose Connected connection has no Server IP
- **THEN** CVL is not called
