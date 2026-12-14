# Tasks

> **Depends on:** `salesforce-two-way-sync`, `crm-connectors-hubspot-dynamics` — on `feature/integration-connections`.
>
> **Phase gate:** rubocop clean on changed files; the phase's features plus every Salesforce, CRM, simulator and
> contract feature green; the real pass on the dev database (`perform_now`); commit. IDs from
> [business-rules.md](business-rules.md).

## 1. Shared read-back (no behaviour change for Salesforce)

- [x] 1.1 `IntegrationCrmReadBack` from `SalesforceReadBack`; connector hooks on `IntegrationProvider`; Salesforce
  implements them with its SOQL; `salesforce_two_way.feature` and security X1 green. (Design D1, D2, D5, D7)
- [x] 1.2 `IntegrationCrmFigures`: `send_rows`, `force`. Mailer: account word, Matches link. (D6, D8, D9)

## 2. HubSpot and Dynamics 365

- [x] 2.1 HubSpot: `read_back?`, hooks, `HubspotClient#batch_read_by`; mock `idProperty` and 207; contract. (D3, D10)
- [x] 2.2 Dynamics: `read_back?`, hooks (lookup as `_x_value`, `merged`); `ODataSubset` GUIDs; schema `merged`;
  contracts. (D4, D10)
- [x] 2.3 Setup guides: two-way sections and FAQs (`docs/modules/integrations/hubspot_setup.md`, `dynamics_setup.md`).

## 3. Features and checks

- [x] 3.1 `crm_two_way.feature` (H1–H5, E1–E4) and security Read-back X1, X2.
- [x] 3.2 Real path on dev: simulated HubSpot 46 and Dynamics 47 (entity 157): a steady pass, then an edit and a
  delete put right (recreated record linked again), then steady again.
- [x] 3.3 All of `features/integrations/` and `features/security/integrations_*.feature` green.
- [ ] 3.4 (QA) Staging: edit and delete records in a HubSpot developer portal and a Dynamics 365 trial; delete / merge a
  matched company and account; confirm the correction, the alert and the email.
