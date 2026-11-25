# Spec Delta

## ADDED Requirements

### Requirement: Defaults per CRM
Each CRM connector SHALL supply its own default mapping (object, external-id field, field names, inbound object and won rule); a connection with no saved mapping SHALL use its connector's defaults, and Salesforce's defaults SHALL stay exactly as before.

#### Scenario: Each CRM's defaults
- **WHEN** an admin opens the Fields tab of a Salesforce, a HubSpot and a Dynamics 365 connection
- **THEN** they show `CapHive_Commitment__c`, `p_caphive_commitment` and `cap_commitment` respectively, with won rules `IsWon = true`, `dealstage = closedwon` and `statecode = 1`

## MODIFIED Requirements

### Requirement: Checked on save
The system SHALL refuse to save a mapping whose object or field doesn't exist in that connection's CRM, can't be written or read as needed, has an incompatible type, or (for the external id) isn't an external-id field (Salesforce external id, HubSpot unique property, Dataverse alternate key), and SHALL refuse names that aren't API names without contacting the CRM. Messages SHALL name the CRM.

#### Scenario: Object missing in HubSpot
- **WHEN** an admin loads fields for an object HubSpot doesn't have
- **THEN** they read "HubSpot has no object <name>"
