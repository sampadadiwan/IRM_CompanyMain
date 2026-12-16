# KYC Extraction Report Fixes — Design

> **Audience:** Engineering.

---

## What this fixes

Two related problems in how the Extraction Report and field tooltips attribute value sources:

1. **XV stub and placeholder loop credit a document even when the value was never extracted from it.** Both paths create entries for fields that were NOT in the extraction results — meaning the value was already on the form (typed by hand, from CKYC, etc.). But they set `primary_doc` to the rule's document name, making it look like the agent extracted the value from that document.

2. **The Extraction Report column header says "Extracted Value" for all rows**, even when some values were manually entered. The "Source Doc" column shows a document name regardless of whether the value was extracted or entered by hand.

## Root cause analysis

Three code paths in `store_extraction_results` create entries:

| Path | When it runs | Value was… | Old `primary_doc` | Correct `primary_doc` |
|---|---|---|---|---|
| Extraction loop (L848) | Agent extracted a value from the document | Extracted by agent | Document name | Document name (correct) |
| XV stub (L854-874) | XV result exists but no entry for the field | On the form already | Document name (wrong) | "Manual" |
| Placeholder loop (L904-927) | Field has a value but no entry at all | On the form already | Document name (wrong) | "Manual" |

The XV stub and placeholder loop only run for fields that were NOT extracted — so the value was always on the form. Setting `primary_doc` to the document name was misleading.

**Example:** Upload Tax ID has 3 rules with blank extraction prompts (XV-only). PAN, Full Name, Date of Birth are typed by hand. Upload Tax ID is uploaded for cross-verification only. The report showed "Source Doc: Upload Tax ID" for all three — implying the agent extracted them.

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
primary_doc = "Manual"
```

### Fix 2: Placeholder loop — always "Manual"

Same logic. The placeholder loop creates entries for fields with values but no entry. The value was on the form, never extracted.

**Before:**
```ruby
"primary_doc" => doc_label,
```

**After:**
```ruby
"primary_doc" => "Manual",
```

### Fix 3: Extraction Report — per-row source label

The report now uses `value_source` to show the correct source per row:
- `value_source == "read"` → "Extracted from {document name}"
- `value_source == "form"` → "Entered manually"

Column header changes across all report sections (Mismatched, Partial Match, Verified, Extracted):
- "Extracted Value" → **"Value"**
- "Source Doc" → **"Source"**

### Fix 4: Field tooltip — source from value_source

The popover tooltip (extraction_indicator_controller.js) also uses `value_source` to show the correct source label instead of always showing `primary_doc`.

## Why this is safe

The extraction loop (which runs when a prompt IS configured) is unchanged. It still credits the document and sets `value_source = "read"`. The XV stub and placeholder only run for fields NOT in the extraction results — so they can never override a legitimately extracted entry.

**Scenario check:**
- Extract PAN from Tax ID (prompt exists) + XV from CML → extraction loop creates entry with `primary_doc = "Upload Tax ID"`, XV stub skips (field already in results) → Source: "Extracted from Upload Tax ID" ✓
- No extraction (blank prompt), XV PAN from Tax ID → XV stub creates entry → Source: "Entered manually" ✓

## Files changed

| File | Change |
|---|---|
| `app/packs/ai/support_agents/services/kyc_doc_extractor_agent.rb` | XV stub: always "Manual"; placeholder loop: always "Manual" |
| `app/packs/core/investor_kycs/views/investor_kycs/_details.html.erb` | Report columns renamed; per-row source label from `value_source` |
| `app/javascript/controllers/extraction_indicator_controller.js` | Tooltip source label from `value_source` |

## Security

No new endpoints, params, queries, or views. Changes affect stored strings in `extraction_results` JSON and display-only UI labels.

## Post-deploy

None — code-only change. Old entries will retain their original `primary_doc` values; only new extractions follow the updated logic.
