# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist;
> (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in this change's code;
> (c) run the phase's Cucumber features green. Do not start the next phase until all three pass.
>
> IDs come from [business-rules.md](business-rules.md) (H301–H323, E301–E381, X301–X331). Every scenario
> carries a `# <ID> — …` comment; feature headers link to business-rules.md; code comments name the IDs of the paths they implement.
> **LLMs are always mocked** (RubyLLM per-provider script stubs; Gemini via Phase 0's WebMock token stub and fake Live client).
> Test runs: `cmd & p=$!; wait $p`, never a pgrep loop; Redis must be up on 6379; `TEST_ENV_NUMBER=$RANDOM` on every run;
> `rvm 4.0.6 do` for Rails commands; UI review only against the running dev server on :3001 (never start another);
> never commit (the user commits). Phase 0, console and Support Assistant features must stay green in every phase.
>
> **Sizes** (for a Sonnet builder, reviewed per phase): 1 M (4–5 d) · 2 M (4 d) · 3 L (6–7 d) · 4 L (5–6 d) · 5 L (6–7 d) · 6 M (4 d) · 7 S (2–3 d) ≈ 5–6 weeks.

## 1. Gold set and score (first)

- [x] 1.1 `JarvisGold::Item` (lld.md › Method Contracts; design › Gold question set): loads `config/jarvis/gold/items/*.yml`, validates fields (`id`, `status`, `question`, `expect.type` in A/B/C). Verify: `rvm 4.0.6 do bin/rails runner 'p JarvisGold::Item.all.size'` prints 30 after 1.2.
- [x] 1.2 Write the 30 seed items G01–G30 exactly as design.md's seed table (status `ready`, scenario keys). Verify: runner prints `{"A"=>8, "B"=>7, "C"=>15}` type counts.
- [x] 1.3 `JarvisGold::Scenarios` + `rake jarvis:gold:scenarios`: builders on `JarvisDemoSeed` for the business-rules shared setup (Kotak side letter and Q3 entry with breakdown, Nair Trust no contact, Arora unverified payment, Iyer bounce, Call 5 unapproved, Arora Holdings balance); idempotent. Verify: running it twice on the test DB prints "30 scenarios ready" and leaves one copy of each record.
- [x] 1.4 `JarvisGold::Importer` + `rake jarvis:gold:import FILE= [ENTITY_ID=]` (design D50): CSV columns, personal-data checks (email, phone, PAN, account number, firm names when `ENTITY_ID`), idempotent by `ticket_ref`, exact report lines. Verify: runner on a fixture CSV prints "Imported 3 · 0 need anonymising".
- [x] 1.5 `JarvisGold::Scorer` + `rake jarvis:gold:score ENGINE=jarvis|support_assistant|both MODE=offline|live`: scoring table in design › Gold question set; outright fail on unverified-as-verified; demo-firm-only guard; CSV under `tmp/jarvis_gold/`. Offline mode scores routing/checklist and the checks pipeline with canned drafts (stubs for phases 2–5 land as those phases build them; until then offline mode scores only what exists and marks the rest "n/a"). Verify: `ENGINE=chatgpt` prints the unknown-engine message.
- [x] 1.6 `rake jarvis:support_topics DAYS=90` (design D51): counts `load_skill` names and lookup tool names from `SupportAssistantRead` summaries (counts only, no text). Verify: runner on test data prints a two-column count table.
- [x] 1.7 Write `features/ai/jarvis/jarvis_gold_set.feature` (H301–H303, E301–E310, X301, X302) and start `features/security/jarvis_slow_brain_isolation.feature` with X303.
- [x] 1.8 UI review: no screens changed in this phase.
- [x] 1.9 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_gold_set.feature`, read `log/prosopite.log` (truncate first, never commit); fix N+1s in this change's code.
- [x] 1.10 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_gold_set.feature features/security/jarvis_slow_brain_isolation.feature` green before starting phase 2.

## 2. Routing and how-to

- [x] 2.1 Migration `*_add_jarvis_slow_brain.rb` (+ `db/schema.rb` + `db/schema_test.rb`, local drift rule): `jarvis_deep_runs` with indexes; `jarvis_turns.question_type/route_source/jarvis_deep_run_id`; six `entity_settings` columns; separate online migration for `support_assistant_reads.call_ref/figures` + `(request_id, call_ref)` (lld.md › Schema Detail). Verify: both schema files contain every column; `bin/rails runner 'p JarvisDeepRun.new'` runs after 3.1.
- [x] 2.2 `jarvis_router.yml`, `JarvisRouter`, `JarvisRouteClassifier` (design D31; lld.md › Algorithms "Route"). Verify: runner — "Who is late on Call 4?" → A rules; "How is the management fee worked out for Fund II?" → C rules; "Kotak का fee अलग क्यों है?" → C.
- [x] 2.3 `JarvisRoutesController#create`, route, `JarvisSessionPolicy#route?`, Redis route key, idempotent per turn; `JarvisTurnsController#create` copies the route server-side; `text` added to `filter_parameters` (lld.md › Controllers). Type C only records the route in this phase (runs start in phase 3). Verify: runner/integration request returns `{type: "C", source: "rules"}` and a repeated post returns the same.
- [x] 2.4 `search_user_guides` and `deep_answer` in `jarvis_tools.yml` (`jarvis_tools:`), declarations, runner dispatch; `JarvisGuideSearch` over `SearchUserGuidesTool`'s search; `jarvis/_guide_card` (design D33). Verify: runner tool call "reissue call notice" returns ≤ 3 passages and `screen_html` with "Open the guide ›".
- [x] 2.5 Instruction: facts-only rule and "say you are checking" in `jarvis_instruction.md.erb` (design D32). Verify: runner renders the Demo Capital instruction containing both lines.
- [x] 2.6 Panel: post the final input transcript / typed text to `routes`; Dig deeper button; 2,000-character limit with `SupportAssistantLimits::TOO_LONG` (design D49) — update the console's panel feature row for the new limit. Verify: on :3001, typing a question posts a route (network tab) and shows no error.
- [x] 2.7 Write `features/ai/jarvis/jarvis_routing.feature` (H304–H306, E311–E325, X304, X307) and `features/ai/jarvis/jarvis_guide_search.feature` (H307, E326–E328, X308); add X305, X306 to the security feature.
- [x] 2.8 UI review: guide card and Dig deeper beside the Phase 0 answer table in the panel (1280 px and 390 px).
- [x] 2.9 N+1 check under Prosopite for the phase's features; fix N+1s in this change's code.
- [x] 2.10 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_routing.feature features/ai/jarvis/jarvis_guide_search.feature features/security/jarvis_slow_brain_isolation.feature features/ai/jarvis/jarvis_console_panel.feature` green before starting phase 3.

## 3. Deep runs, models and limits

- [x] 3.1 `JarvisDeepRun` (statuses and transitions in one constant, `start!`, `ready_for`, `deliver!`), `JarvisDeepRunPolicy` (design ④; lld.md › Transactions). Verify: runner — a run moves queued → running → done; done → queued raises.
- [x] 3.2 `LlmModels` gains Claude Opus 5.5 / Sonnet 5.5 / Haiku 5.5; `jarvis_slow_brain.yml`; `JarvisSlowBrainModel` (pin, ranking, firm keys only, `next_after`) (design D35). Prove the Anthropic request body under WebMock: adaptive thinking, `effort: "high"`, no `temperature`, `tool_choice` none at the limit; add a provider-params passthrough in `LlmService` only if RubyLLM can't send `effort` (lld.md › External Integrations). Verify: runner prints `claude-opus-5-5` for Demo Capital, `gemini-4-carbon` for Plain Capital, nil for an OpenRouter-only firm; captured body assertions pass.
- [x] 3.3 `JarvisDeepLimits` and per-firm `SupportAssistantLimits.daily_limit(entity)` (message shows the firm's number); `EntitySetting` validations and ceilings (design D36). Verify: runner — 20th run allowed, 21st refused with the exact message; Support Assistant window still refuses at 50 by default.
- [x] 3.4 `GenericChatAgent` optional `provider_class:` / `profile:`; `BaseChatProvider.resolve(provider_class:)`; `JarvisSlowBrainProvider < FmCsChatProvider` (shape prompt, `max_tool_iterations` from the firm, template fix tool excluded) and `JarvisCallRefs` (wrap, Redis results, call_ref on reads) (design D34, D41, D42). Verify: Support Assistant features still green; runner with a stubbed chat shows reads c1–c3 for a three-call script.
- [x] 3.5 `JarvisDeepRunJob` (claim, re-check policy + front door, conversation message with `via: jarvis`, engine call, refusal → next model once, failure keys, Redis cleanup), `JarvisDeepRunTimerJob`, `JarvisDeepRunSweepJob` in `config/schedule.rb`; routes controller starts runs for type C (design D37). Verify: runner `perform_now` on a stubbed run reaches `done`.
- [x] 3.6 Progress card partial + Turbo stream on `[user, :jarvis]`; checklist-free labels reuse `FmCsChatProvider#progress_label`. Verify: on :3001 a stubbed run shows labels in order.
- [x] 3.7 Write `features/ai/jarvis/jarvis_deep_run.feature` (H308–H311, E329–E332, E341–E344, X309–X316) and `features/ai/jarvis/jarvis_deep_limits.feature` (E333–E340, E345 with the query-budget step).
- [ ] 3.8 Verify the real job path on dev (memory note): with the firm's real Gemini key on dev (Gemini first since 2026-12-18; deep model gemini-4-carbon from config/jarvis_models.yml), `JarvisDeepRunJob.perform_now(run_id)` (no Chewy strategy) answers one why question; record model, time and the `LlmUsage` cost in design.md › *Changed during the build*. Developer task, not mocked.
- [x] 3.9 UI review: progress card beside the Support Assistant window's progress list.
- [x] 3.10 N+1 check under Prosopite for the phase's features; fix N+1s in this change's code.
- [x] 3.11 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_deep_run.feature features/ai/jarvis/jarvis_deep_limits.feature features/ai/support_assistant` green before starting phase 4.

## 4. Context pack, checklists and rebuilt figures

- [ ] 4.1 Owner input check: compare `rake jarvis:support_topics` counts (from production, by the owner) with the three checklists; swap a checklist if the counts say so and record it in design.md › *Changed during the build* (design D51). Verify: decision recorded.
- [x] 4.2 `JarvisContextPack` (≤ 5 lookups via `McpToolBridge` as the user, ≤ 16 KB fenced message, fast lookups from `JarvisResultCache`) (design D38). Verify: runner on Kotak's page ref returns c1–c4 and a message under 16 KB.
- [x] 4.3 `jarvis_playbooks.yml` (three checklists), `JarvisPlaybook` (boot validation of tool names and arg templates), `JarvisPlaybookRunner` (skip unavailable steps), router picks the playbook; provider adds the verdict list (design D39). Verify: runner — Nair Trust notice checklist runs four steps in order.
- [x] 4.4 Ontology `account_entry_recompute.yml` + `RecomputeAccountEntryTool`; `commitment_balance.yml` + `ExplainCommitmentBalanceTool` (design D40; CLAUDE.md MCP rule; `BREAKDOWN_COLUMNS`). Verify: runner — Kotak entry gives recomputed ₹31,50,000.00, difference ₹0.00; Arora balance uncalled ₹85,00,000.00.
- [x] 4.5 Write `features/ai/jarvis/jarvis_context_pack.feature` (H312, E346–E348), `features/ai/jarvis/jarvis_playbooks.feature` (H313, E349–E351, E353, X317, X321) and `features/ai/mcp_server/mcp_rebuild_tools.feature` (H314, H315, E352, E354–E356, X319); add X318, X320 to the security feature; re-run `features/ai/mcp_server/mcp_ontology.feature`.
- [x] 4.6 UI review: checklist labels in the progress card; no new screens otherwise.
- [x] 4.7 N+1 check under Prosopite for the phase's features; fix N+1s in this change's code.
- [x] 4.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_context_pack.feature features/ai/jarvis/jarvis_playbooks.feature features/ai/mcp_server/mcp_rebuild_tools.feature features/ai/mcp_server/mcp_ontology.feature features/security/jarvis_slow_brain_isolation.feature` green before starting phase 5.

## 5. Deep answer checks and delivery

- [x] 5.1 `JarvisDeepAnswer.parse` (Spoken, Key points, Key figures with refs, verdict, body) after `SupportAssistantAnswerFilter` (design ⑦). Verify: runner on canned draft K1 prints 4 figures, 4 points, the verdict.
- [x] 5.2 `JarvisFigureVerifier` (lld.md › Algorithms "Figure normalise"); writes cited values to `support_assistant_reads.figures` once. Verify: runner — "₹31.50 lakh" vs `amount_cents: 315000000` verified; 3150500.01 not verified.
- [x] 5.3 `JarvisEvidenceCheck` (one no-tools call, effort low, 20 s, strict JSON) and `JarvisSpokenCheck` (≤ 3 sentences, ≤ 2 figures, each a verified key figure); checklist verdict check (design D43, D44). Verify: runner with stubs — unsupported point moves to "Could not check"; a 4-sentence Spoken becomes "Here's what I found."
- [x] 5.4 `JarvisDeepDelivery`, `_deep_card` (tiles copied from `_grid_stats`, layout from `ai_chat/_answer`), `_ready_answers`, launcher badge, `JarvisDeepRunsController#index/#show/#delivered`; `jarvis_controller.js` lit points, `gemini_live_client.js#readVerbatim`, ▶ Play via `speechSynthesis`; fake Live client records read-only turns (design D45, D46). Verify: on :3001 with the fake client, a stubbed run shows the card and the client logs one read-only turn holding the Spoken text.
- [x] 5.5 Write `features/ai/jarvis/jarvis_deep_answer.feature` (H316, H317, E357–E366, X322, X324) and `features/ai/jarvis/jarvis_deep_panel.feature` (@javascript; H318, H319, E367–E369, X325); add X323, X331 to the security feature.
- [x] 5.6 UI review: deep card beside the Support Assistant answer card and Security Events tiles; Ready answers in the panel; 1280 px and 390 px.
- [x] 5.7 N+1 check under Prosopite for the phase's features; fix N+1s in this change's code.
- [x] 5.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_deep_answer.feature features/ai/jarvis/jarvis_deep_panel.feature features/security/jarvis_slow_brain_isolation.feature` green before starting phase 6.

## 6. Typed mode and the front door

- [x] 6.1 Admin › Entities › Jarvis tab: six settings, tooltips with defaults and ceilings, super admin only, validations ("Jarvis must be switched on for this firm first.", "The firm has no key for that model.") (design D36, D47). Verify: on :3001 as a super admin the tab saves; as a company admin the action is refused.
- [x] 6.2 `SupportAssistantWindowHelper` follows the front door; panel `mode: :typed`; "Earlier conversations" link to the existing transcripts (design ① card). Verify: on :3001 with a firm set to Jarvis the icon opens the panel.
- [x] 6.3 Voice off: `JarvisSessionPolicy` skips the Gemini key requirement when `jarvis_voice_enabled` is false and the front door is Both/Jarvis; typed A/B start quick-profile runs (no code tools, ≤ 10 lookups, 60 s) (design D48). Verify: runner — Quiet Capital typed lookup runs on `claude-haiku-5-5` with no code tools.
- [x] 6.4 Retention job and `DevPiiScrubber` cover `jarvis_deep_runs` and `support_assistant_reads.figures`. Verify: runner on a 91-day-old run deletes it.
- [x] 6.5 Write `features/ai/jarvis/jarvis_front_door.feature` (H320, H323, E370–E372, E378, E380, E381, X329) and `features/ai/jarvis/jarvis_typed_mode.feature` (H321, H322, E373–E377); add E379 to `jarvis_deep_run.feature`; add X326–X328, X330 to the security feature.
- [x] 6.6 UI review: admin tab beside Phase 0's allowances form; typed-mode panel at 1280 px and 390 px.
- [x] 6.7 N+1 check under Prosopite for the phase's features; fix N+1s in this change's code.
- [x] 6.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis/jarvis_front_door.feature features/ai/jarvis/jarvis_typed_mode.feature features/ai/jarvis/jarvis_deep_run.feature features/security/jarvis_slow_brain_isolation.feature` green before starting phase 7.

## 7. Whole-change checks

- [x] 7.1 Coverage: every H/E/X ID in business-rules.md (H301–H323, E301–E381, X301–X331) has exactly one `# <ID> —` scenario in features/, and every such comment has an ID row.
- [x] 7.2 Offline gold score with all phases' stubs: `TEST_ENV_NUMBER=$RANDOM bundle exec rake jarvis:gold:score ENGINE=both MODE=offline` routes 30/30 as expected and fails no item outright.
- [ ] 7.3 (Developer, staging_in with the demo firm's own keys) Live score `ENGINE=both MODE=live`; record per-engine scores and the measured cost per deep run in design.md › *Changed during the build*. Exit test: Jarvis ≥ Support Assistant + 10 on ≥ 30 ready items (real tickets once supplied), zero outright failures.
- [x] 7.4 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test is green (or its `N/A — <reason>` holds); Brakeman and bundler-audit clean (docs/security/feature_security_checklist.md).
- [x] 7.5 `bundle exec rubocop` clean on the change's files, including `IRM/RelationBlankPresent`. Verify: zero offences.
- [x] 7.6 Post-deploy steps: write `post_deploy_steps/add-jarvis-slow-brain.md` from design.md's *Post-deploy steps*; run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [x] 7.7 Docs: `docs/modules/ai/jarvis/jarvis_voice_design.md` marks Phase 2b built (with what changed from this plan); `docs/user_guides/jarvis_voice_user_guide.md` gains deep answers, how-tos, Ready answers, typed mode and the front door, with FAQs to the user-guide FAQ standard (why / how / what happens, `**Q?**` + answer). Verify: `UserGuideLint` passes on the guide.
- [x] 7.8 Run all Jarvis and Support Assistant features together: `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/jarvis features/ai/support_assistant features/security/jarvis_isolation.feature features/security/jarvis_console_isolation.feature features/security/jarvis_slow_brain_isolation.feature` green.
- [ ] 7.9 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.
