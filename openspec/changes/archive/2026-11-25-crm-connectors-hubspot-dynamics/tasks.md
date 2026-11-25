# Tasks

> **Depends on:** `salesforce-connector`, `integration-field-mapping`, `integration-simulated-systems`,
> `integration-showcase` — committed on `feature/integration-connections`.
>
> **Phase gate:** (a) rubocop clean on changed files, (b) the phase's features green, plus every existing Salesforce,
> field-mapping, showcase and simulator feature (no behaviour change for Salesforce), (c) the real path on the dev
> database through `bin/rails runner` (`perform_now`, no Chewy strategy) and a reminder to restart web + Sidekiq when a
> pack folder is added, (d) commit. IDs from [business-rules.md](business-rules.md).

## 1. Shared CRM layer (no behaviour change for Salesforce)

- [x] 1.1 CRM hooks on `IntegrationProvider` (`crm_defaults`, `account_object`, `account_word`, `deal_word`, `compatible_types`, `same_account_on_reconnect?`, `sign_in_extra` / `authorize_url_for` / `exchange_code_for`) with Salesforce's values as the defaults. (Design ①)
- [x] 1.2 `IntegrationFieldCatalogue::Defaults`; `IntegrationFieldMapping.effective` / `reset!` / `fields` read the connector's defaults; check and controller messages name the connector; Fields tab uses the connector's words and defaults. (Design ②; IDs E1, X1)
- [x] 1.3 `IntegrationCrmRows`, `IntegrationCrmFigures`, `IntegrationCrmWonDeals` (generic of the Salesforce paths). (Design ③)
- [x] 1.4 Matcher, Review tab, new-items alert and email use `account_word` / `deal_word`; `IntegrationConnection#reconnect!` refuses another account when required (S6); OAuth start/callback carry the connector's sign-in extra in the signed state. (ID X16)
- [x] 1.5 Salesforce, field-mapping, matching, showcase and simulator features green.

## 2. HubSpot and its simulator

- [x] 2.1 `hubspot/simulator` schema, seed, `HubspotMockApi` (OAuth, token info, properties, search, batch upsert / read, associations, owners, errors, faults, 429 headers); `hubspot_id` id format; mock registry; log masking of token paths. (IDs E14, X12, X15)
- [x] 2.2 `HubspotClient` (renew on 401, classification table, paging) and `HubspotProvider` (sign-in, revoke, figures + association, won deals, matching, describe). Registry: HubSpot leaves `COMING_SOON`. (IDs H2–H7, E2–E8, X2–X6)
- [x] 2.3 Console: Mark Closed won (`IntegrationCrmSimulatorController`). (ID H14)
- [x] 2.4 Write `hubspot.feature`, `simulated_crms.feature` (HubSpot rows) and security (X13, X15, X16); real path on dev (Demo Fund, then removed: the dev Sidekiq runs other code); commit. `crm_connectors.feature` needs both CRMs: phase 3.

## 3. Dynamics 365 and its simulator

- [x] 3.1 `dynamics/simulator` schema, seed, `ODataSubset`, `DynamicsMockApi` (Entra token, WhoAmI, EntityDefinitions, queries with paging and expand, UpsertMultiple, errors, faults). (IDs E15, E16, X12)
- [x] 3.2 `DynamicsClient` and `DynamicsProvider` (org URL at connect, sign-in, rotated refresh, figures with lookups, won opportunities, matching, describe). Registry: Dynamics leaves `COMING_SOON`; `COMING_SOON` empty. (IDs H8–H12, E9–E13, X7–X11)
- [x] 3.3 Integrations card: Org URL field on Dynamics' Connect. Console: Close as won. (IDs H8, H15)
- [x] 3.4 Write `dynamics.feature`, `crm_connectors.feature`, its rows of the simulator and security features; real path on dev (Demo Fund, then removed); `contracts.yml` for both simulators (integration-simulated-systems D8); commit.

## 4. Showcase, docs, whole-change checks

- [x] 4.1 Showcase seed adds both CRMs; `ShowcaseCrmLpPays` / `ShowcaseCrmDealWon` bases and four scenarios; catalogue entries. (IDs H16–H19, E17)
- [x] 4.2 `docs/modules/integrations/hubspot_setup.md`, `dynamics_setup.md`.
- [x] 4.3 Coverage: every ID has one scenario and vice versa.
- [x] 4.4 `post_deploy_steps/crm-connectors-hubspot-dynamics.md`; `bin/rails post_deploy:lint`.
- [x] 4.5 All integrations features related to this change green; real showcase path on dev; commit.
- [ ] 4.6 (QA) Run qa-checklist.md on staging and record the sign-off.

## Follow-ups

- [x] F1 Two-way read-back for HubSpot and Dynamics 365 (edits put right, companies / accounts gone, Resend all that
  really resends): done in [`crm-two-way-read-back`](../crm-two-way-read-back/proposal.md).
