# Compliance: trust, daily use and on-screen help — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Business rules](business-rules.md) · [Specs](specs/) · [Tasks](tasks.md)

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

## Review Summary

- **What was accepted** is one id, `approved_result_id`. Names are compared from two stored results — [Method Contracts](#method-contracts).
- **Reopen reasons reach the digest through `digest_notes`**, the existing one-off list, now holding text + fund + path. This avoids a "reopened on" column.
- **A standing record-time breach is read from the open item's `last_result`**, so dashboards need one extra query — [Queries](#queries-and-indexes).
- **Very long lists compare counts**, because names past 500 aren't stored (E11).
- **Approving carries the result the approver saw**. The server compares it with the newest one (E54).
- **Dropping a request sends its notice after commit**, so a rolled-back run tells nobody.

```mermaid
flowchart LR
    R["Tonight's result"] --> F["ComplianceFailures"]
    A["approved_result"] --> F
    F -- "new / worse / more" --> O["reopen! + digest note"]
    F -- "nothing" --> K["stays Explained"]
```

## File Map

Compliance paths are under `app/packs/funds/compliance/`.

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `services/compliance_check_evaluator.rb` | Modified | Writes `failures` for limit and per-group checks |
| ① | `services/compliance_document_check_query.rb`, `compliance_content_check.rb` | Read only | Rows mapped to `failures` by the evaluator |
| ① | `operations/compliance_run_operation.rb` | Modified | Preloads accepted results; record-time sweep; digest notes |
| ② | `services/compliance_failures.rb` | New | Rows, comparison |
| ② | `services/compliance_fix_links.rb` | New | Link per failing type, checked against access |
| ③ | `services/compliance_room.rb` | New | Room text and `close?` |
| ④ | `models/compliance_register_item.rb` | Modified | `needs_action`, `reopen!`, columns |
| ④ | `services/compliance_register_updater.rb`, `compliance_maintenance.rb` | Modified | Reopen rules, review dates, escalation |
| ④ | `app/packs/misc/events/services/fund_deadlines.rb` | Modified | Uses `needs_action` |
| ⑤ | `models/compliance_request.rb`, `services/compliance_request_submit.rb` | Modified | Review date, classification, `drop!` |
| ⑤ | `operations/compliance_request_decide.rb` | Modified | Stale, seen, reason checks |
| ⑤ | `services/compliance_request_effect.rb` | New | What a decision would change |
| ⑤ | `controllers/compliance_requests_controller.rb`, `policies/compliance_request_policy.rb` | Modified | `index`, `show`, scope |
| ⑤ | `views/compliance_requests/*` | New | List, review popup, decided stream |
| ⑥ | `services/compliance_needs_you.rb`, `views/compliance_home/_needs_you.html.erb` | New | Today's list |
| ⑦ | `services/compliance_digest.rb`, `jobs/compliance_digest_job.rb`, `services/compliance_notices.rb`, `notifiers/compliance_notifier.rb` | Modified | Per reader, links |
| ⑦ | `views/compliance_mailer/{digest,notice}.{html,text}.erb` | Modified | Linked lines |
| ⑧ | `services/compliance_help.rb`, `views/compliance_shared/{_page_guide,_guide_body,_guide_details,_meanings}.html.erb`, `app/javascript/controllers/help_popup_controller.js` (focus goes back to the button), `config/locales/compliance_help.en.yml` | New | Guides, meanings, popup words |
| ⑨ | `app/packs/ai/mcp_server/tools/*compliance*`, `ontology/compliance_*.yml` | New | Lookups |
| — | `lib/tasks/compliance.rake` | Modified | Backfill |
| — | `db/migrate/20270101100000_add_acceptance_to_compliance_register_items.rb` | New | Columns |

Help words get their own locale file, `compliance_help.en.yml`, because the glossary file is already 400+ lines. Keys stay under `compliance.help`.

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here
- [ ] Files follow the pack layout

## Schema Detail

**`compliance_register_items`** (existing): an acceptance must record what was accepted and until when.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `approved_result_id` | Added | bigint | — | yes | — | none, like `first_result_id` and `last_result_id`: it is only ever read from its item | Which names were accepted; blank until accepted |
| `review_on` | Added | date | — | yes | — | `idx_creg_review` | When to look again; blank for older ones |
| `reopened_reason` | Added | string | 12 | yes | — | — | `new_name`, `worse`, `review_due` |
| (`status`, `review_on`) | New index | — | — | — | — | `idx_creg_review` | 08:00 job without a scan |

**Migration safety:** small table; reversible; `db/schema.rb` and `db/schema_test.rb` both edited by hand; not run on the developer database from this branch.

**Reviewer checks**
- [ ] Each column has a reason
- [ ] The limit of 12 fits all three reasons
- [ ] Reversible

## Method Contracts

**`ComplianceFailures`** (service, no writes)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.new(result, check)` | result, check hash | instance | — | — | Yes |
| `#rows` | — | `Row(type, id, label, value, text, short, code)` | — | — | Yes |
| `#total` | — | full failing count | — | — | Yes |
| `#changes_since(accepted)` | result or nil | `Changes(new_rows, worse_rows, extra, reason, text)` or nil | — | — | Yes |

- No `failures` on either side → compares the worst figure, as today.
- Either list cut at 500 → compares counts; a longer count reopens (E11).
- Values are compared as displayed.

**`ComplianceRoom`** (service, no queries)

| Method | Returns |
|---|---|
| `.new(result, check)` | instance |
| `#text` | "₹2.50 cr left", "₹4.50 cr over", or nil |
| `#close?` | passes, maximum, limit above 0, figure ≥ 90% |
| `#why_none` | the tooltip when there is no room |

**`ComplianceRegisterItem`**

| Method | Side effects | Idempotent? |
|---|---|---|
| `.needs_action` | — | Yes |
| `#reopen!(reason, on:)` | status, reason, `fix_by`, clears `escalated_on`, inside `with_lock` | Yes: returns false unless explained |
| `#close!(...)` | also drops a waiting explanation | Yes |

**`ComplianceRequest#drop!(why)`**: pending → `dropped`, keeps why in `decision_note`, tells the maker after commit.

**`ComplianceRequestDecide.call(request:, decider:, decision:, note:, seen_result_id:)`**: `ctx[:error]` is one of "Already decided", "No longer needed", "Another approver must approve your request", "Say why you are rejecting this", "The names have changed. Look again".

**`ComplianceRequestEffect.new(request)`**: `#cards` (label, text, colour), `#still_needed?`.

**`ComplianceNeedsYou.new(user, items:, requests:, …)`**: `#rows` (≤ 8), `#total`.

**`ComplianceDigest.new(entity, date)`**: `#for_user(user)` → `Digest(summary, lines)`; facts are gathered once.

**`ComplianceResult.current_for(fund_pack_ids)`**: latest result per check, except a standing record-time breach wins.

**Reviewer checks**
- [ ] Every error above is shown to the user
- [ ] A repeated job changes nothing

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `ComplianceRequestsController#index` | `q`, `status`, `search`, `page` | `index?` + scope | Page, hub pane or grid frame | 403 |
| `#show` | `id` | `show?` + scope | `remote_modal`, or a page without a frame | 403 |
| `#create` | adds `payload[review_on]` | `create?` | Stream | Stream + message |
| `#approve`, `#reject` | `note`, `seen_result_id` | `approve?`, `reject?` | Stream: item or list row, flash | Stream + message |
| `ComplianceHomeController#help` | `page`, matched to a fixed list | `compliance_home, :index?` | `remote_modal` | 404, 403 |

**Reviewer checks**
- [ ] No action without `authorize`
- [ ] No status, approver or result id is taken from a form as a value to store

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| Run | accepted results by id | primary key | ≤ 30 per fund | One query per fund |
| `current_for` | grouped `MAX(id)` + open items with a record-time `last_result` | existing | ≤ 30 per fund pack | Two queries |
| Review dates | `status = explained AND review_on <= ?` | `idx_creg_review` | < 50 | `find_each` |
| Approvals list | requests for visible fund packs or their items | existing | 50 a page | Targets loaded in two queries |
| Digest | last and previous result per check | existing | ≤ 1,500 | Grouped |
| Fix links | which records still exist and open for this user | primary key | ≤ 500 ids | One query per type |

**Reviewer checks**
- [ ] No query inside a row loop
- [ ] Clean under Prosopite

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Reopen | item | `item.with_lock` | Run and 08:00 job together | status must be `explained` |
| Decide | request + target | `request.lock!`, then item | Double click; run closing at once | status must be `pending` |
| Close + drop | item + request | item, then request | Approving a closed item | `open_key` |

- Decide locks request then item; close locks item then request. To keep one order, decide locks the **item first** for explanations.

**Reviewer checks**
- [ ] Item before request everywhere
- [ ] No email inside a transaction

## Background Jobs

| Job | Queue | Trigger | Retry / backoff | Discard on | Concurrency guard | Timeout |
|---|---|---|---|---|---|---|
| `ComplianceScheduleJob` (changed) | `low` | hourly | As today | — | Reopen is idempotent | — |
| `ComplianceDigestJob` (changed) | `low` | 08:00 | As today | — | `last_digest_on` | — |

- 08:00 order: reassign → reopen reviews → escalate → version notices → digest.

**Reviewer checks**
- [ ] Review reopening runs before the digest

## External Integrations

N/A — nothing calls a third party.

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| Bad `failures` data | `ComplianceFailures` | Updater, per item | Item unchanged | Error with item id |
| `ActiveRecord::RecordNotUnique` | open item | Updater, as today | — | — |
| `Pundit::NotAuthorizedError` | controllers | App | Access Denied | As today |

**Reviewer checks**
- [ ] Logs carry ids, never names

## Security Review

| Concern | Decision |
|---|---|
| Authorization | `ComplianceBasePolicy` rules; requests scope narrowed to visible funds |
| Tenant isolation | `entity_id` + visible fund ids on every read |
| Secrets | None |
| Input / output sanitisation | ERB escapes names; popup words come from the locale file |
| Mass assignment | Only `reason`, `review_on`, `note`, `seen_result_id` (compared, never stored) |

**Reviewer checks**
- [ ] Another firm's user can't reach a request, help page or lookup

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | None; the existing Compliance switch applies |
| Cron / schedules | None added |
| Deploy order | Migration → code → `compliance:fill_accepted_results` before 02:00 |
| Rollback | Code rolls back safely; new columns are ignored by old code |

**Reviewer checks**
- [ ] Safe to roll back

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/funds/compliance/{accepted_breaches,approvals,room_left,failing_names,needs_you,on_screen_help}.feature` | `compliance_world.rb` | existing | `compliance_trust_steps.rb`, `compliance_daily_steps.rb`, `compliance_help_steps.rb` |
| `features/funds/compliance/notifications_digest.feature` | same | existing | added to the notice steps |
| `features/ai/mcp_server/mcp_compliance_tools.feature` | same | existing | `mcp_compliance_steps.rb` |
| `features/security/compliance_tenant_isolation.feature` | same | existing | added to the security steps |

- Setup rows are inserted directly, as today. The step under test drives the real screen.

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `ComplianceFailures`, `ComplianceRoom` | Service | compliance | above | `ComplianceWorkingSteps` |
| `ComplianceRequestEffect`, `ComplianceNeedsYou` | Service | compliance | above | `ComplianceNextSteps` |
| `ComplianceHelp` | Service | compliance | `.page(key, user:)` | `ComplianceHub` |
| `ListCompliance*Tool` | Tool | mcp_server | `execute` | `ListSideLetterObligationsTool` |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| Requests list, show, decide | `index?`, `show?`, `approve?`, `reject?` | `policy_scope` | above | firm + fund | X7, X8, X9 |
| Help | `compliance_home#index?` | fixed list | `page` | none stored | X15, X16 |
| Needs you | — | policy scopes | — | firm + fund | X14 |
| Fix links | target's own policy | ids from the result | — | firm | X13 |
| Lookups | `ComplianceAccess.viewer?` | policy scopes | ontology filters | firm + fund | X18, X19, X20 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 15 Hosts and URLs | Path stored; host added by the mail view | `compliance_mailer/digest` | H11 |
| 18 Second person | `check_decider` | `compliance_request_decide.rb` | E17, X6 |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `exists?` / `none?` |
| Dedup in SQL, batch bulk operations | Applies | Grouped SQL, `find_each` |
| `account_entries` column selection | N/A | Not read |
| Dates via `l(...)` | Applies | Screens and emails |
| Date inputs use `date_field_tag` | Applies | Review date |
| Every query entity-scoped; Pundit on every action | Applies | Above |
| MCP surfaces changed only via ontology YAML | Applies | Four files |
| Cucumber only; random `TEST_ENV_NUMBER` | Applies | All runs |
| rubocop clean | Applies | Own files |
| No query inside a row loop | Applies | Prosopite per phase |
| Screens copy their reference | Applies | One new CSS rule, approved in the design |

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| Owner (in chat) | 27/12/2026 | Design approved; "go ahead and code" | The LLD itself still needs a developer's review |

## As built

Where the code differs from the sections above:

| Topic | Planned | Built | Why |
|---|---|---|---|
| Stored `failures` | Every kind of check | Limit and per-name checks | Document and content checks already store their failing records |
| Approvals list | Standard grid | A plain table in the standard style, one per tab | Its fund is reached through each request's target, which the grid can't sort or filter on |
| Fund tab lines | In `ComplianceDashboard` | `ComplianceLines`, used by the tab and by `list_compliance_limits` | One set of rules for the screen and the assistants |
| "Requests I can decide" | In a helper | `ComplianceAccess.to_decide` | Shared by the menu count, Needs you and `list_compliance_requests` |
| A limit that can't be worked out | "Add it in Setup" | Opens the result | Setup can't supply it |
| Gold question records | Existing demo data | `JarvisComplianceDemo` adds them to Demo Capital's Fund VII | The demo firm had no compliance data |
| irm-rs | Matched in phase 5 | Not changed | This work was kept to one worktree |
