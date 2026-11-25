# KPI Report Status Fix — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This document records the implementation-level decisions
> a reviewing developer must check.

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

- Two code changes: (1) `resolve_status_transition` in the controller — adds a fund-workflow branch and an ordinal guard; (2) `reopen_for_portco!` in the model — changes the target status from `draft_saved` to `link_sent`. See [Method Contracts](#method-contracts).
- No schema changes, no new files, no new jobs, no UI changes.
- One new query per save: `kpi_files.any?` — an EXISTS on an indexed column, sub-millisecond.
- Risk: accidentally affecting the portco workflow's save transitions. Mitigation: the fund branch is gated on `!enable_portco_upload`.
- The reopen change is safe: `SendPortcoNotification` already overwrites to `link_sent` — we just make it explicit.

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| Controller | `app/packs/startups/kpis/controllers/kpi_reports_controller.rb` | Modified | `resolve_status_transition` method (lines ~800-808) — add fund-workflow branch and forward-only guard |
| Model | `app/packs/startups/kpis/models/kpi_report.rb` | Modified | `reopen_for_portco!` method (line ~148) — change target status from `draft_saved` to `link_sent` |
| Test | `features/startups/kpi_report_status.feature` | New | Cucumber scenarios for both fund and portco workflow status transitions (H1-H4, E1-E4, X1) |

**Reviewer checks**
- [x] Every class in the design's class diagram has a file here, and nothing here is missing from it
- [x] Files follow the pack layout (`app/packs/<domain>/<sub_domain>/...`) and Packwerk boundaries

---

## Schema Detail

N/A — no schema changes. The existing `kpi_reports.status` column (string, default "shell_created", not null, indexed) is unchanged.

---

## Method Contracts

**`KpiReportsController`** (Controller)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `resolve_status_transition(submit_action)` | `submit_action` — string, "final" or nil | Hash: `{ status: '...' }` or `{}` | None | None (pure decision) | Yes — same inputs always produce same output |

**New logic for `resolve_status_transition`:**

```
Input: submit_action, @kpi_report (current report state)

1. If submit_action == 'final':
     → return { status: 'submitted', submitted_at: Time.current }
     (bypass ordinal guard — portco submit is always valid)

2. Compute proposed_status:
   - If !@kpi_report.enable_portco_upload (fund workflow):
     - If @kpi_report.kpi_files.any? → proposed = 'submitted'
     - Else → return {} (no status change — still a shell)
   - Else (portco workflow):
     - If status is shell_created or link_sent → proposed = 'draft_saved'
     - Else → return {} (no change)

3. Ordinal guard:
   - current_ordinal = KpiReport.statuses.keys.index(@kpi_report.status)
   - proposed_ordinal = KpiReport.statuses.keys.index(proposed)
   - If proposed_ordinal < current_ordinal → return {} (would regress)
   - Else → return { status: proposed }
```

**Key details:**
- `KpiReport.statuses.keys` returns `["shell_created", "link_sent", "draft_saved", "submitted", "reviewed"]` — the enum declaration order, which matches the lifecycle
- `kpi_files` is an association scope on `documents` where `tag = 'kpi_file'` — already defined on the model
- The guard ensures that re-saving a "submitted" report never regresses it to "draft_saved" or "shell_created"

**`KpiReport`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `reopen_for_portco!(entity_id, actor:)` | `entity_id` — integer, `actor:` — User | void | None | Sets status to `link_sent`, clears `submitted_at`/`import_status`/`fund_notified_at`, re-sends portco notification, journey undo | No — sends email each time |

**Change:** Line ~148 in `update_columns` call: `status: 'draft_saved'` → `status: 'link_sent'`

**Why this is safe:** `SendPortcoNotification#enable_self_reporting` (called on line 150) checks `unless model.status_submitted? || model.status_reviewed?`. Since we now set `link_sent` (not submitted/reviewed), the guard passes and the service sets `link_sent` + `link_sent_at` again — idempotent. The end state is identical to the current behaviour; we just make the intermediate state correct too.

**Reviewer checks**
- [x] Every raised error is handled by a caller or listed in Error Mapping
- [x] Anything a retry can repeat is idempotent

---

## Controllers, Params and Responses

No new controller actions. The existing `update` action is unchanged — only its private helper `resolve_status_transition` is modified.

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `KpiReportsController#update` (unchanged) | Existing permitted params (no change) | `update?` (unchanged) | Redirect to edit / turbo_stream | 422 + form errors |

**Reviewer checks**
- [x] No action without `authorize` / `policy_scope`
- [x] Permitted params can't set `entity_id`, `user_id` or other ownership fields
- [x] Status set programmatically, not from user params

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `resolve_status_transition` | `@kpi_report.kpi_files.any?` → `SELECT 1 FROM documents WHERE documentable_type='KpiReport' AND documentable_id=? AND tag='kpi_file' LIMIT 1` | `index_documents_on_documentable` (composite) | 0-10 | N/A — EXISTS query, single report |

**Reviewer checks**
- [x] Every query is scoped by entity_id, or explains why not — `kpi_files` is scoped by report id which is already entity-scoped
- [x] No N+1 on list pages — this runs once per save, not in a loop
- [x] No unbounded loads

---

## Transactions, Locking and Concurrency

N/A — no new multi-row writes or concurrency concerns. The `update!` call is a single-row write in the existing transaction.

---

## Background Jobs

N/A — no new jobs. The existing `ImportKpiWorkbookJob` is unaffected.

---

## External Integrations

N/A — no external API calls.

---

## Error Mapping and Logging

N/A — no new error modes. The method returns a hash; it cannot raise.

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Unchanged — `authorize @kpi_report` already in update action |
| Tenant isolation | Unchanged — report loaded via entity-scoped `set_kpi_report` |
| Secrets | N/A |
| Input / output sanitisation | N/A — status value is a constant string, not user input |
| Mass assignment | Unchanged — status set programmatically in controller, not from params |

**Reviewer checks**
- [x] A user from another entity cannot reach any record through any route — unchanged, existing scoping

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | None — this is a bug fix |
| Cron / schedules | None |
| Deploy order | Code only — no migration |
| Rollback | Revert the commit — no data cleanup needed |

**Reviewer checks**
- [x] Safe to deploy with the feature unused, and safe to roll back

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/startups/kpi_report_status.feature` | None | Existing KPI report factory | May need: `Then the kpi report status should be {string}` if not already defined |

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `KpiReportsController` | Controller | `startups/kpis` | `#update` (existing, unchanged) | Self — modifying existing private method |
| `KpiReport` | Model | `startups/kpis` | `#reopen_for_portco!` (existing, modified) | Self — changing one constant in existing method |

## Security Detail

No new actions, jobs, AI calls, uploads, or tokens. The only change is to a private method inside an existing authorized action.

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `KpiReportsController#update` (existing) | `update?` | `set_kpi_report` (entity-scoped) | Existing (unchanged) | entity_id from current_user | Existing scenarios |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | Using `kpi_files.any?` (not `present?`) |
| Dedup in SQL, batch bulk operations | N/A — single record operation | — |
| Select only needed columns for large loads | N/A — no large loads | — |
| Screen dates via `l(...)` | N/A — no date rendering | — |
| Date inputs use `f.date_field` | N/A — no form changes | — |
| Every query entity-scoped; Pundit authorize on every action | Applies | Existing `authorize` and entity scope unchanged |
| MCP tool surfaces changed only via ontology YAML | N/A — no MCP changes | — |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | New feature file uses Cucumber |
| `bundle exec rubocop` clean | Applies | Will verify after implementation |
| No query inside a row loop | Applies | `kpi_files.any?` runs once per save, not per row |
| Screens copy reference screen in design.md Screen standards | N/A — no screen changes | — |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
