# Spec Delta

## ADDED Requirements

### Requirement: Defaults
A connection with no saved field mapping SHALL send, match and fetch exactly as before this change, and introducing the change SHALL NOT resend records whose figures are unchanged.

#### Scenario: No mapping
- **WHEN** an admin sends all figures on a connection with no saved mapping
- **THEN** the records are written to CapHive's commitment object with the same fields as before

### Requirement: Outbound
An admin SHALL be able to choose the object that holds one record per commitment, the external-id field CapHive writes its id into, and for each CapHive figure the field it goes to (or none) and how it is written; sends SHALL use that mapping.

#### Scenario: Their own object
- **WHEN** Alpha maps its figures to `Fund_Commitment__c` and sends all figures
- **THEN** each commitment is one `Fund_Commitment__c` record carrying the mapped fields, updated in place on the next send

### Requirement: Checked on save
The system SHALL refuse to save a mapping whose object or field doesn't exist, can't be written or read as needed, has an incompatible type, or (for the external id) isn't an external-id field, and SHALL refuse names that aren't Salesforce API names without contacting Salesforce.

#### Scenario: Wrong type
- **WHEN** Paid is mapped to a text field
- **THEN** the mapping isn't saved and the admin reads which field and why

### Requirement: Only admins map
Only a company admin of the connection's firm SHALL change its mapping.

#### Scenario: Employee posts a mapping
- **WHEN** an employee posts a mapping directly
- **THEN** it is refused and nothing changes

### Requirement: Inbound
An admin SHALL be able to choose the object, the won rule and the fields that fill a draft commitment from the other system.

#### Scenario: Their amount field
- **WHEN** the amount comes from `Commitment_Amount__c`
- **THEN** the review item shows that field's value

## MODIFIED Requirements

### Requirement: Match keys
Match suggestions SHALL use the connection's match keys in order (external id, tax id, email, exact name), suggest only when exactly one Account answers, and still save nothing until an admin confirms. The tax id SHALL be the investor's verified KYC tax id (a PAN in India, an EIN or SSN/TIN in the US), compared regardless of punctuation and case.

#### Scenario: Tax id, then name
- **WHEN** the keys are tax id then name
- **THEN** investors whose tax id is on exactly one Account are suggested by tax id, and the rest by name

#### Scenario: US EIN written differently
- **WHEN** CapHive holds `12-3456789` and the Account holds `123456789`
- **THEN** they are suggested as a pair
