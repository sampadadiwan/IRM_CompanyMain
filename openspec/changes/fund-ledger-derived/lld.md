# Fund Ledger (derived) — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Business rules](business-rules.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Adds to [design.md](design.md); links to its diagrams and
> worked examples rather than repeating them.

---

## Contents

- [Review Summary](#review-summary)
- [File Map](#file-map)
- [Schema Detail](#schema-detail)
- [Method Contracts](#method-contracts)
- [Controllers, Params and Responses](#controllers-params-and-responses)
- [Queries and Indexes](#queries-and-indexes)
- [Transactions, Locking and Concurrency](#transactions-locking-and-concurrency)
- [Background Jobs](#background-jobs)
- [External Integrations](#external-integrations)
- [Error Mapping and Logging](#error-mapping-and-logging)
- [Security Review](#security-review)
- [Configuration and Rollout](#configuration-and-rollout)
- [Test Plumbing](#test-plumbing)
- [Project Rules Checklist](#project-rules-checklist)
- [Sign-off](#sign-off)

---

## Review Summary

- **The calculator branch.** `FinancialStatementCalculator#call` returns today's result untouched when `FundLedger::Context.for` is nil; every ledger query sits behind that branch. See [Method Contracts](#method-contracts), E15.
- **Go-live eve shift** for entry pair figures: one extra cut-off in `pair_figures`, subtracting value(eve) from every point. Works for periodic (sum) and cumulative (latest) pairs alike. See [Queries and Indexes](#queries-and-indexes).
- **Distribution recipe columns** are confirmed by a spike (task 1.2) before coding; the recipe asserts gross = net + tax + reinvested + deductions and routes the residual to Fee payable. See [Queries and Indexes](#queries-and-indexes), design risk R3.
- **Approval is always two-person**, independent of the firm's maker–checker setting, using the existing preparer log. See [Security Review](#security-review).
- **Opening-journal uniqueness** via an `opening_key` column with a unique index (MySQL has no partial indexes). See [Schema Detail](#schema-detail).
- **Three flagged touches** on existing code: entity permission bit, `financial_statements.lock_reason`, FS calculator/lock/generate. See [Configuration and Rollout](#configuration-and-rollout).

---

## File Map

All paths under `app/packs/funds/financial_statements/` unless shown otherwise (design D2).

> **As built** (design "Changed during the build"): services live in `services/ledger/` with flat names —
> `fund_ledger_context.rb`, `fund_ledger_switch_check.rb`, `fund_ledger_switch.rb`, `fund_ledger_journal_action.rb`,
> `fund_ledger_notices.rb`, `fund_ledger_mirror.rb`, `fund_ledger_leg_deriver.rb` (all six recipes),
> `fund_ledger_legs.rb` (drill-down), `fund_ledger_tax_summary.rb`, `fund_ledger_chart_builder.rb`,
> `fund_ledger_format.rb`, `fund_ledger_demo_seeder.rb`; notifier and mailer under `mailers/`; drill-down is
> `FinancialStatementsController#legs` + `views/financial_statements/legs.html.erb`; demo data `lib/tasks/fund_ledger.rake`;
> templates `config/fund_ledger/templates/{indian_aif,vc_pe_us}.yml`; `DocumentsController::DOCUMENT_OWNER_TYPES` gains
> `FundLedgerJournal`. The rows below are the plan as reviewed.

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `models/fund_ledger_setting.rb` | New | switch, go-live, fee treatment, bank statement entry; `on_for?` |
| ① | `models/fund_ledger_system_account.rb` | New | `KINDS`, type + same-fund validation |
| ① | `models/fund_ledger_account_setting.rb` | New | settles-against, tax type |
| ① | `operations/fund_ledger_switch.rb` | New | Trailblazer op: checks → enable/disable → notify |
| ① | `services/ledger/fund_ledger_switch_check.rb` | New | gaps, conflicts, required system accounts |
| ① | `policies/fund_ledger_setting_policy.rb`, `fund_ledger_system_account_policy.rb` | New | delegate to `FundPolicy` + entity permission |
| ① | `controllers/fund_ledger_settings_controller.rb`, `fund_ledger_system_accounts_controller.rb` | New | pill, edit, switch, system accounts, create account |
| ① | `controllers/financial_statement_mapping_rules_controller.rb` | Modified | `resolve_conflict` action |
| ② | `services/ledger/fund_ledger_chart_builder.rb` | New | template / copy |
| ② | `config/fund_ledger/templates/indian_aif.yml`, `vc_pe_us.yml` | New | template data |
| ④ | `models/fund_ledger_journal.rb`, `models/fund_ledger_journal_line.rb` | New | journal + lines, balance validation |
| ④ | `operations/fund_ledger_journal_action.rb` | New | `Save`, `Submit`, `Approve`, `Reject`, `Reverse` |
| ④ | `policies/fund_ledger_journal_policy.rb` | New | approve = approver + update + not preparer |
| ④ | `notifiers/fund_ledger_journal_notifier.rb`, `mailers/fund_ledger_mailer.rb` + views | New | journal + switch notifications |
| ④ | `controllers/fund_ledger_journals_controller.rb` + views | New | index/show/new/edit + ops |
| ⑤ | `services/ledger/context.rb` (`FundLedger::Context`) | New | per-request value object |
| ⑤ | `services/ledger/leg_deriver.rb`, `services/ledger/balances.rb`, `services/ledger/mirror.rb` | New | balances, drill-down, mirror |
| ⑤ | `services/ledger/recipes/{calls,collections,distributions,trades,holdings,journals}.rb` | New | one recipe each |
| ⑥ | `services/financial_statement_calculator.rb` | Modified | ledger branch, cash check, no-rule note |
| ⑦ | `services/financial_statement_generate.rb` | Modified | span-go-live guard |
| ⑦ | `services/financial_statement_lock.rb` | Modified | `reason:` |
| ⑦ | `services/financial_statement_xlsx.rb` | Modified | Ledger + tax sheets (phase 2) |
| ⑧ | `controllers/financial_statements_controller.rb` | Modified | `legs` action (phase 2), lock reason param |
| ⑧ | `views/financial_statements/_tabs`, `_checks`, `_statement_table`, `_lock_modal` | Modified | pill, cash row, clickable lines, reason |
| ⑧ | `views/financial_statement_accounts/_form` | Modified | settles-against, tax type |
| ⑧ | `app/javascript/controllers/fund_ledger_journal_controller.js` | New | live balance line, add/remove line |
| ⑧ | `views/fund_ledger_settings/*`, `views/fund_ledger_journals/*`, `views/financial_statements/_legs.html.erb` | New | screens |
| core | `app/packs/core/entities/models/concerns/entity_enabled.rb` | Modified ⚠ | append `enable_fund_ledger` |
| core | entity permissions form partial | Modified | checkbox (support only) |
| routes | `config/routes/fund.rb` | Modified | ledger routes |
| pack | `app/packs/funds/financial_statements/package.yml` | Modified | dependencies |
| db | `db/migrate/*_create_fund_ledger_tables.rb`, `*_add_lock_reason_to_financial_statements.rb` | New | schema |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here, and nothing here is missing from it
- [ ] `package.yml` declares `funds/capital_remittances`, `funds/capital_distribution_payments`, `funds/capital_calls`, `funds/portfolios`, `funds/maker_checker`; `bin/packwerk check` clean
- [ ] No new file outside the FS pack except the core/routes/db rows above

---

## Schema Detail

**`fund_ledger_settings`** (new): one row per fund holding the switch and recipe choices.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id` | Added | bigint | — | no | — | idx, FK entities | tenant scoping; attr_readonly |
| `fund_id` | Added | bigint | — | no | — | unique idx, FK funds | one per fund; attr_readonly |
| `enabled` | Added | boolean | — | no | false | — | ledger mode |
| `go_live_date` | Added | date | — | yes | — | — | nil until chosen |
| `drawdown_fee_treatment` | Added | string | 10 | no | "capital" | — | `capital` / `manager` |
| `bank_statement_entry_type` | Added | string | 60 | yes | — | — | matches `account_entries.entry_type` limit |
| `bank_statement_entry_name` | Added | string | 125 | yes | — | — | matches `account_entries.name` limit |
| timestamps | Added | datetime | — | no | — | — | audited |

**`fund_ledger_system_accounts`** (new)

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id`, `fund_id` | Added | bigint | — | no | — | idx, FKs | scoping |
| `kind` | Added | string | 30 | no | — | unique (`fund_id`, `kind`) | inclusion in `KINDS` |
| `financial_statement_account_id` | Added | bigint | — | no | — | idx, FK | `on_delete: restrict` — FS account delete refused while it is a system account |

**`fund_ledger_account_settings`** (new)

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id`, `fund_id` | Added | bigint | — | no | — | idx, FKs | scoping |
| `financial_statement_account_id` | Added | bigint | — | no | — | unique idx, FK cascade | one per account; goes with the account |
| `settles_against_account_id` | Added | bigint | — | yes | — | idx, FK restrict | mirror target |
| `tax_type` | Added | string | 20 | yes | — | — | `interest dividend stcg ltcg business unrealised` |

**`fund_ledger_journals`** (new)

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id`, `fund_id` | Added | bigint | — | no | — | idx, FKs | scoping |
| `kind` | Added | string | 12 | no | "payment" | — | `opening payment adjustment reversal` |
| `journal_date` | Added | date | — | no | — | composite (`fund_id`, `status`, `journal_date`) | deriver reads approved by date |
| `description` | Added | string | 250 | no | — | — | drill-down label |
| `status` | Added | string | 10 | no | "draft" | in composite | lifecycle |
| `approved_by_id` | Added | bigint | — | yes | — | idx, FK users | second person |
| `approved_at` | Added | datetime | — | yes | — | — | audit |
| `rejection_reason` | Added | text | — | yes | — | — | shown to preparer |
| `reversal_of_id` | Added | bigint | — | yes | — | idx, FK self restrict | trace |
| `document_folder_id` | Added | bigint | — | yes | — | idx | `WithFolder` |
| `opening_key` | Added | string | 30 | yes | — | unique idx | `"opening-#{fund_id}"` for kind opening, else NULL (MySQL allows many NULLs) |
| timestamps | Added | datetime | — | no | — | — | audited |

**`fund_ledger_journal_lines`** (new)

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id`, `fund_id` | Added | bigint | — | no | — | idx `fund_id` | scoping; grouped sums |
| `fund_ledger_journal_id` | Added | bigint | — | no | — | idx, FK cascade | parent |
| `financial_statement_account_id` | Added | bigint | — | no | — | idx, FK restrict | account delete refused while used |
| `amount_cents` | Added | decimal | (20,2) | no | 0 | — | natural sign; matches FS cents scale |

**`financial_statements`** (existing): one nullable column.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `lock_reason` | Added | text | — | yes | — | — | D11 |

**Migration safety:** five new empty tables; `financial_statements` is small (one row per fund-period) so `ADD COLUMN` is instant. Reversible. Update `db/schema.rb` and `db/schema_test.rb`; on the dev DB follow the local-migrate procedure (restore schema files, hand-insert, `db:clean_schema`).

**Reviewer checks**
- [ ] Every FK has an index; `(fund_id, kind)`, `financial_statement_account_id` (settings) and `opening_key` are unique indexes
- [ ] String limits equal validation limits (`kind` 30, `tax_type` 20, `description` 250, entry type/name 60/125)
- [ ] `FinancialStatementAccount#refuse_destroy_in_use` extended (or FK restrict surfaced) so deleting an account used by a system account/line/rule shows a message, not a DB error
- [ ] Migration reversible; both schema files updated

---

## Method Contracts

**`FundLedger::Context`** (Value)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.for(fund, start_date:, end_date:)` | Fund, Date, Date | Context or nil (permission off, disabled, no go-live, `end_date < go_live`) | `FundLedger::SpansGoLive` when `start_date < go_live ≤ end_date` | 2 queries (setting, system accounts + account settings), memoised per fund per request | Yes |
| `#base_date` | — | Date (go-live − 1) | — | — | Yes |
| `#system_account_id(kind)` | Symbol | Integer or nil | — | — | Yes |
| `#settles_against(account_id)` | Integer | Integer or nil | — | — | Yes |

**`FundLedger::LegDeriver`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.balances(context, cut_offs:)` | Context, Array<Date> (eve + 3) | `FundLedger::Balances` | `FundLedger::RecipeError` (wraps, names recipe) | reads only | Yes |
| `.legs_for(context, account_id:, from:, to:, page:)` | …, Integer page | `{legs: [{date:, label:, path:, amount_cents:}], total_cents:, pages:}` | same | reads only | Yes |

**`FundLedger::Mirror`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.apply(figures, accounts:, context:)` | `{account_id => {key => cents}}`, accounts hash | new figures hash with mirror amounts added; `unruled: [{account_id, cents}]` | — | none (pure) | Yes |

**`FinancialStatementCalculator`** (Service, modified)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#call` | unchanged | `Result`; ledger funds: figures include balances; `checks` gains `cash`; balance check note lists `unruled` | `FundLedger::SpansGoLive` (only via Generate, caught there) | reads only | Yes |

**`FinancialStatementLock`** (Service, modified)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call(statement, user:, reason: nil)` | `reason` String | statement | `Refused` ("Give a reason (10–500 characters) for locking with a cash difference") | writes `lock_reason`, `frozen_data["lock_reason"]` | Yes (re-lock overwrites) |

**`FundLedgerSwitch`** (Operation)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call(fund:, user:, on:)` | Fund, User, Boolean | Trailblazer result; `ctx[:gaps]`, `ctx[:conflicts]`, `ctx[:errors]` on failure | — | setting update (audited), notifier after commit | Yes: same state → success, no notification |

**`FundLedgerSwitchCheck`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#required_roles` | — | Array<Symbol> | — | ≤ 3 `exists?` | Yes |
| `#gaps` / `#unruled_accounts` / `#conflicts` / `#blockers` | — | Arrays of hashes with label + fix actions | — | reads | Yes |

**`FundLedgerJournalAction`** (Operations)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `Save.call(params:, fund:, user:, journal: nil)` | permitted params | result with journal / errors | — | journal + lines + preparer row | n/a |
| `Submit.call(journal:, user:)` | — | result | — | status; notifier | Yes (already submitted) |
| `Approve.call(journal:, user:)` | — | result | — | status, approved_by/at; notifier | Yes (already approved) |
| `Reject.call(journal:, user:, reason:)` | reason 5–500 | result | — | status draft, reason; notifier | No (each reject notifies once) |
| `Reverse.call(journal:, user:, date:)` | Date | result with new journal | — | new draft + lines + preparer | No (each call creates one) — button disabled after click |

**`FundLedgerChartBuilder`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.apply_template(fund:, key:, user:)` | key ∈ `TEMPLATES.keys` | `{created:, skipped:, system_accounts_set:}` | `ArgumentError` unknown key (→ 404) | accounts, settings, system accounts in one transaction | Yes (skips existing) |
| `.copy_from(source:, target:, user:)` | Funds of same entity | same shape | `Pundit::NotAuthorizedError` | same | Yes |

**Reviewer checks**
- [ ] `SpansGoLive` is rescued in `FinancialStatementGenerate` and shown as the X8 message; nowhere else can reach it
- [ ] `Reverse` button disables on submit (`data-turbo-submits-with`) — the only non-idempotent op a double click could repeat
- [ ] `Mirror.apply` is pure (no queries) — verified by Prosopite and by reading

---

## Controllers, Params and Responses

| Controller#action | Policy | Loaded through | Permitted params | Success | Failure |
|---|---|---|---|---|---|
| `FundLedgerSettingsController#show` | `show?` | `policy_scope(Fund).find(params[:fund_id])` → setting `find_or_initialize_by` | — | frame | 403 |
| `#edit` / `#update` | `update?` | same | `go_live_date`, `drawdown_fee_treatment`, `bank_statement_entry_type`, `bank_statement_entry_name` | stream row | 422 modal with errors |
| `#switch_on` / `#switch_off` | `switch?` | same | — | redirect + flash | redirect + gaps/conflicts panel |
| `FundLedgerSystemAccountsController#edit/#update` | `FundLedgerSystemAccountPolicy#update?` | system account by `params[:kind]` ∈ `KINDS` | `financial_statement_account_id` | stream | 422 |
| `#create_account` | `update?` | same | `name` | stream | 422 |
| `FinancialStatementMappingRulesController#resolve_conflict` | `update?` (existing) | existing | `resolution` ∈ `exclude bank_statement`, `entry_name` | stream | 422 |
| `FinancialStatementAccountsController#update` (modified) | existing | existing | + `ledger_setting_attributes: [settles_against_account_id, tax_type]` | existing | existing |
| `FundLedgerJournalsController#index/#show` | `index?/show?` | `policy_scope(FundLedgerJournal).where(fund:)` | filters: `status`, `kind` (allowlisted) | HTML | 403 |
| `#new/#create/#edit/#update` | `create?/update?` | same | `journal_date`, `kind`, `description`, `lines_attributes: [:id, :financial_statement_account_id, :amount_cents, :_destroy]` | redirect / stream | 422 |
| `#submit/#approve/#reject/#reverse` | matching `?` | same | `reason` (reject), `date` (reverse) | stream header card | flash error |
| `FinancialStatementsController#legs` | `FinancialStatementPolicy#show?` + ledger available | existing scope | `account_id`, `column` ∈ `period ytd balance`, `page` | frame | 403 / 404 |
| `FinancialStatementsController#lock` (modified) | existing | existing | + `reason` | existing | flash with `Refused` message |
| Entity permissions (modified) | existing support-only policy | existing | `enable_fund_ledger` | existing | existing |

**Reviewer checks**
- [ ] No `status`, `approved_by_id`, `entity_id`, `fund_id`, `opening_key` in any permit list (X20)
- [ ] `financial_statement_account_id` in system accounts/lines/settings validated against `fund.financial_statement_accounts` in the model, not only by the select's options (X5)
- [ ] `column` and `resolution` params checked against allowlists before use

---

## Queries and Indexes

**Entry pair figures with the eve cut-off** — existing grouped query in `FinancialStatementCalculator#pair_figures`, one more cut-off:

```
periodic:   SUM(CASE WHEN reporting_date <= :c THEN amount_cents END)  for c in [eve, start-1, fy-1, end]
cumulative: latest row ≤ c per (entry_type, name)                        for the same four c
ledger value(c) = raw(c) − raw(eve)
```

**Recipes** (each one query; `deleted_at IS NULL`; `fund_id = ?`; `date BETWEEN go_live AND end`):

| Recipe | Query shape | Index |
|---|---|---|
| Calls | `capital_remittances JOIN capital_calls` → `SUM(CASE WHEN due_date <= c THEN call_amount_cents END)`, same for `capital_fee_cents` | `capital_remittances.capital_call_id`; calls by `fund_id` |
| Collections | `capital_remittance_payments` → conditional sums of `amount_cents` by `payment_date` | `fund_id`, `payment_date` |
| Distributions | `capital_distribution_payments` → conditional sums of gross, net, tax, reinvested | `fund_id` |
| Trades | `portfolio_investments` → conditional sums split by `quantity > 0` / `< 0` | `fund_id` |
| Journals | `fund_ledger_journal_lines JOIN fund_ledger_journals` (`status = approved`, `journal_date BETWEEN eve AND end`) `GROUP BY financial_statement_account_id` | new composite |
| Holdings | `AggregatePortfolioInvestment.where(fund_id:)` then `fmv_on_date(c)` and remaining cost per cut-off | existing |

**Drill-down**: same shapes, `GROUP BY` one level finer (`capital_call_id`; `payment_date`; `capital_distribution_id, payment_date`; row id; journal line id; `entry_type, name, reporting_date`), `ORDER BY date`, `LIMIT 200 OFFSET page*200` (bounded result, fund-scoped).

**Distribution identity (spike, task 1.2 — done 2026-11-11 on the prod copy, port 33066, payments since 2024):**

| Identity | Rows holding (of 13,916) |
|---|---|
| `net = gross − tax_with_fees − reinvestment_with_fees − expense_with_fees` | 12,981 (93%) |
| `gross = net + tax_with_fees + reinvestment_with_fees` | 12,793 |
| `gross = net + tax_with_fees` | 9,565 |

- Sample row: gross 7,01,030.96 · net 6,85,243.68 · tax 15,787.28 · reinvested 0 · expense 0 (all in cents ÷ 100).
- The ~935 rows that don't hold sit in 7 funds (e.g. fund 370: 520 rows); their residual is other fees deducted from the payment, and is **negative** in one fund (an amount added on top).
- **Recipe decision:** Distributions −gross · Bank −net · TDS payable +`tax_with_fees_cents` · Contributions +`reinvestment_with_fees_cents` · Fee payable +residual (gross − net − tax − reinvested, which includes `expense_with_fees_cents`), labelled "deducted from distribution" in drill-down. The recipe balances for every row by construction.
- **Calls:** `call_amount_cents = computed_amount_cents + capital_fee_cents + investment_amount_cents` holds for 38,794 of 38,832 remittances; the call recipe uses `call_amount_cents` and, with fee treatment "manager", moves `capital_fee_cents` to Fee payable.

**Reviewer checks**
- [ ] No recipe loads rows of `capital_remittances`, `capital_remittance_payments` or `capital_distribution_payments` (CLAUDE.md large tables) — only aggregates
- [ ] Any new `DISTINCT` query has `unscope(:order)` and is run once on dev MySQL (SQLite hides the error)
- [ ] Spike result recorded above and E38/E39 figures match it

---

## Transactions, Locking and Concurrency

| Operation | Boundary | Lock | Concurrency rule |
|---|---|---|---|
| Switch on/off | one transaction | `setting.with_lock` | two clicks → second sees new state, no-op |
| Journal Approve / Reject / Submit | one transaction | `journal.with_lock` | status re-checked under lock |
| Journal Save | one transaction (header + lines + preparer) | `journal.with_lock` when editing | edit of a submitted journal sets draft in the same save |
| Conflict resolution | one transaction (rule + setting) | `rule.with_lock` | — |
| Chart builder | one transaction | none (find-or-create on unique name) | race on the same name → unique index → retry once |
| Lock statement | existing `statement.with_lock` | existing | reason checked under the lock |
| Approve vs lock race | Approve checks locked sets under the journal lock; Lock reads approved journals via the run | — | a journal approved after a statement's run but before lock shows as drift on the locked set (acceptable, existing banner) |

**Reviewer checks**
- [ ] Notifications sent `after_commit`, never inside the transaction
- [ ] Every status change is under a row lock

---

## Background Jobs

N/A — no new job. Legs are computed inside the existing statements-run job (`GenerateFinancialStatementLines` via the allocation engine); drill-down runs in the request, bounded by paging.

**Reviewer checks**
- [ ] Statements-run timing on the largest dev-copy fund with ledger on is within 2× of ledger off (measured at the phase 1 gate)

---

## External Integrations

N/A — no external system. Tally/Xero push is out of scope.

**Reviewer checks**
- [ ] No HTTP client added

---

## Error Mapping and Logging

| Error | Where raised | User sees | Logged |
|---|---|---|---|
| `FundLedger::SpansGoLive` | Context | X8 message on Generate | info |
| `FundLedger::RecipeError` | LegDeriver | run fails: "Fund ledger (Distributions): <message>" on the FS page (existing run error display) | error with fund id |
| `FinancialStatementLock::Refused` | Lock | flash with reason message | info |
| Switch blockers | `FundLedgerSwitch` | gaps / conflicts panel | none |
| Validation errors | models | inline form errors | none |
| `Pundit::NotAuthorizedError` | controllers | existing 403 handling | existing |

**Reviewer checks**
- [ ] No amounts, names or PII added to logs beyond ids

---

## Security Review

| Action / surface | Policy method | Scope used to load | Permitted params | Scenario |
|---|---|---|---|---|
| Ledger pill show | `FundLedgerSettingPolicy#show?` = `FundPolicy#show?` && `entity.permissions.enable_fund_ledger?` | `policy_scope(Fund)` | — | X21 |
| Setting update / switch | `#update?` / `#switch?` = `FundPolicy#update?` && permission | same | see Controllers | X19 |
| System account update / create account | `FundLedgerSystemAccountPolicy#update?` → setting policy | same | account id, name | X5, X19 |
| Journal index/show | `FundLedgerJournalPolicy#show?` → `FundPolicy#show?` && permission | `policy_scope(FundLedgerJournal)` (entity_id) | — | X22 |
| Journal create/update/submit | `#update?` → `FundPolicy#update?`; update only when draft/submitted | same | lines etc. | X20 |
| Journal approve/reject | `#approve?` = `update?` && `has_cached_role?(:approver)` && `!record.prepared_by?(user)` && status submitted | same | reason | X10, E25, E27 |
| Journal reverse | `#reverse?` = `approve?` rules on an approved journal | same | date | H14 |
| Drill-down | `FinancialStatementPolicy#show?` && permission | existing | allowlisted column | X21 |
| Chart template / copy | setting `update?` on target; `FundPolicy#update?` on source + same entity | `policy_scope(Fund)` | key / source id | X15, X16 |
| Attachments | existing documents policies via `WithFolder` | existing | existing | X14 |

**Items 13–24 helpers:** 13 N/A (no stored paths) · 14 N/A · 15 route helpers only for `path` in drill-down · 16 policies above enforced at each action · 17 preparer = real user via existing `WithApprovalMakers` (support counts as preparer, E27) · 18 `#approve?` · 19 `status`/`approved_by_id` unpermitted · 20 N/A (no catalogue kind; audited) · 21 N/A · 22 notifier links to signed-in pages, no attachments · 23 Stimulus uses `textContent` · 24 N/A (off by default).

**Reviewer checks**
- [ ] `features/security/fund_ledger_security.feature` covers X5, X16, X19–X22 with direct requests
- [ ] Brakeman and bundler-audit clean

---

## Configuration and Rollout

- **Entity permission** ⚠: append `enable_fund_ledger` as the **last** symbol in `flag :permissions` (`entity_enabled.rb`); the support-only permissions form shows it.
- **Templates:** `config/fund_ledger/templates/*.yml`, loaded once and frozen; keys `indian_aif`, `vc_pe_us`.
- **Phases:** 1 setup, switch-on, journals · 2 legs, calculator, cash check, lock reason · 3 drill-down, tax summary, Excel sheets · 4 chart builder · 5 security, coverage, post-deploy. The entity permission stays off in production until phase 2 is green.
- **Flagged touches for product-owner approval:** entity permission bit; `financial_statements.lock_reason`; FS calculator/generate/lock/xlsx behaviour for ledger funds only.

**Reviewer checks**
- [ ] Existing permission bits unchanged (`Entity.where_permissions` queries for existing flags return the same counts on the dev copy before/after)
- [ ] With the permission off, no ledger route renders

---

## Test Plumbing

- Factories: `fund_ledger_setting`, `fund_ledger_system_account`, `fund_ledger_account_setting`, `fund_ledger_journal` (+ `:approved`, `:opening` traits), `fund_ledger_journal_line`.
- A Background step "Given Alpha AIF I is set up for the ledger" builds the shared setup in [business-rules.md](business-rules.md#shared-setup).
- Steps file: `features/step_definitions/fund_ledger_steps.rb`; reuse FS steps for generating/locking statements (grep existing step texts first — dry-run misses ambiguity).
- E15 compares "Financial Statement" entries for Beta Fund generated twice: once normally, once with `FundLedger::Context` stubbed to raise if called (proves no ledger query).
- Redis on 6379; runs via `pcuc -n 4` with a fresh `TEST_ENV_NUMBER`.

**Reviewer checks**
- [ ] Every H/E/X ID has one scenario with its `# ID — …` comment
- [ ] No RSpec files added

---

## Project Rules Checklist

| Rule (CLAUDE.md / memory) | Applies? | How |
|---|---|---|
| Never `blank?`/`present?` on relations | Applies | `exists?` in switch checks; cop `IRM/RelationBlankPresent` |
| Dedup in SQL | Applies | grouped queries only |
| Batch bulk row ops | N/A | no bulk writes |
| Select only needed columns on `account_entries` | Applies | existing grouped `pair_figures`, no row loads |
| No speculative eager loads | Applies | none of the big associations |
| Doc-generation contexts | N/A | no Sablon change |
| Date formatting (screens `l(date)`, emails `Mon dd, yyyy`) | Applies | views use `l`; mailer views inherit `EmailDateLocalization`; journal date via `f.date_field` |
| JS dates via `locale_date_format.js` | Applies | journal form date uses `locale-date` controller |
| Tenant scoping (`entity_id` attr_readonly, same-firm parent ids) | Applies | all new models |
| MCP ontology | N/A | no MCP tool added |
| SQLite hides MySQL DISTINCT/ORDER errors | Applies | run new grouped queries on dev MySQL |
| Ask before changing existing models | Applies | three flagged touches listed above |
| Inline comments with H/E/X IDs | Applies | every recipe and guard |
| Cucumber only | Applies | no specs |

---

## Sign-off

| Reviewer | Date | Decision |
|---|---|---|
| | | approved / changes requested |
