# KYC Doc Extractor Enhancements — Low-Level Design

> **Audience:** Reviewing developer.
> **Companion documents:** [Design](design.md) · [Proposal](proposal.md) · [Spec](specs/)

> This is ADDITIVE to design.md. It does not restate it — it goes one level deeper on
> implementation decisions the reviewer must check before coding starts.

---

## Contents

- [File inventory](#file-inventory)
- [Method contracts](#method-contracts)
- [Config JSON schema](#config-json-schema)
- [Extraction results schema](#extraction-results-schema)
- [LLM prompts](#llm-prompts)
- [Partial contracts](#partial-contracts)
- [Stimulus controller contracts](#stimulus-controller-contracts)
- [Security detail](#security-detail)
- [Project rules checklist](#project-rules-checklist)
- [Sign-off](#sign-off)

---

## File inventory

| File | Action | Design card | What changes |
|---|---|---|---|
| `app/packs/ai/support_agents/services/kyc_doc_extractor_agent.rb` | Modify | ②③④⑤ | Add `cross_verify_fields`, `check_freshness`, `store_extraction_results` methods; modify `extract_and_populate` to call them |
| `app/packs/ai/support_agents/views/support_agents/_kyc_doc_extractor_config.html.erb` | Modify | ① | Add X-V and Freshness columns with sub-rows |
| `app/javascript/controllers/kyc_doc_extractor_config_controller.js` | Modify | ① | Add `toggleCrossVerify`, `toggleFreshness` actions; extend `syncConfig` to derive `doc_label` from `[data-doc-page]` attribute instead of per-row dropdown; add pagination actions |
| `app/packs/core/investor_kycs/views/investor_kycs/_extraction_indicator.html.erb` | New | ⑥ | Badge + tooltip partial |
| `app/packs/core/investor_kycs/views/investor_kycs/_extraction_summary_banner.html.erb` | New | ⑥ | Summary banner partial |
| `app/packs/core/investor_kycs/views/investor_kycs/_form.html.erb` | Modify | ⑥ | Render indicator partials after form fields; render summary banner |
| `app/javascript/controllers/extraction_indicator_controller.js` | New | ⑥ | Tooltip show/hide controller |
| `app/packs/core/investor_kycs/models/investor_kyc.rb` | Modify | ⑤ | Add `extraction_results` accessor |

**Reviewer checks:**
- [ ] All new files have `# frozen_string_literal: true` and YARD class-level comment
- [ ] New partial has ERB header comment explaining its purpose
- [ ] New Stimulus controller has JSDoc comment
- [ ] No files outside `app/packs/ai/` and `app/packs/core/investor_kycs/` are touched

---

## Method contracts

### `KycDocExtractorAgent#cross_verify_fields(investor_kyc, rules, extracted_data)`

| Aspect | Detail |
|---|---|
| Input | `investor_kyc`: InvestorKyc record; `rules`: Array of rule hashes with `cross_verify_doc`; `extracted_data`: Hash `{ target_field => primary_value }` |
| Output | Hash `{ target_field => { status:, cross_verify_value:, cross_verify_doc: } }` |
| Groups by | `cross_verify_doc` — one LLM call per unique cross-verify document |
| Comparison | `normalize(a) == normalize(b)` where `normalize(v) = v.to_s.strip.downcase.gsub(/\s+/, '')` |
| LLM failure | Rescue `StandardError`, log, return status "extracted" for affected fields |
| Doc not found | Skip that group, return status "extracted" |

### `KycDocExtractorAgent#check_freshness(investor_kyc, rules)`

| Aspect | Detail |
|---|---|
| Input | `investor_kyc`: InvestorKyc record; `rules`: Array of rule hashes with `check_freshness: true` |
| Output | Hash `{ doc_label => { freshness_status:, document_age_months:, max_age_months:, freshness_note: } }` |
| Deduplication | Group by `doc_label`, take strictest `max_age_months` (minimum) |
| Date prompt | "What is the issue date, certification date, or most recent date on this document? Return ONLY a date in YYYY-MM-DD format, nothing else." |
| Age calculation | `((Date.today - extracted_date).to_f / 30.44).ceil` (average days per month) |
| Fallback | If LLM returns non-date or raises: use `document.created_at.to_date`, set `freshness_note` |
| Doc not found | Skip that document |

### `KycDocExtractorAgent#store_extraction_results(investor_kyc, extraction_data, xv_results, freshness_results)`

| Aspect | Detail |
|---|---|
| Input | Merged data from extraction, cross-verify, and freshness steps |
| Output | Writes `json_fields["extraction_results"]` on the InvestorKyc |
| Merge logic | For each extracted field: combine primary extraction data + XV result (if any) + freshness result (if the field's primary_doc has freshness data) |
| Save | `investor_kyc.save(validate: false)` — same as existing extraction writes |
| Timestamp | Each result includes `extracted_at: Time.current.iso8601` |

### `InvestorKyc#extraction_results` (accessor)

| Aspect | Detail |
|---|---|
| Read | `json_fields&.dig("extraction_results") || []` |
| Write | `self.json_fields = (json_fields || {}).merge("extraction_results" => value)` |

**Reviewer checks:**
- [ ] `normalize` method handles nil input gracefully (returns empty string)
- [ ] Age calculation uses `30.44` days/month (astronomical average), not 30
- [ ] LLM failure rescue is `StandardError`, not `Exception`
- [ ] `store_extraction_results` does not overwrite other json_fields keys (uses merge)

---

## Config JSON schema

**Enhanced rule hash:**

```json
{
  "doc_label": "PAN Card",
  "prompt": "Extract the PAN number from this document",
  "target_field": "PAN",
  "cross_verify_doc": "CML",
  "cross_verify_prompt": "Extract the PAN number from this document",
  "check_freshness": true,
  "max_age_months": 6
}
```

**Key constraints:**

| Key | Type | Nullable | Validation |
|---|---|---|---|
| `doc_label` | String | No | Non-blank |
| `prompt` | String | No | Non-blank |
| `target_field` | String | No | Non-blank, unique per form_type_id |
| `cross_verify_doc` | String | Yes | If present, non-blank |
| `cross_verify_prompt` | String | Yes | Required when `cross_verify_doc` present |
| `check_freshness` | Boolean | Yes | — |
| `max_age_months` | Integer | Yes | ≥ 1 when `check_freshness` is true |

**Reviewer checks:**
- [ ] `syncConfig` in Stimulus controller serialises missing optional keys as absent (not null or empty string)
- [ ] `max_age_months` is serialised as integer, not string
- [ ] `cross_verify_prompt` is required when `cross_verify_doc` is present — validated in Stimulus before sync

---

## Extraction results schema

**Per-field result hash:**

```json
{
  "target_field": "PAN",
  "primary_doc": "PAN Card",
  "primary_value": "ABCDE1234F",
  "status": "verified",
  "cross_verify_doc": "CML",
  "cross_verify_value": "ABCDE1234F",
  "freshness_status": "fresh",
  "document_age_months": 3,
  "max_age_months": 12,
  "freshness_note": null,
  "extracted_at": "2026-12-05T10:30:00+05:30"
}
```

**Status values:**

| Field | Values | Meaning |
|---|---|---|
| `status` | "extracted" | Value extracted from primary doc only (no XV or XV skipped) |
| `status` | "verified" | XV ran and values matched |
| `status` | "mismatch" | XV ran and values differed |
| `freshness_status` | "fresh" | Document age ≤ max_age_months |
| `freshness_status` | "stale" | Document age > max_age_months |
| `freshness_status` | "unknown" | Date could not be determined from document |

**Reviewer checks:**
- [ ] `status` and `freshness_status` use string values, not symbols (JSON serialisation)
- [ ] `extracted_at` uses ISO 8601 format with timezone
- [ ] Missing optional keys are absent from the hash, not set to null

---

## LLM prompts

### Cross-verification extraction prompt

Same as primary extraction — reuses `extract_json_from_document` with the cross-verify field map. No new prompt template needed.

### Freshness date extraction prompt

| Aspect | Detail |
|---|---|
| System | "You are a document date extractor. Return ONLY the date, nothing else." |
| User | "What is the issue date, certification date, or most recent date on this document? Return ONLY a date in YYYY-MM-DD format. If you cannot determine the date, return 'UNKNOWN'." |
| Parse | `Date.parse(response.strip)` — rescued on failure, treated as UNKNOWN |

**Reviewer checks:**
- [ ] Date prompt asks for YYYY-MM-DD format explicitly
- [ ] "UNKNOWN" string is handled as a special case (triggers upload date fallback)
- [ ] Date.parse failure is rescued (not just "UNKNOWN" string)

---

## Partial contracts

### `_extraction_indicator.html.erb`

| Local | Type | Required | Description |
|---|---|---|---|
| `field_name` | String | Yes | The target_field name to look up in results |
| `extraction_results` | Array | Yes | The full extraction_results array from json_fields |

**Rendering logic:**
1. `result = extraction_results.find { |r| r["target_field"] == field_name }`
2. If `result.nil?` → render nothing
3. Determine badge class: mismatch → `bg-danger`, stale → `bg-warning`, else → `bg-success`
4. Determine badge label: mismatch → "Mismatch", stale → "Warning", verified → "Verified", else → "Extracted"
5. Render: `<span class="badge #{badge_class} ms-2" data-controller="extraction-indicator" data-extraction-indicator-details-value="#{result.to_json}">#{label}</span>`

### `_extraction_summary_banner.html.erb`

| Local | Type | Required | Description |
|---|---|---|---|
| `extraction_results` | Array | Yes | The full extraction_results array |

**Rendering logic:**
1. If `extraction_results.blank?` → render nothing
2. Count: total, mismatches (status == "mismatch"), warnings (freshness_status == "stale" AND status != "mismatch")
3. Render Bootstrap alert with counts

**Reviewer checks:**
- [ ] Partial uses `result.to_json` for data attribute (auto-escaped by ERB)
- [ ] No `html_safe` or `raw` on any LLM-sourced value
- [ ] Banner counts handle edge case: a field with both mismatch AND stale counts only as mismatch

---

## Stimulus controller contracts

### `extraction_indicator_controller.js`

| Aspect | Detail |
|---|---|
| Values | `details`: Object (the full result hash from JSON) |
| Targets | `tooltip` (a hidden div with tooltip content) |
| Actions | `toggleTooltip` on badge click |
| Rendering | Popover content built from `details` value: source docs, values, freshness info |
| Dismiss | Click outside or second click on badge |

**Reviewer checks:**
- [ ] Tooltip content uses `textContent` assignment, not `innerHTML`, for LLM-sourced values
- [ ] Controller disconnects any event listeners on `disconnect()`

---

## Security detail

| Design item | Exact implementation |
|---|---|
| AI/LLM (item 8) | All LLM calls go through existing `extract_json_from_document` which uses `LlmService` with the entity's configured provider. Cross-verify and freshness prompts follow the same pattern. Output is JSON-parsed and treated as untrusted data. |
| PII (item 21) | PAN and bank_account_number are already in `filter_parameters`. Add scrub rule for `json_fields["extraction_results"]` entries containing these field names in `DevPiiScrubber`. |
| Front end (item 23) | Badge tooltip uses `textContent`, not `innerHTML`. ERB escaping handles all rendered values. |

**Reviewer checks:**
- [ ] No `html_safe` or `raw` on any value from extraction_results
- [ ] `DevPiiScrubber` updated to handle PAN/bank values in extraction_results
- [ ] All LLM calls use entity's configured provider (not hardcoded)

---

## Project rules checklist

| Rule | Applies | Detail |
|---|---|---|
| `# frozen_string_literal: true` on new Ruby files | Yes | All new files |
| YARD-style class/method comments | Yes | New methods and partials |
| ERB header comments on new partials | Yes | `_extraction_indicator`, `_extraction_summary_banner` |
| JSDoc on new Stimulus controllers | Yes | `extraction_indicator_controller.js` |
| No teammate/client names in docs | Yes | All openspec docs use neutral roles |
| Pack boundaries (Packwerk) | Yes | AI code stays in `app/packs/ai/`, form UI stays in `app/packs/core/investor_kycs/` |
| Tenant isolation (entity_id scoping) | Yes | Agent loaded via entity; KYC loaded via policy_scope |
| Pagy for pagination | N/A | No list pages added |
| modernize layout | N/A | No new pages, only partials within existing form |
| No N+1 (Prosopite) | Yes | Indicators read from in-memory json_fields; zero extra queries |

**Reviewer checks:**
- [ ] All project rules marked as applying are verified in the implementation

---

## Sign-off

| Reviewer | Date | Decision |
|---|---|---|
| — | — | — |
