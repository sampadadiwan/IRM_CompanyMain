# Tasks

> Apply rules: phase N+1 starts only after phase N's feature is green. Runs use pcuc -n 4 with a fresh
> `TEST_ENV_NUMBER`, Redis on 6379, in the background; no code edits while a run is live. Nothing is committed.

## 1. Connect and read (LLD: File Map rows plaid/*, Schema Detail, Controllers, External Integrations)

- [x] 1.1 Append `plaid` to `Entity` `enabled_integrations`; add `link_sign_in?` (default false) to `IntegrationProvider`; register `PlaidProvider` / `PlaidMockApi` / `PlaidClient` in `IntegrationProviders`, `IntegrationMockApis`, `IntegrationContractChecks::CLIENTS`, `IntegrationLiveCheck::CREDENTIALS`, `IntegrationAbout` — verify `bin/rails runner 'p IntegrationProviders.fetch("plaid").label'`
- [x] 1.2 Migration + `BankFeedDeposit` (schema.rb and schema_test.rb edited by hand) — verify `bin/rails runner -e test 'p BankFeedDeposit.column_names'`
- [x] 1.3 `PlaidClient` (endpoints, hosts, error mapping) and `PlaidMockApi` + schema/seed/contracts.yml — verify contracts feature later in 1.9
- [x] 1.4 `PlaidProvider` (configured?, fund_owner?, connect!, reconnect_with!, revoke, sync_pass, simulated seed, inbound_account_key) and `PlaidFeedSync` (cursor loop, filters, upsert, counts) — verify through 1.9
- [x] 1.5 `IntegrationConnectionPolicy#connect_bank_feed?`; `IntegrationSimulation` link path + Plaid fund owner — verify `integrations:simulate:connect[plaid,<entity>]` dry run prints a USD fund
- [x] 1.6 `PlaidConnectionsController` (link_token, simulated_link, create incl. cancel/reconnect) + routes + `plaid_link_controller.js` — verify routes with `bin/rails routes -g plaid`
- [x] 1.7 `plaid/_bank_feed_card` rendered from `_reconciliation_frame`; `filter_parameter_logging` entries
- [x] 1.8 UI review: screenshot the card states beside `xero_ledger/_fund_card`; N+1 check with `PROSOPITE=1` on the phase feature
- [x] 1.9 Write `features/integrations/plaid_connect.feature` (H1–H3, E1–E8, X1–X5) and run it with pcuc until green; also run `features/integrations/simulator_contracts.feature` and `features/integrations/simulators.feature` green

## 2. Messages, health and disconnect (LLD: Background Jobs, Error Mapping, Transactions)

- [x] 2.1 `PlaidWebhooksController` + `PlaidWebhookVerifier` (ES256, iat, body sha, kid via connection HTTP) + mock signing key — verify X6–X8 in 2.5
- [x] 2.2 Consent expiry warning (settings + `consent_expiring` notifier kind + email, once per date) and card warning
- [x] 2.3 Withdrawn deposits (delete unrecorded; `withdrawn_at` + `deposit_withdrawn` email once)
- [x] 2.4 UI review (card consent / switched-off states); N+1 check on the feed feature
- [x] 2.5 Write `features/integrations/plaid_feed.feature` (H4–H7, E9–E25, X6–X10) and run it with pcuc until green

## 3. Match each open call (LLD: Method Contracts for BankFeedReconcile, agent)

- [x] 3.1 `PlaidNarrationParser`; `BankFeedDeposit.window_for`, `#to_deposit_hash`, `#reference_no`
- [x] 3.2 Agent feed path (`bank_feed:` in `SupportAgentJob`, `ingest_statement`, `parse_narrations`), report `source`, `rows_fingerprint`, email-on-change, cross-source guard
- [x] 3.3 `BankFeedReconcile.enqueue` from `PlaidFeedSync` (changed reads only); agent-missing flag on the card
- [x] 3.4 Run modal source choice + `SupportAgentsController#run` `source=bank_feed`; Source line on the results panel
- [x] 3.5 UI review (modal, source line, card agent-missing); N+1 check on the match feature
- [x] 3.6 Write `features/funds/capital_call_bank_feed_reconciliation.feature` (H8–H13, E26–E40, X11–X12) and run it with pcuc until green; re-run the existing reconciliation features green

## 4. Whole-change checks

- [x] 4.1 Write `features/security/plaid_bank_feed_security.feature` (S1–S4) and run green
- [x] 4.2 Security checklist: confirm all 24 design Security items; Brakeman + bundler-audit clean for the change
- [x] 4.3 Docs: README connector row, catalogue row, `live_testing/plaid.md`, user guide section in the reconciliation / integrations guide (FAQ standard), `DevPiiScrubber` entries
- [x] 4.4 Post-deploy: write `post_deploy_steps/plaid-bank-feed.md` from design; `bin/rails post_deploy:lint`; `features/core/post_deploy_steps.feature` green
- [x] 4.5 Coverage: every H/E/X/S id in business-rules.md has exactly one scenario comment and vice versa
- [x] 4.6 Update design.md "Changed during the build" table; rubocop clean on changed files
- [ ] 4.7 QA runs qa-checklist.md on a deployed build and records sign-off (for QA, not the apply agent)

## 5. After the build — each fund its own account (C21–C23)

- [x] 5.1 Refuse a connection when any chosen account already feeds a fund in the firm (E41)
- [x] 5.2 Six simulated accounts; simulated Link shows taken accounts and ticks the first free one; console picks the next fund (E42); Integrations card links to the Simulators tab
- [x] 5.3 `rake plaid:demo_feed` demo data (E43)
- [x] 5.4 Run the Plaid features with pcuc until green (features/integrations + match + security: 816 run, the one S5 timing flake fixed and rerun green)
- [x] 5.5 "View deposit" popup on feed rows and Source link to the connection (E44, E45, S6)
- [x] 5.6 Run the match and security features with pcuc until green
