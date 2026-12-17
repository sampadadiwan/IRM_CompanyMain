# Support Assistant: capital calls — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/ai/support-assistant-capital-calls/spec.md) ·
> [Business rules](business-rules.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Adds to [design.md](design.md); links rather than repeats.

---

## Contents

- [Review Summary](#review-summary)
- [File Map](#file-map)
- [Schema Detail](#schema-detail)
- [Method Contracts](#method-contracts)
- [Tool Arguments and Responses](#tool-arguments-and-responses)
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

- **The diagnosis calls journey checks outside the journey panel.** The checks are read-only. Wrapping in
  `JourneyReadCache.around` is the only change from how the panel uses them. See [Method Contracts](#method-contracts).
- **`StepInvestors` maps 8 check keys to scopes** built from the checks' own `Support` helpers. This is the one place
  that can drift from a check. See [Queries and Indexes](#queries-and-indexes).
- **The preview builds an unsaved `CapitalCall`** and authorises `create?` on it. It must never call `save`/`valid?`
  with callbacks that write. See [Security Detail](#security-detail).
- **`ValidationRuleEvaluator` is run on an unapproved call** to report approval blockers. It logs at debug level and
  writes nothing. See [Error Mapping](#error-mapping-and-logging).
- **No existing model, controller or check is modified.** Only `lookup_topics.yml`, `McpToolRegistry` and
  `FmCsChatProvider`'s prompt change.

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ② | `app/packs/ai/support_assistant/config/lookup_topics.yml` | Modified | `calls` topic: 5 lookups, `capital_calls` guide, new `about` |
| ② | `app/packs/ai/customer_support_agent/skills/capital_calls.md` | New | The guide |
| ② | `app/packs/ai/customer_support_agent/services/fm_cs_chat_provider.rb` | Modified | One prompt line: load `capital_calls` first for call questions |
| ③ | `app/packs/funds/capital_calls/services/call_review/diagnosis.rb` | New | Steps, current step, findings |
| ③ | `app/packs/funds/capital_calls/services/call_review/step_investors.rb` | New | ≤ 5 names + count per failing check |
| ③ | `app/packs/funds/capital_calls/services/call_review/amount_explanation.rb` | New | Lines of one remittance |
| ③ | `app/packs/funds/capital_calls/services/call_review/missing_remittance.rb` | New | First reason a commitment has none |
| ③ | `app/packs/funds/capital_calls/services/call_review/missing_units.rb` | New | Units or skip reasons |
| ③ | `app/packs/funds/capital_calls/services/call_review/preview.rb` | New | Plan + warnings for an unsaved call |
| ③ | `app/packs/funds/capital_calls/services/call_review/remittance_finder.rb` | New | Remittance by id or call + name/folio |
| ③ | `app/packs/funds/capital_calls/services/call_review/money.rb` | New | `Money` formatting helper shared by the five |
| ③ | `app/packs/ai/mcp_server/tools/support_tools/diagnose_capital_call_tool.rb` | New | Tool |
| ③ | `app/packs/ai/mcp_server/tools/support_tools/explain_remittance_amount_tool.rb` | New | Tool |
| ③ | `app/packs/ai/mcp_server/tools/support_tools/why_no_remittance_tool.rb` | New | Tool |
| ③ | `app/packs/ai/mcp_server/tools/support_tools/why_no_units_tool.rb` | New | Tool |
| ③ | `app/packs/ai/mcp_server/tools/support_tools/preview_capital_call_tool.rb` | New | Tool |
| ③ | `app/packs/ai/mcp_server/ontology/capital_call_review.yml` | New | Descriptions + schemas of the 5 tools |
| ③ | `app/packs/ai/mcp_server/services/mcp_tool_registry.rb` | Modified | Add the 5 class names |
| test | `features/ai/support_assistant/capital_call_diagnosis.feature` | New | § 1, § 6 |
| test | `features/ai/support_assistant/capital_call_investor_answers.feature` | New | § 2–4 |
| test | `features/ai/support_assistant/capital_call_preview.feature` | New | § 5 |
| test | `features/step_definitions/ai/capital_call_answer_steps.rb` | New | Setup + assertions |
| docs | `docs/modules/ai/support_assistant.md` | Modified | § 20 Capital calls |
| docs | `docs/release_notes/<next>.md` | Modified | One entry |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here
- [ ] `CallReview` lives in the funds pack; tools only call `CallReview::*.new(...).call` and `McpRecordLookup`

---

## Schema Detail

N/A — no table or column changes.

---

## Method Contracts

**`CallReview::Diagnosis`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.new(call)` | `CapitalCall` (persisted, already authorised) | — | — | — | — |
| `#call` | — | Hash (see [Tool responses](#tool-arguments-and-responses)) | never; a check that raises becomes `state: "could_not_check"` | none (debug logs) | Yes, reads only |

- Step list: `WorkflowInstance` where `workflowable: call, evaluated: true`, not archived, newest first →
  `snapshot_steps`; else `CapitalCallJourneySetup::FULL_STEPS` mapped to `{name, kind, check_key, skip_key}`, filtered to
  `LIGHT_STEP_NAMES` when `call.manual_generation`. Keys are prefixed `capital_call.`.
- Per step: `Registry.registered?(key)` false → `not_tracked`; skip key passes → `not_applicable`; acknowledge or human:
  instance `step_result(position)["status"]` in `%w[passed reviewed signed_off]` → `done`, no instance → `not_tracked`;
  system: `result.passed` or the instance shows the failure was reviewed (same `step_result` key the panel uses) → `done`.
- The human step with no approvers (`WorkflowEvaluator::NO_APPROVER`) → `not_applicable`, as on the panel.

**`CallReview::StepInvestors`** (Service, `include WorkflowChecks::CapitalCall::Support`)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#for(check_key)` | `"capital_call.send_notices"` etc. | `{names: [{investor, folio_id, view_link}], more: Integer}` or `nil` for an unmapped key | — | — | Yes |

| Check key | Scope (same helpers as the check) |
|---|---|
| `create_remittances` | `call.missing_remittance_commitments` |
| `generate_notices` | `notifiable_remittances(call).where.not(id: generated_notices(call).select(:owner_id))` |
| `approve_notices` | remittances owning `generated_notices(call).where(approved: false)` |
| `send_notices` | `notifiable_remittances(call).where(notification_sent: false)` |
| `collect_payments` | `remittances(call).where("collected_amount_cents < call_amount_cents + other_fee_cents - ?", 10)` |
| `verify_remittances` | `remittances(call).where(verified: false)` |
| `allocate_units` | verified remittances without `FundUnit` (owner_type `CapitalRemittance`) |
| others | `nil` |

**`CallReview::AmountExplanation`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.new(remittance)` / `#call` | `CapitalRemittance` | Hash | — | — | Yes |

- `breakdown = remittance.allocation_breakdown` when `v == 1`; else nil.
- Mode: `breakdown` → lines from it; `call.call_basis == "Upload"` → `uploaded`; `call.uses_allocation?` and no breakdown →
  `not_adjusted` (base only); otherwise → `stored_only` with the note.
- Lines with `0` are dropped; fees from `capital_fee_cents`, `other_fee_cents`, `investment_amount_cents`.
- `changed_since` when `remittance.folio_committed_amount_cents != commitment.folio_committed_amount_cents`.

**`CallReview::MissingRemittance`**, **`CallReview::MissingUnits`**, **`CallReview::Preview`**, **`CallReview::RemittanceFinder`**

| Class / method | Arguments | Returns | Raises | Side effects |
|---|---|---|---|---|
| `MissingRemittance.new(call, commitment).call` | persisted call, commitment of the call's fund | `{reason, detail, what_to_do, view_link}` | — | none |
| `MissingUnits.new(remittance).call` | remittance | `{units: [...]}` or `{reasons: [...], what_to_do}` | — | none |
| `Preview.new(user, fund, attrs).call` | attrs: `percentage`, `amount`, `fund_closes`, `call_date`, `call_basis`, `excluded_commitment_ids`, `cover_shortfall` | Hash or `{error:}` | — | none; never `save` |
| `RemittanceFinder.find(user, capital_remittance_id:, capital_call_id:, investor_name:, folio_id:)` | | `[remittance, nil]`, `[nil, {candidates: [...]}]` or `[nil, message]` | — | none |

- `MissingRemittance` order: has remittance → `excluded_commitment_ids.include?` → `fund_closes` excludes its close →
  committed ≤ 0 → `call.capital_remittances.none?` → `not_generated`. An Upload call skips to `upload_rows`
  (`ImportUpload` of the call with `row_errors`, first 5).
- `MissingUnits`: `fund.unit_types.blank?` first, then `DefaultUnitAllocationEngine.new.allocate_skip_reasons(r).drop(1)`.

**Reviewer checks**
- [ ] No method above calls `save`, `update`, `perform_later`, `deliver` or `WorkflowEvaluator`
- [ ] A check raising inside `Diagnosis` is rescued per step, with the step and call id logged

---

## Tool Arguments and Responses

| Tool | Params (ontology) | Success | Failure |
|---|---|---|---|
| `diagnose_capital_call` | `capital_call_id` integer, required | `{call:{name, fund, basis, approved, view_link}, overall, current_step:{name, message, action:{label, view_link}}, steps:[{name, state}], findings:[{severity, about, message, investors, more}], warnings:[], figures:{…}, journey:"on"\|"off"}` | `error("CapitalCall 77 not found or no access")` |
| `explain_remittance_amount` | `capital_remittance_id`, or `capital_call_id` + `investor_name`/`folio_id` | `{investor, folio_id, basis, mode, lines:[{label, amount}], called, folio_currency, rate_date, changed_since, note, view_link}` | not found / `{candidates}` |
| `why_no_remittance` | `capital_call_id` + `investor_name`/`folio_id` | `{reason, detail, what_to_do, view_link}` | not found / `{candidates}` / `{closest_names}` |
| `why_no_units` | as explain | `{units}` or `{reasons, what_to_do}` | as explain |
| `preview_capital_call` | `fund_id` (req), `percentage` 0–100 or `amount` > 0, `fund_closes` array, `call_date` date, `call_basis`, `excluded_folio_ids` array, `cover_shortfall` bool | `{totals, investors_count, capped:[{investor, folio_id, cut, left}], excluded:[], shortfall, warnings:[]}` | `{error}` / `{missing_rate}` |

- `overall`: `"complete" | "in_progress" | "blocked"`. `severity`: `"problem" | "check" | "note"`. `state`:
  `"done" | "current" | "to_do" | "not_applicable" | "not_tracked" | "could_not_check"`.
- Money: formatted strings (`Money#format` in the fund's currency; the folio currency for folio lines).
- Lists capped at 5 (`MAX_NAMES = 5`), with `more`.

**Reviewer checks**
- [ ] Every param is declared in `capital_call_review.yml` and `mcp_ontology.feature` passes
- [ ] No response includes bank, KYC or contact details

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `Diagnosis` checks | existing check queries | existing (`capital_remittances.capital_call_id`) | counts | `JourneyReadCache.around` |
| `StepInvestors#for` | `scope.limit(5).pluck(:investor_name, :folio_id, :id)` + `scope.count` | `capital_call_id` | 5 + 1 count | — |
| `Diagnosis` figures | `remittances.sum(:call_amount_cents)`; `remittances.where(verified: false).where("collected_amount_cents > 0").pick(Arel count, sum)` | `capital_call_id` | 1 row each | — |
| `Diagnosis` rules | `ValidationRuleEvaluator.call` (provider uses `select(:id, :investor_id, :capital_commitment_id)`) | existing | ≤ 3 queries | `UnitOfWorkCache` |
| `AmountExplanation` | remittance + commitment + call | PK | 1 each | — |
| `MissingRemittance` | `capital_remittances.exists?(capital_commitment_id:)`; `call.capital_remittances.none?` | `[capital_call_id, capital_commitment_id]` | 1 | — |
| `MissingUnits` | `FundUnit.where(owner: r).pluck(:quantity, :price_cents)` | `owner_type, owner_id` | ≤ 5 | — |
| `Preview` | `CapitalCallAllocationInputs` (grouped); KYC: participating `left_joins(:investor_kyc).where(...)` `limit(5).pluck` + count; subscribers: `Investor.capital_call_subscriber_ids` | existing | ≤ 5 names | — |
| `RemittanceFinder` | `policy_scope(CapitalRemittance).where(capital_call_id:).where("investor_name LIKE ?", "%#{sanitize_sql_like(name)}%")`.limit(10) | `capital_call_id` | ≤ 10 | — |

**Reviewer checks**
- [ ] No `present?`/`blank?` on a relation (IRM cop); `exists?`/`none?` used
- [ ] Every row of design's Query budget is asserted by a scenario (E16, E44)
- [ ] `PROSOPITE=1` clean on the three features

---

## Transactions, Locking and Concurrency

N/A — no writes. A lookup racing a Generate/Send job sees a consistent snapshot per query; the answer says counts "now".

---

## Background Jobs

N/A — no new jobs; lookups run inside `SupportAssistantTurnJob`.

---

## External Integrations

N/A — no third-party calls (the model call is the existing chat).

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| Any `StandardError` in one check | `WorkflowChecks::*#call` | `Diagnosis#run_step` | step `could_not_check` | `Rails.logger.warn` with call id, key |
| `FxRateResolver::MissingRate` | `CapitalCallAllocation` | `Preview#call` | `missing_rate` message | none |
| `Date::Error` | arg parsing | tool | "call_date must be YYYY-MM-DD" | none |
| Not found / no access | `McpRecordLookup.find` | tool | `NOT_FOUND` message | existing denied-read log |

**Reviewer checks**
- [ ] The only rescue is per check and per preview, each logs or returns the reason

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Records via `McpRecordLookup.find(user, type, id)` (policy scope + `show?`); preview `Pundit.policy(user, CapitalCall.new(fund:, entity_id: fund.entity_id)).create?` |
| Tenant isolation | Fund via `Pundit.policy_scope(user, Fund)`; commitments only of that fund |
| Secrets | None returned |
| Input / output sanitisation | Names via `sanitize_sql_like`; output is JSON, rendered by the existing filter |
| Mass assignment | `Preview` copies only the allowlisted attrs onto `CapitalCall.new` |

**Reviewer checks**
- [ ] A user from another entity cannot reach any call, remittance, commitment or fund through the five tools (X1, X5, X6, X8)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | None; follows the Support Assistant's existing gate |
| Cron / schedules | None |
| Deploy order | Code only |
| Rollback | Revert; nothing stored |

**Reviewer checks**
- [ ] Safe to deploy with the feature unused, and safe to roll back

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `capital_call_diagnosis.feature` | scripted model (`@scripted_llm`) | existing call/remittance setup | "Golden Angels Fund I has Drawdown 3 with:", "the model will diagnose Drawdown 3", "the diagnosis shows step {string} as {string}", "the diagnosis names {string}", "runs at most {int} database queries" (reuse) |
| `capital_call_investor_answers.feature` | scripted model | as above | "the model will explain the amount of {string}", "the lines are:", "the reason is {string}" |
| `capital_call_preview.feature` | scripted model; FX rate fixture | as above | "the model will preview {int}% of {string}", "the preview caps {string} by {string}" |

- Tags `@support_assistant @ai @capital_call_answers`; After hook cleans nothing extra (no account entries).
- Every scenario: `# H1 — Happy path: …` comment; the code's comments name the IDs.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `CallReview::Diagnosis` | Service | funds/capital_calls | `.new(call).call` | `AllocationReview::Diagnosis` |
| `CallReview::StepInvestors` | Service | funds/capital_calls | `#for(key)` | `WorkflowChecks::CapitalCall::Support` |
| `CallReview::AmountExplanation` | Service | funds/capital_calls | `#call` | `capital_calls/_allocation_tab` lines |
| `CallReview::MissingRemittance` | Service | funds/capital_calls | `#call` | `AllocationReview::EntryGates` |
| `CallReview::MissingUnits` | Service | funds/capital_calls | `#call` | `DefaultUnitAllocationEngine` |
| `CallReview::Preview` | Service | funds/capital_calls | `#call` | `CapitalCallsController#allocation_preview` |
| `CallReview::RemittanceFinder` | Service | funds/capital_calls | `.find` | `AllocationRunLookup` |
| 5 tools | MCP tool | ai/mcp_server | `.call(server_context:, …)` | `DiagnoseAllocationRunTool` |

---

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `diagnose_capital_call` | `CapitalCallPolicy#show?` | `McpRecordLookup.find` | `capital_call_id` | policy scope | X1, X2 |
| `explain_remittance_amount` | `CapitalRemittancePolicy#show?` | `RemittanceFinder` (policy scope) | id or call + name/folio | policy scope | X5 |
| `why_no_remittance` | `CapitalCallPolicy#show?` | `McpRecordLookup.find` | call + name/folio | commitment of the call's fund | X6 |
| `why_no_units` | `CapitalRemittancePolicy#show?` | `RemittanceFinder` | as explain | policy scope | X5 |
| `preview_capital_call` | `CapitalCallPolicy#create?` | `policy_scope(Fund)` | allowlisted attrs | fund in scope | X7, X8 |
| All five | `accessible_by?` → not `curr_role_investor?` | `McpToolRegistry.for` | — | — | X2 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13 Stored paths | N/A — none | — | — |
| 16 Endpoint enforcement | policy inside each tool, not the prompt | tools | X2, X7 |
| 17 Impersonation | existing Support Assistant gate | `SupportAgentPolicy#support_assistant?` | existing |
| 18 Second person on money | read-only; maker–checker reported only | `Diagnosis` | E8 |
| 21 PII | names + folio ids only | tools | review |
| Others 14, 15, 19, 20, 22–24 | N/A — no files, fetches, flags, events, emails, front end or inbound | — | — |

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `exists?`/`none?`; `unit_types.blank?` is an Array-valued column, checked as such |
| Dedup in SQL, batch bulk ops | Applies | `distinct.count` for notice owners (existing check); no bulk ops |
| `account_entries` column hygiene | Applies (E24) | `pick(:amount_cents)` from the latest entry only, via the stored percentage |
| Screen dates via `l(...)` | Applies | dates returned as ISO and formatted by the model's layout as today's tools do |
| Date inputs | N/A | no forms |
| Entity scoping + Pundit | Applies | see Security Detail |
| MCP via ontology | Applies | `capital_call_review.yml`; run `mcp_ontology.feature` |
| Cucumber only, `TEST_ENV_NUMBER` | Applies | pcuc -n 4 on the three features |
| Rubocop clean | Applies | own files only |
| No query in a row loop; Prosopite | Applies | budget rows E16, E44 |
| Screen standards | N/A | no screens |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
