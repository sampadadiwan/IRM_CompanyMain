# Spec Delta

## MODIFIED Requirements

### Requirement: Available systems are listed from a fixed catalogue
The system SHALL list available systems only from a catalogue defined by CapHive. A system SHALL
offer Connect only when its connector is available and configured for the current region;
otherwise it SHALL show "Coming soon" without a Connect button. Slack, connected through each
firm's own Slack app, SHALL need no region configuration: it SHALL show "Set up your Slack app"
until the firm has saved app details, then "Connect a channel" and a "Your Slack app" link.

#### Scenario: Catalogue shown
- **WHEN** a company admin opens the Integrations page
- **THEN** systems that are built show Connect (Slack: Set up your Slack app or Connect a channel) and systems not yet built show "Coming soon"

#### Scenario: Slack before setup
- **WHEN** a company admin of a firm with Slack enabled and no app details opens the Integrations page
- **THEN** the Slack card shows "Set up your Slack app" and no "Not set up in this region" badge

#### Scenario: Slack after setup
- **WHEN** the firm has saved app details
- **THEN** the Slack card shows "Connect a channel" and a "Your Slack app" link

#### Scenario: Unknown system requested
- **WHEN** a request names a system that is not in the catalogue
- **THEN** the request is refused and no connection is created
