# kyc/registry-server Specification

## Purpose
Defines which server a client's CKYC and direct KRA requests leave from, so that each client's requests reach CERSAI and CVL from the IP address that client whitelisted.

## Requirements

### Requirement: A connection records the client's server IP
A CKYC connection (direct to CERSAI) and a KRA connection SHALL each hold a server IP, and SHALL NOT be saved without a valid private IPv4 address in it. Outside production, the loopback address SHALL also be accepted, for testing through an SSH tunnel.

#### Scenario: CKYC connection saved with a private IP
- **WHEN** a super admin creates a CKYC connection for Acme with server IP `10.0.1.150`
- **THEN** the connection is saved and its page shows `10.0.1.150`

#### Scenario: KRA connection saved with the client's server IP
- **WHEN** a super admin creates a KRA connection for Acme, whose CKYC connection uses `10.0.1.150`, with server IP `10.0.1.150`
- **THEN** the connection is saved

#### Scenario: CKYC connection without a server IP
- **WHEN** a super admin submits a CKYC connection with the server IP left blank
- **THEN** nothing is saved and the form shows "Enter the client's server IP"

#### Scenario: KRA connection without a server IP
- **WHEN** a super admin submits a KRA connection with the server IP left blank
- **THEN** nothing is saved and the form shows "Enter the client's server IP"

#### Scenario: Value that is not a private IP
- **WHEN** a super admin enters a public address such as `13.207.139.133`, or text that is not an IP address
- **THEN** nothing is saved and the form says it looks like a public IP, or asks for an IP address

### Requirement: A server belongs to one client
The system SHALL refuse a server IP that another client's CKYC or KRA connection already uses, and SHALL refuse a new connection whose server IP differs from the same client's other connection.

#### Scenario: Another client's server
- **WHEN** a super admin enters for Acme a server IP that another client's CKYC or KRA connection uses
- **THEN** nothing is saved and the form shows "This server belongs to another client"

#### Scenario: New connection that disagrees with the client's other one
- **WHEN** Acme's CKYC connection uses `10.0.1.150` and a super admin creates Acme's KRA connection with `10.0.1.151`
- **THEN** nothing is saved and the form shows "This client's CKYC connection uses 10.0.1.150"

### Requirement: Changing the server IP
Changing the server IP on an existing connection SHALL change it on the same client's other connection in the same save, and SHALL mark every connection whose server IP changed as not tested. A save that leaves the server IP unchanged SHALL NOT affect the test status on that account.

#### Scenario: Tested connection moved to a new server
- **WHEN** a super admin changes the server IP of a Connected CKYC connection
- **THEN** the connection is saved as Not tested

#### Scenario: Client with both connections moves server
- **WHEN** Acme has CKYC and KRA connections on `10.0.1.150` and a super admin changes the CKYC one to `10.0.1.162`
- **THEN** both connections hold `10.0.1.162` and both are Not tested

#### Scenario: Unrelated edit
- **WHEN** a super admin saves a Connected connection without changing the server IP or any credential
- **THEN** the connection is still Connected

### Requirement: Only super admins set the server IP
Only CapHive super admins SHALL be able to view or change a connection's server IP.

#### Scenario: Non-super user submits a server IP
- **WHEN** a user without the super role sends a request to create or update a connection's server IP
- **THEN** the request is refused and nothing is saved

### Requirement: Requests leave through the client's server
Every direct CKYC request to CERSAI and every direct KRA request to CVL, including those made by Test connection, SHALL be sent through the server recorded on that client's connection. No environment-wide setting SHALL choose or override the server.

#### Scenario: CKYC lookup
- **WHEN** a CKYC search runs for Acme, whose connection uses `10.0.1.150`
- **THEN** the request to CERSAI is sent through `10.0.1.150`

#### Scenario: KRA lookup
- **WHEN** a direct KRA lookup runs for Acme, whose connection uses `10.0.1.150`
- **THEN** the request to CVL is sent through `10.0.1.150`

#### Scenario: CKYC test connection
- **WHEN** a super admin clicks Test connection on Acme's CKYC connection
- **THEN** the test request is sent through `10.0.1.150`

#### Scenario: KRA test connection
- **WHEN** a super admin clicks Test connection on Acme's KRA connection
- **THEN** the test request is sent through `10.0.1.150`

#### Scenario: Environment-wide proxy setting is ignored
- **WHEN** `CKYC_EGRESS_PROXY` names another server and a CKYC search runs for Acme
- **THEN** the request is sent through `10.0.1.150`

### Requirement: No fallback
The system SHALL NOT send a direct CKYC or direct KRA request for a client whose connection has no server IP, and SHALL NOT retry a client's request through another client's server.

#### Scenario: CKYC connection with no server IP
- **WHEN** a CKYC lookup is attempted for a client whose connection has no server IP
- **THEN** no request is sent to CERSAI and the user sees "CKYC isn't set up for this fund yet."

#### Scenario: KRA connection with no server IP
- **WHEN** a KRA lookup is attempted for a client whose KRA connection has no server IP
- **THEN** no request is sent to CVL and the lookup is handled as for a client without a usable KRA connection

#### Scenario: One client's server is down
- **WHEN** Acme's server cannot be reached and Exponentia's can
- **THEN** Acme's CKYC lookup fails as unavailable and Exponentia's CKYC lookup succeeds

### Requirement: Existing connections keep their server
When this capability is deployed, each existing CKYC and KRA connection SHALL be given the server it was already using, without anyone entering it.

#### Scenario: Deploy with existing connections
- **WHEN** the upgrade runs where requests go through `10.0.1.111` today
- **THEN** every existing CKYC and KRA connection with no server IP holds `10.0.1.111`, and its test status is unchanged

### Requirement: Outages are reported per server
Every 5 minutes the system SHALL check each distinct server recorded on a connection. It SHALL email CapHive operations once when a server has failed two checks in a row, naming the client and the server IP, and once more when that server is reachable again.

#### Scenario: All servers reachable
- **WHEN** the check runs and every recorded server is reachable
- **THEN** no email is sent

#### Scenario: One failed check
- **WHEN** a server fails one check
- **THEN** no email is sent

#### Scenario: Server down
- **WHEN** Acme's server fails two checks in a row and Exponentia's passes
- **THEN** operations get one email naming Acme Capital and `10.0.1.150`, and none about Exponentia

#### Scenario: Long outage
- **WHEN** a server fails six checks in a row
- **THEN** operations get one email about it, not one per check

#### Scenario: Server back
- **WHEN** a server that was reported as down passes a check
- **THEN** operations get one email that it is reachable again, naming the client

#### Scenario: Server shared by a client's two connections
- **WHEN** Acme's CKYC and KRA connections both hold `10.0.1.150` and the check runs
- **THEN** that server is checked once
