# Integration Field Mapping: Low-Level Design

> **Companions:** [Design](design.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)

> **Planning phase: no code changes.**

## File Map

| Box | File | New / Mod |
|---|---|---|
| ①③ | `connections/models/integration_field_mapping.rb`, `connections/services/integration_field_catalogue.rb` | New |
| ④ | `connections/services/integration_field_mapping_check.rb` | New |
| ⑤ | `salesforce/services/salesforce_commitment_rows.rb`, `salesforce_provider.rb` (upsert object/external id) | Mod |
| ⑥ | `connections/services/integration_matcher.rb`, `salesforce_provider.rb` (`accounts_by_key`) | Mod |
| ⑦ | `salesforce_provider.rb` (`won_query`, `opportunity_fields`) | Mod |
| ⑧ | `connections/controllers/integration_field_mappings_controller.rb`, `views/integration_connections/_fields.html.erb` | New |
| ⑨ | `salesforce/simulator/{schema.yml,salesforce_mock_api.rb}` | Mod |
| db | `…_create_integration_field_mappings.rb` | New |

## Method Contracts

| Method | Returns | Notes |
|---|---|---|
| `IntegrationFieldMapping.effective(connection, direction)` | `Effective(object, external_id_field, rows, settings)` | saved rows, else catalogue defaults |
| `IntegrationFieldMapping.save!(connection, direction, rows, settings)` | count | after the check; replaces the direction's rows in one transaction |
| `IntegrationFieldMappingCheck.call(connection, direction, object, rows, settings)` | `[errors]` | one describe per object |
| `SalesforceClient#describe(object)` | describe JSON | existing; result cached per check |
| `SalesforceProvider#accounts_by_key(connection, key, field, values)` | `{value => [account ids]}` | one SOQL per 100 values |

## Controllers

| Action | Params | Policy | Success | Failure |
|---|---|---|---|---|
| `IntegrationFieldMappingsController#index` | — | `matches?` | tab | 403 |
| `#describe` (POST) | `object` | `update?` | pickers filled | "Salesforce has no object …" |
| `#update` (POST) | `direction`, `object`, `external_id_field`, `rows[]`, settings | `update?` | "Field mapping saved (n fields)" | errors by row, 422 |
| `#destroy` (reset) | `direction` | `update?` | "Back to CapHive's default fields" | — |

## Queries and Indexes

| Where | Shape | Index |
|---|---|---|
| effective | `where(connection, direction).order(:position)` | unique `[connection, direction, caphive_field]` |
| match keys | SOQL `WHERE <field> IN (…)` per 100 | Salesforce side |

## Test Plumbing

Simulated Salesforce for every scenario; `Fund_Commitment__c` and the extra fields live in the simulator schema, so
the Salesforce console can show and edit them.
