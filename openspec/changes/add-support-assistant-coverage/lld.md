# Support Assistant Coverage — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Business rules](business-rules.md) · [Spec](specs/) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Adds to [design.md](design.md); links rather than repeats.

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

- **The area map's switch for each existing lookup** is the decision most likely to be wrong: a wrong
  mapping silently removes lookups from live firms. See [Configuration and Rollout](#configuration-and-rollout)
  (the `mcp:area_check` report runs before Phase 1 ships) and design [card ②](design.md#-area-switches).
- **`McpToolRegistry.for` now filters by area**: `/mcp` clients lose lookups where an area is off. See
  [Method Contracts](#method-contracts).
- **Four policy scopes change screens too** (Task, Note, DealingDate, FinancialStatement). See
  [Queries and Indexes](#queries-and-indexes) and design [D6](design.md#d6-policy-gaps-fixed-in-the-policies).
- **`explain_remittance_fees` reads `json_fields`** (an `unavailable:` column) through a fixed key list
  only. See [Security Detail](#security-detail).
- **Fixed-filter lookups bypass Ransack**; their `where` is built from typed params only. See
  [Queries and Indexes](#queries-and-indexes).

---

## File Map

Paths below are relative to `app/packs/ai/mcp_server/` unless they start with `app/`, `lib/` or `features/`.

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① Catalogue | `services/mcp_ontology.rb` | Modified | `Entity#area`, `Tool#area`; raise `MissingArea` / `UnknownArea` at build |
| ① Catalogue | `ontology/*.yml` (29 existing) | Modified | Add `area:` (tool override for `explain_account_entry` stays in its own file) |
| ① Catalogue | `ontology/{deal,deal_investor,deal_activity}.yml` | New | Deal lookups |
| ① Catalogue | `ontology/{fund_nav,dealing_order,dealing_date,evergreen_terms}.yml` | New | Open-ended lookups |
| ① Catalogue | `ontology/{side_letter,side_letter_obligation}.yml` | New | Side-letter lookups |
| ① Catalogue | `ontology/{fee_rate,call_fee,remittance_fees}.yml` | New | Fee lookups |
| ① Catalogue | `ontology/{fund_ledger_journal,financial_statement}.yml` | New | Ledger and statement lookups |
| ① Catalogue | `ontology/{task,note,custom_notification}.yml` | New | Tasks, notes, templates |
| ② Area switches | `config/mcp_areas.yml` | New | Area → `user_flag` / `entity_flags` / `support_agent_flag` |
| ② Area switches | `services/mcp_areas.rb` | New | `open?`, `names`, boot validation |
| ③ Lookup list | `services/mcp_tool_registry.rb` | Modified | Area filter in `for`; 19 class names added to `TOOL_CLASS_NAMES` |
| ④ Lookups | `tools/application_mcp_tool.rb` | Modified | `self.area` → `ontology_tool.area` |
| ④ Lookups | `tools/support_tools/mcp_fixed_list_support.rb` | New | `fixed_list`, `date_window`, `capped_limit`, `cut_text` |
| ④ Lookups | `tools/deal_tools/{list_deals,list_deal_pipeline,list_deal_steps}_tool.rb` | New | Deal lookups |
| ④ Lookups | `tools/evergreen_tools/{list_fund_navs,list_dealing_orders,list_dealing_days,get_evergreen_terms}_tool.rb` | New | Open-ended lookups |
| ④ Lookups | `tools/side_letter_tools/{list_side_letters,list_side_letter_obligations}_tool.rb` | New | Side-letter lookups |
| ④ Lookups | `tools/fee_tools/{list_fee_rates,list_call_fees,explain_remittance_fees}_tool.rb` | New | Fee lookups |
| ④ Lookups | `tools/ledger_tools/{list_ledger_journals,list_financial_statements,get_statement_checks}_tool.rb` | New | Ledger and statements |
| ④ Lookups | `tools/support_tools/{list_tasks,list_notes,list_notice_templates,explain_notice_template}_tool.rb` | New | Tasks, notes, templates |
| ⑤ Visibility | `app/packs/core/tasks/policies/task_policy.rb` | Modified | Scope: assigned-to-me branch within `user.entity_id` |
| ⑤ Visibility | `app/packs/core/notes/policies/note_policy.rb` | Modified | Scope: non-admin within `user.entity_id` |
| ⑤ Visibility | `app/packs/funds/evergreen/policies/dealing_date_policy.rb` | Modified | New `Scope`: `none` for investor persona / RM |
| ⑤ Visibility | `app/packs/funds/financial_statements/policies/financial_statement_base_policy.rb` | Modified | Scope: `fund_id IN policy_scope(Fund)` |
| ⑥ Record finder | `services/mcp_record_lookup.rb` | Modified | `TYPES` → `{model:, area:}`; 13 new types; area check first |
| ⑥ Record finder | `ontology/{record_history,notification,workflow_instance}.yml` | Modified | `record_type` descriptions list the new types |
| ⑦ AI clients | `app/packs/ai/customer_support_agent/services/fm_cs_chat_provider.rb` | Modified | One system-prompt line (no lookup → say so, offer escalation) |
| Ops | `lib/tasks/mcp_area_check.rake` | New | Read-only per-firm report of areas with data but switch off |
| Tests | see [Test Plumbing](#test-plumbing) | New / Modified | — |

**Reviewer checks**
- [ ] Every class in design's [class diagram](design.md#class-diagram) has a file here
- [ ] No new file outside `app/packs/ai/mcp_server` except the four policies, the prompt line and the rake task
- [ ] `TOOL_CLASS_NAMES` lists all 19 new tools (the drift guard enumerates it)

---

## Schema Detail

N/A — no table or column changes.

**Reviewer checks**
- [ ] `db/schema.rb` and `db/schema_test.rb` are untouched by this change

---

## Method Contracts

**`McpAreas`** (Service, `module_function`)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.open?(user, area)` | `User`, `String` | Boolean | `McpAreas::UnknownArea` for a name not in the file | none; no queries | Yes |
| `.names` | — | `Array<String>` | — | memoised load of `mcp_areas.yml` | Yes |
| `.validate!` | — | `true` | `McpAreas::UnknownFlag` (area + flag named) | none | Yes |

- `open?` evaluation order: `none` → true; `user_flag` → `user.public_send(flag)` only after the flag name
  is checked to be in `User.permissions` keys (by `validate!`, at load); `entity_flags` →
  `user.entity.permissions.public_send("#{flag}?")`; `support_agent_flag` →
  `user.entity.support_agents.public_send("#{flag}?")`.
- `public_send` targets come only from `mcp_areas.yml`, validated against the bitflag key lists — never
  from a request.

**`McpOntology::Tool` / `McpOntology::Entity`** (Value)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `Entity#area` | — | `String` or nil | — | — | Yes |
| `Tool#area` | — | `String` | `McpOntology::MissingArea` (tool named) / `UnknownArea` | — | Yes |
| `McpOntology.build_entities` (private) | — | Hash | the two above, for every tool, eagerly | — | Yes |

**`McpToolRegistry`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.for(user)` | `User` | `Array<Class>` where `accessible_by?(user) && McpAreas.open?(user, area)` | — | none | Yes |
| `.find(name)` | `String` | `Class` or nil (over `all`) | — | none | Yes |

**`McpRecordLookup`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.find(user, type, id)` | `User`, `String`, `Integer/String` | `[record, nil]` / `[nil, msg]` | — | ≤ 3 queries | Yes |
| `.area_for(type)` | `String` | `String` or nil | — | — | Yes |

- Order inside `find`: type allowlist (X22) → `McpAreas.open?` (X23, no query) → `policy_scope.find_by` →
  `show?`.

**`McpFixedListSupport`** (Concern, extended by fixed-filter tools)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `fixed_list(relation, limit:, serialize:)` | Relation, Integer, Proc | `MCP::Tool::Response` (`{rows:, count_shown:, limited:}`) | — | 1 query + preloads | Yes |
| `date_window(from, to)` | ISO strings or nil | `[Date, Date]` or error String | — | — | Yes |
| `capped_limit(limit)` | Integer or nil | `1..100`, default 50 | — | — | Yes |
| `cut_text(text, max)` | String / ActionText | plain String ≤ max + "…" | — | — | Yes |

- `date_window`: nil/nil → last 90 days; > 366 days → `"date window must be at most 366 days"` (E15);
  `to < from` → error.

**New tool classes** — every one: `self.call(server_context:, **typed params)` → `MCP::Tool::Response`;
reads only; no raises reach the client (`McpToolBridge` maps to `{error:}`).

**Reviewer checks**
- [ ] `McpAreas.open?` issues zero queries (user and entity are already loaded) — asserted in E7's step
- [ ] Every `public_send` in `McpAreas` targets a name validated at load
- [ ] `McpRecordLookup.find` checks the area before any query

---

## Controllers, Params and Responses

N/A — no controller actions. `/mcp` (`McpController`) and the Support Assistant turn are unchanged; they
receive a smaller tool set.

**Reviewer checks**
- [ ] `McpController#authorized_tools` still calls `McpToolRegistry.for` and nothing else

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `ListDealsTool` | `policy_scope(Deal).ransack(q).result.order(created_at: :desc).limit(n)` | `deals(entity_id)` | ≤ 100 | — |
| `ListDealPipelineTool` | `policy_scope(DealInvestor).where(deal_id:).ransack(q).result.limit(n)` | `deal_investors(deal_id)` | ≤ 100 | `includes(:investor, :deal)`; current step via `current_deal_activity_id` → one `DealActivity.where(id:).pluck(:id, :title)` |
| `ListDealStepsTool` | `policy_scope(DealActivity).where(deal_id:, deal_investor_id:).order(:sequence)` | `deal_activities(deal_id)` | ≤ 100 | — |
| `ListFundNavsTool` | `policy_scope(FundNav).where(fund_id:, nav_date: window).order(nav_date: :desc)` | `fund_navs(fund_id, …)` | ≤ 100 | — |
| `ListDealingOrdersTool` | `policy_scope(DealingOrder).where(fund_id:).where(kind/status if given).distinct` | `dealing_orders(fund_id)` | ≤ 100 | `includes(:investor, :dealing_date)` |
| `ListDealingDaysTool` | `policy_scope(DealingDate).where(fund_id:, dealing_on: window)` | `dealing_dates(fund_id, …)` | ≤ 100 | — |
| `GetEvergreenTermsTool` | `policy_scope(Fund).find_by(id:)&.evergreen_fund_setting` + `show?` | PK | 1 | `includes(:evergreen_class_terms)` |
| `ListSideLetters*Tool` | `policy_scope(SideLetterObligation).ransack(q).result.limit(n)` | `side_letter_obligations(entity_id)` | ≤ 100 | `includes(side_letter: {capital_commitment: :investor})`; fulfilments `group(:side_letter_obligation_id).count` |
| `ListFeeRatesTool` | `policy_scope(FundUnitSetting).where(fund_id:)` | `fund_unit_settings(fund_id)` | ≤ 20 | — |
| `ListCallFeesTool` | `call.call_fees` (call from ⑥) | `call_fees(capital_call_id)` | ≤ 20 | — |
| `ExplainRemittanceFeesTool` | remittance from ⑥; `json_fields.slice(*FEE_AUDIT_KEYS)` | PK | 1 | — |
| `ListLedgerJournalsTool` | `policy_scope(FundLedgerJournal).where(fund_id:, journal_date: window)` | `fund_ledger_journals(fund_id, journal_date)` | ≤ 100 | `includes(lines: :financial_statement_account)` |
| `ListFinancialStatementsTool` | fixed `policy_scope(FinancialStatement).select(<no frozen_data>)` | `financial_statements(fund_id)` | ≤ 50 | — |
| `GetStatementChecksTool` | statement from ⑥; `select` without `frozen_data` | PK | 1 | — |
| `ListTasksTool` | fixed `policy_scope(Task)`; optional `where(owner:)` from ⑥ | `tasks(entity_id, …)` | ≤ 100 | `includes(:assigned_to, :owner)` |
| `ListNotesTool` | fixed `policy_scope(Note)`; optional `where(owner:)` | `notes(owner_type, owner_id)` | ≤ 100 | `includes(:user, :reminder, :rich_text_details)` |
| `ListNoticeTemplatesTool` | `policy_scope(CustomNotification).ransack(q)` then `select { show? }` in Ruby (no query) | `custom_notifications(entity_id)` | ≤ 100 | `includes(:owner)` |
| `TaskPolicy::Scope` (fixed) | `entity_branch.or(scope.where(assigned_to_id: user.id, entity_id: user.entity_id))` | `tasks(entity_id)` | — | — |
| `NotePolicy::Scope` (fixed) | `scope.where(user_id: user.id, entity_id: user.entity_id)` | `notes(entity_id)` | — | — |
| `FinancialStatementBasePolicy::Scope` (fixed) | `scope.where(entity_id: user.entity_id, fund_id: Pundit.policy_scope(user, Fund).select(:id))` | `financial_statements(fund_id)` | — | subquery, not pluck |

- Exact index names are confirmed against `db/schema.rb` in task 1.x; a missing index is reported, not
  added (no schema change in this change).
- `CustomNotificationPolicy#show?` (`permissioned_employee?`) is evaluated per row only after the owners
  are preloaded; it does not query (checked under Prosopite).

**Reviewer checks**
- [ ] Every query starts from `policy_scope` or a record from `McpRecordLookup`
- [ ] No `blank?`/`present?` on a relation; `.distinct` is preceded by `unscope(:order)` where ordered
- [ ] `frozen_data` and `json_fields` (beyond fee keys) never selected into a returned row
- [ ] Every row of design's [Query budget](design.md#performance) has a "runs at most N queries" scenario
- [ ] Phase features run clean under `PROSOPITE=1`

---

## Transactions, Locking and Concurrency

N/A — reads only; no writes, no locks.

**Reviewer checks**
- [ ] No tool calls `save`, `update`, `create`, `destroy` or a service that does

---

## Background Jobs

N/A — no new job. Lookups run inside the existing `SupportAssistantTurnJob` (assistant) or the `/mcp`
request; the gate is evaluated when `FmCsChatProvider#tools` builds the tool set at the start of each turn.

**Reviewer checks**
- [ ] The tool set is built per turn, not memoised on the conversation or support agent

---

## External Integrations

N/A — no third-party call.

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `McpOntology::MissingArea` | catalogue build | not rescued (boot / drift guard) | — (deploy blocked) | boot error naming tool |
| `McpOntology::UnknownArea` | catalogue build | not rescued | — | boot error naming area + tool |
| `McpAreas::UnknownFlag` | `McpAreas.validate!` (initializer) | not rescued | — | boot error naming area + flag |
| `ActiveRecord::*` in a tool | tool body | `McpToolBridge` (assistant) / MCP server (`/mcp`) | "lookup failed" | `Rails.logger.error` with tool name, user id, entity id; read log `error` |
| Bad params (window, limit, type) | tool body | returns `error(msg)` | the message | read log args only |

**Reviewer checks**
- [ ] No tool rescues broadly; only the bridge's existing rescue applies
- [ ] Error strings never include another firm's names or a record's existence

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Lists via `policy_scope`; single records via `McpRecordLookup` (scope + `show?`); child rows via an authorized parent (design D7) |
| Tenant isolation | Area gate + four scope fixes; other firms' ids → `NOT_FOUND` |
| Secrets | `payment_instructions`, `attachment_password`, reminder `email`, bank fields under ontology `unavailable:`; never serialised |
| Input / output sanitisation | Rich text → `to_plain_text`, cut; ids cast `to_i`; dates parsed with `Date.iso8601` |
| Mass assignment | N/A — no writes |

**Reviewer checks**
- [ ] A Blue Peak id passed to any of the 19 lookups returns "not found or no access" (X7, X8, X12, X15, X21)
- [ ] A user without the area gets no lookup and no record of that area's types (X4, X23)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | None — the gate is the existing firm/user switches; on from deploy |
| Cron / schedules | None |
| Deploy order | Phase 1 (gate, areas, record types, scope fixes) → 2 → 3 → 4; each its own release |
| Pre-ship check | `bundle exec rake mcp:area_check` on the dev prod-dump (port 33066) before Phase 1, per region after deploy |
| Rollback | Revert the release; nothing stored |

- `mcp:area_check` (read-only, no `EXECUTE`): per firm with `enable_mcp` or `enable_support_assistant`, per
  area closed at firm level, counts that area's main table rows (`deals`, `fund_navs`, `side_letters`, …)
  using `exists?`-style `limit(1)` probes; prints only firms with data in a closed area.

**Reviewer checks**
- [ ] The rake task writes nothing and needs no `EXECUTE`
- [ ] Safe to roll back: no data, no migration

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/api/mcp_feature_gating.feature` | Doorkeeper token, `McpHttpClient` (existing) | `:entity`, `:user`, `:fund`, `:deal` | "{user}'s MCP client lists lookups", "the lookups include/exclude {list}", "{firm} has {feature} off" |
| `features/api/mcp_domain_tools.feature` | as above | `:deal`, `:deal_investor`, `:deal_activity`, `:fund_nav`, `:dealing_order`, `:dealing_date`, `:side_letter`, `:side_letter_obligation`, `:task`, `:note`, `:custom_notification`, `:fund_ledger_journal`, `:financial_statement` (check each exists; add missing to `test/factories`) | "Golden Angels has the shared coverage setup", "the MCP call {tool} with {json} returns …", "the MCP call runs at most {int} database queries" |
| `features/ai/support_assistant/coverage_gating.feature` | scripted model (existing `support_assistant_steps.rb`) | as above | "the model was offered no tool named like {string}" |
| `features/security/support_assistant_coverage_isolation.feature` | Blue Peak setup (existing `mcp_coverage_tools_steps.rb`) | as above | "Blue Peak has a deal, journal, task and remittance" |
| `features/security/list_scope_fixes.feature` | Playwright, signed-in users | `:task`, `:note`, `:dealing_date` | "{user} was assigned a task at Blue Peak" |
| `features/ai/mcp_server/mcp_ontology.feature` | test ontology dir for X1–X3 | — | "a catalogue entry without an area" |

- New step file: `features/step_definitions/mcp_domain_tools_steps.rb`; grep step text first (dry-run misses
  ambiguous steps).
- Runs: `TEST_ENV_NUMBER=$RANDOM pcuc -n 4`, in the background, no code edits while running.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `McpAreas` | Service (module_function) + YAML config | ai/mcp_server | `open?`, `names`, `validate!` | `McpOntology` |
| `McpFixedListSupport` | Concern (extend) | ai/mcp_server | `fixed_list`, `date_window`, `capped_limit`, `cut_text` | `McpListToolSupport` |
| 19 `*Tool` classes | MCP tool | ai/mcp_server | `self.call(server_context:, …)` | `ListApprovalsTool`, `ListEmailBouncesTool` |
| `DealingDatePolicy::Scope` | Pundit scope | funds/evergreen | `resolve` | `FundBasePolicy::Scope` |
| rake `mcp:area_check` | Rake task (read-only) | lib/tasks | `rake mcp:area_check` | existing `audits:backfill_entity_id` style |

---

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `list_deals`, `list_deal_pipeline`, `list_deal_steps` | `DealPolicy`/`DealInvestorPolicy`/`DealActivityPolicy::Scope` | `policy_scope` | ontology `params`/`fields` | entity via scope; area `deals` | X7, X9 |
| `list_fund_navs`, `list_dealing_orders`, `list_dealing_days` | `FundNavPolicy`/`DealingOrderPolicy`/`DealingDatePolicy::Scope` | `policy_scope` | `fund_id`, dates, kind, status | area `evergreen`; investor → none (dealing days) | X12, X13 |
| `get_evergreen_terms` | `FundPolicy::Scope` + `EvergreenFundSettingPolicy#show?` | fund in scope | `fund_id` | `payment_instructions` unavailable | X14 |
| `list_side_letters`, `list_side_letter_obligations` | `SideLetter*Policy::Scope` | `policy_scope` | ontology fields | `entity_id = user.entity_id` | X7-style (iso) |
| `list_fee_rates` | `FundUnitSettingPolicy::Scope` | `policy_scope` | `fund_id` | investors → none | X15 |
| `list_call_fees`, `explain_remittance_fees` | `CapitalCallPolicy`/`CapitalRemittancePolicy#show?` | `McpRecordLookup` | id | `FEE_AUDIT_KEYS` only | X15 |
| `list_ledger_journals` | `FundLedgerJournalPolicy::Scope` | `policy_scope` | `fund_id`, dates | area `fund_ledger` | X16 |
| `list_financial_statements`, `get_statement_checks` | fixed `FinancialStatementBasePolicy::Scope` / `show?` | `policy_scope` / ⑥ | `fund_id`, id | fund access | X20 |
| `list_tasks`, `list_notes` | fixed `TaskPolicy`/`NotePolicy::Scope` | `policy_scope` | ontology fields; record via ⑥ | firm only | X18, X19 |
| `list_notice_templates`, `explain_notice_template` | `CustomNotificationPolicy::Scope` + `show?` | `policy_scope` / ⑥ | ontology fields; type, id, `email_method` | `attachment_password` unavailable | X8, X11 |
| record finder (13 types) | each type's Scope + `show?` | `McpRecordLookup` | type, id | area before query | X21–X23 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13 Stored paths | `attachment_password` never read; no `SafeAttributePath` needed | `explain_notice_template_tool.rb` | H11 |
| 15 Hosts and URLs | `view_link` built with route helpers' `_path` (relative) | each tool | H6 |
| 16 Enforce at the endpoint | `McpToolRegistry.for` (tool absent from MCP server) | `mcp_tool_registry.rb` | X4, X6 |
| 21 PII and secrets | ontology `unavailable:` lists; `cut_text` 300/500 | ontology, `mcp_fixed_list_support.rb` | X14, H10, H11, E12 |
| 14, 17–20, 22–24 | N/A — no files, impersonation change, money approval, flags, security events, emails, front end or inbound | — | — |

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | Tools test results with `exists?`/`none?`; rake probes use `exists?` |
| Dedup in SQL, batch bulk operations | Applies | `distinct` (after `unscope(:order)`) on dealing orders; no bulk ops |
| Select only needed columns on `account_entries`; no speculative `includes` | Applies | No new `account_entries` reads; `frozen_data` not selected; preloads only for shown columns |
| Screen dates via `l(...)`; emails `Mon dd, yyyy`; no human `strftime` | Applies | Tools return ISO dates (machine format); the assistant formats |
| Date inputs `f.date_field` / JS `locale_date_format.js` | N/A | No screens |
| Every query entity-scoped; Pundit on every action | Applies | `policy_scope` / `McpRecordLookup` everywhere |
| MCP tool surfaces only via ontology YAML; run drift feature | Applies | 17 new YAML files; drift guard in every phase gate |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | Six feature files; pcuc -n 4 |
| `bundle exec rubocop` clean incl. `IRM/RelationBlankPresent` | Applies | Phase gate |
| No query inside a row loop; Prosopite clean | Applies | Preloads in [Queries and Indexes](#queries-and-indexes); budgets asserted |
| Screens copy the reference screen | N/A | No screens; four lists only return fewer rows |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
