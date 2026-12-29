# KYC Extraction Report Fixes — Design

> **Audience:** Engineering.

---

## What this fixes

Six issues with how the KYC Doc Extractor agent attributes value sources, handles invalid documents, and creates phantom entries:

1. **XV stub and placeholder loop credit a document even when the value was never extracted from it.** Both paths create entries for fields that were NOT in the extraction results — meaning the value was already on the form (typed by hand, from CKYC, etc.). But they set `primary_doc` to the rule's document name, making it look like the agent extracted the value from that document.

2. **The Extraction Report column header says "Extracted Value" for all rows**, even when some values were manually entered. The "Source Doc" column shows a document name regardless of whether the value was extracted or entered by hand.

3. **`value_source` constant mismatch in UI.** The Ruby constant `VALUE_READ` is `"document"`, but the ERB template and JS tooltip checked for `"read"`. Every field displayed "Entered manually" even when the agent had extracted it.

4. **Invalid documents still populated form values.** When `validate_documents` is enabled and the LLM determines the document is invalid, extracted values were still written to form fields — defeating the purpose of validation.

5. **XV loop created phantom entries when the XV document was not uploaded.** The XV loop pushed `{ status: "extracted", value: nil }` into `per_field_xvs` even when the XV document had no file. This triggered the XV stub to create noise entries showing "Entered manually" in the Extracted tab for fields that were never extracted or cross-verified.

6. **Nominee prompt returns `"0"` for no-nominees but dropdown expects `""`** (config fix, not code). The extraction prompt says "Return 0 if none", but the dropdown options are `["", "1", "2", "3"]`. The mismatch causes the `compared` loop on Save to overwrite `value_source` to `"form"`, making a legitimately extracted field show "Entered manually".

## Root cause analysis

Three code paths in `store_extraction_results` create entries:

| Path | When it runs | Value was… | Old `primary_doc` | Correct `primary_doc` |
|---|---|---|---|---|
| Extraction loop (L848) | Agent extracted a value from the document | Extracted by agent | Document name | Document name (correct) |
| XV stub (L854-874) | XV result exists but no entry for the field | On the form already | Document name (wrong) | "Pre-filled" |
| Placeholder loop (L904-927) | Field has a value but no entry at all | On the form already | Document name (wrong) | "Pre-filled" |

The XV stub and placeholder loop only run for fields that were NOT extracted — so the value was already on the form (typed by hand, from CKYC lookup, FM pre-fill, etc.). Setting `primary_doc` to the document name was misleading.

**Example:** Upload Tax ID has 3 rules with blank extraction prompts (XV-only). PAN, Full Name, Date of Birth are pre-filled on the form. Upload Tax ID is uploaded for cross-verification only. The report showed "Source Doc: Upload Tax ID" for all three — implying the agent extracted them.

## The fixes

### Fix 1: XV stub — always "Manual"

The XV stub creates entries for fields with XV results but no prior entry. Since these fields were never extracted, `primary_doc` is always `"Manual"`.

**Before:**
```ruby
rule_doc = rules.find { ... }&.dig("doc_label").to_s.strip
doc_present = rule_doc.present? && ...
primary_doc = doc_present ? rule_doc : "Manual"
```

**After:**
```ruby
primary_doc = "Pre-filled"
```

### Fix 2: Placeholder loop — always "Pre-filled"

Same logic. The placeholder loop creates entries for fields with values but no entry. The value was on the form (typed, CKYC, FM pre-fill), never extracted.

**Before:**
```ruby
"primary_doc" => doc_label,
```

**After:**
```ruby
"primary_doc" => "Pre-filled",
```

### Fix 3: Extraction Report — per-row source label

The report now uses `value_source` to show the correct source per row:
- `value_source == "document"` → "Extracted from {document name}"
- `value_source == "form"` → "Pre-filled"

Column header changes across all report sections (Mismatched, Partial Match, Verified, Extracted):
- "Extracted Value" → **"KYC Record Value"**
- "Source Doc" → **"Source"**

### Fix 4: Field tooltip — source from value_source

The popover tooltip (extraction_indicator_controller.js) also uses `value_source` to show the correct source label instead of always showing `primary_doc`.

## Why this is safe

The extraction loop (which runs when a prompt IS configured and the document is valid) still credits the document and sets `value_source = "document"`. When the document is invalid, extraction is skipped entirely. The XV stub and placeholder only run for fields NOT in the extraction results — so they can never override a legitimately extracted entry.

**Scenario check:**
- Extract PAN from Tax ID (prompt exists) + XV from CML → extraction loop creates entry with `primary_doc = "Upload Tax ID"`, XV stub skips (field already in results) → Source: "Extracted from Upload Tax ID" ✓
- No extraction (blank prompt), XV PAN from Tax ID → XV stub creates entry → Source: "Pre-filled" ✓

### Fix 5: Skip extraction from invalid documents

When `validate_documents` is enabled and the LLM says the document is invalid (`document_valid == false`), the agent no longer writes extracted values to the form. Previously, values were written regardless of validity — an "Account Payment Instruction" form uploaded as "Cancelled Cheque" would still have its values extracted and written.

The validation result is still stored (the "Invalid Doc" badge still shows), but no values are populated from the invalid document.

When `validate_documents` is off, this check doesn't trigger — extraction proceeds as before.

### Fix 6: XV loop — no phantom entries when XV document not uploaded

When the XV document (e.g. CML) has no uploaded file, the XV loop previously still pushed `{ status: "extracted", value: nil }` into `per_field_xvs`. This phantom XV result triggered the XV stub to create entries for every field under that XV rule — producing noise rows in the Extracted tab.

**Before:** XV loop pushes a nil-value result even when `xv_doc.file.blank?`

**After:** When `xv_doc.file.blank?`, the loop logs the skip and calls `next` without pushing any XV result. No stub entry is created.

### Bug found during testing: `value_source` constant mismatch

The ERB template checked `value_source == "read"` and the JS tooltip checked `d.value_source === "read"`, but the Ruby constant `VALUE_READ = "document"`. Every field displayed "Entered manually" regardless of actual source. Fixed by changing all UI checks to compare against `"document"`.

### Config note: Nominee prompt

The nominee count extraction prompt needs updating in the agent config UI (not a code change): change "Return 0 if none" to "Return empty string if none" so the LLM output matches dropdown options `["", "1", "2", "3"]`.

## Files changed

| File | Change |
|---|---|
| `app/packs/ai/support_agents/services/kyc_doc_extractor_agent.rb` | XV stub: always "Manual"; placeholder loop: always "Manual"; skip extraction from invalid docs; XV loop: no phantom entries when XV doc not uploaded |
| `app/packs/core/investor_kycs/views/investor_kycs/_details.html.erb` | Report columns renamed; per-row source label from `value_source`; fixed `value_source` check from `"read"` to `"document"` |
| `app/javascript/controllers/extraction_indicator_controller.js` | Tooltip source label from `value_source`; fixed check from `"read"` to `"document"`; "Entered manually" → "Pre-filled" |
| `app/packs/core/investor_kycs/views/investor_kycs/_extraction_indicator.html.erb` | Inline badge shows "Pre-filled" (grey) for `value_source == "form"`, "Extracted" (blue) for `value_source == "document"` |

## Commits

| SHA | Description |
|---|---|
| `d5639ef2e3` | XV stub credits "Manual" when the rule's document is not uploaded |
| `cb4186eeca` | Per-row source labels and always-Manual for non-extracted fields |
| `ad2099f273` | Fix value_source check: constant is "document" not "read" |
| `3aec050c63` | Skip writing values from invalid documents |
| `9084a0ec60` | Do not create XV result when XV document is not uploaded |

## Bugs found during testing

1. **value_source === "read" everywhere** — the UI was written against the wrong constant value. Every tooltip and report row showed "Entered manually" regardless. Root cause: `VALUE_READ = "document"` in Ruby, but `"read"` in the UI checks.
2. **Nominee shows "Entered manually" despite extraction from CML** — the LLM returns `"0"` for no nominees, which doesn't match the dropdown option `""`. The `compared` loop overwrites `value_source` to `"form"`. Fix: config change, not code.
3. **Phantom "Entered manually" rows in Extracted tab** — fields that were only on the form (never extracted, never cross-verified) appeared in the report because the XV loop created nil XV results even when the document wasn't uploaded.

## QA test scenarios

Eight manual test scenarios covering all fixes have been prepared as a separate QA document. See `qa-checklist.md` in this change directory.

## Security

No new endpoints, params, queries, or views. Changes affect stored strings in `extraction_results` JSON and display-only UI labels.

## Post-deploy

1. **Code changes** take effect immediately on new extractions. Old entries retain their original `primary_doc` values.
2. **Nominee prompt** — update extraction prompt in agent config UI for nominee count field: "Return empty string if none" (manual step by FM admin).
