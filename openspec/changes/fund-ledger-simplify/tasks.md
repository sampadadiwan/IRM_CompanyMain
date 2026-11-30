# Tasks — fund ledger, simplified

Mocks: `openspec/changes/fund-ledger-derived/mocks/simplify/`. Every phase ends with: rendered screenshots on
fund 395 compared with the mock, the UI self-review checklist, rubocop, and the affected features updated
(run only when the user says so).

## Phase 1 — Navigation and Close the period (K1, K2, K9 button)
- [x] 1.1 Tab bar: ledger on → Close the period · Statements · Journal vouchers · Accounts; off → Statements · Accounts; ⚙ Setup button in the header
- [x] 1.2 Setup hub page (Layout, Statement settings, Ledger settings, wizard / switch on-off, Xero)
- [x] 1.3 Close the period page (replaces the Overview's This period card): six steps, collapsed when done, What to do, Why tooltip
- [x] 1.4 Step 3 bank reconciliation layout (as per books / not yet in the bank / as per bank)
- [x] 1.5 Step 5 checks as "A vs B", continuity-failed state with both choices
- [x] 1.6 Periods list: Check now, Audit support, Unlock; Generate any period
- [x] 1.7 Statement page: checks as one line linking to Close the period
- [x] 1.8 Old Ledger Overview route lands on Close the period (ledger on) or Setup (ledger off)

## Phase 2 — Accounts (K3, K5)
- [x] 2.1 Accounts page = Mapping tab renamed, for every fund; Type, Behaviour, Filled by (icons), Other side, Dr/Cr, Tally group sections
- [x] 2.2 Pills: Accounts · Mapping rules (For review / Placed / Excluded) · How CapHive records events · All transactions
- [x] 2.3 How CapHive records events: Fixed cards, adjustments under their line, Adjust form (three kinds)
- [x] 2.4 One "needs attention" line (unmapped, no other side, counted twice)

## Phase 3 — Lines component, account page, trace (K4, K8)
- [x] 3.1 Shared lines component: Date · Particulars · Type · No. · Debit · Credit · Balance (Dr/Cr), source icons, subtotals
- [x] 3.2 Account page: Ledger (default) · How it's filled · Settings
- [x] 3.3 Trace panel on statements with the drill path
- [x] 3.4 All transactions (Day book) with the same columns

## Phase 4 — Journal vouchers (K6, K7, D5)
- [x] 4.1 Kinds: payment, receipt, journal, contra (+ adjustment, opening kept)
- [x] 4.2 List opens on the role's own tab; search and filters kept
- [x] 4.3 "What happened?" flat picker with voucher type badges; Narration; now → after
- [x] 4.4 Approve popup (action summary)

## Phase 5 — Setup in four questions (K9)
- [x] 5.1 Q1 accounts · Q2 bank + paid/owed · Q3 books beginning from + fees + opening + Remind · Q4 counted twice
- [x] 5.2 Switch on popup; settings list once on

## Phase 6 — Words, docs, tests
- [ ] 6.1 One label per site (FundLedgerTerms, en / en-US)
- [x] 6.2 Update features for the new navigation and ids; business-rules rows for new behaviour (Agent F: H39–H41, E93–E96, close_period.feature; dry run 279 scenarios, none undefined; NOT run)
- [ ] 6.3 Fund Ledger and Financial Statements user guides
- [x] 6.4 Companion doc: docs/operations/fund_ledger_showcase_fund_new_screens.md (Agent G)

## Done so far (scaffolding, 30/11/2026)
- [x] Routes: `setup_home_financial_statements`, `events_fund_ledger_setting`, `financial_statement_account` (show)
- [x] Tab bar (`financial_statements/_tabs`): Close the period · Statements · Journal vouchers · Accounts + ⚙ Setup; `active` = close | statements | journals | accounts | setup on every page
- [x] `fund_ledger_settings/_subnav` = the Accounts pills (accounts | upload_rules | events | day_book) + page buttons
- [x] Stub actions + placeholder views: `FinancialStatementsController#setup_home`, `FinancialStatementAccountsController#show`, `FundLedgerSettingsController#events`

## Build split (parallel, by file ownership)
| Agent | Phases | Owns |
|---|---|---|
| A | 1 (rest) | `fund_ledger_settings/show` + `_period` + new `fund_ledger_settings/close/*`, `financial_statements/show` + `_checks`, `financial_statements/setup_home`, `FundLedgerSettingsController#show`, `FinancialStatementsController#setup_home`, `helpers/fund_ledger_close_helper.rb` |
| B | 2 | `financial_statement_mappings/*`, `fund_ledger_settings/events` + `_events`, `fund_ledger_splits/*`, `FinancialStatementMappingsController`, `FundLedgerSettingsController#events`, `helpers/fund_ledger_accounts_helper.rb` |
| C | 3 | new shared lines partial, `financial_statement_accounts/show` (+ `_form` for the Settings tab), `financial_statements/legs`, `fund_ledger_transactions/*`, `helpers/fund_ledger_lines_helper.rb` |
| D | 4 | `fund_ledger_journals/*`, `FundLedgerJournal` kinds, journal import kinds, `FundLedgerJournalsController`, the only editor of `config/locales/fund_ledger.*.yml` |
| E | 5 | `fund_ledger_setups/*`, `FundLedgerSetupsController`, `FundLedgerSetupProgress` (public API kept) |
Shared files (routes, `_tabs`, `_subnav`, `fund_ledger_helper.rb`, features) are not edited by the agents; features are updated in phase 6.

## Integration (after the agents, 30/11/2026)
- [x] All reworked pages render (200) for Meera and Ravi on funds 395 (ledger on) and 394 (ledger off); old wizard steps and the Overview redirect
- [x] Conflict fixes, set_offsets, system-account changes, ledger settings and switch on/off return to the page they came from, else ⚙ Setup
- [x] Posting-rules note (H38) back at the top of Accounts, both views (the user's request); E92 unchanged
- [x] One grouping for the ledger (trace drill path uses the Accounts page's groups)
- [x] Visual review of the main screens (Close, Accounts, Journals, Setup, account page) against the mocks; polish: step 1 one-line portfolio reminder, agreeing bank step has no What to do, no Dr/Cr on the US site
- [ ] Unused helpers in fund_ledger_helper.rb (old journal presets / kind icons) removed after a grep

### Phase 6 notes from the agents
- Features to update: setup.feature (H1 Ledger tab, H5 switch on, H6 conflicts, H38/E92), setup_wizard (4 questions, data-step keys), usability (U8 quick fill → #fl_choice_fee_paid, #fl_blockers, #fl_period → #fl_close_*), journals (default view → view: "all"), drilldown/day_book (trace columns), splits ("Adjust", redirect to events), Xero ledger/statements steps (Xero card on setup_home), financial_statement_steps (#fs_checks inside a collapse on ledger funds)
- Trace over 200 lines: running balance restarts per page (needs the earlier pages' total from the legs action)
- US-site words for the wizard and Accounts groups (hardcoded India labels)

### Still open
- 6.1 US-site words for the wizard and the Accounts group labels (hardcoded India wording)
- 6.3 Fund Ledger and Financial Statements user guides for the new screens
- Run the features (user's call); re-measure the query budget (QB2, QB3): the tab bar adds about 3 queries per page
- Trace over 200 lines: running balance restarts per page
- Unused helpers in fund_ledger_helper.rb (old presets, kind icons)
