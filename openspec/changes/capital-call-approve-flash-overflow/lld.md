# Capital Call Approve — No Error Page on Long Warnings — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/funds/capital-call-journey/spec.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This adds to [design.md](design.md); it links rather than repeats.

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

- **Limit of 500 characters** on all three Approve flashes. Is it comfortably below 4 KB once encrypted, with
  other session keys present? See [Controllers, Params and Responses](#controllers-params-and-responses).
- **Name-level `distinct`**, not investor-id-level: two investors with the same display name show once
  ([design D1](design.md#d1-shorten-the-missing-notices-list-at-its-source)).
- **Subscribers list loses its `LIMIT 10`** so the shared helper can count the overflow. Acceptable
  for ≤ a few hundred investors? See [Queries and Indexes](#queries-and-indexes).
- **The blocked path is bounded too**, although today's default rules can't make it long. Only an entity
  override can ([design D3](design.md#d3-bound-every-approve-flash-to-500-characters)).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ③ Name lists | `app/packs/funds/capital_calls/services/capital_call_rule_context_provider.rb` | Modified | Dedupe, sort and cap `remittances_without_notices`; add `capped_names`; move `MAX_NAMES_IN_MESSAGE` above `private` |
| ⑤ Message after Approve | `app/packs/funds/capital_calls/controllers/capital_calls_controller.rb` | Modified | `APPROVE_FLASH_LIMIT = 500`; truncate the 3 flashes in `approve` |
| Tests | `features/core/validation_rule_engine.feature` | Modified | E1-E4 |
| Tests | `features/step_definitions/validation_rules.rb` | Modified | 2 Givens + 1 Then |
| Tests | `features/fund/capital_call_approve_long_warnings.feature` | New | H1, H2, X1-X3 |
| Tests | `features/step_definitions/capital_call_approve_long_warnings_steps.rb` | New (only if existing steps don't cover it) | override + flash-length steps |

**Reviewer checks**
- [ ] Only the two app files above change; nothing in `core/validation_rules`
- [ ] New feature/step file names don't already exist (checked: `capital_call_approve_long_warnings.feature` is free)

---

## Schema Detail

N/A — no tables or columns change.

---

## Method Contracts

**`CapitalCallRuleContextProvider`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#call(record:, entity:, params: {})` | CapitalCall, Entity, Hash | Hash with 3 keys (unchanged shape) | — | Reads only | Yes |
| `#remittances_without_notices(ids)` (private) | Array<Integer> | `nil` or String ≤ 10 names + optional `" and N more"` | — | Reads only | Yes |
| `#investors_without_notification_subscribers(call)` (private) | CapitalCall | unchanged output | — | Reads only | Yes |
| `#capped_names(names)` (private) | Array<String>, already sorted and unique | `"A, B, C"` or `"A, …, J and N more"` | — | None | Yes |
| `MAX_NAMES_IN_MESSAGE` | — | `10` (public constant, above `private`) | — | — | — |

Query shape for the missing-notices names:

```ruby
CapitalRemittance.where(id: missing_ids).order(:investor_name).distinct.pluck(:investor_name)
```

**`CapitalCallsController`** (Controller)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#approve` | params `id`, `force_save` | redirect with flash ≤ `APPROVE_FLASH_LIMIT` | — | Approves via `CapitalCallApproval` (unchanged) | No (unchanged) |
| `APPROVE_FLASH_LIMIT` | — | `500` | — | — | — |

**Reviewer checks**
- [ ] `capped_names` output for 10 names has no "more"; for 11 it says "and 1 more"
- [ ] `investors_without_notification_subscribers` output is byte-identical to before for the existing scenarios

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `CapitalCallsController#approve` (POST) | none (unchanged) | `approve?` via `set_capital_call` (unchanged) | redirect `capital_call_url`, `notice: notice.truncate(500)` | blocked: `alert: result.errors.to_s.truncate(500)`; failed: `alert: "Call not approved: …".truncate(500)` |

- `result.errors` can be nil on the blocked path only if no blocker fired, which can't happen (`blocked`
  implies blockers). `.to_s` guards anyway.
- Size check: 500 chars of UTF-8 (Indian names, mostly ASCII) is ≤ ~1,000 bytes. After Marshal/JSON +
  AES-GCM + base64 (× ~1.37) it is ≤ ~1,400 bytes, plus ~600 bytes of other session data, which is well
  under 4,096.

**Reviewer checks**
- [ ] No action without `authorize` (unchanged)
- [ ] All three flash writes in `approve` go through the limit; no fourth one is added
- [ ] The JSON branches are untouched

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `remittances_without_notices` | `capital_remittances WHERE id IN (…) ORDER BY investor_name` + `DISTINCT` | PK | ≤ 500 | single pluck |
| `investors_without_notification_subscribers` | `investors WHERE id IN (…) ORDER BY investor_name` (no `LIMIT`) | PK | ≤ 500 | single pluck |

**Reviewer checks**
- [ ] Query count for `evaluate` and `approve` is unchanged (no new query, only modified ones)
- [ ] No query inside a loop
- [ ] Phase features clean under `PROSOPITE=1`

---

## Transactions, Locking and Concurrency

N/A — no new writes. The approval save is unchanged and completes before the flash is built.

---

## Background Jobs

N/A — no jobs. `CapitalCallsBulkActionJob` is unchanged and writes no flash.

---

## External Integrations

N/A — none.

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `ActionDispatch::Cookies::CookieOverflow` | Cookie middleware after `approve` | Prevented by the 500-char limit | Call page (no error) | No longer raised from Approve |

**Reviewer checks**
- [ ] No `rescue CookieOverflow` is added; the fix prevents the error rather than hiding it

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Unchanged: `approve?` |
| Tenant isolation | Provider reads only this call's remittances / investors |
| Secrets | N/A |
| Input / output sanitisation | Flash and dialog render paths unchanged; no `html_safe` added |
| Mass assignment | No params added |

**Reviewer checks**
- [ ] A user from another entity cannot reach any record through any route, job or MCP tool (unchanged)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | None |
| Cron / schedules | None |
| Deploy order | Code only |
| Rollback | Revert the commit; no data to clean up |

**Reviewer checks**
- [ ] Safe to deploy and roll back at any time

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/core/validation_rule_engine.feature` | none | `:investor`, `:entity`, `:capital_commitment`, `:capital_remittance` | `the capital call has {int} remittances without a generated notice for investor {string}`; `the capital call has remittances without a generated notice for {int} investors`; `the rule {string} message includes {string} exactly once` |
| `features/fund/capital_call_approve_long_warnings.feature` | none (Redis up) | as above + `:validation_rule_override` (or direct create) | an override with long `message_override` / blocker `severity_override`; `the flash message is at most {int} characters`; a direct `POST approve` with `force_save=1` for X3 |

- Bulk investors need their own `investor_entity` (`FactoryBot.create(:entity)`). Sharing the GP
  entity trips the "Primary email has already been used" validation.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `CapitalCallRuleContextProvider` | Service (context provider) | funds/capital_calls | `#call` (unchanged) | other `*RuleContextProvider`s |
| `CapitalCallsController` | Controller | funds/capital_calls | `#approve` (unchanged) | `#reminder` flashing a headline |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `CapitalCallsController#approve` (unchanged) | `approve?` | `set_capital_call` | none | existing | existing approve features |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13-24 | N/A — no stored paths, file names, hosts, tokens, events, PII columns or new front end | — | — |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | Only arrays from `pluck` are tested |
| Dedup in SQL (`distinct.pluck`), batch bulk operations | Applies | `order(:investor_name).distinct.pluck` |
| Select only needed columns on `account_entries` | N/A | not touched |
| Screen dates via `l(...)` | N/A | no dates |
| Date inputs | N/A | no inputs |
| Every query entity-scoped; Pundit on every action | Applies | scoped via the call's own ids; `approve?` unchanged |
| MCP tool surfaces via ontology YAML | N/A | no MCP change |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | tasks use it; single worker |
| `bundle exec rubocop` clean | Applies | including `Lint/UselessConstantScoping` fix |
| No query inside a row loop; clean under `PROSOPITE=1` | Applies | no loops added |
| Screens copy the reference screen | N/A | no layout change |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
