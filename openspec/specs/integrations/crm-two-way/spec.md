# integrations/crm-two-way Specification

## Purpose

Keeps the figures CapHive writes to a CRM correct: edits made in the CRM are put right, and accounts deleted or merged there are unmatched with one alert.

## Requirements

### Requirement: Read back
Each sync of a CRM connection CapHive writes figures to (Salesforce, HubSpot, Dynamics 365) SHALL read back the records CapHive wrote, by their external id, and SHALL send CapHive's figures again for any record edited or deleted in the CRM, unless the connection's Put right edits switch is off, in which case edits and deletes SHALL only be counted. Numbers SHALL compare as numbers whatever type the CRM answers in.

#### Scenario: Edited figure
- **WHEN** a figure CapHive sent was edited in Salesforce, HubSpot or Dynamics 365
- **THEN** the next sync puts it right and Activity names the field

#### Scenario: Deleted record
- **WHEN** a record CapHive sent was deleted in HubSpot or Dynamics 365
- **THEN** the next sync recreates it, linked to the LP's company or account

#### Scenario: Switch off
- **WHEN** Put right edits is off and a record was edited
- **THEN** the next sync leaves it and Activity counts it as not corrected

### Requirement: Accounts gone
A matched Salesforce Account, HubSpot company or Dynamics 365 account that no longer exists (deleted, or merged into another) SHALL be unmatched and the firm's admins SHALL get one alert per sync, named in the CRM's own word.

#### Scenario: Deleted company
- **WHEN** a matched company is deleted in HubSpot
- **THEN** its investor is unmatched and admins are alerted once ("1 HubSpot Company to match again")

#### Scenario: Merged account
- **WHEN** a matched account is merged into another in Dynamics 365
- **THEN** its investor is unmatched and admins are alerted once

### Requirement: Resend all
A company admin SHALL be able to resend every matched record's figures to Salesforce, HubSpot or Dynamics 365, including unchanged ones, after confirming. Nobody outside the firm, and no employee who isn't a company admin, SHALL be able to resend or switch Put right edits.

#### Scenario: Resend
- **WHEN** Resend all figures is confirmed on a HubSpot or Dynamics 365 connection
- **THEN** every matched record is sent and none is skipped

#### Scenario: Employee
- **WHEN** an employee switches Put right edits off or resends all directly
- **THEN** both are refused and nothing changes
