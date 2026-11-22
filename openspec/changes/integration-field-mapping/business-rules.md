# Integration Field Mapping: Business Rules

> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Tasks](tasks.md)

## How to read this

- **H** happy · **E** edge · **X** error. Spec short name: **FM** integrations/field-mapping, **CM** crm-matching.
- Scenarios run the real connector against the simulated Salesforce.

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Entity | Alpha Capital | Integrations on; showcase prepared (20 LPs, simulated Salesforce) |
| Entity | Beta Partners | Integrations on |
| User | Meera Shah | Alpha, company admin |
| User | Raj Iyer | Alpha, employee |
| Simulated object | `Fund_Commitment__c` | `CapHive_Id__c` (text, external id), `LP_Account__c` (lookup Account), `LP_Commitment__c`, `LP_Paid__c` (currency), `Fund_Name__c` (text), `Note__c` (text), `Paid_Text__c` (text) |
| Simulated field | Account `PAN__c` | text; set on 16 of the 20 showcase Accounts to the LP's verified KYC tax id (PAN) |
| Simulated field | Account `Tax_ID__c` | text; a US-style EIN for the E9 example |
| Simulated field | Account `CapHive_Investor_Id__c` | text, external id |
| Simulated field | Opportunity `Commitment_Amount__c` | currency; `StageName` gains the value "Signed" |

## 1. Defaults

Feature: `features/integrations/field_mapping_defaults.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H1 | No mapping, today's fields | All LPs matched; no mapping saved | Send all figures | 20 `CapHive_Commitment__c` records with today's 11 fields | FM: Defaults | field_mapping_defaults |
| E1 | Upgrade doesn't resend | H1 sent before this change's code (fingerprints stored) | Send all again | 20 skipped, 0 sent | FM: Defaults | field_mapping_defaults |
| E10 | Long query logged | Tax id key set | 150 names and a tax id looked up | Both calls logged (the long one cut to 2,048 characters); the tax id masked | FM: Checked on save | simulated_salesforce |
| E8 | Describe shape | — | The client describes `Fund_Commitment__c` | `CapHive_Id__c` externalIdField true; `LP_Account__c` reference to Account; `LP_Paid__c` currency | FM: Checked on save | simulated_salesforce |

## 2. Outbound figures

Feature: `features/integrations/field_mapping_outbound.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H2 | Their own object | All LPs matched | Map object `Fund_Commitment__c`, external id `CapHive_Id__c`, Account → `LP_Account__c`, Committed → `LP_Commitment__c`, Paid → `LP_Paid__c`, Fund → `Fund_Name__c`; Save; Send all | "Field mapping saved (5 fields)"; 20 `Fund_Commitment__c` records with those fields; no `CapHive_Commitment__c` written | FM: Outbound | field_mapping_outbound |
| H3 | Fixed value | H2 mapping | Note → fixed "From CapHive"; Send all | every record's `Note__c` = "From CapHive" | FM: Outbound | field_mapping_outbound |
| E2 | Unmapped figure not sent | H2 (Called unmapped) | Send all | records carry no Called value | FM: Outbound | field_mapping_outbound |
| E3 | Changing the object starts afresh | H1 sent to `CapHive_Commitment__c` | Save H2 mapping; Send all | 20 sent to `Fund_Commitment__c`; the 20 old records unchanged | FM: Outbound | field_mapping_outbound |
| X1 | Field doesn't exist | — | Paid → `LP_Paidd__c`; Save | "LP_Paidd__c isn't a field of Fund_Commitment__c"; nothing saved | FM: Checked on save | field_mapping_outbound |
| X2 | Wrong type | — | Paid → `Paid_Text__c`; Save | "Paid_Text__c is a text field; Paid needs a number field" | FM: Checked on save | field_mapping_outbound |
| X3 | External id not marked | — | external id `Fund_Name__c`; Save | "Fund_Name__c isn't an external id field in Salesforce" | FM: Checked on save | field_mapping_outbound |
| X4 | Name that isn't a field name | — | POST Paid → `LP_Paid__c FROM Account--` | Refused "That isn't a Salesforce field name"; Salesforce not called | FM: Checked on save | features/security/integrations_field_mapping.feature |
| X5 | Object doesn't exist | — | object `Nope__c`; Load fields | "Salesforce has no object Nope__c" | FM: Checked on save | field_mapping_outbound |
| X6 | Field deleted after saving | H2 saved; `LP_Paid__c` removed in the simulated org | Send all | Failed "Salesforce rejected field LP_Paid__c" | FM: Outbound | field_mapping_outbound |
| X7 | Employee saves | Raj | POST a mapping | Refused; unchanged | FM: Only admins map | features/security/integrations_field_mapping.feature |
| X8 | Another firm's connection | Beta admin | POST to Alpha's connection | Refused (the app's not-found answer); unchanged | FM: Only admins map | features/security/integrations_field_mapping.feature |

## 3. Match keys

Feature: `features/integrations/field_mapping_match_keys.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H4 | Tax id, then name | Keys: tax id `PAN__c`, name | Suggest | 16 suggested by tax id, 4 by name; the tax id never appears in a log or review item | CM: Match keys | field_mapping_match_keys |
| H5 | Email | Keys: email | Suggest | LPs whose primary email is on a Contact of one Account are suggested | CM: Match keys | field_mapping_match_keys |
| E4 | No tax id, falls back | LP 17 has no verified KYC | Suggest (tax id, name) | LP 17 suggested by name | CM: Match keys | field_mapping_match_keys |
| E5 | Two Accounts, one tax id | LP 03's tax id on two Accounts | Suggest | LP 03 not suggested by tax id | CM: Match keys | field_mapping_match_keys |
| E9 | US EIN written differently | Oak Ridge Partners LLC's KYC tax id `12-3456789`; an Account "Oak Ridge" with `Tax_ID__c` = `123456789` | Suggest (tax id `Tax_ID__c`) | Oak Ridge suggested by tax id | CM: Match keys | field_mapping_match_keys |
| E6 | External id | Keys: external id `CapHive_Investor_Id__c` | Suggest | Accounts carrying an LP's CapHive id are suggested | CM: Match keys | field_mapping_match_keys |
| X9 | Key field not on Account | — | Tax id → `Tax__c`; Save | "Tax__c isn't a field of Account" | FM: Checked on save | field_mapping_match_keys |

## 4. Inbound fields

Feature: `features/integrations/field_mapping_inbound.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H6 | Their amount field | Inbound: amount ← `Commitment_Amount__c`; a won opportunity with it 3,00,00,000 | Sync now | Review item amount 3,00,00,000 | FM: Inbound | field_mapping_inbound |
| E7 | Their won rule | Won rule `StageName = Signed` | Sync now | Signed opportunities listed; Closed Won ones not | FM: Inbound | field_mapping_inbound |
| X11 | Checkbox won value | — | won rule `IsWon = Won!`; Save | "IsWon is a checkbox; its value is true or false"; nothing saved | FM: Checked on save | field_mapping_inbound |
| X10 | Unreadable field | — | amount ← `Nope__c`; Save | "Nope__c isn't a field of Opportunity" | FM: Checked on save | field_mapping_inbound |

## Coverage

| Section | H | E | X | Feature files |
|---|---|---|---|---|
| 1 Defaults | 1 | 3 | 0 | field_mapping_defaults, simulated_salesforce |
| 2 Outbound | 2 | 2 | 8 | field_mapping_outbound, security |
| 3 Match keys | 2 | 4 | 1 | field_mapping_match_keys |
| 4 Inbound | 1 | 1 | 2 | field_mapping_inbound |
| **Total** | **6** | **10** | **11** | **27 scenarios** |
