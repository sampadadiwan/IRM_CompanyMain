# Capital Call Journey Fixes — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Business rules](business-rules.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This document adds to [design.md](design.md); it links to its
> diagrams and decisions rather than repeating them.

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

- **The engine's stale branch now runs first for checks with `reviewable_failures`.** This is the only ordering change in `judge_system`; every other check keeps today's order. See [Method Contracts › WorkflowEvaluator](#method-contracts) and design [D5](design.md#d5-checks-may-name-a-refresh-action-for-stale-steps).
- **`WorkflowAcknowledge` gains a system-step path that reads `reviewable` from the stored `step_results`**, not from a fresh check run. See [Transactions](#transactions-locking-and-concurrency) and design [D2](design.md#d2-a-review-is-a-workflowactorresponse-on-the-system-step).
- **The lapse rule uses strict `>` on `responded_at` vs `changed_at` (newest remittance `created_at`)**, so a same-second tie lapses the review (business rules E9).
- **The approve partial is passed into the shared panel by each type's `_journey` wrapper** (`approve_partial:` local), so `core/workflow_templates` never names a `funds/maker_checker` view. This refines design D8 without changing it.
- **`Result` gains three members** (`reviewable`, `changed_at`, `approval_step`). Every existing factory must set defaults, so other checks' stored results stay byte-identical (only non-nil keys are merged into step results).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ② Check | `app/packs/core/workflow_templates/workflow_checks/result.rb` | Modified | `reviewable`, `changed_at`, `approval_step` members; `fail(...)` keywords |
| ② Check | `app/packs/core/workflow_templates/workflow_checks/base.rb` | Modified | `class_attribute :reviewable_failures` (false); `#refresh_action(record)` → nil |
| ② Check | `app/packs/funds/capital_calls/workflow_checks/capital_call/create_remittances.rb` | Modified | reviewable fail, `changed_at`, Generate action, `refresh_action`, help text |
| ② Check | `app/packs/funds/capital_calls/workflow_checks/capital_call/support.rb` | Modified | `GENERATE_REMITTANCES_BTN` constant |
| ② Check | `app/packs/funds/capital_calls/workflow_checks/capital_call/approve_call.rb` | Modified | `approval_step: true` on the failing result |
| ② Check | `app/packs/funds/capital_distributions/workflow_checks/capital_distribution/approve_distribution.rb` | Modified | `approval_step: true` on the failing result |
| ①/② Model | `app/packs/funds/capital_calls/models/capital_call.rb` | Modified | `#missing_remittance_commitments` scope method |
| ③ Review | `app/packs/core/workflow_templates/services/workflow_acknowledge.rb` | Modified | system-step review path, note validation, archive-then-create |
| ③ Review | `app/packs/core/workflow_templates/controllers/workflow_instances_controller.rb` | Modified | `#acknowledge` passes `params[:note]` |
| ④ Engine | `app/packs/core/workflow_templates/services/workflow_evaluator.rb` | Modified | `judge_system` branches, `reviewed_failure`, stale refresh action, `review_note` |
| ⑤ Panel | `app/packs/core/workflow_templates/views/workflow_instances/_journey_panel.html.erb` | Modified | render review form, review note, approve partial |
| ⑤ Panel | `app/packs/core/workflow_templates/views/workflow_instances/_journey_review_form.html.erb` | New | toggle + textarea + Save |
| ⑤ Panel | `app/packs/funds/capital_calls/views/capital_calls/_journey.html.erb` | Modified | pass `approve_partial:` |
| ⑤ Panel | `app/packs/funds/capital_distributions/views/capital_distributions/_journey.html.erb` | Modified | pass `approve_partial:` |
| ⑥ Approval | `app/packs/funds/maker_checker/policies/maker_checker_policy_methods.rb` | Modified | `#approve_needs_role?` |
| ⑥ Approval | `app/packs/funds/maker_checker/views/maker_checker/_journey_approve_actions.html.erb` | New | Approve / greyed / Request approval for the viewer |
| ⑥ Approval | `app/packs/funds/maker_checker/services/maker_checker_notices.rb` | Modified (build, B3) | `checkers` memoised per request |
| ⑥ Approval | `app/packs/funds/maker_checker/models/approval_maker_cache.rb` | Modified (build, B3) | `checker_lists` per-request memo |
| ⑦ Generate | `config/routes/fund.rb` | Modified | `patch 'generate_remittances', on: :member` |
| ⑦ Generate | `app/packs/funds/capital_calls/controllers/capital_calls_controller.rb` | Modified | `#generate_remittances`; `set_capital_call` list |
| ⑦ Generate | `app/packs/funds/capital_calls/policies/capital_call_policy.rb` | Modified | `#generate_remittances?` |
| ⑦ Generate | `app/packs/funds/capital_calls/views/capital_calls/show.html.erb` | Modified | Actions item `#capital_call_generate_remittances_btn` with count |
| ⑧ Column | `app/packs/funds/capital_remittances/models/capital_remittance.rb` | Modified | `ADDITIONAL_COLUMNS`, `COLUMN_HELP` entry |
| ⑧ Column | `app/packs/funds/capital_remittances/decorators/capital_remittance_decorator.rb` | Modified | `#notification_sent` |
| Docs | `docs/user_guides/capital_calls_user_guide.md` | Modified | step 1 row, journey section, Actions list, FAQ |
| Tests | `features/fund/capital_call_journey_review.feature` | New | § 1, § 2 |
| Tests | `features/fund/capital_call_generate_remittances.feature` | New | § 3 |
| Tests | `features/fund/journey_approve_step.feature` | New | § 4 |
| Tests | `features/fund/capital_remittance_notification_sent_column.feature` | New | § 5 |
| Tests | `features/security/capital_call_journey_fixes_security.feature` | New | § 6 |
| Tests | `features/step_definitions/capital_call_journey_fixes_steps.rb` | New | new steps only |

**Reviewer checks**
- [ ] Every class in the design's [class diagram](design.md#class-diagram) has a file here, and nothing here is missing from it
- [ ] No file under `app/packs/core/` references a constant or partial path from `app/packs/funds/`
- [ ] The test file names were checked as unused before creation (they are, as of planning)

---

## Schema Detail

N/A — no tables or columns change. `step_results` (JSON) gains optional keys `reviewable`, `review_note`, `approval_step`. `workflow_actor_responses.note` (text) already exists.

**Reviewer checks**
- [ ] `db/schema.rb` and `db/schema_test.rb` are untouched by this change

---

## Method Contracts

**`WorkflowChecks::Result`** (Value, `Data.define`)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.fail` | `message:`, action keywords, `new_tab: false`, **`reviewable: false`**, **`changed_at: nil`**, **`approval_step: false`** | Result | — | none | Yes |
| `.pass` / `.confirmed` / `.review` | unchanged; new members default to `false` / `nil` | Result | — | none | Yes |

**`WorkflowChecks::Base`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.reviewable_failures` | — | Boolean (default `false`) | — | none | Yes |
| `#refresh_action(record)` | record | `nil` or `{label:, path:, target:}` | — | none | Yes |

**`WorkflowChecks::CapitalCall::CreateRemittances`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#call(call)` | CapitalCall | generated: `fail("K of N remittances created", reviewable: K>0 && N-K>0, changed_at: max created_at, action Generate)` or `pass`; upload: unchanged | — | read only | Yes |
| `#refresh_action(call)` | CapitalCall | `{label: "Recompute Call", path: call_path, target: RECOMPUTE_BTN}` | — | none | Yes |

**`CapitalCall`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#missing_remittance_commitments` | — | relation: `participating_commitments.where.not(id: capital_remittances.select(:capital_commitment_id))` | — | none | Yes |

**`WorkflowAcknowledge`** (Trailblazer operation)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call` | `instance:`, `step_position:`, `user:`, **`note: nil`** | result with `:errors` on failure | — | archive + create response (system steps); evaluate | No-op on repeat: the 2nd call finds the step not current |

Step order: `check_step` (acknowledge as today; system only if the stored result has `reviewable`) → `check_note` (system: `note.to_s.strip` 1..250) → `record_confirmation` (transaction: archive the step's active responses when system, create the response) → `evaluate`.

**`WorkflowEvaluator`** (Trailblazer operation, private methods)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `judge_system` | step, record, history | outcome hash | rescued by `judge` | none | Yes |
| `reviewed_failure` (new) | response, result | `{status: "passed", message: "Reviewed by <name>: <msg> — <note>", passed_since: responded_at, response:}` | — | none | Yes |
| `stale?` (new helper) | step, result, history | Boolean | — | none | Yes |

Outcome keys added only when set: `reviewable: true`, `review_note: "Mark reviewed is available after Recompute Call"`, `approval_step: true`.

**`MakerCheckerPolicyMethods`** (Policy mixin)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#approve_needs_role?` | — | `!record.approved && update? && !user.has_cached_role?(:approver) && !request_approval?` | — | none | Yes |

**`CapitalCallPolicy`**

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#generate_remittances?` | — | `update? && record.call_basis != "Upload"` | — | none | Yes |

**Reviewer checks**
- [ ] Every raised error is handled by a caller or listed in Error Mapping
- [ ] `Result.pass` and friends produce the same stored hash as before (no new keys when unset)
- [ ] `reviewable` is false for `created == 0` and for upload calls

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `WorkflowInstancesController#acknowledge` | `step_position` (int), `note` (string, read directly, not mass-assigned) | `show?` on instance + `update?` on workflowable (unchanged) | turbo_stream: replace the journey frame; HTML: redirect back, notice "Marked as reviewed." | turbo_stream: frame re-rendered + flash alert with `:errors`; HTML: redirect back with alert |
| `CapitalCallsController#generate_remittances` | none | `generate_remittances?` | redirect to call, notice "Generating remittances. You'll be notified when it finishes." | Pundit `NotAuthorizedError` → existing handler (redirect + "not authorised") |

**Reviewer checks**
- [ ] No action without `authorize` / `policy_scope`
- [ ] `note` is never passed to `update`/`assign_attributes` on any model
- [ ] `#acknowledge` keeps answering `format.turbo_stream` and `format.html` as today
- [ ] `generate_remittances` is added to `set_capital_call`'s `only:` list

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `CreateRemittances#generated` | `participating_commitments.count`; `missing_remittance_commitments.count` | `capital_commitments` fund/close indexes; `index_capital_remittances_on_capital_call_id` | 1 row each | none |
| `CreateRemittances` (fail) | `capital_remittances.maximum(:created_at)` | `index_capital_remittances_on_capital_call_id` | 1 | none |
| Actions confirmation | `@capital_call.missing_remittance_commitments.count` (only if `generate_remittances?`) | as above | 1 | none |
| Evaluator `History` | unchanged (one events query, one responses query per walk) | existing | ≤ few hundred | `includes(:actor)` (existing) |
| Approve partial | policy predicates read `preparer_entries` (memoised on the record) | `approval_makers` existing index | ≤ 10 | memo shared with the Actions menu |
| Grid column | none: reads the loaded row's `notification_sent` | — | page size | — |

**Reviewer checks**
- [ ] Every query is scoped by the call (and therefore its entity)
- [ ] No N+1 on the call page; the approve partial adds zero queries when the Actions menu has already asked
- [ ] Query-budget scenarios in [business rules](business-rules.md) (§ 1, § 4) assert "runs at most N database queries"
- [ ] The phase's features run clean under `PROSOPITE=1`

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Review (system step) | archive active responses + create response | `instance.lock!` inside the transaction | two reviewers at once both archiving and creating | step must be current; unique index on live `(instance, step, actor)` rows |
| Evaluation after a review | the evaluator's own transaction (after commit) | `instance.lock!` (existing) | concurrent tick | — |
| Generate Remittances | none in the request | — | double click | the job skips commitments that already have a remittance (`existing_commitment_ids`), on the `serial` queue |

**Reviewer checks**
- [ ] `WorkflowEvaluator` is never called inside `WorkflowAcknowledge`'s transaction
- [ ] No email or broadcast inside a transaction (the evaluator notifies after commit, as today)

---

## Background Jobs

| Job | Queue | Trigger | Retry / backoff | Discard on | Concurrency guard | Timeout |
|---|---|---|---|---|---|---|
| `CapitalCallJob` (`"Generate"`), reused | `serial` | Generate Remittances click | existing | existing | serial queue + existing-ids set | existing |

**Reviewer checks**
- [ ] A job that runs twice creates no duplicate remittance (E17)
- [ ] The acting user reaches the job (`ApplicationJob` `acting_user_id`), so the preparer log and audits name them

---

## External Integrations

N/A — no third-party calls.

**Reviewer checks**
- [ ] None

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `ActiveRecord::RecordInvalid` / `RecordNotUnique` on response create | `WorkflowAcknowledge#record_confirmation` | rescued → `ctx[:errors]` "This step has already been reviewed." | flash alert | none (expected) |
| Note blank / > 250 | `WorkflowAcknowledge#check_note` | `ctx[:errors]` "A reason is required (max 250 characters)." | flash alert | none |
| Check raises | `WorkflowEvaluator#judge` | existing rescue → `error` status | "Could not check this step — support has been notified" | `ErrorReport.notify` (existing) |
| `Pundit::NotAuthorizedError` | both actions | existing app handler | "not authorised" redirect | existing |
| Row failure in the job | `CapitalCallJob#create_remittances` | existing (`@progress[:failed]`) | finish notice with failed count | `Rails.logger.error` (existing) |

**Reviewer checks**
- [ ] No bare `rescue => e` added
- [ ] Error messages match [business rules](business-rules.md) X1–X5 exactly

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | `#acknowledge`: `show?` on instance + `update?` on the record (unchanged); `#generate_remittances`: `generate_remittances?` |
| Tenant isolation | the instance and call are loaded by existing `before_action`s through policy scopes; other firms get not-authorised / not-found |
| Secrets | none |
| Input / output sanitisation | the reason is plain text, rendered through ERB (escaped) in tooltips and history; never `html_safe` |
| Mass assignment | no model is updated from params; `note` is copied into a new response explicitly |

**Reviewer checks**
- [ ] A user from another entity cannot review or generate (X14, X15)
- [ ] An investor user cannot review (X16)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | none |
| Feature flag | none |
| Cron / schedules | none (the existing 15-minute evaluation picks up reviews) |
| Deploy order | code only |
| Rollback | revert the code; recorded reviews remain as active responses on system steps and are ignored by the old engine (it never reads responses on system steps) |

**Reviewer checks**
- [ ] Safe to deploy with the feature unused, and safe to roll back (old code ignores system-step responses)

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/fund/capital_call_journey_review.feature` | `CapitalCallJob` run inline (existing journey steps); time freeze for E9 | `:capital_call`, `:capital_commitment`, `:capital_remittance` | `When {user} marks "Create remittances" reviewed with reason {string}`; `Then the step {string} shows as reviewed by {user} with reason {string}`; `Then the journey panel shows {string}` (reuse if present) |
| `features/fund/capital_call_generate_remittances.feature` | jobs inline | as above | `When {user} confirms "Generate Remittances"`; `Then the Generate Remittances confirmation reads {string}` |
| `features/fund/journey_approve_step.feature` | maker-checker setting toggled per scenario | `:capital_distribution` | `Then the journey panel shows a greyed Approve with tooltip {string}`; reuse maker-checker request steps |
| `features/fund/capital_remittance_notification_sent_column.feature` | — | remittances with `notification_sent` | reuse grid column steps |
| `features/security/capital_call_journey_fixes_security.feature` | — | second entity (Southbank) | reuse "direct request" steps from `maker_checker_approval.feature` |

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `WorkflowAcknowledge` (modified) | Trailblazer operation | core/workflow_templates | `.call(instance:, step_position:, user:, note:)` | itself |
| `WorkflowEvaluator` (modified) | Trailblazer operation | core/workflow_templates | unchanged | itself |
| `CreateRemittances` (modified) | check service | funds/capital_calls | `#call`, `#refresh_action` | `ApproveNotices` |
| `CapitalCallsController#generate_remittances` (new action) | thin controller | funds/capital_calls | PATCH member | `#recompute_fees` |
| `_journey_approve_actions` (new partial) | view partial | funds/maker_checker | locals `record:` | call page approve block (`show.html.erb`) |
| `_journey_review_form` (new partial) | view partial | core/workflow_templates | locals `instance:, current:, frame_id:` | the panel's Mark reviewed button |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `POST /workflow_instances/:id/acknowledge` (system step) | `WorkflowInstancePolicy#show?` + record policy `update?` | existing `set_instance` (policy-scoped) | `step_position`, `note` | the instance's `entity_id` via policy | X12, X14, X16 |
| `PATCH /capital_calls/:id/generate_remittances` | `CapitalCallPolicy#generate_remittances?` | `set_capital_call` (policy-scoped) | none | `permissioned_employee?` (fund access) | X13, X15 |
| `CapitalCallJob "Generate"` | n/a (enqueued after authorize) | `CapitalCall.find(id)` (existing) | id only | acting user restored by `ApplicationJob` | H7 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13 Stored paths | key added to the `ADDITIONAL_COLUMNS` constant; `GridColumnOptions#allowed_key?` unchanged | `capital_remittance.rb` | E23 |
| 16 Enforce at the endpoint | same policy methods in the panel, the menu and the actions | `capital_call_policy.rb`, `maker_checker_policy_methods.rb` | X7, X13 |
| 17 Impersonation | `Current.user` (support person recorded by existing callbacks) | job / preparer log | — |
| 18 Second person on money | unchanged `approve?`; the panel only reflects it | `maker_checker_policy_methods.rb` | X9–X11 |
| 23 Front end | reason rendered with ERB escaping; no `innerHTML` | `_journey_panel`, `journey_helper.rb` | X4 |
| 14, 15, 19–22, 24 | N/A — no files, hosts, flags written, events, PII, emails or inbound | — | — |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | counts / `maximum` only; no relation `present?` |
| Dedup in SQL (`distinct.pluck`), batch bulk operations | Applies | `select(:capital_commitment_id)` subquery; job unchanged |
| Select only needed columns when loading many rows | Applies | no row loads in checks |
| Screen dates via `l(...)` | N/A | no new dates shown |
| Date inputs | N/A | none |
| Every query entity-scoped; Pundit on every action | Applies | both actions authorize; queries hang off the call |
| MCP tool surfaces via ontology YAML | N/A | no MCP change |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | five new features |
| `bundle exec rubocop` clean incl. `IRM/RelationBlankPresent` | Applies | run on modified files |
| No query inside a row loop; Prosopite clean | Applies | query budget rows |
| Screens copy design.md Screen standards | Applies | panel and Actions only; no new CSS |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
