# KYC Extraction Report Fixes — Design

> **Audience:** Engineering.

---

## What this fixes

The XV (cross-verify) stub path in `store_extraction_results` (L853-867) creates an entry for a field that has an XV result but no existing entry. It always set `primary_doc` to the rule's `doc_label` — even when that document was never uploaded.

**Result:** fields filled manually or from CKYC showed "Extracted · Source: Upload Cancelled Cheque" (or similar) even though the cancelled cheque was never uploaded.

## The fix

One change in `KycDocExtractorAgent#store_extraction_results`, in the XV stub path:

**Before:**
```ruby
primary_doc = rules.find { |r| r["target_field"].to_s.strip == target_field }&.dig("doc_label") || "Unknown"
```

**After:**
```ruby
rule_doc = rules.find { |r| r["target_field"].to_s.strip == target_field }&.dig("doc_label").to_s.strip
doc_present = rule_doc.present? &&
              !conditional_field_hidden?(investor_kyc, rule_doc) &&
              investor_kyc.documents.find { |d| d.name.to_s.strip == rule_doc }&.file.present?
primary_doc = doc_present ? rule_doc : "Manual"
```

This applies the same document-uploaded check as:
- The extraction loop (L173, L181-183)
- The placeholder loop (L907-910, added in PR #2037)

When the document is missing, the source is set to `"Manual"` instead of the document name. The XV status (verified/mismatch) is still preserved — only the source label changes.

## What each issue maps to

| # | Issue | Root cause | Fix |
|---|---|---|---|
| 1 | "Extracted" badge when no document uploaded | XV stub sets `primary_doc` from rule without checking upload | Document check; `"Manual"` when missing |
| 2 | Source shows doc name for manually entered fields | Same XV stub path | Same fix — `"Manual"` when doc not uploaded |
| 3 | View Extraction Report link → show page, tab hidden | Tab guard blocked investors | Already fixed in PR #2037 |

## Design decisions

| # | Decision | Why |
|---|---|---|
| D1 | Use "Manual" instead of hiding the entry | The XV result (verified/mismatch) is valuable even for manual values — it still tells the FM if the value matches the cross-verify document |
| D2 | No data migration for old entries | Agreed scope — only new entries follow the rule |

## Files changed

| File | Change |
|---|---|
| `app/packs/ai/support_agents/services/kyc_doc_extractor_agent.rb` | XV stub: document check before crediting; "Manual" fallback |

## Security

No new endpoints, params, queries, or views. The change only affects which string is stored in `primary_doc` within `extraction_results` (a JSON field).

## Post-deploy

None — code-only change.
