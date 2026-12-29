# Spec Delta

## MODIFIED Requirements

### Requirement: Only company admins manage connections
The system SHALL allow only active company admins of the owning entity to view, connect,
reconnect, pause, resume, test, change events of, or disconnect connections, with one exception:
a person SHALL be able to view, connect, sync, reconnect, pause, resume and disconnect a connection
that belongs to them, without being a company admin. Company admins SHALL be able to view, pause,
resume, sync and disconnect a person's connection but SHALL NOT replace its credentials. Owning a
connection SHALL NOT open its set-up screens (matches, mappings, events) to a non-admin. Users of
other entities SHALL never see or reach another entity's connections.

#### Scenario: Employee without admin role
- **WHEN** an employee who is not a company admin opens the Integrations page or posts to an action of a connection that isn't their own
- **THEN** the request is refused

#### Scenario: Other firm's admin
- **WHEN** a company admin of another entity requests a connection by its id
- **THEN** the request is refused and nothing about the connection is revealed

#### Scenario: Owner manages their own connection
- **WHEN** a non-admin opens the connection that belongs to them
- **THEN** they can sync, pause, reconnect and disconnect it, and no other connection is visible to them

#### Scenario: Admin cannot replace a person's key
- **WHEN** a company admin asks to reconnect a connection that belongs to another person
- **THEN** the request is refused

#### Scenario: Owner has left the firm
- **WHEN** the person a connection belongs to is no longer an active user of the firm
- **THEN** nothing more is read, and a company admin can disconnect it

### Requirement: A connection belongs to the firm, a fund or a portfolio company
Each connection SHALL belong to exactly one owner in its entity: the entity itself, one of its
funds, one of its portfolio companies, or one of its people. The connector SHALL declare which owner
kinds it accepts, and the system SHALL refuse any other owner kind or an owner from another entity.

#### Scenario: Owner kind not accepted by the connector
- **WHEN** a connection for a connector that accepts only the firm is requested with a fund as owner
- **THEN** no connection is created

#### Scenario: Owner from another firm
- **WHEN** a connection is requested with a fund that belongs to another entity
- **THEN** no connection is created

### Requirement: One alert per health transition
The system SHALL notify all active company admins of the owning entity, by email and in-app,
exactly once each time a connection enters Needs reconnecting or Sync failing. For a connection that
belongs to a person, that person SHALL be notified instead of the company admins. Returning to
Connected SHALL NOT notify.

#### Scenario: Repeated refusals
- **WHEN** a connection enters Needs reconnecting and three more deliveries are then refused
- **THEN** admins receive exactly one alert

#### Scenario: Alert wording
- **WHEN** Alpha Capital's Slack connection enters Needs reconnecting
- **THEN** the alert reads "Alpha Capital's Slack connection needs to be reconnected" and links to the connection

#### Scenario: Alert goes to the owner
- **WHEN** a person's connection enters Needs reconnecting
- **THEN** that person is alerted once and company admins are not
