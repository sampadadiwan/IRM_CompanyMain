# Jarvis Slow Brain (Phase 2b) — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/ai/jarvis-slow-brain/spec.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Adds to [design.md](design.md); links rather than repeats.

---

## Contents

- [Review Summary](#review-summary)
- [File Map](#file-map)
- [Schema Detail](#schema-detail)
  - [Redis keys](#redis-keys)
- [Method Contracts](#method-contracts)
  - [Config file shapes](#config-file-shapes)
  - [Algorithms](#algorithms)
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

- **The Support Assistant engine gains one seam:** `GenericChatAgent` takes an optional `provider_class:`; everything else in the engine is reused unchanged ([design D34](design.md#d34-a-deep-run-is-a-support-assistant-turn-with-a-jarvis-provider)).
- **`SupportAssistantRead` gains `call_ref` and `figures`**, written once each; the table stays append-only ([D41](design.md#d41-call-refs-on-every-slow-brain-result)).
- **Model choice never reaches CapHive's credential keys**: `JarvisSlowBrainModel` only returns models whose provider key is present on the firm ([D35](design.md#d35-strongest-model-from-a-ranked-list-firm-key-only)).
- **Claude Opus 5.5 request shape** (adaptive thinking, `effort: "high"`, no `temperature`, no forced `tool_choice`, refusal handling) must be proven through RubyLLM in task 3.2 (risk R22).
- **Limits move to `entity_settings`** and the Support Assistant's daily cap reads the per-firm value; the default (50) and message are unchanged.
- **Two MCP tools are generated from the ontology** and are therefore also live on `/mcp` and in the Support Assistant (CLAUDE.md MCP note).
- **No design open question to resolve.**

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① Panel | `app/packs/ai/jarvis/views/jarvis/_panel.html.erb` | Modified | Ready answers button + count target, Dig deeper, typed-only mode, 2,000 limit |
| ① Panel | `app/packs/ai/jarvis/views/jarvis/_progress_card.html.erb` | New | Progress labels |
| ① Panel | `app/packs/ai/jarvis/views/jarvis/_deep_card.html.erb` | New | Key figures tiles, key points, verdict, full answer, How I know, escalate |
| ① Panel | `app/packs/ai/jarvis/views/jarvis/_ready_answers.html.erb` | New | List ≤ 20, empty state |
| ① Panel | `app/packs/ai/jarvis/views/jarvis/_guide_card.html.erb` | New | Guide steps + link |
| ① Panel | `app/javascript/controllers/jarvis_controller.js` | Modified | Route post on final transcript / Enter; lit points; Play; delivered post |
| ① Panel | `app/javascript/custom/gemini_live_client.js` | Modified | `readVerbatim(text)` |
| ① Panel | `app/javascript/jarvis_test/fake_live_client.js` | Modified | Records read-only turns; emits output transcript |
| ① Front door | `app/packs/ai/support_agents/helpers/support_assistant_window_helper.rb` | Modified | Launcher follows `jarvis_front_door` |
| ② Router | `app/packs/ai/jarvis/services/jarvis_router.rb` | New | Cues, threshold, playbook pick |
| ② Router | `app/packs/ai/jarvis/services/jarvis_route_classifier.rb` | New | One fast-model call, 2 s |
| ② Router | `app/packs/ai/jarvis/config/jarvis_router.yml` | New | Cue lists, word threshold, classifier model order |
| ② Router | `app/packs/ai/jarvis/controllers/jarvis_routes_controller.rb` | New | `create` |
| ③ Fast | `app/packs/ai/jarvis/config/jarvis_tools.yml` | Modified | `search_user_guides`, `deep_answer` under `jarvis_tools:` |
| ③ Fast | `app/packs/ai/jarvis/services/jarvis_guide_search.rb` | New | Wraps `SearchUserGuidesTool` search |
| ③ Fast | `app/packs/ai/jarvis/services/jarvis_tool_declarations.rb`, `jarvis_tool_runner.rb` | Modified | Declarations + dispatch |
| ③ Fast | `app/packs/ai/jarvis/config/jarvis_instruction.md.erb` | Modified | Facts-only rule, "I'm checking", ready count |
| ④ Run | `app/packs/ai/jarvis/models/jarvis_deep_run.rb` | New | Statuses, `start!`, `ready_for`, `deliver!` |
| ④ Run | `app/packs/ai/jarvis/services/jarvis_deep_limits.rb` | New | Deep cap, shared count, one running |
| ④ Run | `app/packs/ai/jarvis/services/jarvis_slow_brain_model.rb` | New | Ranked choice, pin, next-after |
| ④ Run | `app/packs/ai/jarvis/config/jarvis_slow_brain.yml` | New | Ranking, quick ranking, settings per provider |
| ④ Run | `app/packs/ai/jarvis/jobs/jarvis_deep_run_job.rb` | New | Claim, pack, playbook, engine, checks, deliver |
| ④ Run | `app/packs/ai/jarvis/jobs/jarvis_deep_run_timer_job.rb` | New | 30 s mark |
| ④ Run | `app/packs/ai/jarvis/jobs/jarvis_deep_run_sweep_job.rb` | New | Lost runs |
| ④ Run | `app/packs/ai/jarvis/policies/jarvis_deep_run_policy.rb` | New | Own runs; scope |
| ④ Run | `app/packs/ai/jarvis/controllers/jarvis_deep_runs_controller.rb` | New | `index` (ready), `show`, `delivered` |
| ④ Limits | `app/packs/ai/support_assistant/services/support_assistant_limits.rb` | Modified | `daily_limit(entity)`; message uses it |
| ⑤ Pack | `app/packs/ai/jarvis/services/jarvis_context_pack.rb` | New | ≤ 5 lookups, ≤ 16 KB |
| ⑤ Checklists | `app/packs/ai/jarvis/services/jarvis_playbook_runner.rb`, `jarvis_playbook.rb` | New | Load/validate YAML, run steps |
| ⑤ Checklists | `app/packs/ai/jarvis/config/jarvis_playbooks.yml` | New | Three checklists |
| ⑥ Engine | `app/packs/ai/jarvis/services/jarvis_slow_brain_provider.rb` | New | Subclass of `FmCsChatProvider` |
| ⑥ Engine | `app/packs/ai/jarvis/services/jarvis_call_refs.rb` | New | Wrap tools, Redis results, figures write |
| ⑥ Engine | `app/packs/ai/support_agents/services/generic_chat_agent.rb` | Modified | Optional `provider_class:`, `profile:` passthrough |
| ⑥ Engine | `app/packs/ai/support_agents/services/base_chat_provider.rb` | Modified | `resolve(..., provider_class: nil)` |
| ⑥ Engine | `app/packs/ai/llm_models.rb` | Modified | Opus 5.5, Sonnet 5.5, Haiku 5.5 |
| ⑥ Engine | `app/packs/ai/llm_service.rb` | Modified (only if task 3.2 needs it) | Provider params (`effort`) passthrough |
| ⑥ MCP | `app/packs/ai/mcp_server/ontology/account_entry_recompute.yml` | New | `recompute_account_entry` |
| ⑥ MCP | `app/packs/ai/mcp_server/ontology/commitment_balance.yml` | New | `explain_commitment_balance` |
| ⑥ MCP | `app/packs/ai/mcp_server/tools/ledger_tools/recompute_account_entry_tool.rb` | New | Arithmetic on breakdown |
| ⑥ MCP | `app/packs/ai/mcp_server/tools/commitment_tools/explain_commitment_balance_tool.rb` | New | Grouped sums |
| ⑦ Checks | `app/packs/ai/jarvis/services/jarvis_deep_answer.rb` | New | Parse sections |
| ⑦ Checks | `app/packs/ai/jarvis/services/jarvis_figure_verifier.rb` | New | Number match |
| ⑦ Checks | `app/packs/ai/jarvis/services/jarvis_evidence_check.rb` | New | One no-tools call |
| ⑦ Checks | `app/packs/ai/jarvis/services/jarvis_spoken_check.rb` | New | Sentences, figures |
| ⑧ Delivery | `app/packs/ai/jarvis/services/jarvis_deep_delivery.rb` | New | Broadcasts |
| ⑨ Gold | `app/packs/ai/jarvis/services/jarvis_gold/{item,importer,scenarios,scorer}.rb` | New | Gold set |
| ⑨ Gold | `config/jarvis/gold/items/G01.yml` … `G30.yml` | New | Seed |
| ⑨ Gold | `lib/tasks/jarvis_gold.rake` | New | `jarvis:gold:import`, `:scenarios`, `:score`, `jarvis:support_topics` |
| Admin | `app/controllers/admin/entities_controller.rb`, admin Jarvis tab partial | Modified | Six settings, super admin only |
| Schema | `db/migrate/*_add_jarvis_slow_brain.rb`, `db/schema.rb`, `db/schema_test.rb` | New / Modified | See below |
| Routes | `config/routes/ai.rb` | Modified | `routes`, `jarvis_deep_runs` |
| Schedule | `config/schedule.rb` | Modified | Sweep every 10 min |
| Scrubber | `DevPiiScrubber` | Modified | New PII columns |
| Docs | `docs/modules/ai/jarvis/jarvis_voice_design.md`, `docs/user_guides/jarvis_voice_user_guide.md` | Modified | Built status, user guide FAQs |

**Reviewer checks**
- [ ] No new file outside `app/packs/ai/jarvis`, `app/packs/ai/mcp_server`, the listed Support Assistant files, schema, routes, schedule, rake, docs.
- [ ] `FmCsChatProvider` itself is not edited (only subclassed).

---

## Schema Detail

| Table | Column | Type | Null | Default | Notes |
|---|---|---|---|---|---|
| jarvis_deep_runs | entity_id, user_id, jarvis_session_id | bigint | no | — | FK indexes |
| jarvis_deep_runs | turn_seq | integer | no | — | |
| jarvis_deep_runs | question | text | no | — | ≤ 2,000 (model validation) |
| jarvis_deep_runs | question_type | string(1) | no | "C" | A/B for quick profile |
| jarvis_deep_runs | route_source | string(12) | no | — | rules / classifier / fallback / user |
| jarvis_deep_runs | playbook | string(40) | yes | — | |
| jarvis_deep_runs | profile | string(8) | no | "full" | full / quick |
| jarvis_deep_runs | status | string(10) | no | "queued" | queued / running / done / failed |
| jarvis_deep_runs | quick, needs_review | boolean | no | false | |
| jarvis_deep_runs | failure | string(40) | yes | — | not_available / timed_out / model_error / refused / lost / crashed / no_model |
| jarvis_deep_runs | model | string(80) | no | — | |
| jarvis_deep_runs | request_id | string(36) | no | — | unique |
| jarvis_deep_runs | agent_chat_message_id | bigint | yes | — | |
| jarvis_deep_runs | spoken_text | text | yes | — | checked |
| jarvis_deep_runs | key_points, key_figures | json | yes | — | `[{text, refs, state}]`, `[{label, value, ref, source_label, state}]` |
| jarvis_deep_runs | verdict | string(80) | yes | — | |
| jarvis_deep_runs | long_announced | boolean | no | false | timer idempotency |
| jarvis_deep_runs | started_at, finished_at, delivered_at | datetime | yes | — | |
| support_assistant_reads | call_ref | string(8) | yes | — | `c1`…`c99` |
| support_assistant_reads | figures | json | yes | — | `{"3150000.0": "amount"}` cited values only |
| jarvis_turns | question_type | string(1) | yes | — | |
| jarvis_turns | route_source | string(12) | yes | — | |
| jarvis_turns | jarvis_deep_run_id | bigint | yes | — | |
| entity_settings | jarvis_front_door | string(20) | no | "support_assistant" | |
| entity_settings | jarvis_voice_enabled | boolean | no | true | |
| entity_settings | jarvis_deep_runs_per_day, jarvis_deep_lookups_per_run, support_questions_per_day | integer | yes | — | blank = default |
| entity_settings | jarvis_slow_brain_model | string(80) | yes | — | |

- `support_assistant_reads` is bounded by 90-day retention; adding two nullable columns + one index is an online `ALTER` (`algorithm: :inplace, lock: :none`) in its own migration with `disable_ddl_transaction!`.
- Local schema drift rule (memory note): after `db:migrate`, restore `schema.rb`/`schema_test.rb`, hand-insert additions, run `db:clean_schema`.

### Redis keys

| Key | Value | TTL | Cap | Written by | Read by |
|---|---|---|---|---|---|
| `jarvis:route:<session_id>:<turn_seq>` | JSON `{type, source, playbook, run_id}` | session time left | 1 per turn | `JarvisRoutesController` | `JarvisTurnsController#create`, repeat posts |
| `jarvis:deep:<run_id>:<call_ref>` | JSON result (as the tool returned) | 1 h | 64 KB each (trimmed, `cut: true`), ≤ 99 refs | `JarvisCallRefs` | `JarvisFigureVerifier`, `JarvisEvidenceCheck` |
| `jarvis:deep:<run_id>:refs` | list of call refs | 1 h | 99 | `JarvisCallRefs` | cleanup |
| `support_assistant:questions:<user>:<agent>:<date>` | counter (existing) | 48 h | — | `JarvisDeepLimits` via `SupportAssistantLimits.count_question` | unchanged |

**Reviewer checks**
- [ ] Both schema files contain every column; the read-table migration is online.
- [ ] Redis results are deleted at the end of the job (ensure block) and expire anyway.
- [ ] `figures` never holds a whole result.

---

## Method Contracts

| Method | Signature | Returns | Raises / refusals |
|---|---|---|---|
| `JarvisRouter.call` | `(text:, session:, page_ref:, dig: false)` | `Route(type, source, playbook)` | never raises; classifier errors → fallback |
| `JarvisRouteClassifier.call` | `(text:, entity:)` | `"A"/"B"/"C"` or nil | nil on error/timeout (2 s) |
| `JarvisDeepRun.start!` | `(user:, session:, turn_seq:, text:, source:, type: "C", playbook: nil, page_ref: nil, profile: :full)` | run or `Refusal(key, message)` | keys `:no_model, :running, :deep_limit, :question_limit, :not_available` |
| `JarvisDeepLimits.check` | `(user)` | `nil` or refusal key | — |
| `JarvisSlowBrainModel.for` | `(entity, profile: :full)` | model id or nil | — |
| `JarvisSlowBrainModel.next_after` | `(entity, model)` | model id or nil | — |
| `JarvisContextPack.build` | `(run, recorder:)` | `Array<CallRefEntry>`, message text ≤ 16 KB | — |
| `JarvisPlaybookRunner.run` | `(run, name, recorder:)` | `{entries:, skipped:, verdicts:}` | `KeyError` for unknown name (boot-validated) |
| `JarvisCallRefs#wrap` | `(tool)` | tool whose `execute` prefixes `[cN] ` and stores result | — |
| `JarvisDeepAnswer.parse` | `(markdown)` | value with `spoken, key_points, key_figures, verdict, body` | — |
| `JarvisFigureVerifier.verify` | `(figures, run)` | figures with `state: verified/not_verified` | — |
| `JarvisEvidenceCheck.call` | `(points, run, model:)` | points with `state` | — (failure → `not_checked`) |
| `JarvisSpokenCheck.call` | `(spoken, figures)` | spoken or `"Here's what I found."` | — |
| `JarvisDeepDelivery.deliver` | `(run)` | — | broadcasts only |
| `SupportAssistantLimits.daily_limit` | `(entity)` | Integer | — |
| `JarvisGold::Importer.call` | `(path:, entity_id: nil)` | report | `ArgumentError` for missing columns |
| `JarvisGold::Scorer.call` | `(engine:, mode:, entity:)` | report, CSV path | refuses non-demo entity |

### Config file shapes

- `jarvis_router.yml`: `cues: {C: [...], B: [...]}` (case-insensitive word-boundary phrases; Devanagari as plain substrings), `explain_patterns: ["how (is|are) .* (worked out|calculated|computed|derived)"]`, `classifier_min_words: 12`, `classifier_timeout_s: 2`, `classifier_models: [gemini-3.8-flash, claude-haiku-5-5, gpt-5.4-mini]`.
- `jarvis_slow_brain.yml`: `full: [claude-opus-5-5, gpt-5.5, gemini-4-carbon]`, `quick: [gemini-3.8-flash, claude-haiku-5-5, gpt-5.4-mini]`, `anthropic: {thinking: adaptive, effort: high}`, `evidence_effort: low`.
- `jarvis_playbooks.yml`: per name `cues`, `record: {type, from: [page, resolved]}`, `steps: [{tool, args: {param: "record.id" | "record.capital_call_id" | …}, label}]`, `verdicts: [...]`. Args templates take only whitelisted record attributes (`id` and listed foreign keys).

### Algorithms

**Route**

```
text = squish(text); refuse blank / > 2000
return C(user) if dig
return C(rules) if any C cue or explain_pattern matches
return B(rules) if any B cue matches
return A(rules) if words <= 12
t = classifier(text) within 2 s
return t ? t(classifier) : A(fallback)
playbook = first checklist whose cue matches AND whose record resolves (page ref of the type,
           or exactly one record of that type from this turn's jarvis_lookups)
```

**Figure normalise** (`JarvisFigureVerifier`)

```
"₹31,50,000.00" → 3150000.00 (precision 0.01)
"₹31.50 lakh"   → 3150000    (precision 500 = half of 0.01 lakh)
"₹56 Cr"        → 560000000  (precision 5000000)
"2.25%"         → 2.25 or 0.0225 (precision 0.005 / 0.00005)
"−₹25,890.41"   → -25890.41 (also matches 25890.41 with a sign-insensitive pass only for "adj"/"adjustment" labels)
candidates = numeric leaves of the cited result; *_cents leaves also as /100
verified if any |candidate − value| <= precision
```

**Spoken check**: sentences by `.!?` (≤ 3); numbers found by `JarvisSpokenNumber.scan` (console) plus digit forms (≤ 2); each must match a `verified` key figure by the normalise rule.

**Evidence check prompt**: system "Judge only whether each point is supported by its excerpts. Answer JSON."; user: points with their excerpts (≤ 2 KB per ref, filtered by `SupportAssistantAnswerFilter`); response parsed strictly; any parse error → all `not_checked`.

**Reviewer checks**
- [ ] Playbook arg templates can't reach arbitrary attributes (`record.public_send` is not used; a fixed map).
- [ ] Normalise covers Indian and international grouping and negative signs; E359–E361 are the tests.

---

## Controllers, Params and Responses

| Action | Route | Policy | Params permitted | Success | Refusals |
|---|---|---|---|---|---|
| `JarvisRoutesController#create` | `POST /jarvis_sessions/:jarvis_session_id/routes` | `JarvisSessionPolicy#route?` (own open session, `AiSelfGpUser`) | `text, turn_seq, dig, page_type, page_id, page_path, page_label` | 200 `{type, source, run_id, card_html, message}` | 404 other/ended session; 422 blank/too long |
| `JarvisDeepRunsController#index` | `GET /jarvis_deep_runs?ready=1` | `JarvisDeepRunPolicy#index?` + scope | `ready` | 200 html (panel list) | — |
| `JarvisDeepRunsController#show` | `GET /jarvis_deep_runs/:id` | `show?` via `policy_scope` | — | 200 card html | 404 |
| `JarvisDeepRunsController#delivered` | `PATCH /jarvis_deep_runs/:id/delivered` | `delivered?` (owner) | none | 204 | 404 |
| `Admin::EntitiesController#update` | existing | super admin (existing) | + six settings | existing | validation messages |
| `JarvisToolCallsController#create` | existing | existing | existing | `search_user_guides`, `deep_answer` dispatch | existing |

**Reviewer checks**
- [ ] `type`, `source`, `status`, `entity_id`, `user_id` are never permitted.
- [ ] `show`/`delivered` load through `policy_scope(JarvisDeepRun)`.

---

## Queries and Indexes

| Query | Shape | Index |
|---|---|---|
| Deep runs today | `JarvisDeepRun.where(user_id:, created_at: today.all_day).count` | `(user_id, created_at)` |
| One running | `where(user_id:, status: %w[queued running]).exists?` | `(user_id, status)` |
| Ready badge | `where(user_id:, delivered_at: nil, quick: false, status: %w[done failed]).where("finished_at > ?", 7.days.ago).count` | `(user_id, status)` |
| Ready list | same + `order(finished_at: :desc).limit(20).select(:id, :question, :finished_at, :status, :delivered_at)` | same |
| Cited read | `SupportAssistantRead.where(request_id:, call_ref:)` | `(request_id, call_ref)` |
| Commitment balance | grouped `sum` over the commitment's remittances (called, collected verified) | existing `capital_remittances (capital_commitment_id)` |
| Entry rebuild | `AccountEntry.where(id:, reporting_date:).select(BREAKDOWN_COLUMNS)` | primary key |

**Reviewer checks**
- [ ] No `present?`/`blank?` on relations (IRM cop).
- [ ] No list of `account_entries` loaded anywhere.

---

## Transactions, Locking and Concurrency

| Operation | Lock | Why |
|---|---|---|
| `JarvisDeepRun.start!` | `user.with_lock` around checks + create + counter | Two routes at once can't both pass at 19 or both be "first running" |
| Job claim | `run.with_lock` queued → running | Duplicate delivery (E344) |
| Timer | `update_all(long_announced: true) where long_announced = false and status = running` returns 1 | Announce once |
| Deliver | `update_all(delivered_at: now) where delivered_at is null` | Idempotent |
| Figures write | `update_all` per read, once | Append-only log |

**Reviewer checks**
- [ ] No model call inside a DB transaction or lock.

---

## Background Jobs

| Job | Queue | Retry | Timeout | Idempotency | Scheduling |
|---|---|---|---|---|---|
| `JarvisDeepRunJob` | default | 0 | 300 s (`Timeout`), final-answer note at 240 s (quick: 60 s / 45 s) | claim | enqueued by `start!` |
| `JarvisDeepRunTimerJob` | default | 0 | — | `long_announced` | `set(wait: 30.seconds)` |
| `JarvisDeepRunSweepJob` | low | 0 | — | status filter | `config/schedule.rb` every 10 min |
| `JarvisRetentionJob` (existing) | low | existing | — | — | extended to `jarvis_deep_runs` |

**Reviewer checks**
- [ ] Job ensure-block deletes `jarvis:deep:<run>:*`.
- [ ] Job re-checks `SupportAgentPolicy#support_assistant?` and front door before the model call (X312).

---

## External Integrations

| Integration | Call | Settings | Failure mapping |
|---|---|---|---|
| Anthropic via RubyLLM (`claude-opus-5-5`) | Chat with tools | thinking adaptive (cannot be disabled), `output_config.effort: "high"` set explicitly (default is medium), no `temperature`/`top_p`, `tool_choice` only auto or none, prompt caching on system + tools, streaming if RubyLLM's client times out on long turns | `stop_reason: refusal` → `next_after` once, else `refused`; 429/5xx → `model_error` (no retry beyond SDK default) |
| Server-side fallbacks (`server-side-fallback-2026-07-01`, `fallbacks: "default"`) | Only if RubyLLM passes beta headers/params | — | Otherwise app-level next-model retry (above) |
| OpenAI `gpt-5.5`, Gemini `gemini-4-carbon` | Same engine | provider defaults | same mapping |
| Classifier (fast model) | One JSON call | 2 s | nil → fallback |
| Evidence check | One no-tools call, run's model, effort low | 20 s | `not_checked` |
| Gemini Live | `readVerbatim`: a client text turn | — | not sent when session closed |
| `rake irm:ruby_llm:refresh_models` | Model registry | post-deploy | "Unknown model" otherwise |

- Task 3.2 asserts the Anthropic request body under WebMock: `thinking.type == "adaptive"`, `output_config.effort == "high"`, no `temperature`, and that `SupportAssistantFinalAnswer`'s `choice: :none` maps to `tool_choice: {type: "none"}`. If RubyLLM can't express `effort`, add a provider-params passthrough in `LlmService.ruby_llm_chat` (`with_params`), nothing more.

**Reviewer checks**
- [ ] No request uses `Rails.application.credentials` keys for a deep run (X310 asserts the header value is the firm's key).

---

## Error Mapping and Logging

| Condition | Run status / failure | User sees | Log |
|---|---|---|---|
| No model | not created | no-key message | info |
| Limits | not created | limit messages (proposal Behavior Rules) | info |
| Switch off | failed / not_available | failure card | info |
| Timeout | failed / timed_out | failure card | error with run id |
| Refusal, no next | failed / refused | failure card | warn with category |
| Model error | failed / model_error | failure card | error |
| Crash | failed / crashed | failure card | error + ExceptionNotifier |
| Lost | failed / lost | failure card | warn |

- Logs carry run id, model, timings, counts — never question text or answers.

**Reviewer checks**
- [ ] `failure` takes only the listed keys.

---

## Security Review

| Risk | Control | Test |
|---|---|---|
| Code text reaching voice | Filter first; Gemini gets only Spoken | X322, X323 |
| Injection via records | Fenced pack; read-only tools; template fix tool excluded from `JarvisSlowBrainProvider#tools` | X320 |
| Cross-tenant | Scopes; bridge as user | X318, X326, X327 |
| Impersonation | `AiSelfGpUser` at `start!` | X328 |
| Cost abuse | Caps + one running | E333–E338 |
| Forged route / type | Server-side only | X305, E325 |

---

## Configuration and Rollout

| Setting | Where | Default | Who changes it |
|---|---|---|---|
| Front door | `entity_settings.jarvis_front_door` | support_assistant | CapHive super admin |
| Voice answers | `entity_settings.jarvis_voice_enabled` | true | CapHive super admin |
| Allowances | three `entity_settings` integers | 20 / 50 / 50 | CapHive super admin |
| Model pin | `entity_settings.jarvis_slow_brain_model` | nil | CapHive super admin |
| Ranking, cues, checklists | YAML in `app/packs/ai/jarvis/config` | as designed | Release |

- Rollout: staging demo firm `both` → one production firm `both` (owner's choice) → `jarvis` after ≥ 4 weeks and the gold exit test.

---

## Test Plumbing

| Need | How |
|---|---|
| LLM per provider | `jarvis_slow_brain_steps.rb`: stub RubyLLM chat to replay a scripted list of tool calls then a draft ("canned draft K1"); per-provider request capture for H308/X310 |
| Refusal | Stub response with `stop_reason: refusal` |
| Time | `travel_to` for 30 s / 300 s / sweep; job `Timeout` replaced by a clock check stub |
| Redis | Local 6379 (memory note) |
| Gemini | Phase 0 WebMock token stub; fake Live client records `readVerbatim` |
| Browser speech | JS test double on `window.speechSynthesis` |
| Query budget | Existing "runs at most N database queries" step |
| Gold | `config/jarvis/gold/items` fixtures; scorer `MODE=offline` |

Runs: `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber …`, wait on the PID.

---

## Pattern Conformance

| Pattern | Conformance |
|---|---|
| Thin controllers | Each action: authorize, one service, render |
| Services `.call` | Router, classifier, pack, runner, verifiers, delivery |
| Config as data | Three YAML files, per-firm settings |
| Append-only | Reads; runs never revert |
| Jobs idempotent, no retry | As Support Assistant |
| AI through LlmService | Yes, firm keys only |

---

## Security Detail

| New action / job / AI call | Policy method | Scope used to load | Permitted params | Security scenario |
|---|---|---|---|---|
| `JarvisRoutesController#create` | `JarvisSessionPolicy#route?` | `policy_scope(JarvisSession).open` | text, turn_seq, dig, page_* | X305, X306, X328 |
| `JarvisDeepRunsController#index/#show/#delivered` | `JarvisDeepRunPolicy#index?/#show?/#delivered?` | `policy_scope(JarvisDeepRun)` (own runs) | none | X326, X327 |
| `Admin::EntitiesController#update` (new fields) | existing super-admin check | existing | six settings | X330 |
| `JarvisDeepRunJob` | `SupportAgentPolicy#support_assistant?` re-check | `JarvisDeepRun.find(id)` then user's entity | — | X312 |
| Slow-brain model calls | — | firm keys only | — | X310 |
| `recompute_account_entry`, `explain_commitment_balance` | MCP Pundit via data managers | ontology | ontology params | X319 |

Items 13–24: 13 N/A (no stored paths; refs matched by regex); 14 N/A; 15 guide links via `GuideSearch` paths; 16 same refusal at `routes` as the hidden button; 17 `AiSelfGpUser`; 18–20 N/A (no money, flags or access changes; `EntitySetting` audited via `Trackable`); 21 `DevPiiScrubber` entries for `jarvis_deep_runs.question/spoken_text/key_points/key_figures`, `support_assistant_reads.figures`; the routes action's `text` param (the question) is added to `filter_parameters`; 22 N/A; 23 ERB escaping, `textContent`, sanitised markdown; 24 default off.

**Reviewer checks**
- [ ] `config/initializers/filter_parameter_logging.rb` filters `text` for the routes action.
- [ ] Brakeman clean.

---

## Project Rules Checklist

| Rule (CLAUDE.md / memory) | Applies | How |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `exists?`, counts |
| Dedup in SQL | Applies | none needed beyond `distinct` |
| Batch bulk operations | Applies | Retention deletes `in_batches` |
| Select needed columns on `account_entries` | Applies | `BREAKDOWN_COLUMNS` |
| No speculative eager loads | Applies | None |
| Date formatting | Applies | `l(...)` in cards; no `strftime` with human formats |
| MCP tools from the ontology | Applies | Two new YAML files; `mcp_ontology.feature` re-run |
| `RansackerAmounts` money | N/A | No new filter attributes |
| IRM cops | Applies | rubocop clean |
| Cucumber only; LLM mocked | Applies | Test Plumbing |
| Random `TEST_ENV_NUMBER`, Redis up | Applies | Tasks |
| New pack folders need restart | N/A | No new folder (all under existing `app/packs/ai/jarvis`) |
| GET requests are read-only | Applies | `index`/`show` never write; `delivered` is PATCH |
| Verify the real job path | Applies | Task 3.8 `perform_now` on dev |
| Reuse app styles / NewCard | Applies | Copied partials (Screen standards) |
| Never auto-commit | Applies | — |

---

## Sign-off

| Reviewer | Date | Decision |
|---|---|---|
| | | |
