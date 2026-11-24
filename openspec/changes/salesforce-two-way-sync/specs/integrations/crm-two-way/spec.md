# Spec Delta

## ADDED Requirements

### Requirement: Read back
Each sync SHALL read back the records CapHive wrote and SHALL send CapHive's figures again for any record edited or deleted in the CRM, unless the connection's switch is off.

#### Scenario: Edited figure
- **WHEN** a figure CapHive sent was edited in Salesforce
- **THEN** the next sync puts it right and Activity names the field

### Requirement: Accounts gone
A matched Account that no longer exists SHALL be unmatched and the firm's admins SHALL get one alert per sync.

#### Scenario: Deleted Account
- **WHEN** a matched Account is deleted in Salesforce
- **THEN** its investor is unmatched and admins are alerted once

### Requirement: Resend all
A company admin SHALL be able to resend every matched record's figures, including unchanged ones, after confirming.

#### Scenario: Resend
- **WHEN** Resend all figures is confirmed
- **THEN** every matched record is sent and none is skipped
