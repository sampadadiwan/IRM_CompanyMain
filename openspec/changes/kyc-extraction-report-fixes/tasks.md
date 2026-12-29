# Tasks

## 1. XV stub — always "Manual"

- [x] 1.1 In `KycDocExtractorAgent#store_extraction_results` XV stub path, remove document-uploaded check and always set `primary_doc = "Manual"` — the value was never extracted from a document
- [x] 1.2 Verify on local: XV-only rule (blank extraction prompt), document uploaded → tooltip Source = "Entered manually", XV status preserved

## 2. Placeholder loop — always "Manual"

- [x] 2.1 In the placeholder loop, change `primary_doc` from `doc_label` to `"Manual"` — same reasoning as XV stub
- [x] 2.2 Verify on local: field with value, no prior entry, document uploaded → tooltip Source = "Entered manually"

## 3. Extraction Report — per-row source label

- [x] 3.1 Rename column headers: "Extracted Value" → "Value", "Source Doc" → "Source" in Mismatched, Partial Match, Verified, and Extracted sections
- [x] 3.2 Add per-row `source_label`: "Extracted from {doc}" when `value_source == "document"`, "Entered manually" when `value_source == "form"`
- [x] 3.3 Verify on local: report shows correct source per row for mixed extracted/manual fields

## 4. Field tooltip — source from value_source

- [x] 4.1 In `extraction_indicator_controller.js`, change Source row to use `value_source` for label
- [x] 4.2 Verify on local: tooltip shows "Extracted from {doc}" for extracted fields, "Entered manually" for manual fields

## 5. Skip extraction from invalid documents

- [x] 5.1 After parsing validation result, check `doc_valid == false` and skip writing extracted values
- [x] 5.2 Verify on local: upload wrong document (e.g. payment instruction as cancelled cheque) → fields stay blank, "Invalid Doc" badge shows

## 6. Fix `value_source` constant mismatch

- [x] 6.1 In `_details.html.erb`, change all `value_source == "read"` checks to `value_source == "document"` — the Ruby constant `VALUE_READ = "document"`, not `"read"`
- [x] 6.2 In `extraction_indicator_controller.js`, change `d.value_source === "read"` to `d.value_source === "document"`
- [x] 6.3 Verify on local: extracted fields now correctly show "Extracted from {doc}" instead of "Entered manually"

## 7. XV loop — no phantom entries when XV document not uploaded

- [x] 7.1 Remove `per_field_xvs[tf] << { status: "extracted", value: nil, ... }` push when `xv_doc.file.blank?` — only log the skip and call `next`
- [x] 7.2 Verify on local: XV document not uploaded → no phantom "Entered manually" rows in Extracted tab

## 8. Inline badge — "Manual" for cross-verify-only fields

- [x] 8.1 In `_extraction_indicator.html.erb`, check `value_source` in badge_label: show "Pre-filled" when `value_source == "form"`, "Extracted" when `value_source == "document"`
- [x] 8.2 Update badge_class: use `bg-secondary` for "Pre-filled", keep `bg-info` for "Extracted"
- [x] 8.3 Change all "Entered manually" labels to "Pre-filled" in `_details.html.erb` (4 places) and `extraction_indicator_controller.js` (1 place) — value could be from CKYC, FM pre-fill, etc., not necessarily manual entry
- [x] 8.4 Verify on local: XV-only rule (blank extraction prompt) → badge shows "Pre-filled" (grey); extracted field → badge shows "Extracted" (blue)

## 9. Invalid doc skip — extraction report bookkeeping

- [x] 9.1 When skipping extraction for an invalid doc, register each field in `ctx[:extracted_data]` so `store_extraction_results` creates entries that the validation merge marks as "invalid_doc"
- [x] 9.2 In `apply_validation`, check `current_value.present?` alongside `entry["primary_value"].present?` — when the user types a value after an invalid doc skip (stored blank), the current form value must be picked up on re-extract
- [x] 9.3 Verify: R4/R5 (invalid doc → status "invalid_doc"), R7 (replace doc → re-extract works), R8 (user types value → preserved on re-extract)

## 10. Update advisor doc extraction test for invalid doc skip

- [x] 10.1 Add step "the KYC form is filled with what was read off the valid documents" — checks only PAN and Address Proof fields, not CML (which is invalid)
- [x] 10.2 Add step "the advisor completes the rest of the KYC form including bank details" — fills bank_name, bank_account_number, ifsc_code that were not auto-extracted from invalid CML
- [x] 10.3 Update error scenario (line 109-110) to use the new steps

## 11. Nominee prompt config (manual step)

- [ ] 11.1 Update extraction prompt in agent config UI for nominee count field: change "Return 0 if none" to "Return empty string if none" — dropdown options are `["", "1", "2", "3"]`, not `["0", "1", "2", "3"]`

## 12. Whole-change checks

- [ ] 12.1 `bundle exec rubocop app/packs/ai/support_agents/services/kyc_doc_extractor_agent.rb` clean
- [ ] 12.2 (user runs) `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/kyc_doc_extractor_agent.feature features/kyc/kyc_doc_extractor_indicators.feature` green
