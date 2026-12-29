# Spec Delta

## MODIFIED Requirements

### Requirement: Only genuine requests are accepted
The system SHALL accept a capture request only at a firm's own capture address, only when its
signature verifies with that firm's own signing secret, and only when the request timestamp is
within 5 minutes. A request at an unknown address SHALL be rejected with nothing logged against
any firm. A request at a firm's address whose signature does not verify SHALL be rejected with no
record created and no information returned, and SHALL be recorded only as the time of the firm's
last failed check (integrations/slack-app, Saving check). A request without a firm address SHALL
be accepted only when signed by CapHive's simulated app, and then reaches only simulated
connections.

#### Scenario: Bad signature
- **WHEN** a capture request arrives at Alpha Capital's address with a signature that does not verify with Alpha Capital's signing secret
- **THEN** it is rejected, nothing is created, no capture activity is logged, and Alpha Capital's Saving check records the failed check time

#### Scenario: Signed by another firm's app
- **WHEN** a request correctly signed with Beta Partners' signing secret arrives at Alpha Capital's address
- **THEN** it is rejected as a bad signature

#### Scenario: Unknown address
- **WHEN** a request arrives at a capture address that belongs to no firm
- **THEN** it is rejected and nothing is logged against any firm

#### Scenario: No address
- **WHEN** a request signed with a real app's secret arrives at the capture endpoint without a firm address
- **THEN** it is rejected

#### Scenario: Stale request
- **WHEN** a correctly signed request carries a timestamp older than 5 minutes
- **THEN** it is rejected

### Requirement: The request is tied to exactly one firm's connection
The system SHALL find the firm from the capture address, and SHALL then consider only that firm's
connections from the sending system's account id (for Slack, the workspace), which SHALL equal the
workspace fixed on the firm's app. Only connections with capture switched on SHALL be considered.
If none exists, the sender SHALL be told the workspace isn't connected or capture is off. Several
matching connections of the firm SHALL use the oldest. Connections of other firms SHALL never be
considered, even when they use the same workspace.

#### Scenario: Workspace not connected
- **WHEN** a genuine request at Alpha Capital's address comes from a workspace with no Alpha Capital connection
- **THEN** the sender sees "This Slack workspace isn't connected to CapHive."

#### Scenario: Capture switched off
- **WHEN** Alpha Capital's connections all have capture switched off
- **THEN** the sender sees "Saving from Slack isn't switched on for this workspace. Ask a CapHive company admin to switch it on in Settings › Integrations."

#### Scenario: Two firms share a workspace
- **WHEN** Alpha Capital and Beta Partners each have their own app in the same workspace with capture on, and Raj uses Alpha Capital's app
- **THEN** the request is handled only against Alpha Capital's connections

#### Scenario: Unhealthy connection
- **WHEN** the matching connection is Paused, Needs reconnecting or Disconnected
- **THEN** the sender sees "CapHive's Slack connection needs attention. Ask a CapHive company admin to check Settings › Integrations."

#### Scenario: Firm's integrations switched off
- **WHEN** the connection's entity has Integrations switched off
- **THEN** the sender sees "CapHive integrations are switched off for your firm."
