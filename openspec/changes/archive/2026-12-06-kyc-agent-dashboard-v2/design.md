# KYC Agent Dashboard v2 — Design

> **Audience:** Product + Engineering
> **Parent PRs:** #1921 (agent improvements), #1923 (dashboard)
> **Branch:** `feature/kyc-agent-dashboard-v2`

---

## Changes

### 1. Document validity for all setup documents

**Current:** `check_document_validity` (LLM "does file match label?" check) runs only for PAN/Tax ID documents via `pan_or_tax_id_document?` filter. Other documents are skipped. The agent originally validated all documents (Mohit's v1), but was narrowed to PAN/Tax ID when the setup table was added.

**New:** Bring document validity back for **all documents**, controlled through the existing doc verification setup table. Each document row gets two new columns:

1. **Validate checkbox** (default: checked for standard docs) — opt-in/opt-out per document. Unchecking saves LLM tokens for documents the admin doesn't care about.
2. **Validation prompt** (optional text) — one-liner describing what to verify (e.g., "Identify whether this is a beneficial owner document"). Falls back to the generic "does this match its label?" prompt if blank.

Both standard and custom document rows get these columns in the same table — no separate section.

**Implementation approach:**
- Add `validate` (boolean, default true) and `validation_prompt` (string, optional) fields to each row in `doc_verification_rules`
- `check_document_validity` iterates `doc_verification_rules` rows where `validate: true`, finds the matching uploaded document, and sends it to the LLM
- If `validation_prompt` is present, use it; otherwise fall back to the existing generic prompt
- Remove `pan_or_tax_id_document?` filter and `PAN_TAX_ID_PATTERNS` constant (dead code)
- **Extraction prompt default:** when the extraction prompt is blank but a target field is set, default the extraction instruction to the target field name (e.g., target_field "PAN" → extraction prompt "PAN"). The field name alone is usually enough for the LLM to know what to extract.
- `check_field_to_document_consistency` (Step 5) — `parse_new_format_mappings` in `SupportAgentHelper` updated to apply this default

**Setup table UI (4-column layout):**

| Check | Document | Field to Verify | Prompts |
|-------|----------|-----------------|---------|
| ✓ | Upload PAN | PAN | _Extraction:_ PAN / Tax ID number · _Validation:_ _(blank — generic)_ |
| ✓ | Upload Bank Details | bank_name | _Extraction:_ bank name · _Validation:_ Identify this is a bank statement |
| ☐ | Upload Photo | _(empty)_ | _(both blank — skipped)_ |

The "Prompts" cell stacks two labeled textareas vertically: "Extraction prompt" and "Validation prompt".

**Files changed:**
- `kyc_onboarding_agent.rb` — rewrite `check_document_validity` to read from setup table via `validity_rules_from_setup`, remove `pan_or_tax_id_document?` and `PAN_TAX_ID_PATTERNS`, add `validate_single_document` with per-doc custom prompt support
- `support_agent_helper.rb` — `parse_new_format_mappings` defaults blank extraction prompt to `target_field.humanize`
- `_kyc_onboarding_config.html.erb` — 4-column layout with checkbox + stacked prompts cell
- `kyc_onboarding_config_controller.js` — serialize `validate` (boolean) and `validation_prompt` (string) per row

---

### 2. Move Top Failure Reasons below the table

**Current:** Top Failure Reasons section sits below the two-column stat cards (inside `_kyc_dashboard_type_columns.html.erb`).

**New:** Move it to below the KYC table.

**Files changed:**
- `_kyc_dashboard_type_columns.html.erb` — remove top failure reasons section
- `_kyc_dashboard_tab.html.erb` — render `_kyc_dashboard_top_failures` partial after the table turbo-frame
- `_kyc_dashboard_top_failures.html.erb` — new partial extracted from the type columns template

---

### 3. Redesign Agent Metrics stat cards

**Current (6 cards per type):**
```
[Total KYCs] [Pending] [Successful] [Failed] [Partially Failed] [Expired]
                    [  half donut  ]
```

**New labels:**
- **A. Complete** = Total KYCs with submission_status: completed (same count as before)
- **B. Pending agent run** = KYCs with no agent report yet
- **C. All checks passed** = Successful (agent ran, all checks passed)
- **D. Needs attention** = Failed + Partially Failed + Expired (combined into one number)

**Layout decision (confirmed by product):**

Try Option 1 first (interactive donut). If donut click-to-filter is not technically feasible, fall back to Option 2.

**Option 1 — Interactive donut (preferred):**
```
[Complete: 6]  [Pending agent run: 0]
        [ half donut ]
     C (green) | D (red)
```
- 2 stat cards only (A, B)
- Donut shows C vs D as segments — "All checks passed" (green) and "Needs attention" (red)
- Clicking a donut segment filters the table below
- Donut click uses the global Highcharts point-click handler (same pattern as `gridFilterType` in `charts_handler.js`) — plain JSON-safe options on `plotOptions.series`, dispatches `kyc:donut-filter` custom event, Stimulus controller listens and reloads the table Turbo Frame

**Implemented: Option 1 (interactive donut).**

**Files changed:**
- `_kyc_dashboard_type_columns.html.erb` — 2 stat cards + half-donut with `kycDonutType`/`kycSegmentMap` in `plotOptions.series`
- `agent_reports_query.rb` — add `needs_attention` computed column in `kyc_type_stats`, add `needs_attention` case in `apply_kyc_status_filter` (includes failed + partial + expired)
- `charts_handler.js` — extend global Highcharts point-click handler to detect `kycDonutType` and dispatch `kyc:donut-filter` event
- `kyc_donut_click_controller.js` — new Stimulus controller, listens for `kyc:donut-filter` event and reloads the table Turbo Frame
- `_kyc_dashboard_table.html.erb` — simplify Status dropdown to 4 options matching stat cards/donut
- `support_agent_helper.rb` — nil guard in `compare_extracted_with_model` when LLM returns nil extracted value

**Status dropdown (simplified to match stat cards + donut):**

| Label | Value | What it filters |
|-------|-------|----------------|
| All | _(empty)_ | No filter — all completed KYCs |
| Complete | `validated` | All completed KYCs (same as All — the table already scopes to completed) |
| Pending agent run | `pending` | KYCs with no agent report |
| All checks passed | `successful` | Agent ran, final_status = ready |
| Needs attention | `needs_attention` | Failed + Partially Failed + Expired combined |

---

### Bug fix: nil guard in field comparison

`compare_extracted_with_model` in `SupportAgentHelper` crashed with `NoMethodError: undefined method 'gsub' for nil` when the LLM returned a nil extracted value. Added a nil guard that treats nil as a mismatch (returns false).

---

## Resolved Questions

1. **Option 1 vs Option 2** — Try Option 1 (interactive donut) first, fall back to Option 2 if not feasible
2. **Validation prompt** — One text field per document row, plus a validate checkbox for opt-in/opt-out
3. **"Needs attention" filter** — Shows all three (failed + partially failed + expired) together as one combined filter
4. **Validity scope** — Both standard AND custom documents, controlled from the same setup table
5. **Default checkbox state** — Checked by default for standard documents; admin can uncheck to skip
6. **Status dropdown labels** — Simplified from 6 granular statuses to 4 labels matching the stat cards and donut segments
