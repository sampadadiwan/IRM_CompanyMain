# US SPV Exit, Wind-Down and Closing — Low-Level Design

> **Audience:** reviewing developer. **Companions:** [Design](design.md) · [Specs](specs/) · [Tasks](tasks.md). Planning only.

## Contents

[Review Summary](#review-summary) · [File Map](#file-map) · [Schema Detail](#schema-detail) · [Method Contracts](#method-contracts) · [Controllers](#controllers-params-and-responses) · [Queries](#queries-and-indexes) · [Transactions](#transactions-locking-and-concurrency) · [Jobs](#background-jobs) · [Integrations](#external-integrations) · [Errors](#error-mapping-and-logging) · [Security Detail](#security-detail) · [Rollout](#configuration-and-rollout) · [Tests](#test-plumbing) · [Patterns](#pattern-conformance) · [Project Rules](#project-rules-checklist) · [Sign-off](#sign-off)

## Review Summary

- `FundBasePolicy#permissioned_employee?` is asked very often. The lock must return before any query unless `fund.spv?`.
- For `FundPolicy` the record *is* the fund; for the others it is `record.fund`. Unsaved records with no fund are allowed through.
- The create check must not run on update: revaluations and totals still write to closed SPVs' rows.
- `CapitalDistributionDestroy` unlinks sales before it destroys, so the transfer finds its sale by `portfolio_investment_id`.
- `SpvFiling::KINDS` gains a value; `kind` is 20 characters and `state_dissolution` is 17.

## File Map

| Box | File (under `app/packs/`) | New / Modified | Responsibility |
|---|---|---|---|
| ① | `funds/spv/services/spv_in_kind_plan.rb`, `spv_in_kind_create.rb`, `models/spv_in_kind_transfer.rb`, `spv_in_kind_line.rb` | New | Shares |
| ② | `funds/spv/models/spv_wind_down.rb`, `spv_wind_down_confirmation.rb` | New | Record |
| ③ | `funds/spv/services/spv_wind_down_checklist.rb` | New | Items |
| ④ | `funds/spv_filings/models/spv_filing.rb`, `services/spv_filing_sync.rb`, `services/spv_tax_task_sync.rb` | Modified | Last filings |
| ⑤ | `funds/spv/services/spv_wind_down_stage.rb` | New | Stage changes |
| ⑥ | `funds/spv/services/spv_lock.rb`, `models/concerns/refuses_closed_spv.rb` | New | Lock, create check |
| ⑥ | `funds/funds/policies/fund_base_policy.rb`, the seven models, `funds/spv/services/spv_filing_access.rb`, `core/investor_eligibility/jobs/spv_compliance_nightly_job.rb` | Modified | Ask the lock |
| ⑦ | `funds/spv/controllers/spv_wind_downs_controller.rb`, `spv_in_kind_distributions_controller.rb`, policies, views, `notifiers/`, `mailers/`, `jobs/spv_closed_notice_job.rb` | New | Screens, notices |
| ⑦ | `spvs/index`, `spvs/_details`, `funds/_owner_fund_details`, `funds/_investor_fund_details`, distributions `_index` and `_details`, payment `_show`, `payout_eligibility.rb`, `portfolio_investment_policy.rb`, `config/routes/fund.rb` | Modified | As approved in design |

- [ ] Nothing outside this map changes

## Schema Detail

| Column | Type | Null / default | Why this type |
|---|---|---|---|
| `spv_wind_downs.stage` | string(15) | not null, `winding_down` | Fixed list |
| `decided_on` / `tax_end_on`, `closed_on` | date | not null / null | Days, not times |
| `final_distribution_id`, `closed_by_id` | bigint | null | Chosen later |
| `confirmations.item`, `outcome` | string(30), string(10) | not null | Fixed lists |
| `confirmations.note` | string(500) | null | Short reason |
| `transfers.shares` | decimal(24,8) | not null | Same as `portfolio_investments.quantity` |
| `transfers.price` | decimal(20,8) | not null | Prices below a cent exist |
| `transfers.price_source` | string(255) | not null | Free text |
| `lines.shares` / `value_cents` | decimal(24,8) / decimal(20,2) | not null | As above; as payments |

- [ ] Migration on the user's branch and database only; both schema files contain only these four tables
- [ ] The unique index with a null commitment does not stop two manager lines in MySQL: the create service writes one

## Method Contracts

| Method | In | Out | Errors |
|---|---|---|---|
| `SpvLock.refusal(fund, action)` | fund or nil; `:create`, `:update`, `:destroy`, `:commit` | message or nil | none |
| `SpvWindDownChecklist.new(fund).items` | fund | list of item, status, detail, next action | none |
| `#open_items` | — | items neither done nor not needed | none |
| `SpvWindDownStage.start / cancel / close / reopen` | fund, user, attributes | result with record or message | unexpected errors re-raised |
| `SpvInKindPlan.build(fund:, inputs:)` | holding, shares, price, date, source, fee choices | rows, totals, blockers, digest | none |
| `SpvInKindCreate.call(fund:, inputs:, digest:, user:)` | — | result with distribution or message | same |

- Final due date = 15th of (month of `tax_end_on` + 3), then `UsBusinessDay.roll`.
- Item 1 sums `portfolio_investments.quantity` per holding, not the stored counter.
- [ ] No `Float` in the share split; equal fractions break by commitment id
- [ ] `outstanding call money` uses the same rule as the carry change's blocker, not a second one

## Controllers, Params and Responses

| Action | Params | Success | Failure |
|---|---|---|---|
| `spv_wind_down#create` | `decided_on`, `file` | stream: tab, pill, details card | message in the modal |
| `#update` | `final_distribution_id`, `tax_end_on` | stream: tab | same |
| `#close`, `#destroy` (cancel) | — | stream | page alert, tab redrawn |
| `#reopen` | `reason` | stream | message in the modal |
| confirmations `create`, `destroy` | `outcome`, `confirmed_on`, `note` | stream | same |
| in-kind `new`, `create` | holding id, `shares`, `price`, `price_source`, `title`, `distribution_date`, fee choices, `digest` | page; redirect to the distribution | 422 with the preview |
| transfer `show`, `notify` | — | frame; stream | page alert |

- [ ] `stage`, `closed_on` and per-person shares are never permitted

## Queries and Indexes

| Query | Index |
|---|---|
| Stage of a fund | unique `fund_id` |
| Payments not completed, by fund | existing `fund_id` |
| Statements per commitment: `owner_type`, `owner_id`, `from_template_id`, `as_of` | existing owner index; count in SQL |
| Lines of an investor's payment | `capital_commitment_id` |

- [ ] `documents` is counted with a grouped query, never loaded
- [ ] `unscope(:order)` before every `distinct`

## Transactions, Locking and Concurrency

| Case | Handling |
|---|---|
| Close and a new distribution at the same moment | Both lock the fund row where the service does; the create check reads the stage inside its own transaction |
| Two closes | The second finds it closed |
| Share payout | `fund.lock!`, then plan rebuilt and digest compared |

- [ ] A record saved in the instant before close leaves item 4 open on the next look; close rereads after taking the lock

## Background Jobs

| Job | Queue | Idempotent | Trigger |
|---|---|---|---|
| `SpvClosedNoticeJob` | low | Told contacts are skipped, as `SpvMemberNoticeJob` | Close |
| `SpvInKindNoticeJob` | low | `notified_at` claimed before sending | Tell investors |

- [ ] The first stops if the SPV was reopened before it ran

## External Integrations

N/A — none.

## Error Mapping and Logging

| Error | User sees | Reported |
|---|---|---|
| Lock | "<SPV> is closed. Reopen it to make changes." | No |
| Open item, bad input | The message | No |
| Anything else | "Nothing was changed. Something went wrong on our side." | `ExceptionNotifier`, ids only |

- [ ] The lock's message reaches the access-denied page through `denial_message`, as `SpvFreeze` does

## Security Detail

| Action | Policy method | Loaded through | Tenant checks | Scenario |
|---|---|---|---|---|
| tab | `SpvWindDownPolicy#show?` → `SpvFilingAccess.fund_viewable?` | `policy_scope(Fund)` | own firm | X3 |
| update, confirmations | `#update?` → `fund_editable?`, and winding down | same | distribution of the same fund | X3 |
| start, cancel, close, reopen | `#stage?` → `fund_viewable?` and company admin | same | own firm | X3 |
| in-kind page, create | `SpvInKindTransferPolicy#create?` → the carry change's policy | same | holding of the same fund | X10 |
| transfer show | `#show?` → distribution's `show?` | policy scope | own firm | X10 |

- [ ] `#stage?` does not call `FundPolicy#update?` (the lock would block Reopen)
- [ ] Investor's payment page reads only the line of its own commitment

## Configuration and Rollout

- No new flag: `enable_spv` and `us_spv?`. No backfill.

## Test Plumbing

- Reuse `spv_steps.rb`; grep step text first. Statements are attached directly with an `as_of`, not generated from Word.

## Pattern Conformance

| Class | Pattern | Modelled on |
|---|---|---|
| `SpvWindDownStage` | Service with named actions and results | `SpvFirstSale` |
| `SpvWindDownChecklist` | Read-only service | `SpvConversionPlan` |
| `SpvLock` | Module with a refusal message | `SpvFreeze` |
| `SpvInKindPlan` / `Create` | Plan and run | `SpvConversionPlan` / `Run` |
| Notices | Noticed + job | `SpvMemberNotifier` / `Job` |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Yes | `none?` / `exists?` |
| Dedup in SQL, batch bulk work | Yes | Grouped counts, slices of 500 |
| Dates with `l(...)`, inputs with `date_field_tag` | Yes | All dates |
| Entity scope, Pundit on every action | Yes | Security Detail |
| Assistant tools through the ontology | N/A | No tool added |
| Cucumber only, random `TEST_ENV_NUMBER` | Yes | Tasks |
| No query in a row loop | Yes | Budgets asserted |
| Copies named screens | Yes | Screen standards |

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
