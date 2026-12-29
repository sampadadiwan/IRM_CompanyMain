# Spec Delta: CKYC connection

## Purpose

Gives each fund manager (a CKYC reporting entity) its own CapHive-hosted connection to the CKYC 2.0 registry through Digio's service, and keeps CKYC switched off for that fund until the connection is proven to work.

## ADDED Requirements

### Requirement: One connection per fund entity
The system SHALL hold at most one CKYC connection per fund entity, with an environment of UAT or Live, the fund's RE ID, branch code and region code, the address of the fund's hosted CKYC service, and the API client ID and secret for that service. The FI code SHALL be the entity's existing FI code setting. The API client secret SHALL be stored encrypted and SHALL never be shown again after it is saved. CERSAI's consumer key and secret and the fund's private keys SHALL be held only by the fund's hosted service and SHALL never be stored in, entered into or shown by CapHive's application.

#### Scenario: Create a connection
- **WHEN** a CapHive admin creates a CKYC connection for "Acme Capital" (FI code "IN13819") with RE ID "TBRC00369", environment UAT, service address and API client credentials
- **THEN** the connection is saved with status "Not tested" and the API client secret shows as "••••••••"

#### Scenario: Entity without an FI code
- **WHEN** a CapHive admin creates a CKYC connection for an entity whose FI code setting is blank
- **THEN** the save is refused with "Set the entity's FI code first"

#### Scenario: Second connection refused
- **WHEN** a CapHive admin tries to create a second CKYC connection for an entity that already has one
- **THEN** the save is refused with "This entity already has a CKYC connection"

#### Scenario: Service address not allowed
- **WHEN** a CapHive admin saves service "http://169.254.169.254"
- **THEN** the save is refused with "Service URL is not an allowed CKYC host"

#### Scenario: Secret is never shown back
- **WHEN** a CapHive admin opens a saved connection
- **THEN** the API client secret shows as a masked value with a "Replace" action, no page or JSON response contains it, and no field for CERSAI's consumer secret or a private key exists

### Requirement: Connection test
The system SHALL let a CapHive admin test a connection. The test SHALL run a search for the registry's test record through the fund's hosted service and SHALL record the outcome, the time, and a plain-language reason when it fails. Changing the service address, the API client credentials or the environment SHALL set the status back to "Not tested".

#### Scenario: Test passes
- **WHEN** the admin clicks "Test connection" and the fund's service returns a search result
- **THEN** the connection status becomes "Connected" for its environment and the test time is recorded

#### Scenario: Test fails when the registry refuses the login
- **WHEN** the service answers the test search with success false (CERSAI refused its login), even with an empty or null result list
- **THEN** the status is "Failed" with the registry's message, never "Connected"

#### Scenario: Test passes when the test PAN is not in CKYC
- **WHEN** the admin clicks "Test connection" and the fund's service answers that it has no record for the test PAN
- **THEN** the status becomes "Connected", because the answer proves the path to CERSAI works

#### Scenario: Switching environment needs a new test
- **WHEN** an admin switches a Connected UAT connection to Live without changing the service address
- **THEN** the status goes back to "Not tested"

#### Scenario: Test fails because the certificate is not approved
- **WHEN** the admin clicks "Test connection" and the fund's service reports that CERSAI rejected the mTLS handshake
- **THEN** the status becomes "Failed" with "Waiting for CERSAI to approve the mTLS certificate"

#### Scenario: Test fails because the service cannot be reached
- **WHEN** the fund's hosted service does not answer within the timeout
- **THEN** the status becomes "Failed" with "CapHive's CKYC service for this fund is not responding"

### Requirement: CKYC permission gated by a working connection
The system SHALL allow the entity's "Enable CKYC" permission to be switched on only when the entity has a connection whose environment is Live and whose last test passed. Switching the connection back to UAT, or a later failed test, SHALL NOT switch the permission off by itself, but every CKYC action SHALL be refused while the connection is not Live and Connected. On staging only, `CKYC_ALLOW_UAT=1` SHALL let a Connected UAT connection count as usable; production SHALL ignore it.

#### Scenario: Enable refused without a Live connection
- **WHEN** an admin ticks "Enable CKYC" for an entity whose connection is UAT
- **THEN** the save is refused with "CKYC needs a tested Live connection first"

#### Scenario: Enable allowed with a Live connection
- **WHEN** an admin ticks "Enable CKYC" for an entity whose Live connection passed its last test
- **THEN** the permission is saved and CKYC actions appear on the entity's KYCs

#### Scenario: Enable allowed with a UAT connection on staging
- **WHEN** staging runs with `CKYC_ALLOW_UAT=1` and an admin enables CKYC for an entity whose UAT connection passed its test
- **THEN** the permission is saved and lookups use the UAT service

#### Scenario: Actions refused when the connection later fails
- **WHEN** a fund user starts a CKYC lookup and the entity's connection's last test failed
- **THEN** the lookup is refused with "CKYC is not available for this fund right now. Please contact support."

#### Scenario: CKYC not offered outside India
- **WHEN** an admin in a non-India region tries to create a CKYC connection or enable CKYC
- **THEN** the action is refused with "CKYC is only available in the India region"

### Requirement: Certificates and expiry
The system SHALL keep the fund's three public certificates (encryption, signing, mTLS) for download with their validity dates, SHALL never store or show the private keys, and SHALL alert CapHive operations 30 days before any certificate expires.

#### Scenario: Download a public certificate
- **WHEN** a CapHive admin clicks "Download" next to the mTLS certificate
- **THEN** the .crt file downloads and its "Valid until" date is shown next to it

#### Scenario: Expiry warning
- **WHEN** the nightly check runs and a connection's signing certificate expires in 30 days
- **THEN** CapHive operations are alerted once with the entity name, certificate and expiry date, and the connection page shows "Expires in 30 days"

### Requirement: Access to connections
Only CapHive admins SHALL create, change, test or read CKYC connections. Fund users and investors SHALL NOT see connection details.

#### Scenario: Fund admin refused
- **WHEN** a fund's own admin requests the CKYC connection page directly
- **THEN** the request is refused as not authorized
