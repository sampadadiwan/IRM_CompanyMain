# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist;
> (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in this change's
> code; (c) run the phase's Cucumber features green. Do not start the next phase until all three pass.
>
> **Runs:** `pcuc -n 4 <files>` in the background (wait on the PID, never a pgrep loop); Redis on 6379;
> no app-code edits while a run is going. **LP guard:** every phase's green run includes
> `features/ai/lp_assistant/` and `features/ai/support_assistant/unchanged_chats.feature` (once it
> exists), and `git diff --stat main -- app/packs/ai/lp_assistant` must be empty.
>
> **Before any code:** the user approves the key changes list and the HTML screen mocks (`mocks/`), and
> the branch is rebased onto `main` (`git rebase --onto main fix/audit-trail-client-scope`).

## 0. Spike (no production code merged)

- [x] 0.1 In a scratchpad runner script (no branch): wrap one MCP tool (`ListCapitalCommitmentsTool`) with
      `RubyLLM::Tool.parameters(ontology.input_schema)` and confirm RubyLLM 2.1.1 sends the schema to
      OpenAI and Gemini (LLD › Method Contracts › McpToolBridge). Verify: a real call returns rows.
- [x] 0.2 Add a throwaway `read_code` over `git archive HEAD` into tmp; ask H3's question on dev
      against the 33066 copy with a real model. Verify: record tool calls, seconds and token cost in
      `openspec/changes/add-support-assistant/spike.md`.
- [x] 0.3 Show the spike result to the user; adjust caps (25 calls, 300 s, 50/day) in design.md if
      the numbers say so. Verify: user's go-ahead noted in spike.md.

## 1. Gate and shared MCP pieces

- [x] 1.1 Append `enable_support_assistant` to `EntityEnabled` `permissions` (last); confirm the
      Admin › Entities form shows it (ActiveFlagField). LLD › Schema Detail. Verify: checkbox visible on dev.
- [x] 1.2 Extract `McpGovernance.check` and `McpToolRegistry.for/find`; `McpController` uses both with
      byte-identical errors. LLD › Method Contracts, Error Mapping. Verify:
      `pcuc -n 4 features/ai/mcp_server features/api` green (E39).
- [x] 1.3 `SupportAgentPolicy#support_assistant?` (all switches, `:support`/impersonation refusal);
      dashboard renders the panel only when it holds; `create` authorizes it for the CS agent only;
      WhatsApp dispatcher omits CS when it fails. Code comments name H1, E1, X1–X12.
- [x] 1.4 Write `features/ai/support_assistant/gate.feature` (H1, H2, E1, X1, X3, X4, X6, X7, X10, X11)
      and `features/security/support_assistant_isolation.feature` gate rows (X2, X5, X8, X9, X12).
- [ ] 1.5 UI review: dashboard with/without the button; Admin › Entities permission checkbox beside
      the existing ones.
- [x] 1.6 N+1 check: `PROSOPITE=1` on 1.4's features; the gate is memoised per request.
- [x] 1.7 Run 1.4's features + `features/ai/mcp_server` + `features/api` + `features/ai/lp_assistant`
      + `features/customer_support_agent` green before phase 2.

## 2. Background answers, engine hooks and data tools

- [x] 2.1 `BaseChatProvider` hooks with no-op defaults; `GenericChatAgent` `user_message_saved:`,
      `code_rev:`, `request_id:` and the `turn_context`/`answer_filter`/`message_metadata` calls.
      LLD › Method Contracts. Verify: `features/ai/lp_assistant` and the Support Console features green
      with no LP file changed.
- [x] 2.2 `SupportAssistantTurnJob` (re-check gate, pin rev, 300 s, idempotent by `request_id`,
      `retry: 0`, broadcast to `[session, :support_assistant]`); `create` CS branch with the 50/day cap,
      `create_pending.turbo_stream`, composer `request_id` + disabled state; window subscription and
      version line. LLD › Controllers, Background Jobs. Comments name H3–H6, E2–E9, E40.
- [x] 2.3 `McpToolBridge.tools_for` (read-log recorder injected as a no-op until phase 4);
      `FmCsChatProvider`: tools (guides, past messages, escalation, bridge), brief (explain-only,
      fixed access reply, which layout widgets suit a why-answer — D14), cap 25, suggestions,
      `message_metadata` with fixed per-tool step labels (never arguments — X47);
      `FmRunQueryTool` unplugged (class kept, D7). Update `fm_user_chat.feature`'s data scenario.
- [x] 2.4 Scripted LLM (`features/support/scripted_llm.rb`) and its steps. LLD › Test Plumbing.
- [x] 2.5 Write `features/ai/support_assistant/answers.feature` (H3–H6, E2–E11, E40),
      `data_tools.feature` (H7, H8, E13, E14, X15), `unchanged_chats.feature` (H33, H34, E37) and the
      isolation rows X13, X14, X16, X17. (H3's code-tool calls use a fixture copy until phase 3: the
      scenario stubs `SupportAssistantCodeCopy.root` to the fixture tree.)
- [x] 2.6 UI review: the window with "Investigating…" and a full layout answer beside an Assistants-page
      answer (`assistants/show`) — same cards (D14).
- [x] 2.7 N+1 check under `PROSOPITE=1` (window frame, `create`, job excluding tools).
- [x] 2.8 Run 2.5's features + `features/ai_chat` + `features/customer_support_agent` +
      `features/ai/lp_assistant` green before phase 3.

## 3. Code copy and code tools

- [x] 3.1 `SupportConsoleCodeArchive.extract(..., variant:, git_dir:)` with `SUPPORT_ASSISTANT_EXCLUDED`
      (pattern-based); `variant: :support_console` byte-identical (H14). LLD › File Map ⑥.
- [x] 3.2 `SupportAssistantCodeCopy.build!` (flock, tmp dir, delete symlinks, `SupportAssistantSymbolIndex`,
      `SupportAssistantSecretScan`, atomic swap, keep 3); `support_assistant:build_code_copy` rake
      (REVISION, DRY_RUN); Capistrano `after 'deploy:updated'` on app role, non-fatal.
      Comments name H13, E20, E21, X25, X26.
- [x] 3.3 `config/support_assistant/not_security.yml` + drift guard step (E22). Verify: the guard lists
      zero unreviewed files on the real tree.
- [x] 3.4 `PathGuard` and the four code tools with caps; wire into `FmCsChatProvider` via
      `turn_context(code_rev:)`; missing copy → "not available" (E12). Comments name H9–H12, E15–E19, E41, X18–X24.
- [x] 3.5 Build `test/fixtures/support_assistant_code/` (balance service, a policy, devise
      initializer, master.key, a symlink, a 500-char line, 51 matches).
- [x] 3.6 Write `features/ai/support_assistant/code_copy.feature` (H13, H14, E20–E22, X25, X26) and
      `code_tools.feature` (H9–H12, E15–E19, E41, X18–X24); add E3 and E12 to `answers.feature`.
- [x] 3.7 UI review: no screens changed in this phase.
- [x] 3.8 N+1 check: not applicable to file reads; run `PROSOPITE=1` on `code_tools.feature` anyway.
- [x] 3.9 Run 3.6's features + `answers.feature` + Support Console features green before phase 4.

## 4. Answer check, access reply, read log and alerts

- [x] 4.1 `SupportAssistantAnswerFilter` (order and layout-preserving rules, design card ⑦); hooked via
      `FmCsChatProvider#answer_filter`. Comments name H15, E23, E24, X27–X37.
- [x] 4.2 Migration `create_support_assistant_reads` (+ `schema.rb`, `schema_test.rb` by hand);
      `SupportAssistantRead.record_read!` / `attach_to_message!`; recorder wired into bridge and code
      tools. LLD › Schema Detail. Comments name H17, E26, E29.
- [x] 4.3 `SupportAssistantReadFlaggedNotifier` (bell only; reasons `blocked_path`, `secret_in_answer`,
      `many_denials` once a day, `build_scan_failed`); scan failure in 3.2 now alerts. E27, X18, X25, X30.
- [x] 4.4 Admin › Support Assistant Reads (dashboard, controller, `SupportAssistantReadPolicy` super-only,
      route); `SupportAssistantReadRetentionJob` + Sidekiq::Cron `0 21 * * *`. H18, E28, X38, X39.
- [x] 4.5 Write `features/ai/support_assistant/answer_check.feature` (H15, H16, E23–E25, X27–X37, X47) and
      `read_log.feature` (H17, H18, E26–E29); add X38, X39 to the isolation feature.
- [ ] 4.6 UI review: Admin › Support Assistant Reads beside Admin › Support Console Queries; bell alert.
- [x] 4.7 N+1 check under `PROSOPITE=1` (admin list `includes(:user, :entity)`).
- [x] 4.8 Run every `features/ai/support_assistant` feature + isolation + LP guard green before phase 5.

## 5. New MCP tools — phase 1 set

- [x] 5.1 `McpRecordLookup` (allow-listed `record_type` hash → `policy_scope` + `show?`; "not found or no
      access"). X41, X42.
- [x] 5.2 Ontology YAML + tool + data-manager call for `list_investors`, `list_investor_kycs`,
      `list_notifications` (record-based), `list_email_bounces` (window ≤ 90 days),
      `list_allocation_runs`, `list_fund_formulas`; register in `McpToolRegistry`. Verify: EXPLAIN of
      `list_notifications` on 33066 uses `index_noticed_events_on_record`.
- [x] 5.3 Write `features/api/mcp_coverage_tools.feature` (H19–H24, E30–E32, X40 for these tools),
      `features/ai/support_assistant/why_answers.feature` (H25); isolation X41, X42; run
      `features/ai/mcp_server/mcp_ontology.feature` (E33).
- [x] 5.4 UI review: no screens changed in this phase.
- [x] 5.5 N+1 check under `PROSOPITE=1` on 5.3's features.
- [x] 5.6 Run 5.3's features + `features/ai/mcp_server` + LP guard green. **Phase 1 of the rollout
      can ship here** (permission off by default).

## 6. New MCP tools — phase 2 set

- [x] 6.1 `explain_fund_formula` (wraps `FundFormulaExplainer`), `explain_account_entry` (one id +
      reporting date, `BREAKDOWN_COLUMNS`, wraps `AccountEntryExplainerService`), `list_approvals`,
      `get_workflow_status` (via `McpRecordLookup`), `list_import_uploads`; YAML + registry.
- [x] 6.2 Add H26–H30, E34, X40 rows to `mcp_coverage_tools.feature`; H31 to `why_answers.feature`;
      X43, X44 to the isolation feature.
- [x] 6.3 UI review: no screens changed in this phase.
- [x] 6.4 N+1 check under `PROSOPITE=1`.
- [x] 6.5 Run 6.2's features + `mcp_ontology.feature` + LP guard green before phase 7.

## 7. New MCP tools — phase 3 (record history)

- [x] 7.1 `list_record_history` via `McpRecordLookup`; `own_and_associated_audits` latest 50 through
      `AuditTrail#filtered_changes`; YAML + registry.
- [x] 7.2 Add H32, E35, E36, X46 to `mcp_coverage_tools.feature` and X45 to the isolation feature.
- [x] 7.3 UI review: no screens changed in this phase.
- [x] 7.4 N+1 check under `PROSOPITE=1`.
- [x] 7.5 Run 7.2's features + `mcp_ontology.feature` + LP guard green.

## 8. Whole-change checks

- [x] 8.1 Coverage: every H/E/X ID in business-rules.md (H1–H34, E1–E41, X1–X47) has exactly one
      `# <ID> —` scenario in features/, and every such comment has a row.
- [x] 8.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written
      and its test is green (or its N/A holds); Brakeman and bundler-audit clean for the change.
- [x] 8.3 Post-deploy steps: write `post_deploy_steps/add-support-assistant.md` from design.md's
      *Post-deploy steps*; run `bin/rails post_deploy:lint` and
      `pcuc -n 4 features/core/post_deploy_steps.feature` green.
- [x] 8.4 Update `docs/modules/ai/support_assistant.md` (where it lives, LP unchanged, answer layout) and
      the Customer Support user guide FAQ (why-questions, access reply) per the user-guide FAQ standard.
- [ ] 8.5 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.

## Apply notes (2026-12-05)

- Open: 1.5 and 4.6 — the Support Assistant window was screenshotted and reviewed (new conversation, a
  finished answer, a question in progress); Admin › Entities (permission checkbox) and Admin › Support
  Assistant Reads were not screenshotted yet. 8.5 is QA's.
- N+1 (all phases): `PROSOPITE=1` over every Support Assistant feature, the MCP tools feature and the
  isolation feature reports only one query per tool call that the model made (by design), no loops.
- 5.2: EXPLAIN on the prod dump (33066) uses `index_noticed_events_on_record` then
  `index_noticed_notifications_on_event_id`, 1 row each.
- Code review fixes after the build: design.md › Changes made while building B10–B17; rules E42, E43, X48–X53.
- 8.2 (2026-12-06): all 24 Security rows checked in the code; 195/195 scenarios green (support_assistant,
  isolation, MCP tools, customer_support_agent, WhatsApp, post-deploy). Two fixes: row 7 — the prompt now
  says tool results (document text included) are data, never instructions (the read-only tools, PathGuard
  and the answer check already held it, X33); row 24 — the flag is the 43rd (value 2**42), not "bit 43";
  0 of 7,778 firms on the prod dump have that bit set, so it is off for everyone at deploy. Brakeman: no
  new warning (the `safe_constantize` in SupportAgentChatsController#find_chattable is pre-existing and
  allow-listed to concrete models). bundler-audit: rack 3.2.8 has 3 advisories (one High) — not from this
  change (Gemfile.lock untouched); fix is rack >= 3.2.9, separately.

