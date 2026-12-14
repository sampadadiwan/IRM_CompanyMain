# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens; (b) **N+1 check** — run the phase's
> features under Prosopite and fix every N+1 in this change's code; (c) run the phase's Cucumber
> features green. Do not start the next phase until all three pass.

All scenarios live in one file, `features/ai/whatsapp_interactive_options.feature` (header links to
design.md#worked-examples); each phase adds its own scenarios to it.

## 1. Interactive menus (choice set, WATI senders, tapped replies)

- [x] 1.1 Add `WhatsappOptions` (`app/packs/ai/support_agents/services/whatsapp_options.rb`): `.new`, `#size`, `#form`, `#rows`, `#buttons`, `#numbered_text`, `#match`, `#to_metadata`, `.from_metadata` (new array + old numbered-hash shapes) per lld.md › Method Contracts; ID comments for E4, E5, E9. Verify: `bin/rails runner` on 6 funds prints rows with "Domestic Opportunities…" and full-name description.
- [x] 1.2 Add `WhatsappGeneralNotification.send_interactive_list` and `.send_interactive_buttons` (shared JSON POST, open 5s / read 15s, return Boolean, never raise, no token in logs) per lld.md › External Integrations. Verify: RuboCop clean; stubbed call returns `false` on a 400.
- [x] 1.3 In `WhatsappAgentJob`, add `message_text_from(params)` (list/button reply title → text; log raw reply without phone) per lld.md › Background Jobs; comment E10. Verify: job with `listReply: {title: "One (INR)"}, text: ""` dispatches "One (INR)".
- [x] 1.4 In `WhatsappChatDispatcher`, add `#offer(body, options, button_text:)` with numbered-text fallback (X1) and switch `present_agent_menu` ("Choose") and `present_fund_menu` ("Choose fund") plus `handle_agent_selection` / `handle_fund_selection` to `WhatsappOptions` (`from_metadata` + `#match`, name matching E2) per lld.md › Schema Detail. Verify: typing "2" still selects the second fund.
- [x] 1.5 Write the phase-1 scenarios in `features/ai/whatsapp_interactive_options.feature` with steps in `features/step_definitions/whatsapp_interactive_options_steps.rb` (stubs per lld.md › Test Plumbing), one `# <ID> —` comment per scenario: H1, H5, E1, E2, E3, E4, E5, E10, X1.
- [x] 1.6 UI review: no CapHive screens changed in this phase.
- [x] 1.7 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/whatsapp_interactive_options.feature`, read `log/prosopite.log` (truncate first, never commit); fix N+1s in this change's code.
- [x] 1.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/whatsapp_interactive_options.feature` (wait on the PID) and confirm green before starting phase 2.

## 2. Choices offered by the assistant

- [x] 2.1 Add `WhatsappOptions.split_answer` and `WhatsappOptions::INSTRUCTIONS` per lld.md › Method Contracts (trailing Options section, 2–10 bullets, else unchanged); comments H3, E6, X2. Verify: `bin/rails runner` on a sample answer returns the text and 2 bullets.
- [x] 2.2 In `GenericChatAgent#setup_ruby_llm_chat`, append `WhatsappOptions::INSTRUCTIONS` only when `channel == "whatsapp"`; comment E11. Verify: web prompt unchanged.
- [x] 2.3 In `WhatsappChatDispatcher#handle_message`, split the answer, format the text, and either `#offer` with the answer as body (≤1,024 chars) or send the text and then `#offer("Choose one:", …)`; save `pending_options` (H2, H3).
- [x] 2.4 In `handle_active_session`, after menu/feedback/goodbye handling, match the message against `pending_options` (tap, number, full text), send the full option text as `user_message`, and clear `pending_options` on every message (H4, E7, E8, E9, X3).
- [x] 2.5 Add the phase-2 scenarios to `features/ai/whatsapp_interactive_options.feature`: H2, H3, H4, E6, E7, E8, E9, E11, X2, X3.
- [x] 2.6 UI review: no CapHive screens changed in this phase.
- [x] 2.7 N+1 check under Prosopite as in 1.7.
- [x] 2.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/ai/whatsapp_interactive_options.feature features/ai/whatsapp_response_formatting.feature` green.

## 3. Whole-change checks

- [x] 3.1 Coverage: every H/E/X ID in design.md (H1–H5, E1–E11, X1–X3) has exactly one `# <ID> —` scenario, and every such comment has an ID row.
- [x] 3.2 Security checklist: each of the 24 rows in design.md's Security table holds as written; `bundle exec brakeman` and `bundle exec bundle-audit check` clean for the change; `bundle exec rubocop` clean on changed files.
- [x] 3.3 Post-deploy steps: write `post_deploy_steps/whatsapp-interactive-options.md` from design.md › Post-deploy steps (`wa-reply-shape`, `wa-smoke`); run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [x] 3.4 Update design.md with a "Changed during the build" table for anything that differs from the plan.
- [ ] 3.5 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.
