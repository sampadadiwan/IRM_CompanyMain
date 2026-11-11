# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist
> (breadcrumbs, lazy tabs, Turbo streams, stats cards, filters, Actions dropdown, tooltips/help,
> full width); (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in
> this change's code; (c) run the phase's Cucumber features green. Do not start the next phase
> until all three pass — fix the phase you're on rather than coming back later.
>
> **Test runs:** check `pgrep -f pcuc` first (other sessions collide on worker DBs), Redis up on
> 6379, run in the background with `pcuc -n 4 <feature>` (fresh `TEST_ENV_NUMBER` per run), wait on
> the PID. No code edits while a run is in progress.
>
> **Traceability:** every scenario has `# <ID> — <Happy path|Edge case|Error case>: …` above it;
> feature headers link to [business-rules.md](business-rules.md); code comments name the IDs of the
> paths they implement.
>
> **Rollout:** the entity permission stays **off in production** until phase 2 is green — phase 1
> alone can switch a fund on without derived figures.

## 1. Setup, switch-on and manual journals

- [x] 1.1 Migrations for `fund_ledger_settings`, `fund_ledger_system_accounts`, `fund_ledger_account_settings`, `fund_ledger_journals`, `fund_ledger_journal_lines` and `financial_statements.lock_reason` exactly as [LLD › Schema Detail](lld.md#schema-detail); update `db/schema.rb` and `db/schema_test.rb` (dev DB: restore schema files, hand-insert, `db:clean_schema`). Verify: `bin/rails db:schema:load RAILS_ENV=test` succeeds and the five tables exist.
- [x] 1.2 Spike (read-only, dev copy on port 33066): confirm which distribution-payment columns satisfy gross = net + tax + reinvested + deductions, and that `capital_remittances.call_amount_cents` includes `capital_fee_cents`; record the result in [LLD › Queries and Indexes](lld.md#queries-and-indexes). Verify: the LLD section names the columns with three sample payments.
- [x] 1.3 ⚠ Append `enable_fund_ledger` as the last symbol of `flag :permissions` in `entity_enabled.rb` and add the checkbox to the support-only permissions form ([LLD › Configuration](lld.md#configuration-and-rollout)). Verify: existing permission counts on the dev copy are unchanged in a read-only console.
- [x] 1.4 Models `FundLedgerSetting`, `FundLedgerSystemAccount`, `FundLedgerAccountSetting` with validations, `attr_readonly`, same-fund checks, `audited`, and `FinancialStatementAccount` delete refusal when used by a system account/line/setting ([LLD › Method Contracts](lld.md#method-contracts)). Comment IDs E3, E4, X1, X5, X6. Verify: `bin/rails runner` builds each model invalid/valid as the rows say (test DB).
- [x] 1.5 `FundLedger::Context` (nil cases, `SpansGoLive`, memoisation) and `FundLedgerSwitchCheck` (`required_roles`, gaps, unruled accounts, conflicts, blockers incl. locked sets and opening journal). Comment IDs E5–E12, X2–X4. Verify: covered by 1.12.
- [x] 1.6 `FundLedgerSwitch` operation (checks → enable/disable under `with_lock` → notifier after commit; no-op on same state). Comment IDs H5, E13, E14. Verify: covered by 1.12.
- [x] 1.7 Policies `FundLedgerSettingPolicy`, `FundLedgerSystemAccountPolicy`, `FundLedgerJournalPolicy` delegating to `FundPolicy` + entity permission; `approve?` = approver + update + not preparer + submitted ([LLD › Security Review](lld.md#security-review)). Verify: `bundle exec rubocop` on the policies clean; behaviour covered by 1.12/1.13.
- [x] 1.8 `FundLedgerJournal` (+ `WithApprovalMakers`, `WithFolder`, `opening_key`, balance validation, opening rules) and `FundLedgerJournalLine` (+ `ApprovalFigureWatch`); `FundLedgerJournalAction::{Save, Submit, Approve, Reject, Reverse}` with locked-period guard; `FundLedgerJournalNotifier` + mailer views using `l(date)`. Comment IDs H10–H15, E22–E29, X10–X14. Verify: covered by 1.12.
- [x] 1.9 Controllers, routes and views: Ledger pill (`FundLedgerSettingsController`, system accounts modals, switch on/off popup with action-summary cards), mapping-rule `resolve_conflict`, account form "Settles against", journals index/show/form with the `fund-ledger-journal` Stimulus controller (live balance line, `textContent`). Copy the screens named in [design › Screen standards](design.md#what-users-see). Verify: pages render for Meera on the dev server.
- [x] 1.10 User guide: `docs/user_guides/fund_ledger.md` — setup, system accounts, settles against, opening balance, manual journals, switch on/off — with the "Where to find it" box and FAQs per the user-guide standard (why/how/what-happens, `**Q?**` + answer); run `UserGuideLint`. Verify: lint clean.
- [x] 1.11 Move business-rules rows E2, E14, E20, E21 (they need statement figures) to the phase 2 feature — already marked `legs` in [business-rules.md](business-rules.md). Verify: Feature column check.
- [x] 1.12 Write `features/funds/fund_ledger/setup.feature` (H1–H6, E1, E3–E13, X1–X7, X9) and `features/funds/fund_ledger/journals.feature` (H10–H15, E22–E29, X10–X14).
- [x] 1.13 Write `features/security/fund_ledger_security.feature` with X5, X19, X20, X21 (ledger pages and journals), X22 — direct requests bypassing the UI, other firm's user refused, owner allowed.
- [x] 1.14 UI review: screenshots of the Ledger pill, journals index/show/form, system account modal and account form beside `funds/_owner_fund_details`, `capital_calls/_index`, `capital_calls/show`, FormCard; apply the UI self-review checklist; fix differences.
- [x] 1.15 N+1 check: truncate `log/prosopite.log`, run `PROSOPITE=1 pcuc -n 4 features/funds/fund_ledger/setup.feature features/funds/fund_ledger/journals.feature features/security/fund_ledger_security.feature`, fix every N+1 whose stack is in this change's code (never commit the log).
- [x] 1.16 Run `pcuc -n 4 features/funds/fund_ledger/setup.feature features/funds/fund_ledger/journals.feature features/security/fund_ledger_security.feature` (background, wait on PID) and confirm green before starting phase 2.

## 2. Legs, figures, cash check and lock reason

- [x] 2.1 `FundLedger::Balances` and `FundLedger::Mirror` (asset target += capital effect, liability target −= capital effect; returns `unruled`). Comment IDs H8, H9, E17, E18, X17. Verify: covered by 2.9.
- [x] 2.2 Recipes `Calls`, `Collections`, `Distributions` (with the residual-to-Fee-payable rule from 1.2), `Trades` (gain = proceeds − cost), `Holdings` (`fmv_on_date` − remaining cost per cut-off), `Journals` (approved only) — grouped conditional sums only ([LLD › Queries and Indexes](lld.md#queries-and-indexes)). Comment IDs H16, E35–E39, E45–E47. Verify: run each query once on dev MySQL for the largest fund (read-only) without error.
- [x] 2.3 `FundLedger::LegDeriver.balances` composing the recipes at the four cut-offs; wrap failures in `RecipeError` naming the recipe. Verify: covered by 2.9.
- [x] 2.4 ⚠ `FinancialStatementCalculator`: ledger branch returning today's result untouched when `Context.for` is nil; eve cut-off and shift in `pair_figures`; Mirror; merge balances into the five figures; balance-check note for unruled accounts; `cash` check via `latest_value`. Comment IDs H7, E15, E16, E19, E48, X17, X18. Verify: existing `features/funds/financial_statements/*.feature` still green (part of 2.12).
- [x] 2.5 ⚠ `FinancialStatementGenerate`: rescue `SpansGoLive` with the X8 message. Comment ID X8.
- [x] 2.6 ⚠ `FinancialStatementLock.call(statement, user:, reason:)` + `lock_reason` storage + lock popup reason field (required only when the cash check warns). Comment IDs H17, X18.
- [x] 2.7 Checks partial: Cash check row with direction text and Drill down placeholder (link wired in phase 3); statement shows the lock reason. Verify: Q1 FY27 for Alpha renders the row on the dev server.
- [x] 2.8 Update `docs/user_guides/fund_ledger.md` and the Financial Statements guide with how figures are worked out, the cash check and the lock reason; `UserGuideLint` clean.
- [x] 2.9 Write `features/funds/fund_ledger/legs.feature` (H7–H9, H16, H17, E2, E14–E21, E35–E39, E45–E48, X8, X17, X18); E15 stubs `FundLedger::Context` to raise if called for Beta Fund.
- [x] 2.10 UI review: checks panel and lock popup beside `financial_statements/_checks` and the existing lock modal; fix differences.
- [x] 2.11 N+1 check: `PROSOPITE=1 pcuc -n 4 features/funds/fund_ledger/legs.feature`; fix every N+1 in this change's code. Measure Generate time for the largest dev-copy fund with ledger on vs off (≤ 2×) and note it in the LLD.
- [x] 2.12 Run `pcuc -n 4 features/funds/fund_ledger/legs.feature features/funds/financial_statements` (background, wait on PID) and confirm green before starting phase 3.

## 3. Drill-down, tax summary and Excel sheets

- [x] 3.1 `FundLedger::LegDeriver.legs_for` (finer grouping, labels, route-helper paths, 200 per page). Comment IDs H18, E40, E41. Verify: covered by 3.6.
- [x] 3.2 `FinancialStatementsController#legs` + `_legs` frame + clickable statement lines and the Cash check "Drill down" link (ledger funds only); policy `show?` + permission. Comment ID X21.
- [x] 3.3 Tax type on the account form (income/gain only) and the Income by tax type panel computed from figures. Comment IDs H19, E42, E43.
- [x] 3.4 `FinancialStatementXlsx`: "Ledger" and "Income by tax type" sheets for ledger funds. Comment ID E44.
- [x] 3.5 Update the user guide (drill-down, tax types); `UserGuideLint` clean.
- [x] 3.6 Write `features/funds/fund_ledger/drilldown.feature` (H18, H19, E40–E44) and add the drill-down request to X21 in `features/security/fund_ledger_security.feature`.
- [x] 3.7 UI review: drill-down modal beside the `financial_statement_mappings` preview table; tax panel beside the checks panel.
- [x] 3.8 N+1 check: `PROSOPITE=1 pcuc -n 4 features/funds/fund_ledger/drilldown.feature`; fix every N+1 in this change's code.
- [x] 3.9 Run `pcuc -n 4 features/funds/fund_ledger/drilldown.feature features/security/fund_ledger_security.feature` (background, wait on PID) and confirm green before starting phase 4.

## 4. Chart builder

- [x] 4.1 Templates `config/fund_ledger/templates/indian_aif.yml` and `vc_pe_us.yml` with the accounts in the exploration note §7.6 (name, type, system account, settles-against key, tax type). Verify: YAML loads and every system account key is in `FundLedgerSystemAccount::KINDS`.
- [x] 4.2 `FundLedgerChartBuilder.apply_template` / `.copy_from` (one transaction, skip existing normalised names, never overwrite system accounts, place via `FinancialStatementSetup#place_account`). Comment IDs H20, H21, E30–E34, X15, X16.
- [x] 4.3 "Start from template" / "Copy from fund" on the Ledger pill and "Create account" on gap rows. Comment ID H22.
- [x] 4.4 Update the user guide (templates, copy); `UserGuideLint` clean.
- [x] 4.4a (added during apply, user request) Rake task `fund_ledger:seed_demo FUND_ID=… [EXECUTE=1]` that fills one fund with realistic ledger data so every accounting screen has something to show (chart, system accounts, rules, go-live, opening balance, a quarter of calls / payments / distribution / trades / entries / journals in every status, a generated statement set). Dry run by default; refused in production. Verify: a Cucumber scenario runs it on a fresh fund and the Ledger tab, journals list and statements have data.
- [x] 4.5 Write `features/funds/fund_ledger/chart.feature` (H20–H22, E30–E34, X15) and add X16 to `features/security/fund_ledger_security.feature`.
- [x] 4.6 UI review: template/copy modals beside FormCard modals; fix differences.
- [x] 4.7 N+1 check: `PROSOPITE=1 pcuc -n 4 features/funds/fund_ledger/chart.feature`; fix every N+1 in this change's code.
- [x] 4.8 Run `pcuc -n 4 features/funds/fund_ledger/chart.feature features/security/fund_ledger_security.feature` (background, wait on PID) and confirm green before starting phase 5.

## 5. Security, coverage, post-deploy and QA

- [x] 5.1 Security checklist: for each of the 24 items in [design › Security](design.md#security) confirm it is implemented as written and its test is green (or its N/A reason holds); run Brakeman and bundler-audit and tick only when both are clean for the change.
- [x] 5.2 Coverage: list every H/E/X ID in [business-rules.md](business-rules.md) and every `# ID —` comment under `features/`; confirm the sets are equal (92 IDs). Any edge case found during apply gets a new row in business-rules.md and a scenario.
- [x] 5.3 Post-deploy steps: write `post_deploy_steps/fund-ledger-derived.md` from [design › Post-deploy steps](design.md#post-deploy-steps); run `bin/rails post_deploy:lint` and `pcuc -n 4 features/core/post_deploy_steps.feature` green.
- [x] 5.4 Full regression of touched areas: `pcuc -n 4 features/funds/fund_ledger features/funds/financial_statements features/security/fund_ledger_security.feature` (background, wait on PID) green.
- [x] 5.5 Add a "Changed during the build" table to design.md for any decision the build changed.
- [ ] 5.6 (QA, not the apply agent) Run [qa-checklist.md](qa-checklist.md) on a staging_in build and record the sign-off.
