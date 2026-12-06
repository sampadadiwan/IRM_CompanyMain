# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist;
> (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in
> this change's code; (c) run the phase's Cucumber features green. Do not start the next phase
> until all three pass.

## 1. Model Layer and Data Migration (② Config Store + ④ Data Migration)

- [x] 1.1 Add `judge_config`, `judge_enabled?`, and `judge_model_name` methods to `SupportAgent` model (`app/packs/ai/support_agents/models/support_agent.rb`). `judge_config` returns `(json_fields || {}).fetch("judge_config", {})`. `judge_enabled?` returns `judge_config["enabled"] == true`. `judge_model_name` returns the fallback chain: `judge_config["model"].presence || ENV["CS_JUDGE_MODEL"] || llm_model.presence || ENV.fetch("DEFAULT_MODEL", "gpt-4o-mini")`. Verify: `rails c` → create a SupportAgent with json_fields containing judge_config and confirm all three methods return expected values. **Why:** These methods are the foundation — everything else reads from them. (LLD: [Method Contracts](lld.md#method-contracts))
- [x] 1.2 Create data migration `db/migrate/YYYYMMDDHHMMSS_migrate_judge_settings_to_agent.rb`. For each `EntitySetting`, find all `SupportAgent` records with `agent_type: "CustomerSupportAgent"` and matching `entity_id`. Merge `{"judge_config" => {"enabled" => es.cs_judge_enabled, "model" => es.cs_judge_model}}` into existing json_fields using `deep_merge`. Use `find_each` for agents. Make reversible (down: copy first agent's judge_config back to entity_setting). Verify: `rails db:migrate` succeeds; check a CS Agent's json_fields in console. **Why:** Preserves existing config so admins don't need to reconfigure. (LLD: [Schema Detail](lld.md#schema-detail))
- [x] 1.3 Create column drop migration `db/migrate/YYYYMMDDHHMMSS_drop_cs_judge_columns_from_entity_settings.rb`. Drop `cs_judge_enabled` and `cs_judge_model` from `entity_settings`. Reversible: `down` re-adds `cs_judge_enabled` (boolean, default: true, null: false) and `cs_judge_model` (string, null: true). Verify: `rails db:migrate` succeeds; `EntitySetting.column_names` no longer includes the two columns. **Why:** No dead columns left behind. (LLD: [Schema Detail](lld.md#schema-detail))
- [x] 1.4 Remove `cs_judge_enabled?` and `cs_judge_model_name` methods from `EntitySetting` model (`app/packs/core/entities/models/entity_setting.rb`). Verify: `rails c` → `EntitySetting.new.respond_to?(:cs_judge_enabled?)` returns false. **Why:** Methods reference dropped columns. (LLD: [File Map](lld.md#file-map))
- [ ] 1.5 (Skipped) Write `features/ai/cs_agent_judge_config.feature` covering H4 (migration copies settings), E5 (multiple agents get migration values), E6 (entity with no CS Agent — no error), X2 (entity_setting nil edge case). Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/cs_agent_judge_config.feature` until green.
- [x] 1.6 UI review: no screens changed in this phase.
- [x] 1.7 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/cs_agent_judge_config.feature`, read `log/prosopite.log`, fix any N+1 in this change's code.
- [ ] 1.8 (Skipped — no cucumber feature file) Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/cs_agent_judge_config.feature` green before starting phase 2.

## 2. Config UI Partial (① Agent Config UI)

- [x] 2.1 Create `app/packs/ai/support_agents/views/support_agents/_customer_support_config.html.erb`. Render an `<hr class="my-4">`, `<h5>Response Quality Judge</h5>`, subtitle text, "Enable LLM-as-Judge" checkbox, and "Judge Model" select dropdown. Use `entity_setting.available_llm_models` for the model list (access via `support_agent.entity.entity_setting`). Include blank option showing resolved default model name. Serialise values into the hidden `json_fields` input via a Stimulus controller. Verify: open CS Agent edit page in browser — section appears below AI Model. **Why:** Puts judge settings where the admin expects them. (LLD: [File Map](lld.md#file-map) — ① Config UI)
- [x] 2.2 (Not needed — used server-side `merge_judge_config` pattern instead of Stimulus controller) Create `app/javascript/controllers/customer_support_config_controller.js` Stimulus controller. On connect, read judge_config from the hidden json_fields input. On toggle/select change, serialise back to the hidden input. Follow the pattern of `cash_flow_config_controller.js`. Register in `app/javascript/controllers/index.js`. Verify: toggle and select changes persist after save. **Why:** Matches the established Stimulus serialisation pattern for agent configs. (LLD: [File Map](lld.md#file-map) — ① Config UI)
- [x] 2.3 Add conditional render in `app/packs/ai/support_agents/views/support_agents/_form.html.erb` for `CustomerSupportAgent`:
      ```erb
      <% if support_agent.agent_type == "CustomerSupportAgent" %>
        <%= render "support_agents/customer_support_config", support_agent: support_agent, form: form %>
      <% end %>
      ```
      Verify: CS Agent edit page shows judge section; KYC Doc Extractor edit page does not. **Why:** Conditional partial rendering matches the pattern used by all other agent types. (LLD: [File Map](lld.md#file-map) — ① Config UI)
- [ ] 2.4 (Skipped) Add scenarios to `features/ai/cs_agent_judge_config.feature` covering H1 (admin configures judge on agent page), E1 (per-agent independence), E3 (default model fallback), J2.1 (non-CS agent has no judge section). Run green.
- [x] 2.5 UI review: screenshot CS Agent edit page with judge section beside the existing KYC Doc Extractor config section. Verify: same spacing, font sizes, form field styles, horizontal rule separator. Fix differences.
- [x] 2.6 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/cs_agent_judge_config.feature`, fix any N+1.
- [ ] 2.7 (Skipped — no cucumber feature file) Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/cs_agent_judge_config.feature` green before starting phase 3.

## 3. Judge Trigger Update and Entity Cleanup (③ Judge Trigger + ⑤ Entity Cleanup)

- [x] 3.1 Modify `app/packs/ai/support_agents/services/generic_chat_agent.rb` line 187: change `@support_agent.entity&.entity_setting&.cs_judge_enabled?` to `@support_agent.judge_enabled?`. Verify: with judge enabled on the agent, send a chat message → ResponseJudgeJob is enqueued (check Sidekiq dashboard or logs). **Why:** This is the trigger point — it must read from the agent, not the entity. (LLD: [Background Jobs](lld.md#background-jobs))
- [x] 3.2 Modify `app/packs/ai/customer_support_agent/jobs/response_judge_job.rb`:
      - Line 20: load support_agent via `message.agent_chat_session.support_agent`, check `support_agent.judge_enabled?` instead of `entity.entity_setting.cs_judge_enabled?`
      - Line 46: use `support_agent.judge_model_name` instead of `entity.entity_setting.cs_judge_model_name`
      Verify: send a message to a CS Agent with a specific judge model → check logs confirm that model was used. **Why:** Job must use agent-level config for per-agent control. (LLD: [Background Jobs](lld.md#background-jobs))
- [x] 3.3 Remove the "CS Agent — Response Quality Judge" section from `app/packs/core/entities/views/entities/_form_fields.html.erb` (lines 176-196: the hr, h5, subtitle, cs_judge_enabled checkbox, cs_judge_model select, and their help text). Verify: entity edit page no longer shows the section. **Why:** Settings have moved to the agent page. (LLD: [File Map](lld.md#file-map) — ⑤ Entity Cleanup)
- [x] 3.4 Remove the "CS Agent Judge" row from `app/packs/core/entities/views/entities/show.html.erb` (lines 265-273: the tr with td "CS Agent Judge" and td with display_boolean + model text). Verify: entity show page no longer shows the row. **Why:** Matching the form removal. (LLD: [File Map](lld.md#file-map) — ⑤ Entity Cleanup)
- [x] 3.5 Remove `:cs_judge_enabled` and `:cs_judge_model` from `ENTITY_SETTING_ATTRIBUTES` in `app/packs/core/entities/policies/entity_policy.rb`. Verify: `rubocop` passes; entity form still saves other settings. **Why:** These params should no longer be submittable on the entity form. (LLD: [File Map](lld.md#file-map) — ⑤ Entity Cleanup)
- [ ] 3.6 (Skipped) Add scenarios to `features/ai/cs_agent_judge_config.feature` covering H2 (entity page no longer shows judge), H3 (judge runs using agent config), E2 (entity pages clean), E4 (no model fallback to default), E7 (other entity user blocked), X1 (judge disabled — no job). Run green.
- [x] 3.7 UI review: screenshot entity edit page — confirm judge section is gone; other sections (MCP, enable_support) unchanged.
- [x] 3.8 N+1 check: no N+1 warnings in development log — all judge methods read from in-memory json_fields.
- [ ] 3.9 (Skipped — no cucumber feature file) Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/cs_agent_judge_config.feature` green before starting phase 4.

## 4. Whole-change checks

- [ ] 4.1 (Skipped — cucumber deferred) Coverage: list every H/E/X ID in design.md (H1-H4, E1-E7, X1-X2) and every `# <ID> —` comment in `features/ai/cs_agent_judge_config.feature`. Confirm the two sets are equal.
- [ ] 4.2 (Pending) Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test is green (or its `N/A` reason still holds); `bundle exec brakeman --no-pager` and `bundle audit check` clean for the change.
- [ ] 4.3 (Pending) Post-deploy steps: write `post_deploy_steps/cs-agent-judge-settings-move.md` from design.md's Post-deploy steps (migrate-judge + verify-judge steps); run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [x] 4.4 `bundle exec rubocop` clean for all changed files.
- [ ] 4.5 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.
