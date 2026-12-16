# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review**: no screens change in this change, so each phase confirms the chat answer renders in the
> existing layout; (b) **N+1 check**: run the phase's features under Prosopite and fix every N+1 in this change's code;
> (c) run the phase's Cucumber features green. Do not start the next phase until all three pass.
>
> Feature runs use `pcuc -n 4 <feature path>` in the background (check no other pcuc is running first). Wait on the
> run's PID, never a `while pgrep` loop. Worked-example IDs are in [business-rules.md](business-rules.md).

## 1. Diagnose a call, the topic and the guide

- [ ] 1.1 Add `CallReview::StepInvestors` (LLD › Method Contracts): the 7 mapped check keys using
      `WorkflowChecks::CapitalCall::Support` helpers; ≤ 5 names + count. Verify: `bin/rails runner` on a dev call
      prints names for `capital_call.send_notices`.
- [ ] 1.2 Add `CallReview::Diagnosis` (LLD › Method Contracts, design D1–D5): step list from the journey snapshot or
      `CapitalCallJourneySetup`, per-step state, current step, findings, `CapitalCallWarnings`, approval rules while
      unapproved, figures, inside `JourneyReadCache.around`. Code comments name H1–H3, E1–E17. Verify: runner on a dev
      call returns `current_step` equal to that call's journey panel.
- [ ] 1.3 Add `DiagnoseCapitalCallTool` and `capital_call_review.yml` (the `diagnose_capital_call` entry), register it
      in `McpToolRegistry` (LLD › Tool Arguments and Responses). Verify: `McpToolRegistry.all` lists it;
      `features/ai/mcp_server/mcp_ontology.feature` green.
- [ ] 1.4 Write `app/packs/ai/customer_support_agent/skills/capital_calls.md` (design card ②) naming all five
      lookups in backticks; update the `calls` topic in `lookup_topics.yml` (lookups, guides, about); add the
      "load capital_calls first" line to `FmCsChatProvider`. Verify: `SupportAssistantLookups.load_config` raises
      nothing in development.
- [ ] 1.5 Write `features/ai/support_assistant/capital_call_diagnosis.feature` and
      `features/step_definitions/ai/capital_call_answer_steps.rb` covering H1–H3, H12–H13, E1–E17, E45–E46, X1–X4,
      each with its `# <ID> — …` comment; the header links business-rules.md. E16 asserts ≤ 60 queries.
- [ ] 1.6 UI review: no screens changed; screenshot one answer (H1) in the chat window and confirm it uses the
      existing answer layout.
- [ ] 1.7 N+1 check: `PROSOPITE=1` run of the phase's feature; read `log/prosopite.log` (truncate first, never
      commit); fix every N+1 whose stack is in `call_review/`.
- [ ] 1.8 Run `pcuc -n 4 features/ai/support_assistant/capital_call_diagnosis.feature` and
      `features/ai/mcp_server/mcp_ontology.feature` green before starting phase 2.

## 2. One investor: amount, missing remittance, units

- [ ] 2.1 Add `CallReview::RemittanceFinder` (id, or call + name/folio; candidates; closest names). Verify: runner
      with "Ravi" on a dev call with two folios returns candidates.
- [ ] 2.2 Add `CallReview::AmountExplanation` (design D6; modes breakdown / not_adjusted / uploaded / stored_only;
      changed_since; FX). Comments name H4–H5, E18–E26. Verify: runner lines equal the call's Allocation tab row.
- [ ] 2.3 Add `CallReview::MissingRemittance` (LLD order; upload failed rows). Comments name H6–H7, E27–E32.
      Verify: runner on a commitment in another close returns `close_not_in_call`.
- [ ] 2.4 Add `CallReview::MissingUnits` (design D8). Comments name H8–H9, E33–E37. Verify: runner on an
      unverified remittance returns "Remittance not verified".
- [ ] 2.5 Add `ExplainRemittanceAmountTool`, `WhyNoRemittanceTool`, `WhyNoUnitsTool`, their ontology entries and
      registry names. Verify: `mcp_ontology.feature` green.
- [ ] 2.6 Write `features/ai/support_assistant/capital_call_investor_answers.feature` covering H4–H9, E18–E37,
      X5–X6.
- [ ] 2.7 UI review: no screens changed; screenshot H4's answer.
- [ ] 2.8 N+1 check under `PROSOPITE=1`; fix every N+1 in this change's code.
- [ ] 2.9 Run `pcuc -n 4 features/ai/support_assistant/capital_call_investor_answers.feature` green before
      starting phase 3.

## 3. Preview a call

- [ ] 3.1 Add `CallReview::Preview` (design D7, card ⑥): `CapitalCall.new` with allowlisted attrs, `create?`,
      `CapitalCallAllocation.call`, missing-rate handling, KYC / subscriber / template warnings; never `save`.
      Comments name H10–H11, E38–E44, X7–X8. Verify: runner shows Ravi capped; `CapitalCall.count` unchanged.
- [ ] 3.2 Add `PreviewCapitalCallTool`, its ontology entry and registry name. Verify: `mcp_ontology.feature` green.
- [ ] 3.3 Write `features/ai/support_assistant/capital_call_preview.feature` covering H10–H11, E38–E44, X7–X8; E44
      asserts unchanged counts and ≤ 25 queries.
- [ ] 3.4 UI review: no screens changed; screenshot H10's answer.
- [ ] 3.5 N+1 check under `PROSOPITE=1`; fix every N+1 in this change's code.
- [ ] 3.6 Run `pcuc -n 4 features/ai/support_assistant/capital_call_preview.feature` green before starting phase 4.

## 4. Second review and documentation

- [ ] 4.1 Second review (the allocation lesson): read every message, label and reason the five lookups return
      against its rule (direction of words, which amount is "before"/"after", singular/plural, counts vs names);
      fix and add an ID row + scenario for any new edge case found. Verify: a short list of what changed, in
      design.md's "Changed during the build" table.
- [ ] 4.2 Check the guide against real dev-DB calls: ask the five kinds of question in the dev chat on one fund
      (one fund per walkthrough), record the answers in the change folder, and fix the guide where the model
      deviates. Verify: answers recorded.
- [ ] 4.3 Docs: section 20 "Capital calls from start to end" in `docs/modules/ai/support_assistant.md` (key concepts,
      one picture, one example, parts, what it cannot do, FAQ, mermaid); release-notes entry. Verify: mermaid lint
      exits 0.
- [ ] 4.4 Run all three capital-call features and `features/ai/support_assistant/allocation_answers.feature` (shared
      prompt) together with `pcuc -n 4` green.

## 5. Whole-change checks

- [ ] 5.1 Coverage: every H/E/X ID in business-rules.md (H1–H13, E1–E46, X1–X8) has exactly one `# <ID> —`
      scenario in features/, and every such comment has an ID row.
- [ ] 5.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test
      is green (or its `N/A — <reason>` still holds); Brakeman and bundler-audit clean for the change
      (docs/security/feature_security_checklist.md).
- [ ] 5.3 Post-deploy steps: write `post_deploy_steps/add-support-assistant-capital-calls.md` with
      `None — no flags, data or settings; the lookups follow the Support Assistant's existing gate`; run
      `bin/rails post_deploy:lint` and `features/core/post_deploy_steps.feature` green.
- [ ] 5.4 `bundle exec rubocop` on this change's own files only, clean.
- [ ] 5.5 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.
