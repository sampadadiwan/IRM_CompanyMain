# Support Assistant — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Business rules](business-rules.md) · [Specs](specs/) · [Tasks](tasks.md)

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

- **Engine hooks keep the LP chat byte-identical** — four class/instance hooks on `BaseChatProvider`
  with no-op defaults; `LpChatProvider`, `RunQueryTool`, `LpQueryScope`, `lp_assistant/*` are **not in
  the file map**. See [Method Contracts › BaseChatProvider](#method-contracts).
- **`GenericChatAgent` gains a "question already saved" path** for the job — the riskiest edit to a
  shared class. See [Transactions](#transactions-locking-and-concurrency).
- **`McpGovernance` extraction must keep `/mcp` error codes and texts identical** — mapped table in
  [Error Mapping](#error-mapping-and-logging).
- **`PathGuard`** is the one hard control between the LLM and the disk — rules and order in
  [Security Detail](#security-detail).
- **Code copy built by `git --git-dir=<deploy_to>/repo archive`** on each app box during
  `deploy:updated`; failure never fails the deploy. See [Configuration and Rollout](#configuration-and-rollout).
- **`FmRunQueryTool` is unplugged, not deleted** — the LP `run_query_tool.rb` documents its shared layers
  against it, so deleting it would touch an LP file; its F1 security scenarios keep running.

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① Chat window | `app/packs/ai/support_agents/controllers/support_agent_chats_controller.rb` | Modified | CS branch: authorize `support_assistant?`, daily cap, save question, stream bubble, enqueue |
| ① | `app/packs/ai/support_agents/views/support_agents/_chat_window.html.erb` | Modified | `turbo_stream_from [session, :support_assistant]` when background provider; version line |
| ① | `app/packs/ai/support_agents/views/support_agents/_chat_composer.html.erb` | Modified | hidden `request_id` field (CS only), disabled state while running |
| ① | `app/packs/ai/support_agents/views/support_agent_chats/create_pending.turbo_stream.erb` | New | question + pending `ai_chat/_answer` (modelled on `assistants/ask.turbo_stream.erb`) |
| ① | `app/packs/core/entities/views/entities/_fm_dashboard2.html.erb` | Modified | render panel only if `policy(cs_agent).support_assistant?` |
| ② Gate | `app/packs/ai/support_agents/policies/support_agent_policy.rb` | Modified | `support_assistant?` |
| ② | `app/packs/ai/mcp_server/services/mcp_governance.rb` | New | `.check(user:, entity:, application: nil)` → reason symbol |
| ② | `app/packs/ai/mcp_server/controllers/mcp_controller.rb` | Modified | `enforce_entity_governance!` maps `McpGovernance` reasons; `authorized_tools` → `McpToolRegistry.for` |
| ② | `app/packs/core/entities/models/concerns/entity_enabled.rb` | Modified | append `enable_support_assistant` to `permissions` (last) |
| ② | `app/packs/ai/support_agents/services/whatsapp_chat_dispatcher.rb` | Modified | omit CS from the menu when `support_assistant?` fails |
| ③ Investigation | `app/packs/ai/support_assistant/jobs/support_assistant_turn_job.rb` | New | re-check gate, pin rev, run engine with timeout, broadcast |
| ③ | `app/packs/ai/support_agents/services/chat_providers/base_chat_provider.rb` | Modified | hooks with no-op defaults |
| ③ | `app/packs/ai/support_agents/services/generic_chat_agent.rb` | Modified | `user_message_saved:` path; call `turn_context`, `answer_filter`, `message_metadata` |
| ③ | `app/packs/ai/customer_support_agent/services/fm_cs_chat_provider.rb` | Modified | tools, brief, cap 25, hooks, suggestions |
| ③ | `features/ai/customer_support_agent/fm_user_chat.feature`, `features/step_definitions/ai/cs_agent/fm_user_chat_steps.rb` | Modified | "data-specific question" expects a data tool instead of `FmRunQueryTool` |
| ④ Data tools | `app/packs/ai/mcp_server/services/mcp_tool_registry.rb` | New | `.for(user)` (moved list + 11 new) |
| ④ | `app/packs/ai/mcp_server/services/mcp_tool_bridge.rb` | New | `.tools_for(user:, entity:, recorder:)` |
| ④ | `app/packs/ai/mcp_server/tools/{list_investors,list_investor_kycs,list_notifications,list_email_bounces,list_allocation_runs,list_fund_formulas}_tool.rb` | New (P1) | ontology-bound tools |
| ④ | `app/packs/ai/mcp_server/tools/{explain_fund_formula,explain_account_entry,list_approvals,get_workflow_status,list_import_uploads}_tool.rb` | New (P2) | as above |
| ④ | `app/packs/ai/mcp_server/tools/list_record_history_tool.rb` | New (P3) | record-based audits |
| ④ | `app/packs/ai/mcp_server/ontology/{investor,investor_kyc,notification,email_bounce_event,allocation_run,fund_formula,approval,workflow_instance,import_upload,record_history}.yml` | New | names, descriptions, schemas, filters |
| ④ | `app/packs/ai/mcp_server/services/mcp_record_lookup.rb` | New | allow-listed `record_type` → policy-scoped find (notifications, history, workflow) |
| ⑤ Code tools | `app/packs/ai/support_assistant/tools/{search_code,read_code,find_definition,list_code_dir}.rb` | New | `RubyLLM::Tool`s |
| ⑤ | `app/packs/ai/support_assistant/services/support_assistant_code/path_guard.rb` | New | confinement |
| ⑥ Code copy | `lib/support_console_code_archive.rb` | Modified | `extract(sha, dest, variant: :support_console, git_dir: nil)`; `SUPPORT_ASSISTANT_EXCLUDED` |
| ⑥ | `app/packs/ai/support_assistant/services/support_assistant_code_copy.rb` | New | `build!`, `root`, `current_rev`, prune |
| ⑥ | `app/packs/ai/support_assistant/services/support_assistant_secret_scan.rb` | New | regex set over the copy |
| ⑥ | `app/packs/ai/support_assistant/services/support_assistant_symbol_index.rb` | New | Prism → `symbols.json` |
| ⑥ | `lib/tasks/support_assistant.rake` | New | `support_assistant:build_code_copy` (REVISION, DRY_RUN) |
| ⑥ | `config/deploy.rb` | Modified | `after 'deploy:updated', 'support_assistant:build_code_copy'` (app role, non-fatal) |
| ⑥ | `config/support_assistant/not_security.yml` | New | reviewed security-named files that are not security code |
| ⑦ Answer check | `app/packs/ai/support_assistant/services/support_assistant_answer_filter.rb` | New | layout-preserving filter |
| ⑧ Read log | `db/migrate/2026120xxxxxxx_create_support_assistant_reads.rb` | New | table + indexes |
| ⑧ | `app/packs/ai/support_assistant/models/support_assistant_read.rb` | New | `record_read!`, flag rules |
| ⑧ | `app/packs/ai/support_assistant/mailers/support_assistant_read_flagged_notifier.rb` | New | bell only (copy of `SupportConsoleQueryFlaggedNotifier`) |
| ⑧ | `app/packs/ai/support_assistant/jobs/support_assistant_read_retention_job.rb` | New | 90-day delete |
| ⑧ | `app/packs/ai/support_assistant/policies/support_assistant_read_policy.rb` | New | super only |
| ⑧ | `app/packs/ai/support_assistant/dashboards/support_assistant_read_dashboard.rb`, `controllers/admin/support_assistant_reads_controller.rb` | New | Administrate list |
| ⑧ | `config/routes/admin.rb`, `config/initializers/sidekiq.rb` | Modified | admin route; cron `0 21 * * *` |
| — | `app/packs/ai/support_assistant/package.yml` | New | deps: `ai/mcp_server`, `ai/support_agents`, `ai/customer_support_agent` |
| — | `db/schema.rb`, `db/schema_test.rb` | Modified | new table |

**Not in this map on purpose (must stay untouched):** `app/packs/ai/lp_assistant/**`, `RunQueryTool`,
`LpQueryScope`, `DocumentUrlTool`, `app/packs/ai/support_console/**` (except none), `app/packs/ai/assistants/**`.

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here, and nothing here is missing from it
- [ ] Files follow the pack layout and Packwerk boundaries (`bin/packwerk check` clean)
- [ ] `git diff --stat` at each phase gate shows no file under `app/packs/ai/lp_assistant/`

---

## Schema Detail

**`support_assistant_reads`** (new): one row per Support Assistant tool call, for review and alerts.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `id` | Added | bigint | — | no | auto | PK | — |
| `user_id` | Added | bigint | — | no | — | `[user_id, created_at]` | daily denial count needs user + time |
| `entity_id` | Added | bigint | — | no | — | `[entity_id, created_at]` | admin list per firm, newest first |
| `agent_chat_session_id` | Added | bigint | — | yes | — | index | conversation drill-down; null for build alerts |
| `agent_chat_message_id` | Added | bigint | — | yes | — | — | set after the answer is saved |
| `request_id` | Added | string | 64 | yes | — | index | client UUID (36) + margin; joins reads to a turn |
| `tool` | Added | string | 60 | no | — | — | longest tool name 30 |
| `argument_summary` | Added | string | 255 | yes | — | — | bounded summary, never results |
| `outcome` | Added | string | 10 | no | — | — | `ok`/`denied`/`error` |
| `reason` | Added | string | 60 | yes | — | — | `blocked_path`, `excluded_or_missing`, `secret_in_answer`, `many_denials`, `build_scan_failed` |
| `flagged` | Added | boolean | — | no | false | `[flagged, created_at]` | admin "Flagged" filter |
| `code_rev` | Added | string | 40 | no | — | — | full sha |
| `created_at` | Added | datetime | — | no | — | in composites | retention, daily counts |

- No `updated_at`: rows are append-only.
- No FKs at DB level (matches `support_console_queries`; retention deletes freely).

**`entities.permissions`** (existing bit flag): `enable_support_assistant` appended as the last flag — no
column change, no bit moves (`EntityEnabled#validate_critical_flags` unaffected).

**Migration safety:** new empty table; instant. `schema.rb` and `schema_test.rb` both updated by
hand per the local-migrate drift note; reversible (`drop_table`).

**Reviewer checks**
- [ ] Every new column and index has a "why"
- [ ] `[user_id, created_at]` serves `where(user_id:, outcome: "denied", created_at: today).count`
- [ ] Migration is reversible; `schema_test.rb` matches

---

## Method Contracts

**`McpGovernance`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.check(user:, entity:, application: nil)` | User, Entity, Doorkeeper app or nil | `:ok`, `:mcp_off`, `:mcp_not_enabled`, `:role_not_allowed`, `:client_not_allowed` | — | none | Yes |

**`McpToolRegistry`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.for(user)` | User | `Array<Class>` (existing 25 + new, filtered by `accessible_by?`) | — | none | Yes |
| `.find(name)` | String | Class or nil (hash lookup, never constantize) | — | none | Yes |

**`McpToolBridge`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.tools_for(user:, entity:, recorder:)` | User, Entity, `#call(tool:, summary:, outcome:, reason:)` | `Array<RubyLLM::Tool>` (one anonymous subclass instance per registry class) | — | none | Yes |
| `#execute(**args)` (each tool) | ontology args | String (JSON text from `MCP::Tool::Response#content.first[:text]`) | never: errors become `{error:}` JSON | one read-log row | Yes (read-only) |

**`BaseChatProvider`** hooks (defaults = today)

| Method | Default | Returns |
|---|---|---|
| `.runs_in_background?` | `false` | Boolean |
| `#turn_context(code_rev:, request_id:)` | no-op | self |
| `#answer_filter` | `nil` | `#call(text) → Result` or nil |
| `#message_metadata` | `{}` | Hash merged into `agent_chat_messages.metadata`; CS: `progress` = fixed labels from a frozen tool-name → label map (`McpOntology` entity words for data tools), never arguments (X47) |

**`GenericChatAgent`** (Operation) — new inputs

| Input | Type | Default | Effect |
|---|---|---|---|
| `user_message_saved:` | Boolean | false | `persist_conversation` skips creating the user message |
| `code_rev:` | String or nil | nil | passed to `provider.turn_context` |
| `request_id:` | String or nil | nil | passed to `turn_context`; stored in metadata |

**`SupportAssistantCode::PathGuard`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#resolve(path)` | String | `[:ok, abs_path]` / `[:blocked, reason]` / `[:missing, nil]` | — | none | Yes |

**`SupportAssistantCodeCopy`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.build!(sha, base: shared_dir, git_dir:, dry_run: false)` | String | `Result(rev, status: :published/:unchanged/:scan_failed, findings:)` | git errors | writes `<rev>.tmp` → `<rev>`, swaps `current`, prunes to 3, alert on scan failure | Yes (same rev → `:unchanged`) |
| `.current_rev(base:)` | — | String or nil | — | none | Yes |
| `.root(rev, base:)` | String | absolute path | — | none | Yes |

**`SupportAssistantAnswerFilter`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#call(text)` | String | `Result(text:, kinds: [Symbol], secret: Boolean)` | — | notifier on secret (via read log) | Yes |
| `.new(entity:, context:)` | Entity (masked key values), read-log context | — | — | — | — |

**`SupportAssistantRead`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.record_read!(context, tool:, summary:, outcome:, reason: nil)` | Hash (user, entity, session, request_id, code_rev) | row or nil | never (rescues, logs) | insert; may notify | No (one row per call, by design) |
| `.attach_to_message!(request_id, message_id)` | — | count | — | update_all | Yes |

**Reviewer checks**
- [ ] Every raised error is handled by a caller or listed in Error Mapping
- [ ] Bridge `execute` never raises into RubyLLM (an exception would abort the turn)
- [ ] `McpToolRegistry.find` is a frozen Hash lookup
- [ ] Bridge drops `$schema` from `parameters_schema` and rejects argument names not in the schema's
      `properties` with `{error: "unknown argument: <name>. Allowed: …"}` (spike 0.1: an unknown keyword
      otherwise raises `ArgumentError` from the MCP tool's `call` signature)

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `SupportAgentChatsController#create` (CS) | `message` (≤ 2,000), `session_id`, `new_session`, `request_id` (UUID format) | `support_assistant?` | turbo_stream `create_pending` | 403 "Access Denied"; 422 too long; 429-style stream "daily limit" |
| `SupportAgentChatsController#create` (others) | unchanged | unchanged | unchanged (inline) | unchanged |
| `Admin::SupportAssistantReadsController#index/#show` | `flagged`, search, page | `SupportAssistantReadPolicy#index?/show?` (super) | HTML | 403 |

**Reviewer checks**
- [ ] No action without `authorize` / `policy_scope`
- [ ] `request_id` is validated as a UUID and scoped to the session (a reused id from another session is ignored)
- [ ] The LP path through `create` is the old code path, unchanged line for line

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| Gate | `entity.permissions` + `entity_setting` + `has_cached_role?` | PKs; roles cache | 1 | memo per request |
| Daily cap | `AgentChatMessage.joins(:agent_chat_session).where(sessions: {analyst_id:, support_agent_id:}, role: "user", created_at: Time.zone.today.all_day).count` | `agent_chat_sessions` existing indexes; `agent_chat_messages[agent_chat_session_id]` | ≤ 50 | one count |
| Daily denials | `SupportAssistantRead.where(user_id:, outcome: "denied", created_at: today).count` | `[user_id, created_at]` | ≤ 10s | one count |
| `list_record_history` | record via `policy_scope(Model).find_by(id:)`; `record.own_and_associated_audits.reorder(id: :desc).limit(50)` | audits `[auditable_type, auditable_id]` (existing) | ≤ 50 | none |
| `list_notifications` | record as above; `Noticed::Notification.joins(:event).where(noticed_events: {record:}).order(id: :desc).limit(50)` | `noticed_events[record_type, record_id]` (check exists; add if missing) | ≤ 50 | `includes(:recipient)` |
| `list_email_bounces` | `policy_scope(EmailBounceEvent).where(created_at: from..to)` | `[entity_id]` (exists; a firm's bounces are few) | ≤ ontology limit | — |
| `explain_account_entry` | `policy_scope(AccountEntry).where(id:, reporting_date:).select(BREAKDOWN_COLUMNS)` | PK `[id, reporting_date]` | 1 | — |
| Admin list | `SupportAssistantRead.order(created_at: :desc)` (+ flagged) | `[flagged, created_at]` | 25/page | `includes(:user, :entity)` |
| Retention | `where(created_at: ...cutoff).in_batches(of: 1000).delete_all` on id | PK | batches | keyset |

**Reviewer checks**
- [ ] Every query is scoped by `entity_id` (directly or via `policy_scope`)
- [ ] `noticed_events [record_type, record_id]` (`index_noticed_events_on_record`) is used by `list_notifications` (EXPLAIN on 33066 in Phase 1)
- [ ] No `account_entries` list read anywhere in the change
- [ ] The phase's features run clean under `PROSOPITE=1`

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| `create` (CS) | save user message | — | double click | composer disabled + job skips if an assistant message with `metadata.request_id` exists |
| Job save | assistant message + `attach_to_message!` | — | two jobs for one request | same key, checked inside the transaction |
| Code copy swap | filesystem: `rename(<rev>.tmp, <rev>)`, then `ln -sfn` via temp link + `rename` | per-box `flock` on `shared/support_assistant_code/.build.lock` | two deploys on one box | rev directory exists → `:unchanged` |
| Turn pinning | — | — | `current` moving mid-turn | rev resolved once in the job and passed down |

**Reviewer checks**
- [ ] No LLM/HTTP call inside a DB transaction
- [ ] The `current` swap is atomic (`rename` of a symlink), never `rm` + `ln`

---

## Background Jobs

| Job | Queue | Trigger | Retry / backoff | Discard on | Concurrency guard | Timeout |
|---|---|---|---|---|---|---|
| `SupportAssistantTurnJob` | `:default` | `create` (CS web) | `sidekiq_options retry: 0` | `ActiveRecord::RecordNotFound` | `request_id` check | `Timeout.timeout(300)` |
| `SupportAssistantReadRetentionJob` | `:low` | Sidekiq::Cron `0 21 * * *` | 3 | — | idempotent delete | — |
| `WhatsappAgentJob` | unchanged | unchanged | unchanged | — | — | unchanged (25-call cap bounds CS turns) |

**Reviewer checks**
- [ ] A turn job run twice is harmless (second exits on the existing answer)
- [ ] The cron entry is registered in `config/initializers/sidekiq.rb` next to `SupportConsoleRetentionJob`

---

## External Integrations

| Call | Method + path | Auth | Timeouts | Rate limit handling | Error → exception |
|---|---|---|---|---|---|
| LLM (firm's provider) | RubyLLM chat | firm's key from `EntitySetting` (CapHive fallback) | provider default; turn 300 s | provider 429 → RubyLLM error → "Not answered" | `RubyLLM::Error` → broadcast failure |
| git (deploy box) | `git --git-dir=<deploy_to>/repo archive <sha>` | local | 120 s | — | non-zero → build skipped, alert |

**Reviewer checks**
- [ ] Keys never logged; prompts not logged in full (only tool names and summaries)

---

## Error Mapping and Logging

| Exception / outcome | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `McpGovernance` `:mcp_off` | `/mcp` | controller | JSON-RPC −32000, today's text | — |
| `:mcp_not_enabled` | `/mcp` | controller | −32001, today's text | — |
| `:role_not_allowed` | `/mcp` | controller | −32002, today's text | — |
| `:client_not_allowed` | `/mcp` | controller | −32003, today's text | — |
| Gate refused | `create` | Pundit | "Access Denied" (403) | Pundit log |
| Gate refused at job start | job | job | "Not answered: this assistant is no longer available" | info |
| `Timeout::Error` | job | job | "Not answered: the request timed out…" | error log with `request_id` |
| `GenericChatAgent::MaxToolIterationsExceeded` | engine | engine (exists) | auto-escalation message | existing |
| Tool exception | tool | bridge/tool rescue | — (LLM gets `{error: "lookup failed"}`) | read log `error`; Rails log with class |
| Path blocked | `PathGuard` | tool | — | read log `denied`, `flagged`, notifier |
| Copy missing | `SupportAssistantCodeCopy` | provider | answer without code tools | warn log |
| Scan finding | build | rake | — (deploy continues) | stdout names file; notifier `build_scan_failed` |
| Read-log insert fails | model | model rescue | — | error log |

**Reviewer checks**
- [ ] No bare `rescue => e` that swallows silently (each logs class + ids)
- [ ] `/mcp` error codes and texts asserted unchanged (E39)

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | `support_assistant?` on render/create/job/WhatsApp; data tools use each model's `policy_scope`; admin log super-only |
| Tenant isolation | agent `belongs_to_entity?`; tools run as the user; "not found or no access" for both cases |
| Secrets | not in copy (exclusions + scan); answer filter compares masked firm key values; read log stores summaries only |
| Input / output sanitisation | answers rendered by the chat kit's existing sanitised markdown; code inputs only through `PathGuard` |
| Mass assignment | `create` permits four params; `entity_id` never read from params |

**Reviewer checks**
- [ ] A user from another entity cannot reach any record through `create`, the job, any data tool or the admin log

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | none new; LLM keys per firm (existing). `SUPPORT_ASSISTANT_CODE_DIR` default `<deploy_to>/shared/support_assistant_code` (dev: `tmp/support_assistant_code`) |
| Feature flag | per-firm `permissions.enable_support_assistant` (off) |
| Cron / schedules | `SupportAssistantReadRetentionJob` `0 21 * * *` |
| Deploy order | migration → code → `deploy:updated` builds copy → restart |
| Rollback | untick the permission; tables can stay; old releases ignore the copy dir |
| IN / US | independent: each region's deploy builds its own copy; pilot firm chosen per region |

**Reviewer checks**
- [ ] Safe to deploy with the permission off everywhere (no window, no tools, no build impact on deploy time beyond ~20 s)
- [ ] A failing build step logs and continues (`on_fail` swallowed in the Capistrano task)

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/ai/support_assistant/gate.feature` | shared setup firms | entity, user, support_agent | `Given "{firm}" has every Support Assistant switch on`, `Given "{switch}" is off` |
| `…/answers.feature`, `why_answers.feature` | scripted LLM; clock stub for E6 | capital_commitment, allocation_run | `Given the assistant will call:` (table of tool + args), `And then answer:` (docstring) |
| `…/data_tools.feature` | scripted LLM | — | `Then the assistant was offered the user's MCP tools` |
| `…/code_tools.feature`, `code_copy.feature` | `test/fixtures/support_assistant_code/` tree; `SUPPORT_ASSISTANT_CODE_DIR` → tmp per worker | — | `Given the code copy "test0001" is built from the fixture tree` |
| `…/answer_check.feature` | scripted final answers | — | reuse answer-layout steps from `features/step_definitions/ai/ai_chat_steps.rb` |
| `…/read_log.feature` | — | — | `Then the read log for that answer has {n} rows` |
| `…/unchanged_chats.feature` | existing LP/console stubs | — | reuse `features/step_definitions/ai/cs_agent/*`, LP steps |
| `features/api/mcp_coverage_tools.feature` | bearer token helper (existing MCP features) | approval, workflow_instance, import_upload, email_bounce_event | `When the client calls "{tool}" with:` |
| `features/security/support_assistant_isolation.feature` | Blue Peak tenant | — | style of `tenant_isolation_batch1.feature` |

- **Scripted LLM** (`features/support/scripted_llm.rb`): replaces `LlmService.ruby_llm_chat` with an
  object honouring `with_instructions`, `with_tools`, `before_tool_call`, `add_message`, `ask`; `ask`
  looks up each scripted tool by name in the registered tools, calls `execute` (firing
  `before_tool_call`, so the 25-cap is real), then returns the scripted text. Unknown name → "unknown tool".
- Runs: `TEST_ENV_NUMBER=$RANDOM`, pcuc `-n 4`, in the background; no code edits during runs.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `SupportAssistantTurnJob` | Job | ai/support_assistant | `perform(ids…)` | `AssistantQueryJob` |
| `McpGovernance` | Service | ai/mcp_server | `.check` | `McpController#enforce_entity_governance!` |
| `McpToolRegistry` | Service | ai/mcp_server | `.for`, `.find` | `McpController#authorized_tools` |
| `McpToolBridge` | Service | ai/mcp_server | `.tools_for` | `SearchUserGuidesTool` (RubyLLM::Tool) |
| `List*Tool` / `Explain*Tool` | MCP tool | ai/mcp_server | ontology-bound `.call` | `ListCapitalCallsTool` |
| `McpRecordLookup` | Service | ai/mcp_server | `.find(user:, type:, id:)` | `AuditTrail` component's record pattern |
| `SearchCode` etc. | RubyLLM tool | ai/support_assistant | `execute` | `SearchUserGuidesTool` |
| `PathGuard` | Service | ai/support_assistant | `#resolve` | `ImportUtil#import_file_path` |
| `SupportAssistantCodeCopy` | Service | ai/support_assistant | `.build!`, `.current_rev`, `.root` | `SupportConsoleCodeArchive` |
| `SupportAssistantAnswerFilter` | Service | ai/support_assistant | `#call` | `SupportConsolePersonalFields` (masking) |
| `SupportAssistantRead` | Model | ai/support_assistant | `.record_read!` | `SupportConsoleQuery` |
| `SupportAssistantReadFlaggedNotifier` | Notifier | ai/support_assistant | Noticed | `SupportConsoleQueryFlaggedNotifier` |
| `SupportAssistantReadPolicy` | Policy | ai/support_assistant | `index?`, `show?` | `SupportConsoleQueryPolicy` |

---

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `SupportAgentChatsController#create` (CS) | `SupportAgentPolicy#support_assistant?` | `policy_scope(SupportAgent).find` (existing load) | `message, session_id, new_session, request_id` | agent entity = user entity; session belongs to user + agent | X2, X5, X8, X9 |
| `SupportAssistantTurnJob` | same, re-run | `User.find`, `SupportAgent.find_by(id:, entity_id: user.entity_id)`, `AgentChatSession.find_by(id:, analyst: user, support_agent:)` | ids | as left | X10 |
| WhatsApp CS dispatch | same | existing dispatcher load | — | as left | X11 |
| Each data tool | the model's `policy_scope` (+ `show?` for record lookups) | data manager / `McpRecordLookup` | ontology-validated args | Pundit | X13–X17, X41–X45 |
| Each code tool | — (no data) | `PathGuard` under pinned root | `path`, `from`, `to`, `query`, `name`, `path_prefix` | n/a | X18–X24 |
| Admin read log | `SupportAssistantReadPolicy` (super) | `policy_scope` | Administrate filters | super only | X38, X39 |
| LLM call | — | `LlmService.ruby_llm_chat(entity:)` | — | firm's provider | X33 |

**`PathGuard` rule order:** (1) reject empty, absolute, `~`, NUL, any `..` segment, backslash;
(2) `File.join(root, path)` → `File.realpath` (missing → `:missing`); (3) must start with `root + "/"`;
(4) `File.file?` and not `File.symlink?`; (5) extension in allow-list; (6) basename ≠ `symbols.json`.
Steps 1 and 3 → `:blocked` (flagged); others → `:missing`.

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13 Stored paths | N/A — no stored paths | — | — |
| 14 File names from data | `PathGuard` (realpath confinement; symlinks deleted at build) | `path_guard.rb`, `support_assistant_code_copy.rb` | X18–X24 |
| 15 Hosts and URLs | `view_link` route helpers (existing in MCP tools) | tools | — |
| 16 Enforce at the endpoint | `support_assistant?` in controller, job, dispatcher, dashboard | as listed | X2, X5, X10, X11 |
| 17 Impersonation | gate refuses when `support_user_id` is present ("Login as"); support's own login in the firm is allowed | `support_agent_policy.rb` | X7, H41 |
| 20 Security events | none new (entity audit records the permission change) | — | H2 |
| 21 PII and secrets | no new PII column; `argument_summary` truncation; filter masks firm keys | `support_assistant_read.rb`, filter | E26, X30, X31 |
| 23 Front end | existing chat-kit markdown sanitiser | `ai_chat` helper | E24 |
| 24 Switch-on | permission off by default; post-deploy pilot step | `entity_enabled.rb` | post-deploy |

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `exists?`/counts only; rubocop cop |
| Dedup in SQL, batch bulk operations | Applies | retention `in_batches` on id; no `.uniq` on plucks |
| `account_entries`: needed columns only; no speculative `includes` | Applies | `explain_account_entry` one row, `BREAKDOWN_COLUMNS` |
| Screen dates via `l(...)`; emails `Mon dd, yyyy` | Applies | version line "data as of" via `l(time)`; no emails |
| Date inputs `f.date_field` | N/A | no date inputs |
| Every query entity-scoped; Pundit everywhere | Applies | see Security Detail |
| MCP tool surfaces only via ontology YAML | Applies | 11 YAMLs; `mcp_ontology.feature` (E33) |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | Test Plumbing |
| rubocop clean incl. `IRM/RelationBlankPresent` | Applies | each phase gate |
| No query in a row loop; `PROSOPITE=1` clean | Applies | Query budget rows; admin list `includes` |
| Screens copy their reference | Applies | window = itself; admin list = Support Console queries |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
