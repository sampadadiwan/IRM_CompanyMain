# KYC Extraction Report Fixes — Manual QA Checklist

> **How to use:** work top to bottom. Tick and write Pass or Fail for each row.

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | Staging |
| Account | Fund manager with KYC Doc Extractor enabled |
| Seed data | Extraction rules with cross-verify (e.g. bank_name from Cancelled Cheque, XV against Bank Statement) |

## Tests

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | F1 | Manual field, doc not uploaded | Bank Name filled manually, Cancelled Cheque NOT uploaded | Save KYC | Tooltip Source = "Manual"; XV status (Verified/Mismatch) preserved | | |
| ☐ | F2 | Field with doc uploaded | Bank Name filled, Cancelled Cheque uploaded | Save KYC | Tooltip Source = "Cancelled Cheque"; XV status preserved | | |
| ☐ | F3 | CKYC-filled field, doc not uploaded | PAN filled from CKYC, PAN Card not uploaded | Save KYC | Tooltip Source = "Manual" | | |
| ☐ | F4 | Extracted field (agent read it) | PAN extracted from uploaded PAN Card | Save KYC | Tooltip Source = "Upload PAN Card" (unchanged) | | |
| ☐ | F5 | Extraction Report tab (investor) | Investor with extraction results | Click "View Extraction Report" | Tab visible, report shows (PR #2037) | | |
| ☐ | R1 | Regression: Verified badge | Field extracted + XV verified | Save | Badge "Verified", correct source | | |
| ☐ | R2 | Regression: Mismatch badge | Field extracted + XV mismatch | Save | Badge "Mismatch", correct source | | |

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
