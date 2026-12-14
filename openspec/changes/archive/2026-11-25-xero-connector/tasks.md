# Tasks

> **Depends on:** `salesforce-connector` (pass job, review list, session renewal) — committed.
>
> **Phase gate:** (a) UI review in a real browser where screens change, (b) Prosopite, (c) the real
> job path on a dev firm (`perform_now`, no Chewy strategy) and a reminder to restart web + Sidekiq
> when a pack folder is added, (d) the phase's features green. IDs from [business-rules.md](business-rules.md).

## 1. Simulated Xero, sign-in and connect links

- [x] 1.1 Generalise `SalesforceSession` → `IntegrationOauthSession` (stores a rotated `refresh_token`); Salesforce features stay green. (LLD ③; IDs E14, E15)
- [x] 1.2 `xero/simulator` schema (Organisation, Account, MonthlyAmount), seed, dynamic seed (3 closed months + current), `XeroMockApi` (consent, token code/refresh-rotation/revocation, connections, Accounts, P&L, Balance sheet, errors, faults). (IDs E20, X12)
- [x] 1.3 `XeroProvider` (authorize, exchange, organisations, revoke, owner Investor/Portfolio Company), `XeroClient`, `XeroReportParser`; register provider and mock; `integrations_view_paths` + `xero`. (IDs H4)
- [x] 1.4 Migration `integration_connect_links`; model, controller (send / show / start), mailer view, link pages; `IntegrationOauthState` link variant; `send_connect_link?` policy; rack-attack throttle; scrubber entry. (IDs H1, H2, E1–E4, X2–X5)
- [x] 1.5 `IntegrationOrganisationChoice` + picker pages; duplicate-organisation refusal. (IDs H3, X1)
- [x] 1.6 UI review (real browser): link page, picker, done page, Connect Xero on the portfolio company.
- [x] 1.7 Prosopite; real path on dev; restart reminder.
- [x] 1.8 Write `features/integrations/xero_connect.feature`, `simulated_xero.feature` (E20, X12 in security), security rows E3, X2–X5; run green before phase 2.

## 2. Mapping, fetch and KPIs

- [x] 2.1 Migration `integration_account_mappings`; model (`upsert_seen!`, `suggest`, `confirm!`); Mapping tab + controller; Add standard KPIs. (IDs H5, E5–E7, X6, X7)
- [x] 2.2 `XeroProvider#sync_pass` (3 closed months, 3 calls, day-limit guard) and `XeroKpiSheet` (rows in the KPI template for changed figures → `ImportUpload` type `Kpi`, owner the company, user `connected_by`; the run's subject is the import); restore `capabilities = %i[pull]` (emptied until then, design review defect 1). (IDs H6–H8, E8–E13, E16, E17, X8–X10)
- [x] 2.3 UI review (real browser): Mapping tab beside the Matches tab.
- [x] 2.4 Prosopite (30 KPIs); real path on dev.
- [x] 2.5 Write `xero_mapping.feature`, `xero_fetch.feature`; security X6, X7; run green before phase 3.

## 3. Review, agent and showcase

- [x] 3.1 Corrections through the existing KPI approval (no new review kind): scenarios for approve / leave / newer value / no user. (IDs H9, H10, E18, X11)
- [x] 3.2 Agent check (no code change expected; scenario E19).
- [x] 3.3 Showcase: Prepare adds "Showcase Portco" + simulated Xero; scenario `portco_books_to_kpis`. (ID H12)
- [x] 3.4 Note in `xero-pull-sync`: part B moved here; part A to be re-based.
- [x] 3.5 UI review (real browser): KPI report with a waiting correction; the import "Xero · <company>" under Imports.
- [x] 3.6 Prosopite; real path on dev (both showcase scenarios on Demo Fund).
- [x] 3.7 Write `xero_corrections.feature`, E19, H12; run the full integrations suite green.

## 4. Whole-change checks

- [x] 4.1 Coverage: every ID has one scenario and vice versa.
- [x] 4.2 Security checklist (24 rows); Brakeman clean.
- [x] 4.3 `post_deploy_steps/xero-connector.md`; lint; post-deploy feature green.
- [ ] 4.4 (QA) Run qa-checklist.md on staging and record the sign-off.
