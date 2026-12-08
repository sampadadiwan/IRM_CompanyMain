# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist
> (breadcrumbs, lazy tabs, Turbo streams, stats cards, filters, Actions dropdown, tooltips/help,
> full width); (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in
> this change's code; (c) run the phase's Cucumber features green. Do not start the next phase
> until all three pass — fix the phase you're on rather than coming back later.

> Builds on `fix/whatsapp-assistant-flow` (Phase 1). Open question 1 in design.md (wider roles for the
> screen) is deferred and does not change what is built: company admin only.

## 1. Who is writing: the user's switch, every login, one queue per number

- [x] 1.1 Migration adding the non-unique `index_users_on_call_code_and_phone`; update `db/schema.rb` and
      `db/schema_test.rb`, run `db:clean_schema` (LLD › Schema Detail; design D11). Verify:
      `bin/rails db:migrate:status` shows it up and both schema files carry the index.
      _Done: migration + both schema files; not run on the shared dev DB (it follows the main checkout's
      branch) — test DBs build from schema_test.rb._
- [x] 1.2 `WhatsappLogins.on_number(wa_id)` → `all` / `enabled` (LLD › Method Contracts; design D1, D2,
      card ②), with `# H1 E1 E2` comments. Verify: `bin/rails runner` on a dev number with two users.
- [x] 1.3 `WhatsappAgentJob`: logins on the number; whole-message "STOP" → the STOP reply; no login with
      WhatsApp on → the switch-off reply; otherwise `WhatsappInbox.deliver(wa_id:)` (design D8, card ①).
      Verify: `bin/rails whatsapp:chat … MESSAGE=STOP` prints the STOP reply.
- [x] 1.4 `WhatsappInbox` queue and lock keyed by number; `WhatsappChatDispatcher.call(wa_id:, …)` loads
      the enabled logins and, for now, answers as the first (choices come in phase 2); update
      `lib/tasks/whatsapp_chat.rake` (design D5). Verify: simulator answers on a dev number.
- [x] 1.5 Update the Phase 1 WhatsApp steps: users created with `whatsapp_enabled: true`; the inbox lock
      step uses the number. Verify: grep shows no `WhatsappInbox.send(:lock_key, …id)`.
- [x] 1.6 Write `features/ai/whatsapp_assistant_trust.feature` (header links design.md#worked-examples) with
      H1, E1, E6, E7, E13, E14, each with its `# <ID> — …` comment; steps in
      `features/step_definitions/ai/whatsapp_assistant_trust_steps.rb` reusing the Phase 1 helpers.
- [x] 1.7 UI review: no screens changed in this phase.
- [x] 1.8 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/whatsapp_assistant_trust.feature`;
      truncate `log/prosopite.log` first, fix every N+1 in this change's code, never commit the log.
      _Prosopite scans controller actions only, so `wa_inbound` now scans the job too. Found: Phase 1's
      per-agent `InvestorAccess.exists?` (18×) — fixed by 2.1's single pluck._
- [x] 1.9 Run `whatsapp_assistant_trust.feature` and the three Phase 1 WhatsApp features
      (`TEST_ENV_NUMBER=$RANDOM`, wait on the PID) green before starting phase 2.

## 2. Pooled choices, a session per choice, limits and the welcome

- [x] 2.1 `WhatsappAssistants.choices_for(users)`: Phase 1's eligibility moved out of the dispatcher, per
      login, pooled, with "<fund manager> · <investor name>" labels when an agent repeats, accesses in one
      pluck (design D3, card ③; LLD › Queries). Verify: dispatcher's eligibility is a one-line call.
- [x] 2.2 Dispatcher: menu values carry `support_agent_id` + `user_id`; `current_session` across the number's
      logins; `select_choice` points or splits the session (`split_session` in a transaction) (design D4;
      LLD › Method Contracts, Transactions). Verify: simulator — Alpha then "menu" → Beta makes two sessions.
- [x] 2.3 Dispatcher: `limits_refused?` for both agent types against the acting login (D9); welcome ends
      "<Fund manager> can see this conversation." (H7). Verify: simulator.
- [x] 2.4 Update `docs/modules/ai/whatsapp_integration/business_design.md` and `technical_design.md`
      (user switch, logins on a number, sessions per choice, limits, STOP reply; mermaid diagrams).
      Verify: mermaid-cli renders them.
- [x] 2.5 Add to `whatsapp_assistant_trust.feature`: H2, H3, H7, E2, E3, E4, E5, E10, X5.
- [x] 2.6 UI review: no screens changed in this phase.
- [x] 2.7 N+1 check under Prosopite for `whatsapp_assistant_trust.feature`; fix every N+1 in this change's code.
      _Clean for this change. Shared code (not edited): `AssistantsController#find_or_create_chat:214`,
      `SupportAssistantRead.alert_many_denials:93`._
- [x] 2.8 Run `whatsapp_assistant_trust.feature` and the Phase 1 WhatsApp features green before starting phase 3.

## 3. Complete transcripts

- [x] 3.1 `AgentChatMessage::ROLES` + inclusion validation + `model_history` scope (design D6; LLD › Method
      Contracts). Verify: `bin/rails runner` rejects an unknown role.
- [x] 3.2 `GenericChatAgent`: history from `model_history`; skip the user row when `question_message:` is
      given (D7). Verify: the Support Assistant features still pass in 3.8.
- [x] 3.3 Dispatcher: `record` for every bot message (`whatsapp_out`; agent menus with `kind` and choices)
      and inbound note (`whatsapp_in`); `menu_message_ids` for the open round, moved by `split_session`;
      held question saved on arrival and relabelled `user` when asked (D4, D7). Verify: transcript order
      in the simulator.
- [x] 3.4 Label the new roles in the escalation view and confirm the support console / feedback review
      only read `user` / `assistant` (LLD › Queries, last row). Verify: open an escalation of a WhatsApp session.
- [x] 3.5 Add to `whatsapp_assistant_trust.feature`: H4, E8, E9, E11.
- [x] 3.6 UI review: escalation page beside its current version (labels only). _Screenshotted with 4.6._
      _Screenshot: the escalation page labels "WhatsApp bot" and "<name> (not sent to the assistant)". It still shows only the last 2 messages before the escalation (unchanged)._
- [x] 3.7 N+1 check under Prosopite for `whatsapp_assistant_trust.feature`.
      _Clean for this change. Shared code only (not edited): `AssistantsController#find_or_create_chat:214`,
      `SupportAgentChatsController#destroy:67`, `SupportAssistantRead.alert_many_denials:93`._
- [x] 3.8 Run `whatsapp_assistant_trust.feature`, the Phase 1 WhatsApp features, `features/ai/support_assistant/`
      and the LP Assistant web chat features green before starting phase 4.
      _205 scenarios, 205 passed (with floating_window, support_agent_chat_target, chat_agent_settings)._

## 4. WhatsApp conversations screen (read-only)

- [x] 4.1 `SupportAgentPolicy#whatsapp_conversations?` (= `update?` and LP Assistant) (D10). Verify: runner
      check for Meera / employee / investor.
- [x] 4.2 Routes and `WhatsappConversationsController#index` (lazy frame, period + search, pagy, grouped
      counts / last message / investor names) copying capital_calls/_index; pill on support_agents/show
      (LLD › Controllers, Queries). Verify: tab loads on the dev DB; the grouped `MAX(id)` query runs on dev MySQL.
      _The list queries ran on dev MySQL (read-only): grouped count, grouped MAX(id), DISTINCT pluck, search OR. Sessions are read through AgentChatSession.where(support_agent_id:), so no association was added to SupportAgent._
- [x] 4.3 `#show` transcript copying capital_calls/show: number masked, content escaped, agent menus rendered as
      "Fund-manager menu · <user> chose <this fund manager>". Verify: open on dev.
- [x] 4.4 Add the conversations screen to the LP Assistant user guide FAQ (user-guide-faqs skill;
      `UserGuideLint`). Verify: lint passes.
      _support_agents_user_guide.md › 7.12 + 11 FAQs; UserGuideLint clean (65 questions)._
- [x] 4.5 Write `features/ai/whatsapp_conversations.feature` (Playwright, end to end): H5, H6, E12, X1, X2,
      X3, X4, plus a "runs at most N database queries" step for the list (design Query budget).
- [x] 4.6 UI review: screenshots of the list and transcript beside capital_calls/_index and capital_calls/show;
      apply the UI self-review checklist; fix differences.
      _Screenshots beside capital_calls/_index and capital_calls/show. Fixed: added the guide button (user_guide_info_icon, mapped for whatsapp_conversations) and the "Showing x of y" footer on one page._
- [x] 4.7 N+1 check: `PROSOPITE=1` run of `whatsapp_conversations.feature`; fix every N+1 in this change's code.
      _Prosopite: no N+1 in whatsapp_conversations.feature._
- [x] 4.8 Run `features/ai/whatsapp_conversations.feature` green.
      _8 scenarios passed; re-run in the final run._

## 5. Whole-change checks

- [x] 5.1 Coverage: every H/E/X ID in design.md (H1–H7, E1–E23, X1–X6) has exactly one `# <ID> —` scenario in
      features/, and every such comment has an ID row.
      _All 36 IDs (H1–H7, E1–E23, X1–X6) have exactly one "# <ID> —" scenario; no duplicates._
- [x] 5.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and
      its test is green (or its `N/A — <reason>` still holds); Brakeman and bundler-audit clean for the change.
      _All 24 rows hold. bundler-audit clean. Brakeman on the changed packs: one High warning in support_agent_chats_controller.rb:280 (safe_constantize on chattable_type), which predates this change and is not edited by it._
- [x] 5.3 Post-deploy steps: write `post_deploy_steps/whatsapp-assistant-trust.md` from design.md (migrate, qa);
      run `bin/rails post_deploy:lint` and
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
      _post_deploy_steps/whatsapp-assistant-trust.md; post_deploy:lint clean._
- [x] 5.4 `bundle exec rubocop` on every changed file clean (incl. `IRM/RelationBlankPresent`).
      _RuboCop clean on the 23 changed Ruby files (one Rails/WhereExists fixed)._
- [ ] 5.5 (QA, not the apply agent) Run qa-checklist.md on staging_in and record the sign-off.
