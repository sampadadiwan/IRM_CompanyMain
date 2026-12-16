# KYC Extraction Report Fixes — Manual QA Checklist

> **How to use:** work top to bottom. Tick and write Pass or Fail for each row.

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | Staging |
| Account | Fund manager with KYC Doc Extractor enabled |
| Seed data | Extraction rules — some with extraction prompts, some XV-only (blank extraction prompt) |

## Tests

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | F1 | XV-only rule, doc uploaded, field typed by hand | PAN rule with blank extraction prompt, XV = Upload Tax ID, Tax ID uploaded, PAN typed manually | Save KYC | Tooltip Source = "Entered manually"; XV status preserved; Report Source = "Entered manually" | | |
| ☐ | F2 | XV-only rule, doc NOT uploaded | Same as F1 but Tax ID not uploaded | Save KYC | Tooltip Source = "Entered manually"; XV status preserved | | |
| ☐ | F3 | Extraction + XV rule, doc uploaded | PAN rule with extraction prompt + XV, Tax ID uploaded | Extract → Save KYC | Tooltip Source = "Extracted from Upload Tax ID"; Report Source = "Extracted from Upload Tax ID" | | |
| ☐ | F4 | Mixed report (some extracted, some manual) | Some fields extracted, some typed with XV-only rules | Save KYC → View Extraction Report | Report shows correct per-row Source for each field | | |
| ☐ | F5 | Report column headers | Any KYC with extraction results | View Extraction Report | Columns say "Value" and "Source" (not "Extracted Value" / "Source Doc") | | |
| ☐ | F6 | Extraction Report tab (investor) | Investor with extraction results | Click "View Extraction Report" | Tab visible, report shows (PR #2037) | | |
| ☐ | R1 | Regression: Extracted field badge | Field extracted from uploaded document | Save | Badge "Extracted", Source = "Extracted from {doc}" | | |
| ☐ | R2 | Regression: Verified badge | Field extracted + XV verified | Save | Badge "Verified", Source = "Extracted from {doc}" | | |
| ☐ | R3 | Regression: Mismatch badge | Field extracted + XV mismatch | Save | Badge "Mismatch", Source = "Extracted from {doc}" | | |

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
