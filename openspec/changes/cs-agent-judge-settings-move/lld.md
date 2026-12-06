# Move CS Agent Judge Settings to Agent Level — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/ai/cs-agent-judge-config/spec.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This document records the implementation-level decisions
> a reviewing developer must check. It adds to [design.md](design.md): link to its diagrams and
> worked examples rather than repeating them.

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

- json_fields namespace is `judge_config` with keys `enabled` (bool) and `model` (string/nil) — see [Method Contracts](#method-contracts)
- Migration merges into existing json_fields without overwriting other keys — see [Schema Detail](#schema-detail)
- GenericChatAgent line 187 and ResponseJudgeJob lines 20, 46 change from entity_setting to support_agent — see [Background Jobs](#background-jobs)
- Entity form/show/policy cleanup removes 3 blocks of code — see [File Map](#file-map)
- Deploy order: code first, then migration — see [Configuration and Rollout](#configuration-and-rollout)

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① Config UI | `app/packs/ai/support_agents/views/support_agents/_customer_support_config.html.erb` | New | Renders judge toggle + model dropdown |
| ① Config UI | `app/javascript/controllers/customer_support_config_controller.js` | New | Serialises judge form fields to hidden json_fields input |
| ① Config UI | `app/packs/ai/support_agents/views/support_agents/_form.html.erb` | Modified | Adds conditional render for CustomerSupportAgent partial |
| ② Config Store | `app/packs/ai/support_agents/models/support_agent.rb` | Modified | Adds `judge_config`, `judge_enabled?`, `judge_model_name` methods |
| ③ Judge Trigger | `app/packs/ai/support_agents/services/generic_chat_agent.rb` | Modified | Line 187: reads from `@support_agent.judge_enabled?` |
| ③ Judge Trigger | `app/packs/ai/customer_support_agent/jobs/response_judge_job.rb` | Modified | Lines 20, 46: reads from support_agent instead of entity_setting |
| ④ Data Migration | `db/migrate/YYYYMMDDHHMMSS_migrate_judge_settings_to_agent.rb` | New | Copies entity-level values to agent json_fields |
| ⑤ Entity Cleanup | `app/packs/core/entities/views/entities/_form_fields.html.erb` | Modified | Removes lines 176-196 (judge section) |
| ⑤ Entity Cleanup | `app/packs/core/entities/views/entities/show.html.erb` | Modified | Removes lines 265-273 (judge row) |
| ⑤ Entity Cleanup | `app/packs/core/entities/policies/entity_policy.rb` | Modified | Removes `:cs_judge_enabled, :cs_judge_model` from ENTITY_SETTING_ATTRIBUTES |
| ⑤ Entity Cleanup | `app/packs/core/entities/models/entity_setting.rb` | Modified | Removes `cs_judge_enabled?` and `cs_judge_model_name` methods |
| ⑤ Entity Cleanup | `db/migrate/YYYYMMDDHHMMSS_drop_cs_judge_columns_from_entity_settings.rb` | New | Drops `cs_judge_enabled` and `cs_judge_model` columns |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here, and nothing here is missing from it
- [ ] Files follow the pack layout (`app/packs/<domain>/<sub_domain>/...`) and Packwerk boundaries
- [ ] New partial is in `ai/support_agents/views/` (same directory as other config partials)
- [ ] Stimulus controller is registered in `app/javascript/controllers/index.js`

---

## Schema Detail

Two migrations:

1. **Data migration** (`migrate_judge_settings_to_agent.rb`): copies `cs_judge_enabled` and `cs_judge_model` from `entity_settings` into `support_agents.json_fields["judge_config"]`. Table size is small (typically < 50 agents total). JSON merge is done in Ruby, one `update` per agent.

2. **Column drop** (`drop_cs_judge_columns_from_entity_settings.rb`): removes `cs_judge_enabled` (boolean) and `cs_judge_model` (string) from `entity_settings`. Reversible — `down` re-adds the columns with their original types and defaults. `entity_settings` is a small table (one row per entity), so the ALTER TABLE is fast.

**Reviewer checks**
- [ ] Data migration runs BEFORE column drop (migration timestamps ordered correctly)
- [ ] Data migration uses `update_column` or `update!` per agent (not bulk update) to trigger `audited`
- [ ] Existing json_fields keys are preserved (merge, not replace)
- [ ] Column drop migration is reversible (`down` re-adds columns with `boolean default: true` and `string null: true`)
- [ ] `EntitySetting` model no longer references `cs_judge_enabled` or `cs_judge_model` after the drop

---

## Method Contracts

**`SupportAgent`** (Model — modified)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `judge_config` | none | `Hash` — `{"enabled" => bool, "model" => string/nil}` or `{}` | Never | None (read-only) | Yes |
| `judge_enabled?` | none | `true` or `false` | Never | None | Yes |
| `judge_model_name` | none | `String` — always non-nil (fallback chain guarantees a value) | Never | None | Yes |

**`ResponseJudgeJob`** (Job — modified)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `perform` | `message_id` (Integer) | `nil` | `ActiveRecord::RecordNotFound` (discarded) | Writes `AgentChatMessageFeedback` | Yes — upserts by message_id |

**Reviewer checks**
- [ ] `judge_model_name` never returns nil — the fallback chain ends with a hardcoded string
- [ ] `judge_enabled?` returns false when json_fields is nil or judge_config is absent (safe for new/unconfigured agents)
- [ ] ResponseJudgeJob loads support_agent through the existing message → session → agent chain

---

## Controllers, Params and Responses

N/A — no new controller actions. The existing `SupportAgentsController#update` handles the form submission. The `support_agent_params` method already:
1. Reads existing `json_fields` (deep_dup)
2. Parses and merges the submitted `json_fields` string
3. Preserves keys not in the form

The judge config fields (`judge_config.enabled`, `judge_config.model`) are serialised by the Stimulus controller into the hidden `json_fields` input, which the controller parses and merges. No changes to `support_agent_params` or permitted params needed.

**Reviewer checks**
- [ ] No new controller actions or routes
- [ ] `support_agent_params` merge logic handles the `judge_config` namespace correctly
- [ ] Form submits `json_fields` as a JSON string (not individual params)

---

## Queries and Indexes

N/A — no new database queries. `judge_enabled?` and `judge_model_name` read from the in-memory `json_fields` attribute (already loaded with the SupportAgent record). No additional queries.

**Reviewer checks**
- [ ] `judge_enabled?` does not trigger a database query
- [ ] ResponseJudgeJob does not add queries beyond the existing message → session → agent chain

---

## Transactions, Locking and Concurrency

N/A — no multi-row writes in the application code. The data migration updates one agent at a time. ResponseJudgeJob's existing `with_lock` on AgentChatMessageFeedback is unchanged.

**Reviewer checks**
- [ ] Migration does not wrap all updates in a single transaction (each agent updated independently)

---

## Background Jobs

**`ResponseJudgeJob`** (modified — existing)

| Job | Queue | Trigger | Retry / backoff | Discard on | Concurrency guard | Timeout |
|---|---|---|---|---|---|---|
| `ResponseJudgeJob` | `:low` | `GenericChatAgent#persist_conversation` when `support_agent.judge_enabled?` | 2 attempts, 5s wait | `ActiveRecord::RecordNotFound` | None (message_id is unique) | Default |

**Changes:**
- Line 20: `entity.entity_setting.cs_judge_enabled?` → load support_agent from message chain, check `support_agent.judge_enabled?`
- Line 46: `entity.entity_setting.cs_judge_model_name` → `support_agent.judge_model_name`
- The support_agent is loaded via: `message.agent_chat_session.support_agent`

**Reviewer checks**
- [ ] ResponseJudgeJob can load support_agent from the message's agent_chat_session
- [ ] The double-check guard (line 20) now checks the agent, not entity_setting
- [ ] A job that runs twice produces the same result (upsert on message_id — unchanged)

---

## External Integrations

N/A — no external API calls. The LLM call in ResponseJudgeJob goes through `LlmService.ruby_llm_chat`, which is unchanged. Only the model parameter source changes.

**Reviewer checks**
- [ ] LlmService.ruby_llm_chat call signature is unchanged

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| JSON parse failure in judge response | `ResponseJudgeJob#parse_judge_response` | Returns nil, job exits silently | Nothing | Existing warn log |
| LLM API error | `LlmService.ruby_llm_chat` | Job retry (2 attempts) then discarded | Nothing | Existing error log |

No new error paths. All existing error handling in ResponseJudgeJob is unchanged.

**Reviewer checks**
- [ ] No new bare `rescue => e` added
- [ ] Existing error handling in ResponseJudgeJob is not modified

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | No new actions. Existing `SupportAgentPolicy#update?` requires `company_admin` on own entity. |
| Tenant isolation | No new queries. Agent loaded via `policy_scope(SupportAgent)` which scopes by `entity_id`. |
| Secrets | No new secrets. Judge model name is not sensitive. |
| Input / output sanitisation | Model name from json_fields passed to LlmService which validates it. No HTML rendering of judge config values. |
| Mass assignment | json_fields submitted as a serialised JSON string, parsed and merged by existing controller logic. No new permitted params. |

**Reviewer checks**
- [ ] A user from another entity cannot reach any CS Agent config through any route

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | No new env vars. `CS_JUDGE_MODEL` and `DEFAULT_MODEL` remain as fallbacks. |
| Feature flag | None — this is a config relocation, not a new feature |
| Cron / schedules | None |
| Deploy order | 1. Deploy code (new code falls back gracefully — `judge_enabled?` returns false when no judge_config exists). 2. Run migrations (`rails db:migrate`) — data migration copies values, then column drop removes old columns. Brief window where judge is disabled for existing agents until data migration runs. |
| Rollback | Run migration `down` (re-adds columns, copies values back from agents). Then revert code → old code reads from entity_setting. |

**Reviewer checks**
- [ ] Safe to deploy with the migration not yet run (judge_enabled? returns false)
- [ ] Column drop migration's `down` re-adds columns with correct types and defaults
- [ ] Safe to roll back (entity_setting columns untouched)

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/ai/cs_agent_judge_config.feature` | LLM calls stubbed via WebMock or VCR | `:entity` with `:entity_setting`, `:support_agent` with `agent_type: "CustomerSupportAgent"`, `:user` with `company_admin` role | Steps to check json_fields content; steps to verify ResponseJudgeJob enqueue; steps to verify entity form does not contain judge section |

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `SupportAgent` (modified) | Model | `ai/support_agents` | `judge_config`, `judge_enabled?`, `judge_model_name` | `SupportAgent#chat_config`, `#chat_enabled?` |
| `_customer_support_config.html.erb` | View partial | `ai/support_agents` | Rendered conditionally in `_form.html.erb` | `_cash_flow_config.html.erb` |
| `customer_support_config_controller.js` | Stimulus controller | `app/javascript/controllers` | `connect()`, serialise to hidden field | `cash-flow-config` Stimulus controller |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `SupportAgentsController#update` (existing) | `update?` | `policy_scope(SupportAgent).find(params[:id])` | `:json_fields` (string, parsed by controller) | `entity_id` scoped by policy_scope | E7 |
| `ResponseJudgeJob#perform` (existing) | N/A (background job) | `AgentChatMessage.find` → `agent_chat_session.support_agent` | N/A | Agent loaded through message chain (entity-scoped) | H3 |

No items 13–24 apply (no stored paths, file names, URLs, impersonation, money, verification flags, security events, PII, emails, front-end changes, or inbound webhooks).

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | N/A | No relation checks added |
| Dedup in SQL, batch bulk operations | Applies | Migration iterates agents with `find_each` |
| Select only needed columns for large loads | N/A | No large loads; single agent records |
| Screen dates via `l(...)` | N/A | No dates displayed in this change |
| Date inputs use `f.date_field` | N/A | No date inputs |
| Every query entity-scoped; Pundit authorize/policy_scope | Applies | Existing policy_scope on SupportAgent; no new actions |
| MCP tool surfaces changed only via ontology YAML | N/A | No MCP tool changes |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | One feature file, run with random TEST_ENV_NUMBER |
| `bundle exec rubocop` clean | Applies | Run after implementation |
| No query inside a row loop; Prosopite clean | Applies | No new queries; `judge_enabled?` reads in-memory json_fields |
| Screens copy reference screen in Screen standards | Applies | CS Agent edit form is an existing screen; new section added below existing fields using the same form builder |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
