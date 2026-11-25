# Integration Showcase: Low-Level Design

> **Audience:** reviewing developer. **Companions:** [Design](design.md) · [Tasks](tasks.md)

## Review Summary

- The seed uses `CapitalCommitmentCreate` and the KYC pattern from `lib/tasks/support/ops_demo_entity.rb` (`approved_kyc`, `quietly`).
- Runs persist step results as JSON; one active run per `[entity_id, scenario_key]`.
- Jobs are drained inline for the showcase connection only.

## File Map

| File | New / Modified | Responsibility |
|---|---|---|
| `db/migrate/…_create_integration_showcase_tables.rb` | New | two tables |
| `app/packs/integrations/showcase/models/integration_showcase.rb`, `integration_showcase_run.rb` | New | seed record, runs |
| `app/packs/integrations/showcase/services/integration_showcase/seed.rb` | New | seed |
| `app/packs/integrations/showcase/services/integration_showcase/catalogue.rb`, `runner.rb`, `step.rb` | New | runner |
| `app/packs/integrations/showcase/services/integration_showcase/scenarios/*.rb` | New | one class per scenario |
| `app/packs/integrations/showcase/controllers/integration_showcase_scenarios_controller.rb` + views | New | tab |
| `config/application.rb` | Modified | `showcase` view path |
| `features/integrations/showcase.feature`, `features/security/integrations_showcase.feature`, steps | New | tests |

## Schema Detail

| Table | Column | Type | Null | Notes |
|---|---|---|---|---|
| integration_showcases | entity_id | bigint | no | unique |
| | data | json | no | ids of seeded records |
| | prepared_by_id | bigint | yes | FK users |
| integration_showcase_runs | entity_id | bigint | no | FK |
| | scenario_key | string(60) | no | catalogue key |
| | status | string(10) | no | ready / running / passed / failed |
| | current_step | integer | no | default 0 |
| | context, step_results | json | no | default {} / [] (model) |
| | started_by_id | bigint | yes | FK users |
| | started_at, finished_at | datetime | yes | |

## Method Contracts

| Method | Returns | Notes |
|---|---|---|
| `Seed#call` | `IntegrationShowcase` | idempotent; `WithValidationRules.skip`, `quietly` |
| `Catalogue.all` / `.fetch(key)` | scenario classes | fixed hash |
| `Scenario#available?` / `#ready_checks(entity)` | bool / `[{ok, label, fix}]` | |
| `Runner.start!/step!/run_all!/reset!` | run | `run.with_lock` on step |
| `Step#perform(ctx)` / `#check(ctx)` | ctx updates / `{ok, caphive, vendor, links, expected, got}` | |

## Transactions, Locking and Concurrency

| Operation | Lock | Race |
|---|---|---|
| step! | `run.with_lock` | double click running a step twice |
| seed | `integration_showcases` unique entity_id | two prepares |

## Security Detail

| Action | Policy | Loaded through |
|---|---|---|
| tab, prepare, step, run_all, reset | `IntegrationSimulatorPolicy#simulate?(entity)` | entity by id; runs scoped by entity |

## Project Rules Checklist

| Rule | Applies? | How |
|---|---|---|
| GET read-only | Applies | tab GET only reads; all runner actions POST |
| Batch bulk work | Applies | seed in one pass, `find_each` where reading |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | |
| Dates | Applies | scenario dates via `l(...)` |

## Sign-off

| Reviewer | Date | Decision |
|---|---|---|
| | | |
