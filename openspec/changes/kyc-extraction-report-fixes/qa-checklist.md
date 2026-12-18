# KYC Extraction Report Fixes — Manual QA Checklist

> **How to use:** work top to bottom. Tick and write Pass or Fail for each row.

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | Staging |
| Account | Fund manager with KYC Doc Extractor enabled, `validate_documents: true` |
| Seed data | Extraction rules — some with extraction prompts, some XV-only (blank extraction prompt). At least one rule with XV against CML. |

## QA Test Scenarios

The following 8 scenarios cover all 6 fixes and the bugs found during testing. Each scenario should be tested on a fresh KYC.

### Scenario 1: XV-only rules — Upload Tax ID (no extraction, XV only)

| Step | Action | Expected |
|---|---|---|
| 1 | Create fresh KYC | Clean form |
| 2 | Type PAN, Full Name, DOB by hand | Fields filled manually |
| 3 | Upload Tax ID document | Extraction runs (but rules have blank prompts — no extraction) |
| 4 | Save KYC | Verify runs; XV compares hand-typed values against Tax ID |
| 5 | Check tooltips on PAN, Full Name, DOB | Source = "Entered manually" (not "Upload Tax ID") |
| 6 | Check Extraction Report → Extracted tab | Source = "Entered manually" for all three fields |

### Scenario 2: Extraction + XV — Cancelled Cheque (valid document)

| Step | Action | Expected |
|---|---|---|
| 1 | Upload valid Cancelled Cheque | Extraction runs — Bank Name, Branch, IFSC, Account No extracted |
| 2 | Check tooltips | Source = "Extracted from Cancelled Cheque" |
| 3 | Save KYC | Verify runs; XV compares against CML if configured |
| 4 | Check Extraction Report | Source = "Extracted from Cancelled Cheque" for bank fields |

### Scenario 3: Invalid document — wrong document uploaded as Cancelled Cheque

| Step | Action | Expected |
|---|---|---|
| 1 | Upload Account Payment Instruction as Cancelled Cheque | Extraction runs → document flagged invalid |
| 2 | Check form fields | Bank Name, Branch, IFSC, Account No remain BLANK (not populated) |
| 3 | Check field badges | "Invalid Doc" badge on each field |
| 4 | Check Extraction Report | Invalid document noted, no extracted values shown |

### Scenario 4: CML extraction — DP, Client, Nominee fields

| Step | Action | Expected |
|---|---|---|
| 1 | Upload CML document | Extraction runs — DP Name, Client ID, nominee fields extracted |
| 2 | Check tooltips | Source = "Extracted from CML" |
| 3 | Save KYC | Verify runs |
| 4 | Check nominee count tooltip | Source = "Extracted from CML" (if prompt returns valid option) |

### Scenario 5: XV document (CML) not uploaded — no phantom entries

| Step | Action | Expected |
|---|---|---|
| 1 | Create fresh KYC, type all fields by hand | Fields filled manually |
| 2 | Do NOT upload CML | CML not present |
| 3 | Upload Tax ID (XV-only rules, XV against Tax ID) | Extraction runs |
| 4 | Save KYC | Verify runs |
| 5 | Check Extraction Report → Extracted tab | NO phantom "Entered manually" rows from CML-linked fields |

### Scenario 6: Document changed after extraction — Save behavior

| Step | Action | Expected |
|---|---|---|
| 1 | Upload valid Cancelled Cheque → extract | Values extracted |
| 2 | Delete Cancelled Cheque, upload a different valid one | New document present |
| 3 | Save KYC (without re-extracting) | Verify runs; freshness may flag stale if doc changed. No re-extraction on Save — Save only verifies. |

### Scenario 7: Mixed report — some extracted, some manual, some XV-only

| Step | Action | Expected |
|---|---|---|
| 1 | Set up rules: some with extraction prompts, some XV-only | Mixed configuration |
| 2 | Upload documents, type some values by hand | Mix of extracted and manual |
| 3 | Save KYC → View Extraction Report | Each row shows correct per-row Source: "Extracted from {doc}" or "Entered manually" |
| 4 | Check column headers | "Value" and "Source" (not "Extracted Value" / "Source Doc") |

### Scenario 8: Nominee prompt — dropdown mismatch (config fix)

| Step | Action | Expected |
|---|---|---|
| 1 | Check nominee count extraction prompt in agent config | Should say "Return empty string if none" (not "Return 0") |
| 2 | Extract from CML with 0 nominees | Nominee count = "" (empty), not "0" |
| 3 | Save KYC | Nominee count tooltip Source = "Extracted from CML" (not "Entered manually") |

## Bugs Found During Testing

| ID | Bug | Root Cause | Fix |
|---|---|---|---|
| B1 | Every field shows "Entered manually" even when extracted | UI checked `value_source == "read"` but Ruby constant `VALUE_READ = "document"` | Changed all UI checks to compare against `"document"` (commit `ad2099f273`) |
| B2 | Phantom "Entered manually" rows in Extracted tab for fields with no extraction or XV | XV loop pushed `{status: "extracted", value: nil}` even when XV doc not uploaded → XV stub created noise entries | Removed `per_field_xvs` push when `xv_doc.file.blank?` (commit `9084a0ec60`) |
| B3 | Nominee shows "Entered manually" despite being extracted from CML | LLM returns "0" for no nominees, dropdown options are ["", "1", "2", "3"]. `compared` loop overwrites `value_source` to "form". | Config fix: update extraction prompt to "Return empty string if none" |

## Regression Tests

| ☐ | ID | What to check | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | R1 | Extracted field badge | Badge "Extracted", Source = "Extracted from {doc}" | | |
| ☐ | R2 | Verified badge (XV match) | Badge "Verified", Source = "Extracted from {doc}" | | |
| ☐ | R3 | Mismatch badge (XV mismatch) | Badge "Mismatch", Source = "Extracted from {doc}" | | |
| ☐ | R4 | Partial match badge | Badge "Partial Match", correct Source per row | | |
| ☐ | R5 | Invalid Doc badge | Badge "Invalid Doc", no values populated from invalid document | | |
| ☐ | R6 | Extraction Report tab visibility | Tab visible on investor detail page | | |

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
