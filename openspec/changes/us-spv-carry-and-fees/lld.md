# US SPV Fees and Carry on Distributions — Low-Level Design

> **Audience:** reviewing developer. **Companions:** [Design](design.md) · [Spec](specs/funds/spv-carry-and-fees/spec.md) · [Tasks](tasks.md). Planning only.

## Contents

[Review Summary](#review-summary) · [File Map](#file-map) · [Schema Detail](#schema-detail) · [Method Contracts](#method-contracts) · [Controllers](#controllers-params-and-responses) · [Queries](#queries-and-indexes) · [Transactions](#transactions-locking-and-concurrency) · [Jobs](#background-jobs) · [Integrations](#external-integrations) · [Errors](#error-mapping-and-logging) · [Security Detail](#security-detail) · [Rollout](#configuration-and-rollout) · [Tests](#test-plumbing) · [Patterns](#pattern-conformance) · [Project Rules](#project-rules-checklist) · [Sign-off](#sign-off)

## Review Summary

- Entries are bulk inserted, so callbacks don't run: `folio_amount_cents`, `period`, `rule_for` must be set in the row.
- Fee lines filter by `parent_type = "CapitalDistribution"` and `parent_ids`, so two payouts on one date never mix.
- `payments_completed` recomputes fees from entries after approval; that is why the entries are protected.
- Create relies on `after_create_commit` waiting for the outer transaction.

## File Map

| Box | File | New / Modified | Responsibility |
|---|---|---|---|
| ② | `app/packs/funds/spv/services/spv_payout_history.rb` | New | Totals so far |
| ③ | `app/packs/funds/spv/services/spv_waterfall_calc.rb` | New | Arithmetic |
| ④ | `app/packs/funds/spv/services/spv_waterfall_plan.rb` | New | Rows, blockers, digest |
| ④ ⑦ | `app/packs/funds/spv/controllers/spv_waterfalls_controller.rb`, `policies/spv_waterfall_policy.rb`, `views/spv_waterfalls/` | New | Screens |
| ⑤ | `app/packs/funds/spv/services/spv_waterfall_create.rb` | New | Save |
| ⑦ | `app/packs/funds/spv/models/spv_waterfall.rb`, `spv_waterfall_line.rb` | New | Working, tie-out |
| ⑥ | `app/packs/funds/spv/models/concerns/spv_waterfall_guards.rb` | New | Guards, included by `CapitalDistribution` |
| ⑥ | `capital_distribution.rb`, `distribution_fee.rb`, `account_entry_policy.rb`, `account_entry_delete_job.rb`, `capital_distributions_controller.rb`, `_index`, `_details` | Modified | As approved in design |
| — | `config/routes/fund.rb` | Modified | `resources :spvs { resources :waterfalls, only: new create }`, `resources :spv_waterfalls, only: show` |

- [ ] Nothing new outside `funds/spv` except the listed guards

## Schema Detail

| Column | Type | Null / default | Why this type |
|---|---|---|---|
| money columns | decimal(20,2) | not null, 0 | Same as `capital_distribution_payments`; shares can hold fractions of a cent |
| `*_pct` | decimal(24,8) | not null, 0 | Same as `fund_unit_settings` |
| `unit_type` | string(40) | not null | Same limit as the class name |
| `setup_fee` | boolean | not null, false | Off unless ticked |
| `management_fee_from`, `_to` | date | null | Blank means no fee |
| foreign keys | bigint | not null | Standard |

- [ ] Migration run only on the user's branch and database; schema files contain only these two tables

## Method Contracts

| Method | In | Out | Errors |
|---|---|---|---|
| `SpvPayoutHistory.call(fund)` | fund | totals per commitment id, plus blockers and warnings | none |
| `SpvWaterfallCalc.call(share_cents:, commitment_cents:, rates:, setup:, days:, before:)` | BigDecimal | row struct | `ArgumentError` on nil rates |
| `SpvWaterfallPlan.build(fund:, inputs:)` | validated inputs | `rows`, `totals`, `warnings`, `blockers`, `digest`, `creatable?` | none; problems are blockers |
| `SpvWaterfallCreate.call(fund:, inputs:, digest:, user:)` | — | result with `distribution` or `plan` + message | unexpected errors re-raised after reporting |
| `SpvWaterfall#ties_out?` | — | boolean | none |

- Days = to − from + 1. Digest = SHA-256 of inputs and rows as strings.
- [ ] No `Float` in ③
- [ ] `share_for` is called with the same income and money-back figures that are saved: money back depends on the share, so ④ takes the share of the whole amount first, then checks the saved pair gives the same share within one cent

## Controllers, Params and Responses

| Action | Params | Success | Failure |
|---|---|---|---|
| `new` | `title`, `distribution_date`, `amount`, `setup_fee`, `management_fee_from`, `management_fee_to` | Form, and preview in a frame when an amount is given | Messages on the form, 422 |
| `create` | Same + `digest` | Redirect to the distribution | Page with fresh preview, 422 |
| `show` | `id` | Tab frame | 404 / access denied |

- `approve` on a failed tie-out redirects to the distribution with the message.
- [ ] No amounts per investor accepted from the form

## Queries and Indexes

| Query | Index |
|---|---|
| Earlier payments grouped by commitment, for the fund | existing `fund_id` |
| Earlier lines grouped by commitment | `spv_waterfalls.fund_id`, unique line index |
| Entries of a distribution: fund + date + parent | existing `reporting_date` / commitment indexes, as `Crystalliser.reverse` |

- [ ] Never sums `account_entries` for history; saved lines are used

## Transactions, Locking and Concurrency

| Case | Handling |
|---|---|
| Two creates | `fund.lock!`; the second sees an unapproved distribution and is refused |
| Failure part-way | Whole transaction rolls back; queued jobs dropped |
| Delete | Working and entries removed inside `CapitalDistributionDestroy`'s transaction, before the soft delete |

- [ ] Double submit tested through the page (E8)

## Background Jobs

N/A — uses `CapitalDistributionJob` unchanged.

## External Integrations

N/A — none.

## Error Mapping and Logging

| Error | User sees | Reported |
|---|---|---|
| Blocker, digest mismatch | The message | No |
| Record invalid | Its messages | No |
| Anything else | "The distribution was not created. Something went wrong on our side." | `ExceptionNotifier`, ids only |

## Security Detail

| Action | Policy method | Loaded through | Permitted params | Tenant checks | Scenario |
|---|---|---|---|---|---|
| `new`, `create` | `SpvWaterfallPolicy#create?`: `spv_feature?`, `us_spv?`, `CapitalDistributionPolicy#create?` | `policy_scope(Fund)` | Listed above | ids from the fund | X11 |
| `show` | `#show?`: `CapitalDistributionPolicy#show?` and staff | the policy scope of `SpvWaterfall` | `id` | own firm only | X11 |

| Item | Helper / rule used | Covered by |
|---|---|---|
| 16 | Guards in models, `AccountEntryPolicy#destroy?`, `AccountEntryDeleteJob` | X9 |
| 18 | `ApprovalFigureWatch` | H5 |

- [ ] `AccountEntryDeleteJob` leaves out entries with `parent_type = "CapitalDistribution"`; it checks `destroy?` per fund only

## Configuration and Rollout

- No new flag; `enable_spv` and `us_spv?` gate it.

## Test Plumbing

- Reuse `spv_steps.rb`; grep step text first. Query-count steps for preview, create and tab with 30 investors.

## Pattern Conformance

| Class | Pattern | Pack | Modelled on |
|---|---|---|---|
| `SpvWaterfallPlan` | Service, read only | `funds/spv` | `SpvConversionPlan` |
| `SpvWaterfallCreate` | Service, one transaction | `funds/spv` | `SpvConversionRun` |
| `SpvWaterfallCalc`, `SpvPayoutHistory` | Service, `.call` | `funds/spv` | `PayoutEligibility` |
| `SpvWaterfall(Line)` | Model | `funds/spv` | `SpvConversion(Line)` |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Yes | `none?` / `exists?` |
| Dedup in SQL, batch bulk work | Yes | Slices of 500 |
| Select only needed columns | Yes | Grouped sums |
| Dates with `l(...)`, inputs with `f.date_field` | Yes | All dates |
| Entity scope, Pundit on every action | Yes | Security Detail |
| Assistant tools only through the ontology | N/A | No tool added |
| Cucumber only, random `TEST_ENV_NUMBER` | Yes | Tasks |
| Rubocop clean | Yes | Own files only |
| No query in a row loop | Yes | Budgets asserted |
| Copies named screens | Yes | Screen standards |

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
