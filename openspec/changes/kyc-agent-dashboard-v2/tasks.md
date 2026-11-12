# KYC Agent Dashboard v2 — Tasks

## Change 1: Document validity for all setup documents

- [x] Remove `PAN_TAX_ID_PATTERNS` constant and `pan_or_tax_id_document?` method
- [x] Add `DEFAULT_VALIDITY_PROMPT` constant
- [x] Rewrite `check_document_validity` to use `validity_rules_from_setup`
- [x] Add `validity_rules_from_setup` — reads `doc_verification_rules`, returns entries where `validate: true`
- [x] Add `validate_single_document` — uses custom `validation_prompt` if set, else generic prompt
- [x] Add info-level loggers with `[DocValidity]` prefix
- [x] Update `_kyc_onboarding_config.html.erb` — 4-column layout (Check, Document, Field to Verify, Prompts)
- [x] Stacked textareas in Prompts cell (Extraction prompt + Validation prompt)
- [x] Checkbox defaults to checked for standard docs and new rows
- [x] Backward compat: existing rules without `validate` key default to checked
- [x] Update `kyc_onboarding_config_controller.js` — serialize `validate` (boolean) and `validation_prompt` (string)
- [x] Default blank extraction prompt to `target_field.humanize` in `parse_new_format_mappings`
- [x] Add info-level loggers with `[FieldConsistency]` prefix in `SupportAgentHelper`

## Change 2: Move Top Failure Reasons below the table

- [x] Extract Top Failure Reasons into `_kyc_dashboard_top_failures.html.erb` partial
- [x] Remove top failures section from `_kyc_dashboard_type_columns.html.erb`
- [x] Render `_kyc_dashboard_top_failures` after table turbo-frame in `_kyc_dashboard_tab.html.erb`

## Change 3: Redesign Agent Metrics stat cards + interactive donut

- [x] Replace 6 stat cards with 2 (Complete, Pending agent run) in `_kyc_dashboard_type_columns.html.erb`
- [x] Half-donut with 2 segments: All checks passed (green) / Needs attention (red)
- [x] Add `needs_attention` computed column in `kyc_type_stats` (`agent_reports_query.rb`)
- [x] Add `needs_attention` case in `apply_kyc_status_filter` (failed + partial + expired)
- [x] Donut click-to-filter via Highcharts global handler (`kycDonutType`/`kycSegmentMap` in `plotOptions.series`)
- [x] Extend `charts_handler.js` — dispatch `kyc:donut-filter` custom event on point click
- [x] Create `kyc_donut_click_controller.js` — listens for `kyc:donut-filter`, reloads table Turbo Frame
- [x] Simplify Status dropdown to 4 options: Complete, Pending agent run, All checks passed, Needs attention

## Bug fix

- [x] Nil guard in `compare_extracted_with_model` — `extracted_val.gsub` crashed on nil

## Cucumber tests

- [x] Rewrite Phase 3 scenarios: PAN-only filter → setup-table-driven validate checkbox
- [x] Add scenarios: validate=true, validate=false, not-in-rules, multiple docs, custom prompt, legacy compat
- [x] Document `needs_attention` filter as MySQL-only (JSON_UNQUOTE/CURDATE) with expected behavior
- [x] Add step definitions for status filter, expired KYC, named KYC with no report

## Openspec

- [x] Update `design.md` with implementation details, all files changed, resolved questions
- [x] Create `tasks.md`
