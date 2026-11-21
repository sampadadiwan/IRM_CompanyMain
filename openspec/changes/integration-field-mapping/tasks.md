# Tasks

> **Depends on:** `salesforce-connector` (send, fetch, matches) — committed.
>
> **Phase gate:** (a) UI review in a real browser where screens change, (b) Prosopite, (c) the real path on a dev
> firm (Demo Fund's showcase Salesforce), (d) the phase's features green, including every existing Salesforce
> feature (no behaviour change without a saved mapping). IDs from [business-rules.md](business-rules.md).

## 1. Foundation (no behaviour change)

- [x] 1.1 Migration `integration_field_mappings`; model; `IntegrationFieldCatalogue` (outbound, inbound, transforms, defaults). (D1, D2)
- [x] 1.2 `IntegrationFieldMapping.effective`; `SalesforceCommitmentRows`, the upsert, `won_query`/`opportunity_fields` read it; defaults reproduce today's hash and fingerprints. (IDs H1, E1)
- [x] 1.3 Simulated Salesforce: fuller describe (externalIdField, types, length, referenceTo, createable/updateable); schema gains `Fund_Commitment__c`, `Account.PAN__c`, `Account.Tax_ID__c`, `Account.CapHive_Investor_Id__c`, `Opportunity.Commitment_Amount__c`, "Signed". (ID E8)
- [x] 1.4 All existing Salesforce and showcase features green; write `field_mapping_defaults.feature`, E8.

## 2. Outbound figures

- [x] 2.1 `IntegrationFieldMappingCheck` (names, existence, writability, types, external id, lookup). (IDs X1–X5)
- [x] 2.2 Fields tab (outbound card, Load fields, Save, Reset to defaults); controller; policy. (IDs H2, H3, E2, E3, X6–X8)
- [x] 2.3 UI review (real browser); Prosopite; real path on Demo Fund.
- [x] 2.4 Write `field_mapping_outbound.feature`; security X4, X7, X8.

## 3. Match keys

- [ ] 3.1 Match keys card; `IntegrationMatcher.suggest` by key (external id, tax id, email, name), one SOQL per key per batch; tax id in each written form, compared letters-and-digits only, never logged. (IDs H4, H5, E4–E6, E9, X9)
- [ ] 3.2 Write `field_mapping_match_keys.feature`; Prosopite (20 LPs, 3 keys).

## 4. Inbound fields

- [ ] 4.1 Inbound card; `won_query` and `opportunity_fields` from the mapping. (IDs H6, E7, X10)
- [ ] 4.2 Write `field_mapping_inbound.feature`.

## 5. Whole-change checks

- [ ] 5.1 Coverage: every ID has one scenario and vice versa.
- [ ] 5.2 Security rows; Brakeman clean.
- [ ] 5.3 `docs/modules/integrations/salesforce_setup.md` (using your own object); `post_deploy_steps/integration-field-mapping.md`.
- [ ] 5.4 (QA) Run qa-checklist.md on staging.
