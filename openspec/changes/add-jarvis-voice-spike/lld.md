# Jarvis voice spike (Phase 0) — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/ai/jarvis-voice/spec.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)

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

- **Gemini token request shape was researched in task 1.1** (single use, start window, expiry; lock of instruction/tools unconfirmed and not relied on; Vertex has no tokens) — see [External Integrations](#external-integrations) and design › Changed during the build.
- **Result cache holds investor names and amounts in Redis for ≤ 15 min** — see [Schema Detail › Redis keys](#redis-keys) and [Security Review](#security-review).
- **Tool name resolution** is a hash lookup over `McpToolBridge.tools_for(...)` filtered by the YAML allowlist — never a constant lookup from params ([Method Contracts › JarvisToolAllowlist](#method-contracts)).
- **Per-firm allowances are snapshotted** onto the session row at start (`lookup_limit`, `minute_limit`), so a lookup reads no `entity_settings`; a change applies from the next session — see [Schema Detail](#schema-detail) and [Method Contracts](#method-contracts) (design D9).
- **Allowance fields are super-admin only** although the admin area also admits the `support` role — guarded in `Admin::EntitySettingsController#update`, not just hidden ([Security Detail](#security-detail)).
- **Session lookup counter under a row lock** on `jarvis_sessions` per tool call — one extra `SELECT … FOR UPDATE` per lookup; acceptable at the default 150/session ([Transactions](#transactions-locking-and-concurrency)).
- **`AiSelfGpUser` extraction touches `SupportAgentPolicy`** — behaviour must stay identical; existing Support Assistant features are the regression guard ([File Map](#file-map)).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① Panel | `app/packs/ai/jarvis/views/jarvis/_panel.html.erb` | New | Card markup, data attributes (urls, limits) |
| ① Panel | `app/javascript/controllers/jarvis_controller.js` | New | States, hold-to-talk, relay tool calls, captions, turn reports |
| ① Panel | `app/javascript/custom/jarvis/gemini_live_client.js` | New | Gemini Live websocket wrapper (only Gemini-aware JS) |
| ① Panel | `app/javascript/custom/jarvis/fake_live_client.js` | New | Scripted client for Cucumber (loaded only when `data-jarvis-fake` set in test) |
| ① Panel | `public/jarvis/pcm_worklet.js` | New | AudioWorklet: 16 kHz PCM capture (served as a static file; worklets can't be importmap modules) |
| ① Panel | `app/packs/core/entities/views/entities/_fm_dashboard.html.erb` | Modified | Render `jarvis/_panel` on the GP (fund manager) dashboard when `policy(JarvisSession).new?` (`custom/jarvis/*` is already covered by `pin_all_from "app/javascript/custom"`) |
| ② Gate | `app/packs/ai/jarvis/controllers/jarvis_sessions_controller.rb` | New | create, reconnect, destroy |
| ② Gate | `app/packs/ai/jarvis/policies/jarvis_session_policy.rb` | New | Gate + Scope (own sessions) |
| ② Gate | `app/packs/ai/base/services/ai_self_gp_user.rb` | New | "GP acting as themselves" rule (D3) |
| ② Gate | `app/packs/ai/support_agents/policies/support_agent_policy.rb` | Modified | Call `AiSelfGpUser.allowed?` (no behaviour change) |
| ② Gate | `app/packs/ai/jarvis/services/jarvis_token_service.rb` | New | Mint Gemini short-lived token |
| ② Gate | `app/packs/ai/jarvis/services/jarvis_limits.rb` | New | `DEFAULTS`, `CEILINGS`, `for(entity)`, session/day and lookup limits |
| ② Gate | `app/packs/core/entities/models/entity_setting.rb` | Modified | Validations for the four `jarvis_*` allowances against `JarvisLimits::CEILINGS` |
| ② Gate | `app/packs/core/dashboards/entity_setting_dashboard.rb` | Modified | Show/edit the four allowances (blank = default hint) |
| ② Gate | `app/packs/core/base/controllers/admin/entities_controller.rb` | Modified | `update`: refuse nested `jarvis_*` changes unless `current_user.has_role?(:super)` (settings are edited nested in the entity form; `entity_settings_controller` has no route) |
| ② Gate | `app/packs/core/entities/models/concerns/entity_enabled.rb` | Modified | Append `enable_jarvis` to `permissions` flags |
| ③ Voice | `app/packs/ai/jarvis/services/jarvis_tool_declarations.rb` | New | Gemini function declarations from allowed tools + `show_table` |
| ③ Voice | `app/packs/ai/jarvis/config/jarvis_instruction.md.erb` | New | System instruction template |
| ④ Lookups | `app/packs/ai/jarvis/controllers/jarvis_tool_calls_controller.rb` | New | One tool call |
| ④ Lookups | `app/packs/ai/jarvis/services/jarvis_tool_runner.rb` | New | Dispatch, recorder, cache write |
| ④ Lookups | `app/packs/ai/jarvis/services/jarvis_tool_allowlist.rb` | New | YAML ∩ `McpToolBridge.tools_for` |
| ④ Lookups | `app/packs/ai/jarvis/config/jarvis_tools.yml` | New | Allowed tool names |
| ⑤ Cache | `app/packs/ai/jarvis/services/jarvis_result_cache.rb` | New | Redis read/write |
| ⑥ Table | `app/packs/ai/jarvis/services/jarvis_answer_table.rb` | New | Build table data, totals |
| ⑥ Table | `app/packs/ai/jarvis/services/jarvis_filter_label.rb` | New | Server header line |
| ⑥ Table | `app/packs/ai/jarvis/views/jarvis/_answer_table.html.erb` | New | Table partial |
| ⑦ Records | `app/packs/ai/jarvis/models/jarvis_session.rb`, `jarvis_turn.rb`, `jarvis_lookup.rb` | New | Models |
| ⑦ Records | `app/packs/ai/jarvis/controllers/jarvis_turns_controller.rb` | New | Turn reports |
| ⑦ Records | `app/packs/ai/jarvis/services/jarvis_figure_check.rb` | New | Spoken vs looked-up numbers |
| ⑦ Records | `app/packs/ai/jarvis/jobs/jarvis_retention_job.rb` | New | Delete per firm's retention days (default 90) |
| ⑦ Records | `app/packs/ai/jarvis/services/jarvis_spike_score.rb` | New | Score report |
| ⑦ Records | `app/packs/ai/jarvis/config/jarvis_spike_questions.yml` | New | 30 questions + targets |
| ⑦ Records | `lib/tasks/jarvis.rake` | New | `jarvis:seed_demo`, `jarvis:score` |
| ⑦ Records | `config/initializers/sidekiq.rb` | Modified | Cron for `JarvisRetentionJob` |
| All | `config/routes.rb` | Modified | `resources :jarvis_sessions, only: %i[create destroy] { post :reconnect; resources :tool_calls, :turns, only: :create }` |
| All | `db/migrate/*_create_jarvis_tables.rb`, `db/migrate/*_add_jarvis_allowances_to_entity_settings.rb`, `db/schema.rb`, `db/schema_test.rb` | New / Modified | Three tables + four `entity_settings` columns |
| All | `config/initializers/filter_parameter_logging.rb` | Modified | Filter `token` in Jarvis responses' logs |
| All | `app/packs/core/base/services/dev_pii_scrubber.rb` | Modified | Scrub `jarvis_turns.heard_text/spoken_text` |
| All | `app/packs/core/security_events/services/security_events.rb` (+ catalogue) | Modified | Kind `jarvis_enabled` |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here, and nothing here is missing from it
- [ ] New folder `app/packs/ai/jarvis/` follows the sibling `support_assistant/` layout (no `package.yml` under `app/packs/ai`); web server and Sidekiq restarted after adding it

---

## Schema Detail

**`jarvis_sessions`** (new): server handle for one sitting.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id` | Added | bigint | — | no | — | FK, `(entity_id, status)` | Tenant; `attr_readonly` |
| `user_id` | Added | bigint | — | no | — | FK, `(user_id, created_at)` | Owner; daily count |
| `status` | Added | string | 10 | no | "open" | in composite | `open`/`ended`; short fixed values |
| `expires_at` | Added | datetime | — | no | — | — | 15-minute cap |
| `ended_at` | Added | datetime | — | yes | — | — | Set on end |
| `live_model` | Added | string | 80 | no | — | — | Model locked into the token |
| `lookups_count` | Added | integer | — | no | 0 | — | Counted against `lookup_limit` |
| `lookup_limit` | Added | integer | — | no | — | — | Snapshot of the firm's lookups per session at start (D9) |
| `minute_limit` | Added | integer | — | no | — | — | Snapshot of the firm's lookups per minute at start (D9) |

**`jarvis_turns`** (new): one browser-reported turn.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id`, `user_id` | Added | bigint | — | no | — | FK | Scoping |
| `jarvis_session_id` | Added | bigint | — | no | — | FK, unique `(jarvis_session_id, turn_seq)` | One row per turn |
| `turn_seq` | Added | integer | — | no | — | in unique | Joins lookups |
| `heard_text` | Added | text | 2,000 chars (validated) | yes | — | — | Review/scoring |
| `spoken_text` | Added | text | 4,000 chars (validated) | yes | — | — | Figure check |
| `first_word_ms`, `total_ms` | Added | integer | 0–120,000 (validated) | yes | — | — | Speed target |
| `figure_check` | Added | string | 10 | no | "none" | — | `ok`/`mismatch`/`none` |
| `created_at` | Added | datetime | — | no | — | index | Retention |

**`jarvis_lookups`** (new): one server-run read.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id`, `user_id` | Added | bigint | — | no | — | FK | Scoping |
| `jarvis_session_id` | Added | bigint | — | no | — | FK, unique `(jarvis_session_id, call_ref)`, `(jarvis_session_id, turn_seq)` | Idempotency, turn join |
| `turn_seq` | Added | integer | — | no | — | in index | Which turn |
| `call_ref` | Added | string | 64 | no | — | in unique | Gemini call id |
| `tool_name` | Added | string | 80 | no | — | — | Tool names are short |
| `args_summary` | Added | string | 255 | no | "" | — | `McpToolBridge.summarize` caps at 255 |
| `outcome` | Added | string | 10 | no | — | — | `ok`/`refused`/`error` |
| `reason` | Added | string | 60 | yes | — | — | Bridge truncates reasons to 60 |
| `row_count` | Added | integer | — | yes | — | — | Review without rows |
| `figures` | Added | json | ≤ 100 numbers | yes | — | — | Figure check |
| `duration_ms` | Added | integer | — | yes | — | — | Speed breakdown |
| `created_at` | Added | datetime | — | no | — | index | Retention |

**`entity_settings`** (existing): the firm's Jarvis allowances; blank = default.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `jarvis_sessions_per_day` | Added | integer | ≥ 1 | yes | null | — | Override of 100 |
| `jarvis_lookups_per_session` | Added | integer | ≥ 1 | yes | null | — | Override of 150 |
| `jarvis_lookups_per_minute` | Added | integer | 1–120 | yes | null | — | Override of 30; ceiling protects DB |
| `jarvis_retention_days` | Added | integer | 30–3650 | yes | null | — | Override of 90; bounds PII retention |

- Null (not a stored default) so a change to `JarvisLimits::DEFAULTS` reaches every firm without a data migration.

### Redis keys

| Key | Value | TTL | Why |
|---|---|---|---|
| `jarvis:result:<session_id>:<call_ref>` | JSON `{tool, args, columns, rows (≤ 50), total, fetched_at}` | Seconds left in session (≥ 1) | Answer table source |
| `jarvis:lookups:<user_id>` | Sorted set of lookup times (sliding 60 s window; changed during the build, see design) | 120 s | lookups per minute |
| `jarvis:reconnects:<session_id>` | Integer | Seconds left in session | Reconnect cap (E24) |

**Migration safety:** three new empty tables plus four nullable columns on `entity_settings` (one row per firm, small; instant add); no backfill; reversible; `db/schema.rb` and `db/schema_test.rb` both updated (local `db:migrate` drift rule: restore and hand-insert, then `db:clean_schema`).

**Reviewer checks**
- [ ] Every new or changed column and index has a "why", and none is unjustified
- [ ] Every foreign key has an index, and every uniqueness rule is enforced by a unique index
- [ ] Column limits match validation limits
- [ ] Migration is reversible and safe on the production table size

---

## Method Contracts

| Class | Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|---|
| `AiSelfGpUser` | `.allowed?(user)` | User | Boolean | — | — | Yes |
| `JarvisSessionPolicy` | `#new?`, `#create?` | — | Boolean / refusal reason via `#refusal` | — | — | Yes |
| `JarvisLimits` | `.for(entity)` | Entity | `Allowance(sessions_per_day, lookups_per_session, lookups_per_minute, retention_days)` — each the firm's value or `DEFAULTS` | — | reads the already-loaded `entity.entity_setting` | Yes |
| `JarvisLimits` | `.session_allowed?(user)` | User | Boolean + the limit for the message | — | 1 count query | Yes |
| `JarvisLimits` | `.lookup_allowed!(session)` | locked JarvisSession | true or `[:session_limit, n]` / `[:minute_limit, n]` (n from the session snapshot, for the message) | — | Redis INCR; `lookups_count += 1` | No — call once per new call_ref |
| `JarvisTokenService` | `.call(session)` | JarvisSession | `{token:, expires_at:}` | `JarvisTokenService::Error` | HTTPS to Google | No (new token each call) |
| `JarvisToolDeclarations` | `.for(user:, entity:)` | — | Array of Gemini function declarations | — | — | Yes |
| `JarvisToolAllowlist` | `.tools_for(user:, entity:, recorder:)` | — | `Hash{name => McpToolBridge::Tool}` | — | — | Yes |
| `JarvisToolRunner` | `.call(session:, call_ref:, name:, args:, turn_seq:)` | strings/hash | `{for_model:, screen_html:}` | — | Lookup row, cache write, counter | Yes per `call_ref` |
| `JarvisResultCache` | `.write(session, call_ref, data)` / `.read(session, call_ref)` | — | — / Hash or nil | — | Redis | Yes |
| `JarvisAnswerTable` | `.render(session:, call_ref:, columns:, title:)` | — | `{html:, dropped_columns:}` or nil | — | — | Yes |
| `JarvisFilterLabel` | `.call(user:, tool_name:, args:)` | — | String | — | ≤ 3 name lookups | Yes |
| `JarvisFigureCheck` | `.call(turn)` | JarvisTurn | `"ok"`/`"mismatch"`/`"none"` | — | Updates `figure_check` once on create | Yes |
| `JarvisSpikeScore` | `.call(session_ids:)` | Array | Score struct + CSV path | — | Writes `tmp/jarvis_score_<ts>.csv` | Yes |
| `JarvisSession` | `#open?`, `#expire_if_due!` | — | Boolean | — | Writes nothing (expired is derived); `end!` sets ended | Yes |

- `JarvisLimits::DEFAULTS = {sessions_per_day: 100, lookups_per_session: 150, lookups_per_minute: 30, retention_days: 90}`; `CEILINGS = {sessions_per_day: 1.., lookups_per_session: 1.., lookups_per_minute: 1..120, retention_days: 30..3650}`. Messages: "…limit of %{n} sessions…", "…this session's limit of %{n} lookups…", "…limit of %{n} lookups a minute…".
- Number parsing in `JarvisFigureCheck`: `4.2 crore` → 42,000,000; `85 lakh` → 8,500,000; `1.1 million` → 1,100,000; Hindi `करोड़` / `लाख`; plain digits with Indian grouping (`4,20,00,000`). Match if any lookup figure is within ±1%.

**Reviewer checks**
- [ ] Every raised error is handled by a caller or listed in Error Mapping
- [ ] Anything a retry can repeat is idempotent (tool calls by `call_ref`, turns by `turn_seq`)

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `JarvisSessionsController#create` | `page_path` | `create?` (`authorize JarvisSession`) | 201 JSON `{id, token, model, expires_at, limits}` | 403 `{error}`; 422 no key; 429 daily; 502 token failure |
| `#reconnect` | — | `reconnect?` on `policy_scope(JarvisSession).find(id)` | 200 `{token}` | 404 not own; 410 ended/expired; 403 gate now off |
| `#destroy` | — | `destroy?` on scoped find | 204 | 404 |
| `JarvisToolCallsController#create` | `call_ref`, `name`, `turn_seq`, `args: {}` (permitted as an arbitrary hash, then checked against the tool's schema by the bridge) | `create?` on the scoped session (open) | 200 `{for_model, screen_html?}` | 404 / 410; refusals are 200 with `for_model` refusal text (Gemini must hear them) |
| `Admin::EntitySettingsController#update` | Administrate's permitted dashboard attributes, now incl. the four `jarvis_*` | admin gate (`super` or `support`) + new check: `jarvis_*` changed → `super` only | redirect with notice | 403-style alert "Only super admins can change Jarvis limits."; validation errors re-render the form |
| `JarvisTurnsController#create` | `turn_seq`, `heard_text`, `spoken_text`, `first_word_ms`, `total_ms` | `create?` on the scoped session (open or ended < 1 min) | 201 | 404; 422 too long |

- JSON-only controllers; CSRF token sent from the panel's meta tag (same-origin fetch).
- No breadcrumbs or Turbo streams — not page actions.

**Reviewer checks**
- [ ] No action without `authorize` / `policy_scope`
- [ ] Permitted params can't set `entity_id`, `user_id` or other ownership fields
- [ ] Turbo-stream rule: N/A — JSON endpoints only; the panel swaps `screen_html` itself
- [ ] Breadcrumbs: N/A — no pages added

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| Policy scope | `JarvisSession.where(entity_id: user.entity_id, user_id: user.id)` | `(user_id, created_at)` | 1 | — |
| Daily limit | `JarvisSession.where(user_id:, created_at: Time.zone.today.all_day).count` | `(user_id, created_at)` | ≤ firm's sessions per day | — |
| Turn link | `JarvisLookup.where(jarvis_session_id:, turn_seq:)` | `(jarvis_session_id, turn_seq)` | ≤ 10 | one query |
| Idempotency | `JarvisLookup.find_by(jarvis_session_id:, call_ref:)` | unique | 1 | — |
| Retention | days per firm: one `EntitySetting.where(entity_id: JarvisSession.distinct.pluck(:entity_id)).pluck(:entity_id, :jarvis_retention_days)`; then per firm `JarvisLookup.where(entity_id:, created_at: ...days.ago).in_batches(of: 1000).delete_all` (same for turns) | `created_at` (+ `entity_id` FK index) | bounded | `in_batches`; no per-row query |
| Filter label | `McpRecordLookup.find(user, type, id)` per id in args | existing | ≤ 3 | — |

**Reviewer checks**
- [ ] Every query is scoped by `entity_id`/`user_id`, or explains why not (retention is global by design)
- [ ] No N+1; no unbounded loads
- [ ] Query budget rows in design.md have their preloads named here
- [ ] The phase's features run clean under Prosopite

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Start session | end old open + create new | `user.with_lock` | Two tabs both under the daily limit; two open sessions | — |
| Tool call | count increment only (tool runs outside) | `session.with_lock` for the counter | 121st lookup via parallel calls | `(session, call_ref)` unique |
| Turn report | insert | — | Double POST | `(session, turn_seq)` unique (rescue `RecordNotUnique` → 200) |

**Reviewer checks**
- [ ] No external HTTP call inside a transaction (token mint happens after the session row commits; on failure the session is ended)
- [ ] Lock order: user before session, everywhere

---

## Background Jobs

| Job | Queue | Trigger | Retry / backoff | Discard on | Concurrency guard | Timeout |
|---|---|---|---|---|---|---|
| `JarvisRetentionJob` | `:low` | sidekiq-cron `30 21 * * *` (after `SupportAssistantReadRetentionJob`) | Sidekiq default | — | Deletes are idempotent | — |

**Reviewer checks**
- [ ] A job that runs twice, or out of order, is harmless
- [ ] Cron registered in `config/initializers/sidekiq.rb` beside the Support Assistant entries

---

## External Integrations

| Call | Method + path | Auth | Timeouts | Rate limit handling | Error → exception |
|---|---|---|---|---|---|
| Create Live short-lived token | `POST https://generativelanguage.googleapis.com/v1beta/auth_tokens` (verified in task 1.1, 2026-12-17) | `x-goog-api-key: <EntitySetting#gemini_api_key>` | 3 s open / 5 s read | 429 → `Error(:rate_limited)`, no retry | non-2xx → `JarvisTokenService::Error` with status |
| Gemini Live socket | `wss://…BidiGenerateContentConstrained?access_token=…` (path inferred; the JS SDK hides it, confirm on first real run) | token | browser | — | close → panel reconnect once |

- Token body (task 1.1): `uses: 1`, `newSessionExpireTime: now + 60 s`, `expireTime: now + 30 min` (explicit; covers one session and a resumed reconnect), `bidiGenerateContentSetup: { model, generationConfig: { responseModalities: ["AUDIO"] }, sessionResumption: {}, systemInstruction, tools, inputAudioTranscription, outputAudioTranscription }`. Response: the token is `name`.
- The docs confirm locking only `model`, `responseModalities` and `sessionResumption`; `systemInstruction`, `tools` and transcription are sent but never relied on. Security is the allowlist plus Pundit at the tool-call endpoint, not the lock.
- Model: `ENV["JARVIS_LIVE_MODEL"]`, default `gemini-live-1`. HTTP: plain `Net::HTTP`, no new gem.
- Vertex AI offers no ephemeral tokens: Vertex-only firms need a server relay, out of scope for Phase 0 (open item).
- Sources: https://aistudio.google.com/docs/live-api/ephemeral-tokens, https://aistudio.google.com/api-reference/live, https://aistudio.google.com/docs/live-api/session-management, https://aistudio.google.com/docs/live-api/capabilities, https://aistudio.google.com/docs/live-api/tools, https://docs.cloud.google.com/vertex-ai/generative-ai/docs/live-api
- Fallback if a firm's key cannot mint tokens: none for the spike; the session ends and "Jarvis couldn't connect" shows.

**Reviewer checks**
- [ ] Secrets never logged (the key is a header; `token` filtered in logs)
- [ ] Every non-2xx status maps to a named exception

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `JarvisTokenService::Error` | token mint | `JarvisSessionsController#create` (ends the session) | "Jarvis couldn't connect — try again" | error log with entity_id, status; `ExceptionNotifier` |
| Tool `StandardError` | `McpToolBridge::Tool#execute` (already rescued) | bridge returns `{error: "lookup failed"}` | Jarvis says "That lookup failed — try again" | bridge logs `[McpToolBridge] name failed`; lookup outcome `error` |
| `ActiveRecord::RecordNotUnique` | turn insert | controller rescue | nothing (200) | debug log |
| `Redis::BaseError` | cache write/read, limits | runner: write skipped (table later "unknown reference"); limits fall back to DB counter only | possibly no table | warn log |

**Reviewer checks**
- [ ] No bare `rescue => e` that swallows errors silently
- [ ] Log lines carry entity_id, session id, call_ref

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | `JarvisSessionPolicy` for every action; sessions only via `policy_scope` |
| Tenant isolation | Scope = own user + entity; tools run with `{user:, entity:}` server context as `/mcp` |
| Secrets | Gemini key `encrypts` (existing), sent only server-to-Google; token returned once, never stored, filtered from logs |
| Input / output sanitisation | Captions `textContent`; partial uses ERB escaping; model title escaped; turn text length-capped |
| Mass assignment | Explicit permits above; no ownership ids |

**Reviewer checks**
- [ ] A user from another entity cannot reach any session, lookup, turn or cache entry through any route

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | `JARVIS_LIVE_MODEL` (staging_in only for the spike); no CapHive Gemini key used |
| Feature flag | `entities.permissions.enable_jarvis` (off) |
| Allowances | Defaults in `JarvisLimits::DEFAULTS`; per-firm overrides in Admin › Entity settings (super admins); nothing to set per region |
| Cron / schedules | `JarvisRetentionJob` daily |
| Deploy order | migration → code → cron (auto with Sidekiq restart) |
| Rollback | Untick the flag; tables can stay; dropping them loses only spike records |

**Reviewer checks**
- [ ] Safe to deploy with the feature unused, and safe to roll back

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/ai/jarvis/jarvis_gate.feature` | WebMock token stub | `:jarvis_session` | `Given Jarvis is enabled for "Demo Capital"` |
| `features/ai/jarvis/jarvis_sessions.feature` | Token stub (ok / 500); time travel | `:jarvis_session` | `When Meera starts Jarvis` / `reconnects` |
| `features/ai/jarvis/jarvis_lookups.feature` | Redis up; Demo Capital remittances | `:jarvis_session` | `When the browser forwards tool call "<name>" with args …` |
| `features/ai/jarvis/jarvis_answer_table.feature` | as above | — | `When Jarvis shows table for "<call_ref>" with columns …` |
| `features/ai/jarvis/jarvis_turns.feature` | — | `:jarvis_turn`, `:jarvis_lookup` | `When the browser reports turn …` |
| `features/ai/jarvis/jarvis_panel.feature` (@javascript) | `fake_live_client.js` scripted via `data-jarvis-script` | — | `Given the fake voice client is scripted with "<script>"` |
| `features/ai/jarvis/jarvis_spike.feature` | YAML fixture sessions | `:jarvis_turn` | `When I run the Jarvis score for …` |
| `features/ai/jarvis/jarvis_limits.feature` | — | entity_setting with allowances | `Given Demo Capital's Jarvis lookups per session is 300` / `When a super admin saves Jarvis lookups per minute 500` |
| `features/security/jarvis_isolation.feature` | — | — | reuses tenant-isolation steps |

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `JarvisSessionsController` | Controller | ai/jarvis | create/reconnect/destroy | `SupportAgentChatsController` |
| `JarvisToolCallsController` | Controller | ai/jarvis | create | `McpController` (in-process tools) |
| `JarvisTurnsController` | Controller | ai/jarvis | create | — |
| `JarvisSessionPolicy` | Policy | ai/jarvis | `new?/create?/reconnect?/destroy?` + Scope | `SupportAgentPolicy#support_assistant?` |
| `AiSelfGpUser` | Service (module_function) | ai/base | `allowed?` | `McpGovernance` |
| `JarvisLimits` | Service | ai/jarvis | `for`, `session_allowed?`, `lookup_allowed!` | `SupportAssistantLimits` (counters) + global-default/entity-override pattern |
| `JarvisTokenService` | Service | ai/jarvis | `.call` | — |
| `JarvisToolDeclarations`, `JarvisToolAllowlist`, `JarvisToolRunner` | Services | ai/jarvis | `.for`, `.tools_for`, `.call` | `McpToolBridge` |
| `JarvisResultCache`, `JarvisAnswerTable`, `JarvisFilterLabel` | Services | ai/jarvis | read/write, render, call | — |
| `JarvisSession`, `JarvisTurn`, `JarvisLookup` | Models | ai/jarvis | associations, validations, scopes | `SupportAssistantRead` |
| `JarvisFigureCheck`, `JarvisSpikeScore` | Services | ai/jarvis | `.call` | — |
| `JarvisRetentionJob` | Job | ai/jarvis | `perform` | `SupportAssistantReadRetentionJob` |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| POST `/jarvis_sessions` | `create?` | `authorize JarvisSession` | `page_path` | gate uses user.entity | X1–X6 |
| POST `reconnect` | `reconnect?` | `policy_scope(JarvisSession).find` | — | scope | X7 |
| DELETE session | `destroy?` | scope | — | scope | X7 |
| POST `tool_calls` | `create?` (open) | scope | `call_ref, name, turn_seq, args` | scope + tool server context | X7, X9, X10, X11, X15 |
| POST `turns` | `create?` | scope | turn fields | scope | X7 |
| Gemini token mint | — | — | — | firm key of `session.entity` | H2, X16 |
| `JarvisRetentionJob` | — | — | — | per-firm delete by that firm's days | E12, E20 |
| Admin allowance edit | admin gate + `super` check in `update` | Administrate `requested_resource` | dashboard attributes | n/a (CapHive staff) | X19, X21 |
| Firm Entity Settings form | `EntityPolicy` (unchanged) | existing | `ENTITY_SETTING_ATTRIBUTES` (no `jarvis_*`) | existing | X20 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13 Stored paths | N/A — columns matched against cached keys (`Hash#slice`), no `send` | `jarvis_answer_table.rb` | E7 |
| 15 Hosts and URLs | `page_path` validated with `SupportAssistantPageRef::PATH` | `jarvis_sessions_controller.rb` | X15 |
| 17 Impersonation | `AiSelfGpUser.allowed?` refuses `support_user_id` | `ai_self_gp_user.rb` | X4 |
| 20 Security events | `SecurityEvents.record` kind `jarvis_enabled` + catalogue entry | `security_events.rb` | E17 |
| 11 Audit | `Trackable` already on `EntitySetting` (associated with entity) records allowance changes | `entity_setting.rb` | E23 |
| 21 PII and secrets | `filter_parameters` `:token` (Jarvis); `DevPiiScrubber` covers `jarvis_turns.heard_text/spoken_text` | initializers, `dev_pii_scrubber.rb` | E12 |
| 23 Front end | `textContent` for captions; ERB-escaped partial | `jarvis_controller.js`, `_answer_table` | X17 |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | Limits and links use `count`/`exists?` |
| Dedup in SQL, batch bulk operations | Applies | Retention `in_batches.delete_all` |
| Select only needed columns for `account_entries`; no speculative `includes` | Applies | Jarvis never queries them; MCP tool's own selection; cache ≤ 50 rows |
| Screen dates via `l(...)`; email format | Applies (screen) | Table dates and header time via `l`; no emails |
| Date inputs / JS dates | Applies (JS) | Panel shows no dates; server renders them |
| Every query entity-scoped; Pundit on every action | Applies | See Security Detail |
| MCP surfaces only via ontology YAML | Applies | Jarvis reuses tool schemas; no hand-written attribute lists |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | tasks.md |
| Rubocop incl. `IRM/RelationBlankPresent` | Applies | tasks.md |
| No query inside a row loop; Prosopite clean | Applies | Table rows from Redis; label lookups ≤ 3 |
| Screens copy the reference in *Screen standards* | Applies | Panel card copies the Support Assistant window card |

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
