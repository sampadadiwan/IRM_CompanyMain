# Spec Delta

## ADDED Requirements

### Requirement: Send-time same-firm check
Immediately before an event is sent through a connection, the system SHALL check that the event's
firm, the Activity entry's firm and the connection's firm are the same. When they differ the event
SHALL NOT be sent, the Activity entry SHALL be Failed with "Not sent: this event belongs to another
firm", CapHive's team SHALL be alerted, and the connection's health SHALL be unchanged.

#### Scenario: Same firm
- **WHEN** Alpha Capital's call approval is delivered to Alpha Capital's #fund-ops connection
- **THEN** the message is sent

#### Scenario: Mismatched firm
- **WHEN** an Activity entry for Beta Partners' connection carries an event of Alpha Capital
- **THEN** nothing is sent, the entry is Failed with "Not sent: this event belongs to another firm", CapHive's team is alerted, and the connection stays Connected
