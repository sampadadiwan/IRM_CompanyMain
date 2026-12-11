# KYC Doc Extractor Enhancements — QA Checklist

> **Audience:** QA tester. Run manually after implementation is deployed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

---

## Prerequisites

- [ ] KYC Doc Extractor agent enabled for the test entity
- [ ] At least one KYC form type (IndividualKyc or NonIndividualKyc) configured
- [ ] Extraction rules configured with at least one cross-verify rule and one freshness rule
- [ ] Test documents prepared: PAN Card, Address Proof (old + fresh), CML, Cancelled Cheque

---

## 1. Config UI

### 1.1 Cross-Verify Toggle

- [ ] Open Agent Config → KYC Doc Extractor → Edit
- [ ] Check the X-V toggle on a rule → Cross-Verify Document and Cross-Verify Prompt fields appear
- [ ] Uncheck the X-V toggle → fields hide
- [ ] Enter cross-verify doc label and prompt, save → config saved with new keys
- [ ] Reload page → cross-verify values persist

### 1.2 Freshness Toggle

- [ ] Check the Fresh? toggle on a rule → Max Age Months input appears
- [ ] Enter a valid number (e.g., 6), save → config saved with freshness keys
- [ ] Enter 0 or negative → validation prevents save
- [ ] Uncheck toggle, save → freshness keys removed from config

### 1.3 Mixed Config

- [ ] Configure one rule with X-V only, one with Freshness only, one with both, one with neither → all save correctly
- [ ] Existing extraction-only rules unchanged after save

---

## 2. Extraction + Cross-Verification

### 2.1 Matching Values

- [ ] Upload PAN Card (PAN: ABCDE1234F) and CML (PAN: ABCDE1234F) with cross-verify rule
- [ ] Run extraction → PAN field shows 🟢 Verified badge
- [ ] Click badge → tooltip shows "PAN Card: ABCDE1234F — matches CML: ABCDE1234F"

### 2.2 Mismatching Values

- [ ] Upload PAN Card (PAN: ABCDE1234F) and CML (PAN: XYZAB5678G) with cross-verify rule
- [ ] Run extraction → PAN field shows 🔴 Mismatch badge
- [ ] Click badge → tooltip shows both values with both source documents
- [ ] Form field contains the primary document's value (ABCDE1234F)

### 2.3 Cross-Verify Doc Not Uploaded

- [ ] Configure cross-verify rule pointing to CML, but do not upload CML
- [ ] Run extraction → PAN extracted from PAN Card, no cross-verify indicator
- [ ] No error message about missing cross-verify document

### 2.4 Case-Insensitive Match

- [ ] Upload PAN Card (PAN: "ABCDE 1234F") and CML (PAN: "abcde1234f")
- [ ] Run extraction → values match (case-insensitive, whitespace-trimmed) → 🟢 Verified

---

## 3. Freshness Check

### 3.1 Stale Document

- [ ] Upload Address Proof dated >6 months ago with freshness rule (max_age: 6)
- [ ] Run extraction → address field shows 🟡 Warning badge
- [ ] Click badge → tooltip shows "Address Proof is X months old (limit: 6 months)"
- [ ] Extracted value still written to the field (not blocked)

### 3.2 Fresh Document

- [ ] Upload Address Proof dated <6 months ago
- [ ] Run extraction → address field shows 🟢 (no freshness warning)

### 3.3 Date Cannot Be Determined

- [ ] Upload a document with no clear date (e.g., plain text file)
- [ ] Run extraction → freshness falls back to upload date
- [ ] Tooltip notes "Could not determine document date — using upload date"

---

## 4. Field Indicators

### 4.1 Summary Banner

- [ ] After extraction with mixed results → banner shows "✅ N extracted · 🔴 M mismatches · 🟡 K warnings"
- [ ] After extraction with all verified → banner shows "✅ N extracted — all verified"
- [ ] On a KYC with no extraction → no banner appears

### 4.2 Badge Rendering

- [ ] Each extracted field has an inline badge next to its input
- [ ] Fields not configured for extraction have no badge
- [ ] Custom fields (json_fields) show badges same as standard fields
- [ ] Badges persist after page reload (stored in extraction_results)

### 4.3 Tooltip Interaction

- [ ] Click badge → tooltip appears with source details
- [ ] Click outside or click badge again → tooltip dismisses
- [ ] Tooltip content is correctly escaped (no HTML injection from LLM values)

### 4.4 Manual Edit

- [ ] Edit a field that has a badge → badge remains
- [ ] Check tooltip → notes "Value was manually edited after extraction"
- [ ] Submit form → submission succeeds normally (no blocking)

---

## 5. Re-Extraction

- [ ] After initial extraction, replace a document
- [ ] Re-run extraction → all previous indicators replaced with new results
- [ ] No stale indicators from previous run

---

## 6. No Regression

- [ ] Extraction-only rules (no X-V, no freshness) → work exactly as before the enhancement
- [ ] Doc-first wizard flow → unchanged
- [ ] KYC Onboarding Agent → unchanged (runs independently post-submission)
- [ ] Agent config page → existing rules display correctly with new columns empty
- [ ] KYC form without extraction → no indicators, no banner, form unchanged

---

## Sign-off

| Tester | Date | Environment | Result |
|---|---|---|---|
| — | — | — | — |
