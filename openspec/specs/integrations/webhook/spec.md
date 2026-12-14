# integrations/webhook Specification

## Purpose

Posts chosen CapHive events, signed, to any HTTPS address a firm gives, with secret rotation and reconnect.

## Requirements

### Requirement: Add
A company admin SHALL be able to add a webhook endpoint (a name and an HTTPS address) and SHALL see its signing secret once.

#### Scenario: Add endpoint
- **WHEN** Meera adds "Northwind notices" at a public HTTPS address
- **THEN** the endpoint is connected and its secret is shown once and never again

### Requirement: Address checks
The system SHALL post only to HTTPS addresses without credentials that resolve only to public internet addresses, checked when saved and before every delivery, and SHALL never follow redirects.

#### Scenario: Private address
- **WHEN** the address is or resolves to a private, loopback or link-local address
- **THEN** it is refused and nothing is sent

### Requirement: Signed events
The system SHALL post each subscribed event as JSON with a delivery id stable across retries and an HMAC-SHA256 signature over the time and the body, and SHALL include no investor data.

#### Scenario: Call approved
- **WHEN** a capital call is approved
- **THEN** the endpoint receives one signed message whose signature verifies with the secret

### Requirement: Retries
The system SHALL retry slow and failing receivers with back-off, honour Retry-After, move the connection to Needs reconnecting with one alert on 410, 401 or 403, and fail only the delivery on other 4xx answers.

#### Scenario: Gone
- **WHEN** the receiver answers 410
- **THEN** the connection needs reconnecting and admins get one alert

### Requirement: Rotation
Rotating SHALL issue a new secret shown once, and messages SHALL carry signatures with both the new and the previous secret for 24 hours.

#### Scenario: Overlap
- **WHEN** the secret was rotated an hour ago
- **THEN** each message carries one signature per secret

### Requirement: Admins only
Only a company admin of the firm, not CapHive support signed in as them, SHALL add endpoints or rotate secrets.

#### Scenario: Support signed in
- **WHEN** support signed in as the admin adds an endpoint
- **THEN** it is refused with a message

### Requirement: Simulated receiver
The system SHALL provide a simulated receiver that checks signatures, lists what arrived and can be told to fail, and SHALL never post a simulated connection's messages to the network.

#### Scenario: Ping received
- **WHEN** a test message is sent to a simulated endpoint
- **THEN** the console lists the ping with its signature valid
