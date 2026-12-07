# Tasks

## 1. Config UI Enhancement

- [ ] 1.1 Add Cross-Verify (X-V) checkbox column to each rule row in `_kyc_doc_extractor_config.html.erb`. When checked, show a sub-row with Cross-Verify Document (dropdown of standard + File-type FormCustomFields) and Cross-Verify Prompt (text input). Also convert Document Label column from text input to a dropdown of the same options. Copy sub-row pattern from `_kyc_onboarding_config.html.erb` freshness sub-rows. Verify: open agent config page, toggle X-V on a rule → sub-row appears/hides. (LLD: Partial contracts, Config JSON schema)
- [ ] 1.2 Add Freshness (Fresh?) checkbox column to each rule row. When checked, show inline Max Age Months numeric input. Verify: toggle freshness → input appears/hides. (LLD: Partial contracts, Config JSON schema)
- [ ] 1.3 Add **Validate Documents** checkbox at the top level (next to Overwrite Mode dropdown). Single toggle — when enabled, every document is validated against its label before extraction in the same LLM call. Serialised as `validate_documents: true/false` in `json_fields`. Verify: toggle on, save, reload → value persists.
- [ ] 1.4 Extend `kyc_doc_extractor_config_controller.js` `syncConfig()` to serialise new keys: `validate_documents`, `cross_verify_doc`, `cross_verify_prompt`, `check_freshness`, `max_age_months`. Add `toggleCrossVerify` and `toggleFreshness` actions. Add JSDoc comment on controller. Verify: configure a rule with X-V + freshness, save, reload → values persist. (LLD: Stimulus controller contracts)
- [ ] 1.5 Add validation in Stimulus: `cross_verify_prompt` required when `cross_verify_doc` present; `max_age_months` must be ≥ 1 when `check_freshness` is true. Verify: try saving invalid config → validation prevents save.
- [ ] 1.6 UI review — screenshot the config page with Validate Documents checkbox, X-V and freshness columns visible. Compare against `_kyc_onboarding_config.html.erb` freshness sub-rows for consistency. Fix any layout differences.
- [ ] 1.7 N+1 check — run `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/support_agents/kyc_doc_extractor_config.feature` and check `log/prosopite.log`. Fix any N+1 from this change's code.
- [ ] 1.8 Write `features/support_agents/kyc_doc_extractor_config.feature` covering H7 (config with XV and freshness), H8 (validate_documents toggle), E8 (extraction-only rules), X3 (invalid max_age_months). Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/support_agents/kyc_doc_extractor_config.feature` until green before starting Phase 2.

## 2. Document Validation (combined with extraction)

- [ ] 2.1 Modify `extract_json_from_document` in `KycDocExtractorAgent` to accept a `validate` boolean parameter. When true, prepend validation instructions to the extraction prompt: "First verify this document matches the label '<doc_label>'. Return `document_valid` (boolean) and `validation_note` (string) alongside the extracted fields." Uses the same approach as `KycOnboardingAgent#DEFAULT_VALIDITY_PROMPT`. Add YARD comment. Verify: call with validate=true → response JSON includes `document_valid` and `validation_note`.
- [ ] 2.2 Read `validate_documents` from agent config in `extract_and_populate`. Pass it to `extract_json_from_document` for each document group. Validation runs once per unique `doc_label` (grouping already deduplicates). Verify: enable validate_documents in config, run agent → each doc group's LLM call includes validation prompt.
- [ ] 2.3 Parse `document_valid` and `validation_note` from the LLM response. Store per-document validation results in a hash keyed by `doc_label`. When `document_valid == false`, skip extraction for that document's rules (do not populate fields from an invalid document). Verify: upload wrong document → fields not populated, validation_note explains mismatch.
- [ ] 2.4 Handle graceful degradation: if LLM response omits `document_valid`, treat as `true` (assume valid) and log a warning. Verify: stub LLM to omit validation keys → extraction proceeds normally.
- [ ] 2.5 Write `features/support_agents/kyc_doc_extractor_validation.feature` covering H8 (valid document passes), H9 (invalid document blocks extraction), E9 (validate_documents disabled — no validation keys in prompt). Run until green before starting Phase 3.

## 3. Cross-Verification Step

- [ ] 3.1 Add `cross_verify_fields(investor_kyc, rules, extracted_data)` method to `KycDocExtractorAgent`. Groups rules by `cross_verify_doc`, calls `extract_json_from_document` per unique XV doc, normalises and compares values. Returns per-field status hash. Add YARD comment. Verify: in rails console, run agent with XV rule on a KYC with matching docs → returns `{ "PAN" => { status: "verified", ... } }`. (LLD: Method contracts — cross_verify_fields)
- [ ] 3.2 Add `normalize_for_comparison(value)` private method: `value.to_s.strip.downcase.gsub(/\s+/, '')`. Verify: `normalize_for_comparison("ABCDE 1234F") == normalize_for_comparison("abcde1234f")` returns true.
- [ ] 3.3 Modify `extract_and_populate` to call `cross_verify_fields` after extraction. Pass extracted_data hash and rules with `cross_verify_doc`. Verify: run extraction on a KYC with XV rules → cross_verify_fields called, results available.
- [ ] 3.4 Handle graceful degradation: rescue `StandardError` in `cross_verify_fields` per-document group. On failure, set affected fields to status "extracted" and log the error. Verify: stub LLM to raise → no crash, fields still extracted.
- [ ] 3.5 UI review — no new screens in this phase.
- [ ] 3.6 N+1 check — run cross-verify scenarios with `PROSOPITE=1` and check `log/prosopite.log`.
- [ ] 3.7 Write `features/support_agents/kyc_doc_extractor_cross_verify.feature` covering H1 (XV match), H2 (XV mismatch), E1 (XV doc not uploaded), E4 (re-extraction replaces results), E6 (LLM returns empty), X1 (LLM failure). Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/support_agents/kyc_doc_extractor_cross_verify.feature` until green before starting Phase 4.

## 4. Freshness Check Step

- [ ] 4.1 Add `check_freshness(investor_kyc, rules)` method to `KycDocExtractorAgent`. Deduplicates by `doc_label`, asks LLM for document date, computes age, compares against `max_age_months`. Returns per-doc freshness hash. Add YARD comment. Verify: run on a KYC with a 14-month-old document and max_age=6 → returns "stale". (LLD: Method contracts — check_freshness)
- [ ] 4.2 Implement upload date fallback: if LLM returns "UNKNOWN" or non-date, use `document.created_at.to_date` and set `freshness_note`. Verify: stub LLM to return "UNKNOWN" → falls back to upload date.
- [ ] 4.3 Handle multiple rules sharing same doc: deduplicate by `doc_label`, use strictest (minimum) `max_age_months`. Verify: two rules with same doc, max_age 6 and 12 → uses 6.
- [ ] 4.4 Modify `extract_and_populate` to call `check_freshness` after cross-verify step. Verify: run extraction on a KYC with freshness rules → freshness results available.
- [ ] 4.5 UI review — no new screens in this phase.
- [ ] 4.6 N+1 check — run freshness scenarios with `PROSOPITE=1` and check `log/prosopite.log`.
- [ ] 4.7 Write `features/support_agents/kyc_doc_extractor_freshness.feature` covering H3 (stale doc), H4 (fresh doc), E2 (freshness doc not uploaded), X2 (LLM cannot determine date). Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/support_agents/kyc_doc_extractor_freshness.feature` until green before starting Phase 5.

## 5. Results Storage

- [ ] 5.1 Add `store_extraction_results(investor_kyc, extraction_data, xv_results, freshness_results, validation_results)` method to `KycDocExtractorAgent`. Merges all four data sources into per-field result hashes. Writes to `json_fields["extraction_results"]`. Each result includes `document_valid` and `validation_note` when validation was enabled. Add YARD comment. Verify: run full pipeline → `investor_kyc.reload.json_fields["extraction_results"]` contains expected array with validation keys. (LLD: Method contracts — store_extraction_results, Extraction results schema)
- [ ] 5.2 Add `extraction_results` accessor to `InvestorKyc` model. Read: `json_fields&.dig("extraction_results") || []`. Write: merges into json_fields without overwriting other keys. Verify: `investor_kyc.extraction_results = [{...}]; investor_kyc.save; investor_kyc.reload.extraction_results` returns the saved array. (LLD: Method contracts — InvestorKyc#extraction_results)
- [ ] 5.3 Wire `store_extraction_results` into `extract_and_populate` — called after validation, cross_verify and freshness, before final save. Verify: full pipeline stores results.
- [ ] 5.4 Ensure re-extraction replaces the entire `extraction_results` key. Verify: run extraction twice → only second run's results exist.
- [ ] 5.5 N+1 check — no new pages; verify storage adds zero extra queries beyond the existing save.
- [ ] 5.6 Existing validation, cross-verify and freshness feature files still green after wiring storage. Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/support_agents/kyc_doc_extractor_validation.feature features/support_agents/kyc_doc_extractor_cross_verify.feature features/support_agents/kyc_doc_extractor_freshness.feature` to confirm.

## 6. Field Indicators on KYC Form

- [ ] 6.1 Create `_extraction_indicator.html.erb` partial in `app/packs/core/investor_kycs/views/investor_kycs/`. Accepts `field_name` and `extraction_results`. Renders coloured badge based on priority: `invalid_doc` (bg-danger, highest) > `mismatch` (bg-danger) > `stale` (bg-warning) > `verified` (bg-success) > `extracted` (bg-info). Include ERB header comment. Verify: render partial with test data → correct badge appears for each status. (LLD: Partial contracts)
- [ ] 6.2 Create `_extraction_summary_banner.html.erb` partial. Accepts `extraction_results` array. Renders counts: total extracted, invalid docs, mismatches, stale, verified. Renders nothing when results blank. Include ERB header comment. Verify: render with test data → correct counts including invalid_doc count.
- [ ] 6.3 Create `extraction_indicator_controller.js` Stimulus controller. Toggles tooltip visibility on badge click. Tooltip shows `validation_note` for invalid docs, `details` for other statuses. Content built via `textContent` (not `innerHTML`). Include JSDoc comment. Verify: click badge → tooltip appears/disappears with correct content.
- [ ] 6.4 Integrate indicators into `_form.html.erb`: render `_extraction_summary_banner` after the doc-first banner area; render `_extraction_indicator` after each standard form field (`form.text_field` for PAN, full_name, address, bank_account_number, ifsc_code, etc.). Load `@extraction_results` from `investor_kyc.extraction_results` in the controller. Verify: open KYC form after extraction → badges visible next to extracted fields.
- [ ] 6.5 Integrate indicators with custom form fields: pass `extraction_results` to the `custom_form_fields` helper (or render indicator partial after each custom field output). Verify: custom field with extraction rule shows badge.
- [ ] 6.6 Handle "manually edited" state: when RM changes a field that has an indicator, the tooltip should note "Value was manually edited after extraction". Implement via comparing current field value with `primary_value` in the result. Verify: edit a field → tooltip shows the note.
- [ ] 6.7 UI review — screenshot the KYC form with indicators (invalid_doc, verified, warning, mismatch) and summary banner. Check: badges align with field inputs, tooltip is readable, banner colours match Bootstrap conventions. Fix layout issues.
- [ ] 6.8 N+1 check — run `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/support_agents/kyc_doc_extractor_indicators.feature` and check `log/prosopite.log`. Verify zero additional DB queries from indicator rendering.
- [ ] 6.9 Write `features/support_agents/kyc_doc_extractor_indicators.feature` covering H5 (indicator rendering), H6 (summary banner), H8/H9 (invalid doc indicator), E5 (no extraction results), E7 (manual edit after extraction). Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/support_agents/kyc_doc_extractor_indicators.feature` until green before starting Phase 7.

## 7. Security, Documentation & Final Verification

- [ ] 7.1 Update `DevPiiScrubber` to scrub PAN and bank_account_number values from `json_fields["extraction_results"]` entries. Verify: run scrubber on test data → PII values replaced. (LLD: Security detail — PII item 21)
- [ ] 7.2 Add YARD comments to all new methods (`cross_verify_fields`, `check_freshness`, `store_extraction_results`, `extraction_results` accessor, validation logic in `extract_json_from_document`). Verify: `@param`, `@return` present on each.
- [ ] 7.3 Run `bundle exec rubocop` on changed files. Fix any offenses.
- [ ] 7.4 Run all five feature files together: `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/support_agents/kyc_doc_extractor_config.feature features/support_agents/kyc_doc_extractor_validation.feature features/support_agents/kyc_doc_extractor_cross_verify.feature features/support_agents/kyc_doc_extractor_freshness.feature features/support_agents/kyc_doc_extractor_indicators.feature` — all green.
- [ ] 7.5 Run existing KYC-related cucumber features to verify no regression: `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/investor_kycs/` — all green.
- [ ] 7.6 Write `post_deploy_steps/kyc-doc-extractor-enhancements.md` following format in `post_deploy_steps/README.md`. Content: "No post-deploy steps required — feature is per-entity config."
- [ ] 7.7 Run QA checklist (`qa-checklist.md`) on staging after deploy. Record sign-off.
