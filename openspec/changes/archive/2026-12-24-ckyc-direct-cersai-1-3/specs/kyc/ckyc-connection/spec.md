# Spec Delta: CKYC connection

## MODIFIED Requirements

### Requirement: One connection per fund entity
The system SHALL hold at most one CKYC connection per fund entity, with an environment of UAT or Live, the fund's signing private key and its signing certificate. The FI code SHALL be the entity's existing FI code setting. A connection SHALL NOT need a service address, an API login, an RE ID, a branch code or a region code; any of these already saved SHALL be kept and SHALL NOT be used by CKYC 1.0 lookups. The signing private key SHALL be stored encrypted and SHALL never be shown, downloaded or returned again after it is saved; leaving it blank on edit SHALL keep the saved one. CERSAI's consumer key and secret SHALL never be stored in, entered into or shown by CapHive's application.

#### Scenario: Create a connection
- **WHEN** a CapHive admin creates a CKYC connection for "Acme Capital" (FI code "IN13819") with environment UAT, a signing private key and the matching signing certificate
- **THEN** the connection is saved with status "Not tested" and the signing key shows as "••••••••"

#### Scenario: Key and certificate don't match
- **WHEN** a CapHive admin saves a connection whose signing private key does not belong to its signing certificate
- **THEN** the save is refused with "The signing key does not match the signing certificate"

#### Scenario: Connection without a key
- **WHEN** a CapHive admin saves a new connection with no signing private key or no signing certificate
- **THEN** the save is refused with "A CKYC connection needs the fund's signing key and certificate"

#### Scenario: Entity without an FI code
- **WHEN** a CapHive admin creates a CKYC connection for an entity whose FI code setting is blank
- **THEN** the save is refused with "Set the entity's FI code first"

#### Scenario: Second connection refused
- **WHEN** a CapHive admin tries to create a second CKYC connection for an entity that already has one
- **THEN** the save is refused with "This entity already has a CKYC connection"

#### Scenario: Secrets are never shown back
- **WHEN** a CapHive admin opens a saved connection
- **THEN** the signing private key shows as a masked value with a "Replace" action, no page, download, JSON response or audit entry contains it, and no field for CERSAI's consumer secret exists

#### Scenario: Blank key on edit keeps it
- **WHEN** a CapHive admin edits a connection and leaves the signing key field blank
- **THEN** the saved signing key is kept and the connection still signs with it

### Requirement: Connection test
The system SHALL let a CapHive admin test a connection by sending a signed, encrypted search for the registry's test record straight to CERSAI's environment (testbed for UAT, live for Live) from CapHive's fixed IP. The test SHALL record the outcome, the time, and a plain-language reason when it fails. Changing the signing key or certificate, or the environment, SHALL set the status back to "Not tested".

#### Scenario: Test passes
- **WHEN** the admin tests a UAT connection and CERSAI's testbed answers the signed search with a record or with "No records found"
- **THEN** the status becomes "Connected", because CERSAI accepted the fund's signature, FI code and IP, and the test time is recorded

#### Scenario: Test fails on the IP
- **WHEN** CERSAI answers the test with "Please configure your IP address." or "The given IP does not match with the institution's registered IP."
- **THEN** the status becomes "Failed" with "CERSAI doesn't accept CapHive's IP for this fund yet. The fund's CKYC admins must register it on the CKYC portal and approve it." followed by CERSAI's text in brackets

#### Scenario: Test fails on the signature
- **WHEN** CERSAI answers the test with "Digital signature cannot be verified" or "Public key not available in the server"
- **THEN** the status becomes "Failed" with "CERSAI couldn't verify the fund's signature. Check that the certificate approved on the CKYC portal is the one on this connection." followed by CERSAI's text in brackets

#### Scenario: Test fails on the FI code
- **WHEN** CERSAI answers the test with "Institution does not exists" or "Please enter valid FI Code"
- **THEN** the status becomes "Failed" with "CERSAI doesn't recognise the fund's FI code" followed by CERSAI's text in brackets

#### Scenario: Test fails on the clock
- **WHEN** CERSAI answers the test with "Time difference should be less than 5 minutes"
- **THEN** the status becomes "Failed" with "CERSAI refused the request time. CapHive's server clock needs checking."

#### Scenario: Answer not signed by CERSAI
- **WHEN** the answer to a test carries a signature that does not verify with CERSAI's certificate, or carries a record without a signature
- **THEN** the status becomes "Failed" with "The answer could not be verified as coming from CERSAI" and nothing from it is used

#### Scenario: Test cannot reach CERSAI
- **WHEN** a test gets no answer from CERSAI within the timeout
- **THEN** the status becomes "Failed" with "CERSAI is not responding. Please try again later."

#### Scenario: Switching environment needs a new test
- **WHEN** an admin switches a Connected UAT connection to Live
- **THEN** the status goes back to "Not tested"

#### Scenario: Replacing the signing key needs a new test
- **WHEN** an admin replaces the signing key and certificate of a Connected connection
- **THEN** the status goes back to "Not tested"

### Requirement: Certificates and expiry
The system SHALL keep the fund's signing certificate for download with its validity date, SHALL never show or offer for download a private key, and SHALL alert CapHive operations 30 days before the certificate expires. The certificate of CERSAI's public key that requests are encrypted to and answers are verified with SHALL be watched the same way, once for the platform, with the alert naming every fund that has a CKYC connection.

#### Scenario: Download the signing certificate
- **WHEN** a CapHive admin clicks "Download" next to the signing certificate
- **THEN** the certificate file downloads and its "Valid until" date is shown next to it

#### Scenario: Expiry warning
- **WHEN** the nightly check runs and a connection's signing certificate expires in 30 days
- **THEN** CapHive operations are alerted once with the entity name, certificate and expiry date, and the connection page shows "Expires in 30 days"

#### Scenario: No private key download
- **WHEN** a CapHive admin opens a connection
- **THEN** a "Download" is offered for the signing certificate only, never for the signing key

#### Scenario: CERSAI's certificate expiring
- **WHEN** the nightly check runs and CERSAI's public certificate expires in 30 days while two funds have CKYC connections
- **THEN** CapHive operations get one alert naming CERSAI's certificate, its expiry date and both funds
