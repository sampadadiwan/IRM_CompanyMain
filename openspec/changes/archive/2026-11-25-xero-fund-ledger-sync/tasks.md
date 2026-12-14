# Tasks

> **Depends on:** `integration-connections`, `xero-connector`, `fund-ledger-derived`.
> **Phase gate:** rubocop; the phase's features green; the real path on Demo Fund; UI review where screens change.

## 1. Connector, mapping, simulator

- [x] 1.1 Migration: `integration_account_mappings.direction`; `IntegrationAccountMapping` ledger targets, direction rules (X1, X2, X3).
- [x] 1.2 `xero_ledger` pack: provider (owner Fund, scopes, redirect), OAuth owner_for Fund, Ledger settings card, policy (H1, E1, X4).
- [x] 1.3 Simulator `xero_ledger` (ManualJournal, lock date) and mock API (D11).
- [x] 1.4 Mapping tab branch for ledger targets with direction and clearing accounts (H2).
- [x] 1.5 Write `xero_ledger_connect.feature`, security X3, X4.

## 2. Both ways

- [x] 2.1 `XeroLedgerInbound` (H3, E2–E6, X5).
- [x] 2.2 `XeroLedgerOutbound` (H4, E7–E10, X6) and the pass.
- [x] 2.3 Reconcile tab (H5).
- [x] 2.4 Write `xero_ledger_inbound.feature`, `xero_ledger_outbound.feature`; real path on Demo Fund.

## 3. Showcase, docs, checks

- [x] 3.1 Showcase `fund_books_both_ways` (H6).
- [x] 3.2 `docs/modules/integrations/xero_ledger_sync.md`; `post_deploy_steps/xero-fund-ledger-sync.md`; mark `xero-pull-sync` part A superseded.
- [x] 3.3 Coverage; Brakeman; related features green.
- [ ] 3.4 (QA) Staging run of qa-checklist.md.
