# integrations/entitlements Specification

## Purpose

Switches the Integrations feature and each connector on per firm; a switched-off connector stays visible with Ask to enable and a simulated try.

## Requirements

### Requirement: Each integration enabled per firm
Each integration SHALL be switched on or off per firm, separately from Integrations itself; real connections of an integration that is off SHALL send and fetch nothing, and new real connections of it SHALL be refused.

#### Scenario: Existing connection switched off
- **WHEN** Slack is switched off for a firm with a Slack connection and a call is approved
- **THEN** nothing is queued for it and its page says Slack isn't enabled for the firm

### Requirement: Integrations that are off are listed
An integration that is off SHALL still be listed with Ask to enable, which SHALL email CapHive support at most once a week per integration.

#### Scenario: Ask to enable
- **WHEN** a company admin asks to enable Microsoft Teams
- **THEN** CapHive support gets one email and the card shows who asked and when

### Requirement: About page per integration
Each integration SHALL have a page describing what it does, how it connects, whether it is enabled and the firm's connections of it.
