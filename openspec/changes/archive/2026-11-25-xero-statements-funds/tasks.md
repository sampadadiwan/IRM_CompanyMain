# Tasks

> **Depends on:** `xero-fund-ledger-sync`, `fund-financial-statements`, `integration-connections`.
> **Phase gate:** rubocop on changed files; the phase's features green; the real path on Demo Fund (dev DB).

## 1. Mode, connect, mapping

- [x] 1.1 Mode in settings (`books`), set for new connections only (D1); `books_mismatch?` (D10).
- [x] 1.2 `connect_fund_books?` accepts statements-set-up funds; Statements card; Ledger card warning (D2, H1, E1, E2).
- [x] 1.3 Rule targets: `set_rule!`, `set_books_target!`, `statement_rule_rules`, same-mode copy (D3, D11, X1–X5, H3).
- [x] 1.4 Statements Mapping tab with mode text, balancing rule + Xero clearing (H2).
- [x] 1.5 `xero_statements_connect.feature`, `security/integrations_xero_statements.feature`; ledger E1 now also removes the statements settings.

## 2. Both ways

- [x] 2.1 `XeroStatementsInbound` (D4–D7; H4, H5, E3–E7, X7–X11).
- [x] 2.2 `XeroStatementsOutbound` via the statements calculator (D8; H6, E8–E11, X12).
- [x] 2.3 `XeroStatementsReconcile`, mode text on Reconcile (D12, H7).
- [x] 2.4 `xero_statements_inbound.feature`, `xero_statements_outbound.feature`, `xero_statements_mode.feature` (E12–E14).
- [x] 2.5 Real path on the dev DB (a Demo Fund statements fund, simulated Xero, pass job).

## 3. Docs and checks

- [x] 3.1 About text (both modes); `docs/modules/integrations/xero_ledger_sync.md`.
- [x] 3.2 rubocop, brakeman; `features/integrations/` green.
- [ ] 3.3 (QA) Staging: connect a statements fund, map, sync, check the statements and Xero's manual journals.
- [ ] 3.4 (Follow-up) Showcase scenario for statements mode.
