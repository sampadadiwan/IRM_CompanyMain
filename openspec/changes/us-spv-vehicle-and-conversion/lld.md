# US SPV vehicle and conversion — Low-Level Design

> **Audience:** Reviewing developer. **Companions:** [Design](design.md) · [Spec](specs/) · [Tasks](tasks.md)
> **Planning phase — no code changes.**

## Contents
- [Review Summary](#review-summary) · [File Map](#file-map) · [Schema Detail](#schema-detail) · [Method Contracts](#method-contracts) · [Controllers, Params and Responses](#controllers-params-and-responses) · [Queries and Indexes](#queries-and-indexes) · [Transactions, Locking and Concurrency](#transactions-locking-and-concurrency) · [Background Jobs](#background-jobs) · [External Integrations](#external-integrations) · [Error Mapping and Logging](#error-mapping-and-logging) · [Security Review](#security-review) · [Configuration and Rollout](#configuration-and-rollout) · [Test Plumbing](#test-plumbing) · [Pattern Conformance](#pattern-conformance) · [Security Detail](#security-detail) · [Project Rules Checklist](#project-rules-checklist) · [Sign-off](#sign-off)

## Review Summary

- Unique `active_io_id` is the idempotency guard ([Transactions](#transactions-locking-and-concurrency)).
- Investor resolution order KYC → RM lookup → EOI ([design ④](design.md#-plan-preview)).
- One long transaction of up to ~500 commitments; check lock time on MySQL.
- Fund soft delete is relied on for undo; verify `dependent: :destroy` cascade on an SPV with calls.

## File Map

Base: `app/packs/funds/spv/` unless a full path is given.

| Box | File | New / Modified | Responsibility |
|---|---|---|---|
| — | `package.yml` | New | deps core, funds |
| ① | `models/spv_template.rb`, `policies/spv_template_policy.rb`, `controllers/spv_templates_controller.rb`, `views/spv_templates/*` | New | templates |
| ② | `models/spv_setting.rb`, `services/spv_factory.rb` | New | build SPV |
| ③ | `app/packs/funds/investment_opportunities/{models/investment_opportunity.rb, policies/*.rb, jobs/investment_opportunity_job.rb, views/investment_opportunities/_show.html.erb}` | Modified | freeze, menu |
| ④ | `services/spv_conversion_plan.rb` | New | rows, checks |
| ⑤ | `models/spv_conversion.rb`, `models/spv_conversion_line.rb`, `services/spv_conversion_run.rb`, `jobs/spv_conversion_job.rb` | New | run |
| ⑥ | `services/spv_conversion_undo.rb` | New | undo |
| ⑤⑥ | `controllers/spv_conversions_controller.rb`, `policies/spv_conversion_policy.rb`, `views/spv_conversions/*` | New | preview, status |
| ⑦ | `controllers/spvs_controller.rb`, `policies/spv_policy.rb`, `views/spvs/*`, `helpers/spv_helper.rb` | New | list, form, card, popups |
| ⑦ | `app/packs/funds/funds/{models/fund.rb, views/funds/_show.html.erb}`, `app/packs/core/base/views/layouts/sidebars/*`, `config/routes.rb` | Modified | guarded by `spv?` / flag |
| — | `app/packs/core/entities/models/concerns/entity_enabled.rb`, `config/initializers/filter_parameter_logging.rb`, DevPiiScrubber, `db/migrate/*`, `db/schema.rb`, `db/schema_test.rb` | Modified | flag, PII, schema |

**Reviewer checks**
- [ ] Every class in the design class diagram has a file
- [ ] Packwerk dependencies declared; no new dependency from funds packs back into `spv` beyond the model associations

## Schema Detail

| Table.column | Change | Type / limit | Null | Default | Why |
|---|---|---|---|---|---|
| funds.vehicle_type | Added | string 10 | yes | nil | nil or "spv" |
| funds.market | Added | string 2 | yes | nil | nil or "us" |
| funds idx (entity_id, vehicle_type) | Added | — | — | — | SPVs list |
| spv_settings.entity_id / fund_id | Added | bigint | no | — | scope; one per fund (unique) |
| spv_settings.spv_template_id | Added | bigint | yes | — | provenance |
| .target_company | Added | string 100 | yes | — | list and card; from IO company |
| .structure | Added | string 20 | no | "llc" | llc, series_llc |
| .formation_state | Added | string 2 | yes | "DE" | filings later |
| .ein | Added | string (encrypted) | yes | — | tax id |
| .exemption | Added | string 6 | no | "506b" | 506b, 506c |
| .ic_exemption | Added | string 4 | no | "3c1" | 3c1, 3c7 |
| .max_investors | Added | int | yes | 100 | cap; nil = none |
| .default_unit_type | Added | string 40 | no | "Member" | matches commitment limit |
| .fund_close_name | Added | string 40 | no | "First Close" | `fund_close` is required on commitments |
| spv_templates.entity_id, name | Added | bigint, string 100 | no | — | unique per firm |
| spv_templates settings columns | Added | as above | as above | as above | defaults to copy |
| .market | Added | string 2 | yes | "us" | copied to fund |
| .folio_id_prefix | Added | string 10 | yes | "F-" | matches fund limit |
| .management_fee, setup_fee, carry | Added | decimal 24,8 | no | 0 | same type as fund_unit_settings |
| .source_fund_id | Added | bigint idx | yes | — | document templates |
| .archived | Added | boolean | no | false | hide, never delete |
| spv_conversions.investment_opportunity_id | Added | bigint idx | no | — | source |
| .active_io_id | Added | bigint unique | yes | — | idempotency |
| .fund_id | Added | bigint idx | yes | — | result |
| .spv_template_id, user_id | Added | bigint | no | — | input, actor |
| .fund_name, commitment_date | Added | string 255, date | no | — | job inputs |
| .status | Added | string 10 | no | "pending" | lifecycle |
| .error_message | Added | string 500 | yes | — | shown on failure |
| .completed_at, undone_at, undone_by_id | Added | datetime, bigint | yes | — | history |
| spv_conversion_lines.spv_conversion_id, expression_of_interest_id | Added | bigint, unique pair | no | — | one per EOI |
| .investor_id, investor_kyc_id, capital_commitment_id | Added | bigint | kyc yes | — | what was used and made |
| .amount_cents | Added | decimal 20,2 | no | 0 | as committed |
| *.entity_id on all new tables | Added | bigint idx | no | — | tenant scope, readonly |

**Migration safety:** `funds` is small; two nullable columns, no backfill. New tables only. Reversible. Update `schema.rb` and `schema_test.rb` by hand-added diff (local migrate drift). The working tree already has uncommitted schema changes from other work: do not sweep them in.

**Reviewer checks**
- [ ] Every column justified; limits match validations
- [ ] Unique indexes back the uniqueness rules

## Method Contracts

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `SpvFactory.call` | template:, name:, currency:, target_company:, user: | Result(fund, errors) | — | creates fund, setting, unit setting, documents | no; caller's transaction |
| `SpvConversionPlan.build` | io:, template:, fund_name:, commitment_date: | plan (rows, excluded, blockers, warnings, total_cents) | — | none | yes |
| `SpvConversionRun.call` | conversion | boolean | re-raises unexpected | SPV, commitments, lines, status | yes: pending only |
| `SpvConversionUndo.call` | conversion, user: | Result(ok, error) | — | destroys, status undone | yes: completed only |
| `InvestmentOpportunity#spv_converted?` | — | boolean | — | none | yes |

**Reviewer checks**
- [ ] No failure path leaves status pending
- [ ] A retry creates nothing twice

## Controllers, Params and Responses

| Action | Permitted params | Policy | Success | Failure |
|---|---|---|---|---|
| `SpvTemplatesController#create/update` | name, market, structure, formation_state, exemption, ic_exemption, max_investors, default_unit_type, fund_close_name, folio_id_prefix, management_fee, setup_fee, carry, source_fund_id, archived | `create?` / `update?` | redirect | 422 |
| `SpvsController#create` | spv_template_id, name, target_company, ein | `create?` | redirect to fund | 422 |
| `SpvConversionsController#new` | spv_template_id, fund_name, commitment_date | `create?` | plan frame | message |
| `#create` | same | `create?` | redirect to status | 422 preview with blockers |
| `#show` | — | `show?` | status frame | — |
| `#destroy` | — | `destroy?` | redirect to IO, flash | alert with reason |

- Policies: `create?` = `enable_spv` and company_admin and `InvestmentOpportunityPolicy#update?` (conversion) and `FundPolicy#create?` for a new fund of the firm. `destroy?` = same without IO state, plus `FundPolicy#update?`.

**Reviewer checks**
- [ ] No action without `authorize` / `policy_scope`
- [ ] No ownership fields permitted
- [ ] Breadcrumbs on every page

## Queries and Indexes

| Where | Query shape | Index | Rows | Preload |
|---|---|---|---|---|
| Plan | approved EOIs of IO, allocation > 0, order id | eoi io_id | ≤ 500 | investor, kyc, user roles |
| Plan RM lookup | investors where entity_id and investor_name in (…) | investors entity | ≤ 500 | match email in Ruby |
| Plan KYCs | `InvestorKyc.where(entity_id:, investor_id: ids)` select id, investor_id, verified | investor_id | ≤ 1000 | — |
| Undo money check | `CapitalRemittancePayment.where(fund_id:).exists?`; `capital_commitments.where("collected_amount_cents > 0").exists?` | fund_id | — | — |
| Undo other records | `fund_units`, `account_entries`, `capital_distributions`, commitments not in lines: `exists?` | fund_id | — | — |
| SPVs list | `policy_scope(Fund).where(vehicle_type: "spv")` | new index | ≤ 200 | spv_setting; grouped count |

**Reviewer checks**
- [ ] All `exists?`, no loading of `account_entries`
- [ ] Features clean under Prosopite

## Transactions, Locking and Concurrency

| Operation | Transaction | Lock | Race prevented | Key |
|---|---|---|---|---|
| Confirm | insert conversion | unique index | double submit (`RecordNotUnique` → show existing) | active_io_id |
| Run | all records, `requires_new` | conversion row | two workers | status pending |
| Undo | checks + destroys | fund row, then conversion row | payment arriving mid-undo | status completed |
| Stale pointer | before insert, null `active_io_id` of a completed conversion whose fund is deleted | — | support-deleted SPV | — |

- A payment import does not lock the fund row: re-run the money check inside the undo transaction immediately before destroying.

**Reviewer checks**
- [ ] No mail or HTTP inside the transaction; jobs deferred
- [ ] Same lock order everywhere

## Background Jobs

| Job | Queue | Trigger | Retry | Discard on | Guard | Timeout |
|---|---|---|---|---|---|---|
| `SpvConversionJob` | default | confirm, or "Retry" on a stale pending | none | RecordNotFound | row lock + status | default |

**Reviewer checks**
- [ ] Running twice is harmless
- [ ] No cron entry needed

## External Integrations

N/A — none.

## Error Mapping and Logging

| Case | Raised in | User sees | Logged |
|---|---|---|---|
| Blocker at run | plan | "SPV was not created: …" | info with conversion id |
| Invalid record | run | investor name + messages | warn |
| Unexpected | run | "SPV was not created. Nothing was saved." | error reporter, entity and conversion ids |
| Undo refused | undo | rule message | info |

**Reviewer checks**
- [ ] No silent rescue

## Security Review

| Concern | Decision |
|---|---|
| Authorization | per action as above |
| Tenant isolation | scopes by entity; same-firm validation on source fund, template, IO |
| Secrets | `encrypts :ein`; show last 4 |
| Sanitisation | ERB escaping; popups via `tag` |
| Mass assignment | lists above |

**Reviewer checks**
- [ ] Another firm cannot reach any record by URL or forged post

## Configuration and Rollout

| Item | Value |
|---|---|
| Env vars | none new (encryption keys exist) |
| Feature flag | entity `enable_spv`, off |
| Cron | none |
| Deploy order | migrate, code, switch flag |
| Rollback | switch flag off; SPVs remain ordinary funds |

- With the flag off, `spv_converted?` still freezes IOs already converted (data rule, not UI).

**Reviewer checks**
- [ ] Safe with the feature unused

## Test Plumbing

| Feature file | Fixtures | Factories | New steps |
|---|---|---|---|
| `features/funds/spv/spv_vehicle.feature` | a docx template | `spv_template` | templates, new SPV |
| `spv_preview.feature` | — | IO, EOI (existing) | allocated IO |
| `spv_conversion.feature` | — | payment, units | run jobs, undo |
| `features/security/spv_tenant_isolation.feature` | — | second entity | reuse `browser_submit` |

## Pattern Conformance

| Class | Pattern | Public interface | Modelled on |
|---|---|---|---|
| SpvFactory, Plan, Run, Undo | service | `.call` / `.build` | `InvestorOnboard` |
| SpvConversionJob | job | `perform(id)` | fund jobs |
| Policies | Pundit | `create?` etc. | `FundPolicy` delegation |
| SpvSetting | settings model | associations | `EvergreenFundSetting` |

## Security Detail

| Action / job | Policy method | Loaded through | Params | Tenant check | Scenario |
|---|---|---|---|---|---|
| templates CRUD | `SpvTemplatePolicy` | policy_scope | list above | source fund same firm | X4, X7 |
| new SPV | `SpvPolicy#create?` | templates scope | list above | template scope | X9 |
| preview / confirm | `SpvConversionPolicy#create?` | IO via scope | list above | IO and template same firm | X6–X9 |
| status / undo | `#show?` / `#destroy?` | policy_scope | none | entity | X7, X9 |
| job | `#create?` again | by id | — | entity of conversion | E13 |

| Item | Helper / rule | File | Covered by |
|---|---|---|---|
| 16 Endpoint | policy refusals | IO and EOI policies | X16, X17 |
| 21 PII | `encrypts`, `filter_parameters /\Aein\z/i`, DevPiiScrubber | initializer, model | H4 |
| 24 Switch-on | `enable_spv` | post-deploy | X6 |

## Project Rules Checklist

| Rule | Applies? | How |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `exists?` / `none?` |
| SQL dedup, batch | Applies | `distinct.count(:investor_id)`, `find_each` |
| `account_entries` hygiene | Applies | `exists?` only |
| Dates via `l`, date inputs via `date_field` | Applies | preview and card |
| Entity scope + Pundit | Applies | above |
| MCP ontology | N/A | no ransackable change |
| Cucumber only, random TEST_ENV_NUMBER | Applies | tasks |
| rubocop on own files | Applies | tasks |
| No N+1; screens copy references | Applies | design budget and standards |
| Inline comments with H/E/X IDs | Applies | tasks |

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
