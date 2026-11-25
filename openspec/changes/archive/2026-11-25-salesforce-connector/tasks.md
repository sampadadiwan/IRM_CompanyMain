# Tasks

> **Depends on:** `integration-connections` (built through phase 3), `integration-simulated-systems`
> phases 1–2, `integration-showcase` M1 — all committed.
>
> **Phase gate:** each phase ends with (a) UI review where screens change, (b) the N+1 check under
> Prosopite, (c) the real job path run on a dev firm (`perform_now`, no Chewy strategy), and (d) a
> green run of the phase's features. IDs from [business-rules.md](business-rules.md).

## 1. Scheduled fetch (connector-neutral)

- [x] 1.1 `IntegrationPassJob` (claim, pass run, `sync_pass`, counts, explicit retries, release in `ensure`). Verify: rails runner on a test-fetcher-like connection. (LLD Method Contracts; IDs H1, E3, E4, E7, X1, X2)
- [x] 1.2 Sweep enqueues due passes (pull connectors, healthy, flag on, interval). (IDs E1, E2, E8)
- [x] 1.3 `#sync_now` action, policy `sync_now?`, header button. (ID E3)
- [x] 1.4 `features/support/integrations/test_fetcher_provider.rb` (scripted records, failures, origin caphive rows).
- [x] 1.5 Mark `integration-connections` deferred rows as moved here (its business-rules note).
- [x] 1.6 UI review: Sync now button beside the header actions of `capital_calls/show`.
- [x] 1.7 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/integrations/pull_passes.feature`.
- [x] 1.8 Write `features/integrations/pull_passes.feature` (H1, H2, E1–E8, X1–X3) and X4 in `features/security/integrations_salesforce.feature`; run green before phase 2.

## 2. Salesforce connector and simulated Salesforce

- [x] 2.1 `salesforce` id format; `salesforce/simulator/schema.yml` (Account, Contact, Opportunity, CapHive_Commitment__c), `seed.yml`, dynamic seed (an Account per investor, first 50). (IDs H14)
- [x] 2.2 `SoqlSubset` parser and `SalesforceMockApi` (token, revoke, query + paging, describe, composite upsert, error bodies, faults). (IDs E23, E24, X13)
- [x] 2.3 `SalesforceClient`, `SalesforceSession` (renew under lock), `SalesforceSoql.quote`. (IDs E17, E19, E22, X9)
- [x] 2.4 `SalesforceProvider`: sign-in (instance host allowlist), revoke, `supported_events`, `deliver_event` with `SalesforceCommitmentRows`, `figures.all`, limit guard, `sync_pass`. (IDs H8–H13, E15–E21, X10, X11)
- [x] 2.5 Register provider and mock; Simulators tab; console Mark Closed Won tool. (ID H14)
- [x] 2.6 `#send_all` action and button; `new_items` notifier kind. (IDs H11, H13)
- [x] 2.7 UI review: Salesforce card, console tool beside `integration_simulator_console/show`.
- [x] 2.8 N+1 check under Prosopite for both features (H10 on a 600-commitment fund).
- [x] 2.9 Real path on dev: create a simulated Salesforce connection for a dev firm, `IntegrationPassJob.perform_now`, a delivery `perform_now`.
- [x] 2.10 Write `features/integrations/salesforce.feature` (H8–H13, E15–E22, X9–X11), `features/integrations/simulated_salesforce.feature` (H14, E23, E24, X13), X12 in the security feature; run green before phase 3.

## 3. Matches, review and showcase

- [x] 3.1 Migration `integration_review_items`; model with `upsert_from!`, `accept!`, `dismiss!`; schema files. (IDs E11–E14)
- [x] 3.2 `IntegrationMatcher` + `IntegrationMatchesController` + Matches tab. (IDs H3, H4, E9, E10, X5)
- [x] 3.3 `IntegrationReviewAccept` + `IntegrationReviewItemsController` + Review tab + accept form. (IDs H5–H7, X6)
- [x] 3.4 `DevPiiScrubber` entry for `integration_review_items.fields`.
- [x] 3.5 Showcase: Prepare adds a simulated Salesforce connection; scenarios `lp_pays_to_crm`, `won_opportunity_to_draft_lp`. (IDs H15, H16)
- [x] 3.6 `docs/modules/integrations/salesforce_setup.md` (the CapHive commitment object: fields, external id, page layout).
- [x] 3.7 UI review: Matches and Review tabs beside `capital_calls/_index` in `funds/_owner_fund_details`.
- [x] 3.8 N+1 check under Prosopite (tabs on 25+ rows; Accept).
- [x] 3.9 Real path on dev: run both showcase scenarios on a prepared dev firm through the runner.
- [x] 3.10 Write `features/integrations/crm_matching.feature` (H3–H7, E9–E14, X5, X6), X7–X8 in the security feature, H15–H16 in `showcase.feature`; run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/integrations/ features/security/integrations_*.feature` green.

## 4. Whole-change checks

- [x] 4.1 Coverage: every H/E/X ID in business-rules.md has exactly one `# <ID> —` scenario, and vice versa.
- [x] 4.2 Security checklist: the 24 rows in design.md; Brakeman and bundler-audit clean.
- [x] 4.3 Post-deploy steps: `post_deploy_steps/salesforce-connector.md`; `bin/rails post_deploy:lint`; `features/core/post_deploy_steps.feature` green.
- [ ] 4.4 (QA, not the apply agent) Run qa-checklist.md on staging and record the sign-off.
