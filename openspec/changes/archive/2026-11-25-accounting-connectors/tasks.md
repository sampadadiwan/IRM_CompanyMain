# Tasks

> **Depends on:** `xero-connector`, `integration-simulated-systems`, `integration-showcase` — committed on
> `feature/integration-connections`. Branch: `feature/accounting-connectors`.
>
> **Phase gate:** (a) rubocop clean on changed files, (b) the phase's features green, plus every existing Xero,
> simulator, contract and connections feature (no behaviour change for Xero), (c) the real path on the dev database
> through `bin/rails runner` (`perform_now`, Demo Fund, a throwaway portfolio company), (d) commit. IDs from
> [business-rules.md](business-rules.md).

## 1. Shared books layer and QuickBooks Online

- [x] 1.1 Hooks on `IntegrationProvider`: `callback_params`, `simulated_callback_params`, `exchange_code_for(…, redirect_uri:)`, `vendor_name` / `organisation_word` / `organisation_phrase`, `account_suggestions`, `mapping_note` / `mapping_empty_note`, `uploads_exports?`, `scheduled_passes?`, `simulated_form_grant`. Controllers, simulation and simulated consent pass the callback's extra params; messages name the connector. (Design ①)
- [x] 1.2 `IntegrationKpiSheet` (was `XeroKpiSheet`) and `IntegrationBooks`; Suggest reads the connector's suggestions; the sweep honours `scheduled_passes?`.
- [x] 1.3 A Connect item and modal per books system on the portfolio company page (Xero's ids unchanged).
- [x] 1.4 `QuickbooksProvider`, `QuickbooksClient`, `QuickbooksReportParser`; simulator (mock, schema, seed, contracts; id format `quickbooks_id`). (IDs QB1–QB10, S1, S2)
- [x] 1.5 `quickbooks.feature`, security S1–S4 rows; Xero, simulator and contract features green; real path on dev; commit.

## 2. Zoho Books

- [x] 2.1 `ZohoBooksProvider` (data-centre hosts, organisations), `ZohoBooksClient`, `ZohoBooksReportParser`; simulator (incl. HTTP 200 token errors; id format `zoho_id`). (IDs ZB1–ZB9, S5, S6)
- [x] 2.2 `zoho_books.feature`, security rows; real path on dev; commit.
- [ ] 2.3 Confirm the report shapes with the live contract run against a Zoho Books sandbox organisation (`integrations.zoho_books.sandbox`) before the first real client (proposal A6).

## 3. Tally

- [x] 3.1 `TallyExportParser` (streaming, UTF-16, groups, signs, balances, closed months). (IDs TA6, TA7, S7)
- [x] 3.2 `TallyProvider` (connect by name, upload, pass from the stored export), `TallyConnectionsController`, upload card, founder upload page and email text, Simulators tab button. (IDs TA1–TA5, TA8, TA9, S8, S9)
- [x] 3.3 `TallyClient` + `TallyMockApi` (TallyPrime's XML server) and the sample export; contracts.
- [x] 3.4 `tally.feature`, security rows; real path on dev (sample export as UTF-16, upload, map, Sync now); commit.

## 4. Showcase, docs, whole-change checks

- [x] 4.1 Showcase seed adds a portco per system; `ShowcaseBooksToKpis` and three scenarios; catalogue entries. (IDs SH1–SH3)
- [x] 4.2 `docs/modules/integrations/quickbooks_setup.md`, `zoho_books_setup.md`, `tally_setup.md`.
- [x] 4.3 Coverage: every ID has one scenario and vice versa.
- [x] 4.4 `post_deploy_steps/accounting-connectors.md`; `bin/rails post_deploy:lint`.
- [x] 4.5 All integrations features related to this change green; commit.
- [ ] 4.6 (QA) Run qa-checklist.md on staging and record the sign-off.
