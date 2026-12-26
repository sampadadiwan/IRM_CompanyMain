# Debt Fund Management — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Specs](specs/) · [Business rules](business-rules.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Every section states decisions and ends with checks to tick.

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
- [Pattern Conformance](#pattern-conformance)
- [Security Detail](#security-detail)
- [Project Rules Checklist](#project-rules-checklist)
- [Sign-off](#sign-off)

---

## Review Summary

- **One loan per holding, dues in a new table** — see [Schema Detail](#schema-detail). Everything else follows from this ([design D1, D4](design.md#design-decisions)).
- **Position columns have one writer**, `LoanPositionRefresher` — see [Method Contracts](#method-contracts).
- **Receipts and draws go through existing holding operations**, so counters and callbacks run — see [Transactions](#transactions-locking-and-concurrency).
- **Rounding:** each due is rounded to the cent or paisa, and the last one takes the remainder.
- **Existing-model changes** are limited to the rows in [design › Changes to existing models](design.md#data-model-and-schema-changes).
- **Not verified yet:** how a realised-gain correction reads in the ledger's cash check. Task 5.1 proves it before the rest of phase 5.

---

## File Map

All paths are under `app/packs/funds/debt/` unless shown in full.

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| Pack | `package.yml` | New | Depends on `core`, `funds` |
| ① | `models/loan_terms_draft.rb`, `loan_terms_round.rb` | New | Draft, rounds, readiness |
| ① | `services/loan_terms_drafter.rb`, `loan_terms_reviser.rb`, `loan_known_figure_matcher.rb` | New | AI calls; code check of figures |
| ① | `jobs/loan_terms_draft_job.rb` | New | Runs one round |
| ② | `models/loan.rb`, `loan_terms_version.rb`, `benchmark_rate.rb` | New | Loan, terms, rates |
| ② | `services/loan_terms_validator.rb`, `loan_terms_describer.rb`, `loan_schedule_builder.rb`, `loan_schedule_import.rb`, `loan_dues_rebuilder.rb`, `loan_draw_recorder.rb` | New | Validate, read back, calculate, upload, rebuild, draw |
| ③ | `models/loan_due.rb`, `loan_receipt.rb`, `loan_receipt_match.rb` | New | Payments |
| ③ | `services/loan_receipt_matcher.rb`, `loan_receipt_poster.rb`, `loan_charge_recorder.rb` | New | Split; save or reverse; charges |
| ④ | `services/loan_accrual.rb`, `loan_position_refresher.rb` | New | Earned interest; position |
| ④ | `jobs/loan_daily_job.rb`, `models/loan_daily_run.rb` | New | Daily run |
| ④ | `notifiers/loan_notifier.rb`, `mailers/loan_mailer.rb` | New | Alerts |
| ⑤ | `models/loan_covenant.rb`, `loan_covenant_test.rb`, `loan_credit_decision.rb` | New | Credit records |
| ⑤ | `services/loan_credit_suggester.rb`, `loan_credit_decider.rb` | New | Suggest, apply |
| ⑤ | `config/debt_ratios.yml` (app root) | New | The standard ratio definitions |
| ⑤ | `services/debt_ratio_definitions.rb`, `debt_ratio_figures.rb`, `debt_ratio_calcs.rb` | New | Load and check definitions; add up named figures; run each definition |
| ⑥ | `controllers/loan_workspaces_controller.rb`, `loans_…`, `loan_dues_…`, `loan_draws_…`, `loan_receipts_…`, `loan_charges_…`, `loan_terms_versions_…`, `loan_terms_drafts_…`, `loan_covenants_…`, `loan_covenant_tests_…`, `loan_credit_decisions_…`, `benchmark_rates_…` | New | Thin controllers |
| ⑥ | `services/loan_attention_list.rb`, `loan_overview_figures.rb` | New | Overview data |
| ⑥ | `policies/loan_policy.rb` and one per model above | New | Access |
| ⑥ | `views/…`, `helpers/loans_helper.rb` | New | Screens |
| ⑦ | `models/loan_period_close.rb`, `loan_period_figure.rb`; `services/loan_close_builder.rb`, `loan_close_approver.rb`, `loan_journal_builder.rb`, `loan_interest_distribution.rb`; `controllers/loan_period_closes_controller.rb` | New | Close |
| ⑦ | `models/fund_facility.rb`, `fund_borrowing.rb`; `controllers/fund_facilities_controller.rb` | New | Fund borrowing (phase 6) |
| ⑧ | `app/packs/core/entities/models/concerns/entity_enabled.rb` | Modified | Two flags appended last |
| ⑧ | `app/packs/funds/funds/models/concerns/fund_enabled.rb`, `services/fund_feature_guard.rb`, `views/funds/_features.html.erb` | Modified | One flag appended last |
| ⑧ | `app/packs/funds/funds/views/funds/_owner_fund_details.html.erb` | Modified | Portfolio becomes a dropdown: Investments, Loans |
| ⑧ | `app/packs/core/base/views/layouts/_dropdown_tab.html.erb` | Modified | Optional count badge; unchanged when none is passed |
| ⑧ | `app/packs/funds/portfolios/views/aggregate_portfolio_investments/show.html.erb` | Modified | Open loan button |
| ⑧ | `app/packs/funds/funds/models/concerns/fund_ratio_calcs.rb`, `jobs/fund_ratios_job.rb`, `models/fund_ratio.rb` | Modified | Loan interest; loan ratios |
| ⑧ | `app/packs/funds/funds/models/fund_ratio_working.rb`, `services/ratio_review/stored_working.rb` | Modified | A new kind of working, `definition`; no column change |
| ⑧ | `app/packs/funds/funds/views/fund_ratios/show.html.erb` | Modified | How it's worked out, for loan ratios only |
| ⑧ | `app/packs/funds/funds/policies/fund_ratio_policy.rb` | Modified | Scope and `show?` hide loan ratios from investors |
| ⑧ | `app/packs/core/quick_capture/services/quick_capture_owner.rb`, `app/packs/core/documents/controllers/documents_controller.rb` | Modified | `Loan` allowed as an owner |
| ⑧ | `app/packs/funds/compliance/services/compliance_data_catalog.rb` | Modified | Two sources |
| – | `config/routes/debt.rb`, `config/initializers/sidekiq.rb`, `config/initializers/filter_parameter_logging.rb`, `config/initializers/rack_attack.rb` | New / Modified | Routes, cron, log filter, limits |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here
- [ ] New flags are appended last, so no existing bit moves
- [ ] Packwerk passes

---

## Schema Detail

- Every table has `id`, `created_at`, `updated_at`, and `entity_id` (bigint, not null, indexed) for tenant scoping.
- Money is `decimal(20,2)` in cents, not null, default 0, as in the other fund tables. "Money" below means this.
- Loan amounts are in the loan's own currency. Never add them across loans without converting to the fund's currency first.

**`loans`** (new): gives one holding its loan status and position.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `fund_id` | Added | bigint | – | no | – | FK; `[fund_id, status]` | Lists are per fund |
| `investment_instrument_id` | Added | bigint | – | no | – | FK, indexed | Finds terms |
| `portfolio_company_id` | Added | bigint | – | no | – | FK, indexed | Borrower totals |
| `aggregate_portfolio_investment_id` | Added | bigint | – | yes | – | FK, unique | One loan per holding; empty until the first draw |
| `name`, `borrower_name` | Added | string | 100 | no | – | – | Lists without a join |
| `currency` | Added | string | 5 | no | – | – | The instrument's; may differ from the fund's |
| `live_key` | Added | string | 45 | yes | – | unique | Fund and instrument ids; empty once deleted. Stops two undrawn loans claiming one holding |
| `status` | Added | string | 15 | no | `draft` | composite above | Lifecycle |
| `commitment_cents` | Added | money | – | no | 0 | – | This fund's share of face value; draw limit |
| `outstanding_cents` | Added | money | – | no | 0 | – | Position |
| `overdue_cents` | Added | money | – | no | 0 | – | Position |
| `oldest_unpaid_on` | Added | date | – | yes | – | `[fund_id, oldest_unpaid_on]` | Days overdue; ordering |
| `next_due_on`, `next_due_cents` | Added | date, money | – | yes, no | –, 0 | `[fund_id, next_due_on]` | "Due soon" |
| `accrued_interest_cents` | Added | money | – | no | 0 | – | Position |
| `on_account_cents` | Added | money | – | no | 0 | – | Excess received |
| `document_folder_id` | Added | bigint | – | yes | – | FK, indexed | `WithFolder`: the loan's own documents |
| `deleted_at` | Added | datetime | – | yes | – | indexed | Soft delete; only a loan with no draws can be deleted |
| `non_accrual_from` | Added | date | – | yes | – | – | Stops income |
| `position_at` | Added | datetime | – | yes | – | – | "As of"; finds stale loans |
| `partly_modelled` | Added | boolean | – | no | false | – | Shown on every screen |

**`loan_terms_versions`** (new): keeps approved terms and their history.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `investment_instrument_id` | Added | bigint | – | no | – | FK; unique with `version_no` | Owner of the terms |
| `version_no` | Added | integer | – | no | 1 | above | Order; blocks a duplicate version |
| `status` | Added | string | 12 | no | `draft` | `[investment_instrument_id, status]` | Finds the active one |
| `effective_from` | Added | date | – | yes | – | – | Which dues are rebuilt; required on submit |
| `schema_version` | Added | integer | – | no | 1 | – | Old terms stay readable |
| `terms` | Added | json | – | no | – | – | The blocks |
| `schedule_snapshot` | Added | json | – | yes | – | – | First approved schedule; never changes |
| `source_document_id` | Added | bigint | – | yes | – | FK, indexed | The agreement the terms come from |
| `source_reference` | Added | string | 250 | yes | – | – | Clause and page |
| `schedule_source` | Added | string | 10 | no | `built` | – | Built or uploaded |
| `maturity_on` | Added | date | – | yes | – | indexed | Lists, average life; required on submit |
| `rate_type` | Added | string | 10 | yes | – | – | Fixed or floating, for filters; required on submit, except for an uploaded list |
| `rating`, `seniority` | Added | string | 20 | yes | – | – | Compliance, filters |
| `security_note` | Added | string | 250 | yes | – | – | Shown on the loan page |
| `loan_terms_draft_id` | Added | bigint | – | yes | – | FK, indexed | Trace back to the description. **Added in phase 3**, with the drafts table |
| `submitted_at`, `approved_at` | Added | datetime | – | yes | – | – | History |
| `approved_by_id` | Added | bigint | – | yes | – | FK, indexed | Who approved |
| `rejection_reason` | Added | string | 500 | yes | – | – | Shown to the preparer |

**`benchmark_rates`** (new): dated reference rates.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `benchmark` | Added | string | 20 | no | – | unique `[entity_id, benchmark, rate_on]` | SOFR, MIBOR, T-bill |
| `rate_on` | Added | date | – | no | – | above | Which period it sets |
| `rate_pct` | Added | decimal(9,6) | – | no | – | – | Six decimals, as SOFR averages are published |

**`loan_dues`** (new): one row per payment owed.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `loan_id` | Added | bigint | – | no | – | FK; `[loan_id, due_on]` | Owner |
| `fund_id` | Added | bigint | – | no | – | `[fund_id, state, due_on]` | Dues list without a join |
| `kind` | Added | string | 10 | no | `scheduled` | – | scheduled or charge |
| `charge_type` | Added | string | 20 | yes | – | – | Penal interest, revenue share or other fee |
| `charge_reason`, `cancel_reason` | Added | string | 500 | yes | – | – | Why it's owed, or no longer owed |
| `charged_from`, `charged_to` | Added | date | – | yes | – | – | Days covered by penal interest |
| `client_token` | Added | string | 36 | yes | – | unique `[loan_id, client_token]` | Double submit of a charge |
| `user_id` | Added | bigint | – | yes | – | FK, indexed | Who added the charge |
| `loan_terms_version_id` | Added | bigint | – | yes | – | FK, indexed | Which terms made it; empty for a charge |
| `period_from` | Added | date | – | no | – | – | Accrual start |
| `due_on`, `original_on` | Added | date | – | no | – | above | Current and first promised date |
| `interest_cents`, `principal_cents`, `fee_cents`, `pik_cents` | Added | money | – | no | 0 | – | Parts settle in order; PIK isn't cash |
| `original_total_cents` | Added | money | – | no | 0 | – | What was first promised |
| `settled_cents` | Added | money | – | no | 0 | – | Avoids summing matches per row |
| `state` | Added | string | 20 | no | `open` | composite above | open, part, paid, replaced, cancelled, waiting_for_rate |
| `settled_on` | Added | date | – | yes | – | – | Days late |
| `estimated` | Added | boolean | – | no | false | – | Future floating periods |

**`loan_draws`** (new): one row per amount lent.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `loan_id` | Added | bigint | – | no | – | FK; `[loan_id, drawn_on]` | Owner |
| `drawn_on` | Added | date | – | no | – | above | Interest starts |
| `amount_cents` | Added | money | – | no | 0 | – | Face value lent |
| `client_token` | Added | string | 36 | no | – | unique `[loan_id, client_token]` | Double submit |
| `portfolio_investment_id` | Added | bigint | – | yes | – | FK, unique | The purchase it made. The purchase keeps this row's id in `ref_id`, so two equal draws on one day are both allowed |
| `user_id` | Added | bigint | – | no | – | FK, indexed | Who recorded it |

**`loan_receipts`** (new): one row per payment received.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `loan_id` | Added | bigint | – | no | – | FK; `[loan_id, received_on]` | Owner |
| `received_on` | Added | date | – | no | – | above | Lateness; period lock |
| `cash_cents`, `tax_cents` | Added | money | – | no | 0 | – | Tax withheld isn't a shortfall |
| `reference` | Added | string | 100 | yes | – | – | Bank reference |
| `excess_use` | Added | string | 10 | yes | – | – | On account, or early repayment |
| `client_token` | Added | string | 36 | no | – | unique `[loan_id, client_token]` | Double submit |
| `reversal_of_id` | Added | bigint | – | yes | – | FK, unique | Reversed at most once |
| `reversal_reason` | Added | string | 500 | yes | – | – | History |
| `portfolio_cashflow_id`, `portfolio_investment_id`, `fund_ledger_journal_id` | Added | bigint | – | yes | – | FK, indexed | Undo exactly what was made |
| `user_id` | Added | bigint | – | no | – | FK, indexed | Who recorded it |

**`loan_receipt_matches`** (new): how a receipt was split.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `loan_receipt_id` | Added | bigint | – | no | – | FK, indexed | Receipt |
| `loan_due_id` | Added | bigint | – | no | – | FK, indexed | Due |
| `fee_cents`, `interest_cents`, `principal_cents` | Added | money | – | no | 0 | – | Income and principal stay apart |

**`loan_daily_runs`** (new): makes the daily summary send once.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `run_on` | Added | date | – | no | – | unique `[entity_id, run_on]` | One per firm and day |
| `finished_at`, `summary_sent_at` | Added | datetime | – | yes | – | – | Safe retry |
| `failed_loan_ids` | Added | json | – | yes | – | – | Shown as data gaps |

**`loan_terms_drafts`** and **`loan_terms_rounds`** (new): a description and its corrections.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| drafts: `loan_id` | Added | bigint | – | no | – | FK, indexed | Owner |
| drafts: `user_id` | Added | bigint | – | no | – | FK, indexed | Who asked; told when ready |
| drafts: `description` | Added | text | 10,000 chars | no | – | – | Source of every term |
| drafts: `source_document_id` | Added | bigint | – | yes | – | FK, indexed | The uploaded term sheet |
| drafts: `status` | Added | string | 10 | no | `drafting` | – | drafting, ready, used, failed |
| drafts: `current_round_no` | Added | integer | – | no | 0 | – | Refuses a stale change |
| drafts: `terms`, `sources`, `questions`, `known_figures`, `locked_paths` | Added | json | – | yes | – | – | Current terms and what is still open |
| drafts: `sent_context` | Added | json | – | yes | – | – | Record of what went to AI |
| drafts: `failure_reason` | Added | string | 120 | yes | – | – | Shown to the user |
| rounds: `loan_terms_draft_id`, `round_no` | Added | bigint, integer | – | no | – | FK, unique pair | Order; one writer per round |
| rounds: `kind`, `input` | Added | string, text | 12, 2,000 chars | no, yes | – | – | What the person said |
| rounds: `changes_offered`, `terms_before` | Added | json | – | yes | – | – | Before and after; exact undo |
| rounds: `status` | Added | string | 10 | no | `proposed` | – | running, proposed, applied, declined, undone, failed, no_match |

**`loan_covenants`** and **`loan_covenant_tests`** (new): promises and results.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| covenants: `loan_id` | Added | bigint | – | no | – | FK, indexed | Owner |
| covenants: `name`, `plain_words` | Added | string | 100, 250 | no, yes | – | – | What is tested |
| covenants: `kind` | Added | string | 12 | no | `figure` | – | figure, document or confirmation |
| covenants: `compare`, `limit_value`, `warning_value` | Added | string, decimal(20,4) | 5 | yes | – | – | at least / at most, the limit, and when to warn |
| covenants: `limit_steps` | Added | json | – | yes | – | – | Limits that change from a date |
| covenants: `frequency`, `next_test_on` | Added | string, date | 12 | no | –, – | `[entity_id, next_test_on]` | Finds due tests |
| covenants: `kpi_name` | Added | string | 100 | yes | – | – | Hint from the borrower's KPIs |
| tests: `loan_covenant_id`, `test_on` | Added | bigint, date | – | no | – | FK; `[loan_covenant_id, test_on]` | Which test |
| tests: `current` | Added | boolean | – | yes | true | unique `[loan_covenant_id, test_on, current]` | One counting result per date; empty on corrected ones |
| tests: `limit_used` | Added | decimal(20,4) | – | yes | – | – | The limit in force that day |
| tests: `document_id`, `kpi_report_id` | Added | bigint | – | yes | – | FK, indexed | Evidence |
| tests: `waived_until` | Added | date | – | yes | – | – | End of a waiver |
| tests: `value`, `result` | Added | decimal(20,4), string | 10 | yes, no | – | – | pass, warning, breach, missing, untestable, waived |
| tests: `fix_by`, `note` | Added | date, string | 500 | yes | – | – | Cure date and context |

**`loan_credit_decisions`** (new): append-only suggestions and decisions.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `loan_id` | Added | bigint | – | no | – | FK; `[loan_id, kind, status]` | Owner |
| `open_key` | Added | string | 45 | yes | – | unique | One open suggestion per loan and kind; empty once decided |
| `kind` | Added | string | 15 | no | – | above | watch, default, performing, restructure, value, write_off, waiver |
| `status` | Added | string | 10 | no | – | `[entity_id, status]` | Lifecycle; approvals list |
| `effective_on` | Added | date | – | no | – | – | When it applies |
| `amount_cents`, `recovery_pct` | Added | money, decimal(5,2) | – | yes | – | – | New value or loss; expected recovery |
| `reason` | Added | string | 1,000 | yes | – | – | Required on request |
| `loan_covenant_test_id` | Added | bigint | – | yes | – | FK, indexed | What a waiver closes |
| `requested_by_id`, `decided_by_id`, `decided_at` | Added | bigint, bigint, datetime | – | yes | – | FK, indexed | Who and when |

**`loan_period_closes`** and **`loan_period_figures`** (new): saved period figures.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| closes: `fund_id`, `period_from`, `period_to` | Added | bigint, date, date | – | no | – | FK; `[fund_id, period_to]` | Which period |
| closes: `open_key` | Added | string | 40 | yes | – | unique | One live close per period; empty once reopened |
| closes: `status` | Added | string | 10 | no | `draft` | – | Lifecycle |
| closes: `fund_ledger_journal_id`, `reversal_journal_id` | Added | bigint | – | yes | – | FK, indexed | Links to the books |
| closes: `closed_by_id`, `closed_at`, `reopen_reason` | Added | bigint, datetime, string | 500 | yes | – | FK | History |
| figures: `loan_period_close_id`, `loan_id` | Added | bigint | – | no | – | FK, unique pair | One per loan |
| figures: `outstanding_cents`, `accrued_cents`, `receivable_cents`, `income_cents`, `discount_cents`, `value_cents` | Added | money | – | no | 0 | – | What was reported |

**`fund_facilities`** and **`fund_borrowings`** (new, phase 6): the fund's own debt.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| facilities: `fund_id`, `lender_name` | Added | bigint, string | 100 | no | – | FK, indexed | Who lends |
| facilities: `limit_cents`, `rate_pct`, `ends_on` | Added | money, decimal(9,6), date | – | no, yes, yes | 0, –, – | – | Limit, cost, expiry |
| borrowings: `fund_facility_id`, `fund_id` | Added | bigint | – | no | – | FK; `[fund_id, repaid_on]` | Open borrowings per fund |
| borrowings: `drawn_on`, `due_on`, `repaid_on` | Added | date | – | no, yes, yes | – | above | Days used |
| borrowings: `amount_cents`, `repaid_cents`, `interest_cents` | Added | money | – | no | 0 | – | Balance and cost |

**`loan_settings`** (new, phase 4): one row per fund, like `fund_ledger_settings`. `funds` gets no new column.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `fund_id` | Added | bigint | – | no | – | FK, unique | One per fund |
| `non_accrual_days` | Added | integer | – | no | 90 | – | When non-accrual is suggested |
| `close_frequency` | Added | string | 10 | no | `quarterly` | – | Monthly or quarterly |

**Migration safety:** only new, empty tables. No backfill. Reversible. One migration per phase. Update `schema.rb` and the test schema by hand, as local migrations drift.

**Reviewer checks**
- [ ] Every column has a "why", and every foreign key an index
- [ ] Unique indexes back: one loan per holding, one version number, one receipt per token, one reversal, one live close
- [ ] Column limits match validations

---

## Method Contracts

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `LoanTermsValidator.call(terms)` | Hash | Array of messages | – | None | Yes |
| `LoanScheduleBuilder.call(terms:, draws:, rates:)` | Hash, arrays | Array of lines | `MissingRate`, `InvalidTerms` | None: no database | Yes |
| `LoanDuesRebuilder.call(loan, version)` | Records | Loan | `PeriodClosed` | Replaces unpaid scheduled dues from the date; never charges | Yes |
| `LoanDrawRecorder.call(loan, attrs, user:)` | Loan, date and amount | Result | – | Draw row, holding purchase, rebuild, refresh | Yes, by `client_token` |
| `LoanReceiptMatcher.call(dues, amount, chosen: nil)` | Array, cents | Matches and excess | – | None | Yes |
| `LoanReceiptPoster.call(loan, attrs, user:)` | Loan, hash | Result | – | Receipt, matches, income, sale, draft journal | Yes, by `client_token` |
| `LoanReceiptPoster.reverse(receipt, user:, reason:)` | Receipt | Result | `PeriodClosed` | Undoes linked records | Yes, unique `reversal_of_id` |
| `LoanChargeRecorder.suggest(loan, on:)` | Loan, date | Amount and its working, or nil | – | None | Yes |
| `LoanChargeRecorder.call(loan, attrs, user:)` | Loan, hash | Result | `PeriodClosed` | One due, position | Yes, by `client_token` |
| `LoanChargeRecorder.cancel(due, user:, reason:)` | Due | Result | `PeriodClosed` | State, position | Yes |
| `LoanScheduleImport.call(file, loan)` | xlsx | Lines, or every problem by row | – | None | Yes |
| `LoanAccrual.as_of(loan, date)` | Loan, date | Cents | – (a payment waiting for its rate counts as 0) | None | Yes |
| `LoanIncomeStatement.call(loan, from:, to:)` | Loan, dates | Months and roll-forwards | – (says which payment waits for its rate) | None | Yes |
| `LoanReceiptImport.call(file, fund)` | xlsx | Previewed receipts, or every problem by row | – | None | Yes |
| `LoanPositionRefresher.call(loan, on:)` | Loan | Loan | – | Position columns only | Yes |
| `LoanCreditSuggester.call(loan, on:)` | Loan | Decision or nil | – | Creates or withdraws a suggestion | Yes |
| `LoanCreditDecider.approve(decision, user:)` | Decision | Result | – | Status, value, reversal, refresh | Yes; refuses if decided |
| `DebtRatioDefinitions.all` | – | Definitions, each with its version | `InvalidDefinition` | None | Yes |
| `DebtRatioFigures.call(fund, end_date)` | Fund, date | Named figures in the fund's currency, the loans behind each, and any loan with a figure missing | – | None | Yes |
| `DebtRatioCalcs.call(fund, end_date)` | Fund, date | For each ratio: value, n/a or "Can't be calculated", and its working | – | None; the job saves the value and the working | Yes |
| `LoanAttentionList.call(fund, user:)` | Fund | Array of items | – | None | Yes |
| `LoanCloseBuilder.call(fund, period)` | Fund, dates | Figures and blockers | – | None | Yes |
| `LoanCloseApprover.approve(close, user:)` | Close | Result | – | Figures, prices, journal | Yes; status checked under lock |
| `LoanTermsDrafter.call(draft)`, `LoanTermsReviser.call(draft, round)` | Draft | Draft | – | One AI call; saves a proposed round | No; one per round number |

**How the main sums work**

| Sum | Rule |
|---|---|
| Equal instalments | principal × rate ÷ payments a year |
| Actual/365, actual/360, 30/360 | principal × rate × days ÷ 365 or 360 |
| Draw inside a period | Each draw earns for its own days |
| Accrued | Due interest × days so far ÷ days in the period; exact days for actual methods |
| Penal interest | Late amount × penal rate × days ÷ 365 or 360, from the due date or the last `charged_to` |
| Floating rate | max(benchmark, floor) + spread, using the latest rate on or before the reset date and at most 7 days old |
| Yield to maturity | Existing XIRR service over remaining dues and today's value |

**Reviewer checks**
- [ ] `LoanScheduleBuilder`, `LoanReceiptMatcher` and `LoanAccrual` use `BigDecimal` and never `Float`
- [ ] Nothing but the refresher writes position columns
- [ ] Every raised error appears in Error Mapping

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `LoansController#create, #update` | `name, investment_instrument_id, portfolio_company_id, commitment, terms: [allowlisted keys]` | `create?`, `update?` | Next wizard step | 422 + errors |
| `LoanTermsVersionsController#submit, #approve, #reject` | `rejection_reason` | `submit?`, `approve?`, `reject?` | Stream: header, terms pane | Stream: flash |
| `LoanDrawsController#create` | `drawn_on, amount, client_token` | `record?` | Stream | 422 in popup |
| `LoanReceiptsController#preview, #create` | `received_on, cash, tax, reference, excess_use, client_token, due_ids: []` | `record?` | Stream: row, cards, list | 422 in popup |
| `LoanReceiptsController#reverse` | `reversal_reason` | `reverse?` | Stream | Stream: flash |
| `LoanChargesController#create, #cancel` | `charge_type, amount, due_on, charge_reason, client_token`; `cancel_reason` | `record?` | Stream: row, cards, list | 422 in popup |
| `LoanCovenantTestsController#create` | `test_on, value, note` | `record?` | Stream | 422 |
| `LoanCreditDecisionsController#…` | `kind, effective_on, amount, recovery_pct, reason` | `request?`, `approve?`, `reject?`, `dismiss?` | Stream | 422 |
| `LoanTermsDraftsController#…` | `description, kind, input, path, value, round_no` | `draft?` | Stream | Stream: message |
| `LoanPeriodClosesController#…` | `period_to, values: {loan_id => amount}, reopen_reason` | `prepare?`, `approve?`, `reopen?` | Stream | Stream: blockers |
| `BenchmarkRatesController#create` | `benchmark, rate_on, rate_pct` | `create?` | Stream | 422 |
| `FundFacilitiesController#…` | `lender_name, limit, rate_pct, ends_on`, draw and repayment fields | `create?`, `record?` | Stream | 422 |

**Reviewer checks**
- [ ] `due_ids` and `values` keys are checked against the loan or fund
- [ ] No action without `authorize` or `policy_scope`
- [ ] Every page sets breadcrumbs; every pane renders only its frame

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `LoanAttentionList` | `loans` by fund, `oldest_unpaid_on < today` | `[fund_id, oldest_unpaid_on]` | ≤ 60 | One query per kind |
| Overview cards | `loans` sums by fund | `[fund_id, status]` | 1 | `pick` with SQL sums |
| Expected and received | `loan_dues` grouped by month | `[fund_id, state, due_on]` | 12 | Grouped sum |
| Dues list | `loan_dues` by fund and state | Same | 25 a page | `includes(:loan, matches: :receipt)` |
| Daily job | `loans` not closed, by firm | `entity_id` | ≤ 500 | `find_each`, dues and versions preloaded |
| Period close | Latest price per instrument | `idx_latest_valuation` | ≤ 60 | One grouped query |
| Borrower total | Sum of outstanding by borrower | `[fund_id, status]` | ≤ 60 | Grouped sum |
| `DebtRatioFigures` | `loans`, dues, receipts, decisions and prices by fund and date | `[fund_id, status]`, `[fund_id, state, due_on]`, `idx_latest_valuation` | ≤ 60 loans | Grouped queries, at most 12 per fund whatever the number of ratios or loans |

**Reviewer checks**
- [ ] Every row of the design's query budget has its preload here
- [ ] The phase's features are clean under Prosopite

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Receipt, reversal | Receipt, matches, dues, income, sale, position | `loan.lock!` | Two receipts settling one due | `client_token`; `reversal_of_id` |
| Charge, cancellation | Due, position | `loan.lock!` | Cancelling while a receipt settles it | `client_token` |
| Draw | Draw row, purchase, dues, position | `loan.lock!` | Two draws passing the limit | `client_token` |
| Terms approval | Version, older version, dues | Version, then loans by id | Two approvals | Status re-checked under lock |
| Credit decision | Decision, loan, price | Decision, then loan | Approve and dismiss together | Status re-checked |
| Close approval | Close, figures, prices, journal | Close, then loans by id | Receipt during approval | `open_key` |
| AI round | Round only | Unique `round_no` | Two people correcting | `round_no` |

- A receipt checks for a closed period **after** taking the loan lock.
- The holding sale runs its attribution **at once**, as imports do (`created_by_import`). In the background, the units held would be out of date for the next repayment and the mismatch check.

**Reviewer checks**
- [ ] No AI call, email or HTTP request inside a transaction
- [ ] Lock order is always parent, then loans by id

---

## Background Jobs

| Job | Queue | Trigger | Retry / backoff | Discard on | Concurrency guard | Timeout |
|---|---|---|---|---|---|---|
| `LoanDailyJob` | `:low` | Cron 01:30 UTC in India's region, 11:00 UTC in the US | 3, polynomial | Firm switched off | Unique `[entity_id, run_on]` | 10 min |
| `LoanTermsDraftJob` | `:default` | A person's request | None | Draft deleted, AI off | One running round | 60 s |

**Reviewer checks**
- [ ] A second run the same day changes nothing and sends nothing
- [ ] One bad loan doesn't stop the rest

---

## External Integrations

| Call | Method + path | Auth | Timeouts | Rate limit handling | Error → exception |
|---|---|---|---|---|---|
| Draft or revise terms | `LlmService.ruby_llm_chat(entity:)` with a schema | The firm's configured provider | 45 s | 30 rounds per user an hour, 200 per firm a day | Any → draft `failed` |

**Reviewer checks**
- [ ] Prompts and replies aren't logged
- [ ] Limits are enforced before the job is queued

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `InvalidTerms` | Schedule builder | Controller | Each problem, by field | – |
| `MissingRate` | Builder, accrual | Controller, daily job | "Add the SOFR rate for …" | Info; attention item |
| `PeriodClosed` | Poster, rebuilder | Controller | Closed period and first open date | – |
| `InvalidDefinition` | `DebtRatioDefinitions` | The tests, before release | Nothing | – |
| Any error in one ratio | `DebtRatioCalcs` | Same; the other ratios are still saved | That ratio isn't updated | Error, with fund id and ratio name |
| `ActiveRecord::RecordNotUnique` | Receipt, round | Poster, reviser | First receipt, or "terms changed" | Info |
| Holding save failure | Existing operation | Poster rolls back | The existing message | Warn, loan id |
| AI error or timeout | Drafter, reviser | Same | "Drafting didn't work…" | Warn, class only |

**Reviewer checks**
- [ ] No rescue hides an error
- [ ] Log lines carry firm, fund and loan ids, never the description

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | `LoanPolicy` → `FundPolicy`, and the user's firm must own the fund |
| Tenant isolation | `policy_scope` everywhere; same-firm checks on borrower, instrument and fund |
| Secrets | None added |
| Input / output sanitisation | Everything escaped; schedule upload parsed as data only |
| Mass assignment | Lists above; nothing about approval or position |

**Reviewer checks**
- [ ] A user from another firm can't reach any record by route, job, export or MCP

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | `enable_debt_funds`, `enable_loan_ai` (firm); `enable_loans` (fund) |
| Cron / schedules | `config/initializers/sidekiq.rb`, beside `DerivativeExpiryJob` |
| Deploy order | Migration, code, cron; then the pilot firm's switch |
| Rollback | Turn the switch off; data stays |

**Reviewer checks**
- [ ] Safe to deploy with every switch off

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/funds/debt/{loan_terms,loan_schedules,loan_draws}.feature` | Schedule xlsx, written by the step at run time | `:loan`, `:loan_terms_version` | Loan and terms steps |
| `loan_collections.feature` | Time frozen at 31/03/2027 | `:loan_receipt` | "Given the Alpha Credit Fund loans" |
| `loan_workspace.feature` | 60-loan setup by bulk insert | – | "runs at most N database queries" (exists) |
| `loan_terms_ai.feature` | `LlmService` stub with fixed replies | `:loan_terms_draft` | AI reply steps |
| `loan_credit.feature` | – | `:loan_covenant` | Decision steps |
| `loan_period_close.feature` | Ledger switched on | – | Close steps |
| `loan_borrowing.feature` | A small pack | `:fund_facility` | – |
| `features/security/debt_fund_isolation.feature` | Zenith Ventures | – | Direct-request steps (exist) |

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `LoanDrawRecorder` | Service | funds/debt | `.call` | `DerivativeContractCreator` |
| `LoanReceiptPoster` | Service | funds/debt | `.call`, `.reverse`, `.preview` | `DerivativeEventRecorder` |
| `LoanScheduleBuilder`, `LoanAccrual` | Pure service | funds/debt | `.call`, `.as_of` | – |
| `DebtRatioCalcs`, `DebtRatioFigures`, `DebtRatioDefinitions` | Service | funds/debt | `.call`, `.call`, `.all` | – |
| Loan models' approval | Concern | funds/debt | See *Approval* below | `WithApprovalMakers` |
| `LoanTermsVersion` | Model, needs approval | funds/debt | `submit!`, `approve!`, `reject!` | `FundLedgerJournal` |
| `LoanTermsDrafter` | AI service | funds/debt | `.call` | `ComplianceCheckDrafter` |
| `LoanDailyJob` | Job | funds/debt | `perform(entity_id, date)` | `DerivativeExpiryJob` |
| `LoanPolicy` | Policy | funds/debt | Methods above | Switch checks from `DerivativeContractPolicy`; its scope is **not** copied, see below |
| `LoanCloseBuilder` | Service with steps | funds/debt | `.call` | `FundLedgerClose` |

**Reviewer checks**
- [ ] No controller holds business logic

---

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| Any loan page or list | `show?`, `index?` | `policy_scope(Loan)` | – | Firm owns the fund | X15, X16 |
| Receipt, charge, draw, result | `record?` | Same | Table above | Dues belong to the loan | X17 |
| Terms approval | `approve?` | `policy_scope(LoanTermsVersion)` | – | Approver role | X4 |
| Credit decision | `approve?` | `policy_scope(LoanCreditDecision)` | Table above | Approver role | X35 |
| Loan ratio and its working | `FundRatioPolicy#show?` | `policy_scope(FundRatio)` | – | Investors refused, whatever the fund's LP switch says | X37 |
| Close approval | `approve?` | `policy_scope(LoanPeriodClose)` | – | Approver role | X39 |
| AI round | `draft?` | `policy_scope(LoanTermsDraft)` | Table above | Firm switch on | X30, X28 |
| `LoanTermsDraftJob`, `LoanDailyJob` | Re-checks access | Firm, then record | Ids | Firm switch on | X33 |
| Compliance result on loans | Existing compliance policy | Existing scope | – | Compliance access | X44 |

**Who can see loans**

| Rule | How |
|---|---|
| Only funds the user can see | `LoanPolicy::Scope` keeps loans whose `fund_id` is in `FundPolicy::Scope`. The derivatives scope checks the firm only, so staff without the fund would see its loans |
| Never investors | `curr_role_investor?` gets `scope.none`, and every method refuses |
| Never a switched-in advisor | `investor_advisor?` is refused the same way, because switching puts them inside the firm |
| Child records | Terms, draws, dues and receipts scope through `loan_id` |

**Approval**

| Rule | How |
|---|---|
| Who approves | Anyone with the Approver role who can see the loan, including its preparer. The firm's maker–checker setting covers calls and distributions, not loans |
| Preparers are still recorded | For the page and the audit trail: the creator, plus everyone who edits or submits: each save and submit calls `record_preparer!` |
| What the concern needs | `approved`, `approved_by_user_id` and `skip_journey?`, defined as in `FundLedgerJournal` |
| Test | H16 and X4 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13 Stored paths | Fixed path list, read with `dig` | `loan_terms_reviser.rb` | X29 |
| 16 Endpoint | Same policy method in controller and job | policies | X17 |
| 17 Impersonation | The audit names the support person | Existing audit | X4 |
| 18 Approval | `has_cached_role?(:approver)` | Three models | X39 |
| 20 Security events | `SecurityEvents.record("loan_ai.enabled", …)` and a catalogue entry | `entity_enabled.rb` | X30 |
| 21 PII | `filter_parameters`: description, input, sent_context; `DevPiiScrubber` | initializer, scrubber | X31 |

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `exists?`, `none?` |
| Dedup in SQL, batch bulk operations | Applies | `find_each`, `insert_all` |
| `account_entries` column selection | N/A | No loan code loads it |
| Screen dates via `l(...)`; emails `Mon dd, yyyy` | Applies | `l` in views; `format: :email` in Ruby |
| Date inputs use `f.date_field` | Applies | All forms and popups |
| Every query scoped; Pundit on every action | Applies | Security Detail |
| MCP surfaces only through the ontology | Yes | Section 7 of tasks.md: one ontology file per loan entity |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | Tasks |
| Rubocop clean | Applies | Phase gate |
| No query inside a row loop | Applies | Query budget tests |
| Screens copy the reference screen; no new CSS | Applies | Screen standards |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
