# integrations/health Specification

## Purpose

Shows CapHive staff the connections across firms that need attention before the firm notices.

## Requirements

### Requirement: Connections health across firms
CapHive staff acting as themselves SHALL see the connections that need attention across the firms they may support — super users every firm, support users mapped firms only — and nobody else SHALL.

#### Scenario: Across firms
- **WHEN** a super user opens Integrations health
- **THEN** each firm's connections needing reconnecting, failing, quiet, low on API allowance, switched off or long paused are listed with their issues
