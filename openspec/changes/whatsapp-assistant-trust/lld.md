# WhatsApp Assistant — Trust and Oversight (Phase 2) — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Tasks](tasks.md)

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

- **Session split (D4)** — a different choice after answered questions creates a new session and moves the menu round's rows to it. The most intricate change; see [Method Contracts](#method-contracts) and [Transactions](#transactions-locking-and-concurrency).
- **Inbox keyed by number (D5)** — `WhatsappInbox` and the dispatcher's entry point change from `user_id:` to `wa_id:`. See [Method Contracts](#method-contracts).
- **Two new `role` values on `agent_chat_messages`** and a history filter in `GenericChatAgent` — every other reader of WhatsApp sessions must cope. See [Queries and Indexes](#queries-and-indexes).
- **`GenericChatAgent#persist_conversation` skips the user row when `question_message:` is given** — a shared operation also used by the Support Assistant's background turns.
- **Only gate added is the user's `whatsapp_enabled`** (D1) — day-one effect: most investors are told to switch it on. See [Configuration and Rollout](#configuration-and-rollout).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① Webhook | `app/packs/ai/support_agents/jobs/whatsapp_agent_job.rb` | Modified | logins on the number; STOP and switch-off replies; deliver by number |
| ① Webhook | `app/packs/ai/support_agents/services/whatsapp_inbox.rb` | Modified | queue and lock keyed by number |
| ② Who is writing | `app/packs/ai/support_agents/services/whatsapp_logins.rb` | New | number → logins; switch rule |
| ③ Assistants on offer | `app/packs/ai/support_agents/services/whatsapp_assistants.rb` | New | pooled choices (agent + login + label) |
| ④ Conversation | `app/packs/ai/support_agents/services/whatsapp_chat_dispatcher.rb` | Modified | per-number entry, choices with logins, session split, limits for both agents, welcome line, record messages |
| ⑤ Transcript | `app/packs/ai/support_agents/models/agent_chat_message.rb` | Modified | `ROLES`, validation, `model_history` scope |
| ⑤ Transcript | `app/packs/ai/support_agents/services/generic_chat_agent.rb` | Modified | history = `model_history`; skip user row with `question_message` |
| ⑤ Escalations | `app/packs/ai/customer_support_agent/views/customer_support_escalations/show.html.erb` | Modified | label the new roles |
| ⑥ Screen | `app/packs/ai/support_agents/controllers/whatsapp_conversations_controller.rb` | New | index (frame), show |
| ⑥ Screen | `app/packs/ai/support_agents/views/whatsapp_conversations/{index,_list,show,_message}.html.erb` | New | list, transcript |
| ⑥ Screen | `app/packs/ai/support_agents/views/support_agents/show.html.erb` | Modified | lazy pill + frame |
| ⑥ Screen | `app/packs/ai/support_agents/policies/support_agent_policy.rb` | Modified | `whatsapp_conversations?` |
| ⑥ Screen | `config/routes/ai.rb` (or where support_agents routes live) | Modified | nested `whatsapp_conversations` index/show |
| ② Schema | `db/migrate/*_add_index_users_on_call_code_and_phone.rb`, `db/schema.rb`, `db/schema_test.rb` | New / Modified | the index |
| Simulator | `lib/tasks/whatsapp_chat.rake` | Modified | deliver by number |
| Tests | `features/ai/whatsapp_assistant_trust.feature`, `features/ai/whatsapp_conversations.feature`, `features/step_definitions/ai/whatsapp_assistant_trust_steps.rb`, `features/step_definitions/ai/whatsapp_conversations_steps.rb` | New | H/E/X |
| Tests | Phase 1 WhatsApp steps (`whatsapp_interactive_options_steps.rb`, `whatsapp_assistant_flow_steps.rb`) | Modified | inbox lock by number; users created with `whatsapp_enabled: true` |
| Docs | `docs/modules/ai/whatsapp_integration/{business_design,technical_design}.md` | Modified | Phase 2 behaviour |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here, and nothing here is missing from it
- [ ] Files follow the pack layout and Packwerk boundaries

---

## Schema Detail

**`users`** (existing): index only, so a number's logins are found without a full scan.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `(call_code, phone)` | New index | — | — | — | — | `index_users_on_call_code_and_phone`, **non-unique** | ① and every inbox drain load all logins on a number; non-unique because several logins may share a number (D2) |

**Migration safety:**
- `users` is small (thousands of rows); MySQL 8 builds the index online (`ALGORITHM=INPLACE, LOCK=NONE`).
- Reversible (`add_index` / `remove_index`). No backfill.
- `db/schema.rb` and `db/schema_test.rb` both updated; run `db:clean_schema` afterwards.
- No other schema change: roles are a string (limit 20 fits `whatsapp_out`); menu data lives in existing JSON columns.

**Reviewer checks**
- [ ] The index is non-unique and covers `(call_code, phone)` in that order (the job filters on both)
- [ ] Migration reversible; both schema files updated

---

## Method Contracts

**`WhatsappLogins`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.on_number(wa_id)` | String, digits with country code | `Data(all: Array<User>, enabled: Array<User>)`, ordered by id | — | none | Yes |

- Split: `phone = wa_id[-10..]`, `call_code = wa_id[..-11]` (as Phase 1).
- `enabled` = `all.select(&:whatsapp_enabled?)` — no second query.

**`WhatsappAssistants`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.choices_for(users)` | `Array<User>` (enabled logins) | `Array<Choice(agent:, user:, label:)>`, LP first by fund manager name, then by investor name | — | none | Yes (read) |

- Per login: Phase 1 `eligible_agents` rules, moved here unchanged.
- An LP agent reached by 2+ logins → one choice per login, `label = "#{entity.name} · #{investor_name}"` (WhatsApp list row title cut to 24 characters by `WhatsappOptions`; full text in the description).
- The Support Assistant → one choice, the first login allowed.

**`WhatsappInbox`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.deliver(wa_id:, message_text:, conversation_id: nil)` | String | — | — | RPUSH on `whatsapp_inbox:<env>:<wa_id>:queue`; drain | No (a message) — dedupe is upstream (W17) |
| `.drain(wa_id)` | String | — | — | lock `…:<wa_id>:lock` NX EX 300; LPOP → `WhatsappChatDispatcher.call(wa_id:, …)` | Yes |

**`WhatsappChatDispatcher`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call(wa_id:, message_text:, conversation_id: nil)` | String | — | — (rescues; W15) | sessions, messages, WATI sends | No (a message) |

Private additions:
- `current_session` — newest `active` WhatsApp session with `analyst_id IN logins.enabled.ids`, updated in 30 minutes.
- `select_choice(session, choice)` — same `(agent, user)` or no `user`/`assistant` rows → point the session (`support_agent`, `analyst`, `chattable`); else `split_session(session, choice)`.
- `split_session` — in a transaction: create `AgentChatSession(analyst: choice.user, support_agent: choice.agent, channel: "whatsapp", wa_state: "active")`, `AgentChatMessage.where(id: menu_message_ids, agent_chat_session_id: session.id).update_all(agent_chat_session_id: new.id)`, reset the old session's `wa_state` to nil.
- `record(session, role, content, metadata = {})` — one `create!`; rescued and logged; ids added to `wa_metadata["menu_message_ids"]` while a menu round is open.
- `limits_refused?(session, agent)` — replaces `support_assistant_refused?`; gate Support-Assistant-only, limits for both, against `session.analyst`.
- `hold_question` — saves a `whatsapp_in` row, keeps its id in `wa_metadata["held_question_id"]`; when asked, updated to `role: "user"` and passed as `question_message:`.

**`AgentChatMessage`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `ROLES` | — | `%w[user assistant whatsapp_in whatsapp_out]` | — | — | — |
| `.model_history` | — | scope `where(role: %w[user assistant])` | — | — | — |

**`GenericChatAgent`** (Operation) — `load_conversation_history` uses `model_history`; `persist_conversation` skips creating the user row when `ctx[:question_message]` is present.

**Reviewer checks**
- [ ] `GenericChatAgent` change is a no-op for callers that don't pass `question_message`
- [ ] Recording a message never raises out of the dispatcher
- [ ] STOP and the switch-off reply never reach the inbox or limits
- [ ] After a split, the old session has no `whatsapp_in`/`whatsapp_out` rows from the moved round

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `WhatsappConversationsController#index` | `q` (string ≤ 100), `period` (`7`/`30`/`90`/`all`), `page` | `authorize(@support_agent, :whatsapp_conversations?)`; agent via `policy_scope(SupportAgent).find` | frame `whatsapp_conversations` | 403 via Pundit |
| `WhatsappConversationsController#show` | `id` | same; session from `@support_agent.agent_chat_sessions.where(channel: "whatsapp").find(params[:id])` | page | 404 / 403 |

**Reviewer checks**
- [ ] No action without `authorize`; sessions only through the authorized agent
- [ ] No write action exists
- [ ] `show` sets `@bread_crumbs`; `index` renders only its frame for `turbo_frame_request?`

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| ② | `User.where(call_code:, phone:).order(:id)` | new `(call_code, phone)` | 1–5 | — |
| ③ | `SupportAgent.for_user(user).enabled.includes(:entity)` per login | existing | ≤ 10 | entity preloaded |
| ③ | `InvestorAccess.approved.where(user_id: login_ids, entity_id: agent_entity_ids).joins(:investor).pluck(:user_id, :entity_id, "investors.investor_name")` | `investor_accesses(user_id)` | ≤ 20 | one pluck replaces Phase 1's per-agent `exists?` |
| ④ | `AgentChatSession.where(analyst_id: login_ids, channel: "whatsapp", status: "active").where("updated_at > ?", 30.minutes.ago).order(updated_at: :desc).first` | `agent_chat_sessions(analyst_id)` | 1 | — |
| ⑥ list | `agent.agent_chat_sessions.where(channel: "whatsapp", updated_at: period).includes(:analyst).order(updated_at: :desc)` + pagy | `agent_chat_sessions(support_agent_id)` | 25/page | `includes(:analyst)` |
| ⑥ counts | `AgentChatMessage.where(agent_chat_session_id: ids).group(:agent_chat_session_id).count` | FK index | 25 | grouped |
| ⑥ last message | `where(id: AgentChatMessage.where(agent_chat_session_id: ids).group(:agent_chat_session_id).select("MAX(id)")).pluck(:agent_chat_session_id, :content)` | PK | 25 | grouped; run on dev MySQL too |
| ⑥ investor names | `InvestorAccess.where(entity_id: agent.entity_id, user_id: analyst_ids).joins(:investor).pluck(:user_id, "investors.investor_name")` | `investor_accesses(user_id)` | 25 | one pluck |
| ⑥ search | users `first_name/last_name LIKE ?` OR analyst in accesses whose investor name `LIKE ?`, both `sanitize_sql_like` | — | — | — |
| ⑤ other readers | support console, feedback review, escalations read `where(role: "user"/"assistant")` or all rows | existing | — | escalations view labels the new roles |

**Reviewer checks**
- [ ] Every screen query goes through the authorized agent; job queries through the number's logins
- [ ] Nothing in the list's row loop queries
- [ ] Budgets from design.md asserted with "runs at most N database queries"; features clean under `PROSOPITE=1`

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Message handling | none (inbox serialises per number) | `WhatsappInbox` Redis lock per number | two logins on one phone racing | WATI message id (Phase 1) |
| Session split | new session + `update_all` of the round's rows + old `wa_state` reset | DB transaction | half-moved round | — |
| Daily count | `user.with_lock` (existing) | acting login's row | double count | — |

**Reviewer checks**
- [ ] No WATI call inside the split transaction
- [ ] Phase 1 per-user inbox keys left in Redis expire on their own (QUEUE_TTL); nothing reads them

---

## Background Jobs

N/A — no new job; `WhatsappAgentJob` keeps `retry: 0` and its queue.

**Reviewer checks**
- [ ] Re-running the job for the same message is dropped by the Phase 1 dedupe

---

## External Integrations

N/A — WATI calls unchanged (`send_session_message`, interactive senders).

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| any `StandardError` in `record` | dispatcher | rescued there | nothing different | error log with session id |
| `ActiveRecord::ActiveRecordError` in `split_session` | dispatcher | dispatcher's rescue | Phase 1 apology (W15) | error log; transaction rolled back |
| WATI refusal | WATI client | existing | numbered-text fallback / nothing | warn, last 4 digits |
| `Pundit::NotAuthorizedError` | ⑥ | ApplicationController | "not authorized" | — |
| `ActiveRecord::RecordNotFound` | ⑥ show | Rails | 404 | — |

**Reviewer checks**
- [ ] No bare rescue that hides a failed answer
- [ ] Log lines use the last 4 digits of numbers only

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | `SupportAgentPolicy#whatsapp_conversations?` = `update? && record.agent_type == "LpAssistantAgent"` |
| Tenant isolation | sessions via the authorized agent; one assistant per session (D4) |
| Secrets | none new; numbers masked on screen and in logs |
| Input / output sanitisation | transcript content escaped (`simple_format(h(...))`); no `html_safe`; menu rows render a fixed summary |
| Mass assignment | N/A — no writes |

**Reviewer checks**
- [ ] A Beta user cannot list or open anything of Alpha's by any route (X1)
- [ ] An Alpha transcript never shows Beta's name or messages (X4)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | none |
| Feature flag | none — the tab is only for LP Assistants |
| Cron / schedules | none |
| Deploy order | migration (index) → code |
| Rollback | revert code; the index is harmless. Sessions split while live stay split |
| Day one | users with `whatsapp_enabled` off are told to turn it on (local dev: 1 of 73 investor users with a phone has it on) |

**Reviewer checks**
- [ ] Safe to deploy with the screen unused, and safe to roll back

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/ai/whatsapp_assistant_trust.feature` | Phase 1 WATI + `GenericChatAgent` stubs; real `GenericChatAgent` with scripted model for E8/E9 | `:user` (two on one number), `:entity`, `:investor`, `:investor_access` | second login on the number, switch off, limit counter seeding, revoke access, session assertions |
| `features/ai/whatsapp_conversations.feature` | none (Playwright, end to end) | same + seeded sessions/messages | open tab, search, period, open transcript, query budget |
| Phase 1 WhatsApp features | users now created with `whatsapp_enabled: true` | — | inbox lock step uses the number |

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `WhatsappLogins` | service (`.on_number`) | ai/support_agents | `.on_number(wa_id)` | `SupportAssistantLimits` (module functions) |
| `WhatsappAssistants` | service | ai/support_agents | `.choices_for(users)` | Phase 1 `eligible_agents` |
| `WhatsappConversationsController` | thin controller | ai/support_agents | index, show | `SupportAgentChatsController` |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| conversations#index | `whatsapp_conversations?` | `policy_scope(SupportAgent)` | q, period, page | agent's entity | X2, X3 |
| conversations#show | same | the agent's WhatsApp sessions | id | session belongs to agent | X1, X4 |
| WhatsappAgentJob / dispatcher | — (number holder) | logins on the number, `whatsapp_enabled` only | — | choices from approved accesses only | E1, X5 |
| GenericChatAgent call | existing | `analyst_id` = chosen login | — | existing provider scoping | H3 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 16 Enforce at the endpoint | same policy for tab visibility and actions | support_agent_policy.rb | X2 |
| 21 PII | number masked `"+#{cc} ••••••#{last4}"`; menu rows render a fixed summary | `_message` view | H6, X4 |
| 13–15, 17–20, 22 | N/A — see design Security table | — | — |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `exists?`/`none?` in ③ and the split check |
| Dedup in SQL, batch bulk operations | Applies | grouped counts; `update_all` on ≤ 10 rows |
| `account_entries` column selection | N/A | not touched |
| Screen dates via `l(...)` | Applies | list and transcript times via `l(time, format: :abbr_date_time)` |
| Date inputs | N/A | period is a select |
| Entity-scoped queries; Pundit everywhere | Applies | see Security Detail |
| MCP ontology | N/A | no MCP tool changes |
| Cucumber only, `TEST_ENV_NUMBER` | Applies | two features + Phase 1 features re-run |
| RuboCop clean incl. `IRM/RelationBlankPresent` | Applies | run on changed files |
| No query in row loops; `PROSOPITE=1` | Applies | Query budget rows asserted |
| Screens copy the reference | Applies | capital_calls/_index, show; lazy pill |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
