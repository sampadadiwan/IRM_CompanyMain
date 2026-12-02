# Multi-File Import Fix — QA Checklist

> **Audience:** QA, developer testing.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [LLD](lld.md)

---

## Test scenarios

### Multi-file import — shared report cache (fix ①)

| # | Scenario | Steps | Expected result | Priority |
|---|---|---|---|---|
| Q1 | 3 files, 2 with yearly-only data, 1 with quarterly | Upload Income Statement (Q1-Q4), Balance Sheet (FY only), Cash Flow (FY only) for a quarterly report. Submit. | Import completes. All KPIs from all 3 files staged. No `sheet_failed` error. | P0 |
| Q2 | 2 files with identical yearly data | Upload two files both containing FY 2026 data for the same KPIs. Submit. | Import completes. Last-file-wins dedup applies. No uniqueness collision. | P0 |
| Q3 | Single file — no regression | Upload one consolidated multi-tab file. Submit. | Same behavior as before the fix. Import completes. | P0 |
| Q4 | Single file with yearly-only data in quarterly report | Upload one file with FY data only, no quarterly columns. Submit. | `requested_period_missing` error. Import fails. Report reopened. (Existing behavior, unchanged.) | P1 |

### Cross-file period downgrade in import (fix ②)

| # | Scenario | Steps | Expected result | Priority |
|---|---|---|---|---|
| Q5 | Period downgrade in import verdict | Upload Income Statement (quarterly) + Balance Sheet (yearly only). Submit. Check import verdict on the report. | Balance Sheet's `requested_period_missing` is a **warning** (not error) in the import verdict. Message includes "(another uploaded file covers this period)." | P0 |
| Q6 | No downgrade when no file has the period | Upload Balance Sheet (yearly only) + Cash Flow (yearly only), no file with quarterly data. Submit. | Both files have `requested_period_missing` **error**. Import fails. Report reopened. | P0 |
| Q7 | Validation and import verdicts agree | Upload 3 files (mixed periods). Check validation panel before submit. Submit. Compare import verdict. | Per-file error/warning counts match between validation and import verdicts. | P1 |

### Resilient find_or_create (fix ③)

| # | Scenario | Steps | Expected result | Priority |
|---|---|---|---|---|
| Q8 | Pre-existing yearly report for same portco+period | Ensure a yearly KPI report already exists for the portco at the same `as_of` date. Upload a file with yearly data. Submit. | Import succeeds — `find_or_create_kpi_report` finds the existing report instead of crashing. | P0 |

### Cross-file KPI missing downgrade (fix ④)

| # | Scenario | Steps | Expected result | Priority |
|---|---|---|---|---|
| Q8b | 3 files covering all KPIs — no kpi_missing in email | Upload IS (4 KPIs) + BS (4 KPIs) + CF (4 KPIs). Submit. Check email. | Email has 0 `kpi_missing` warnings. Per-file verdicts also have no `kpi_missing` for KPIs found in other files. | P0 |
| Q8c | 2 files covering 8 of 12 KPIs — only truly missing shown | Upload IS (4 KPIs) + BS (4 KPIs), no CF file. Submit. Check email. | Email shows 4 `kpi_missing` warnings for the 4 Cash Flow KPIs. No warnings for IS/BS KPIs. | P0 |
| Q8d | Single file — kpi_missing unchanged | Upload one IS file (4 KPIs). Submit. | 8 `kpi_missing` warnings in email (single-file, no cross-file dedup). Same as before. | P1 |
| Q8e | Validation UI — kpi_missing deduped in multi-file | Upload IS + BS + CF. Check validation panel per-file tabs. | No `kpi_missing` warnings for KPIs covered by other files. | P0 |

### Regression — existing features

| # | Scenario | Steps | Expected result | Priority |
|---|---|---|---|---|
| Q9 | File add/remove/reorder | Upload 3 files. Remove file 2. Reorder remaining files. | Positions renumbered correctly. Validation re-runs. | P1 |
| Q10 | Portco submit and rejection flow | Portco uploads and submits. FM rejects all. Portco gets rejection email. | Report reopened, rejection email sent. (Unrelated to this fix but touching same job.) | P1 |
| Q11 | Cross-file period downgrade in validation | Upload Income Statement (quarterly) + Balance Sheet (yearly only). Check validation panel. | Balance Sheet shows period warning, not error. Existing behavior preserved. | P1 |
| Q12 | Approve-all after multi-file import | Import 3 files. Approve all KPIs. | All KPIs approved. Journey progresses. | P2 |

---

## Environment setup for testing

- Need a portco with KPI mappings (12+ KPIs spanning Income Statement, Balance Sheet, Cash Flow)
- Need test XLSX files:
  - Income Statement with quarterly columns (Q1-Q4)
  - Balance Sheet with yearly-only column (FY 2026)
  - Cash Flow with yearly-only column (FY 2026)
  - A consolidated multi-tab file with all three sheets
- For Q8: manually create a yearly KPI report for the same portco + as_of date before uploading

---

## Automated test coverage

| Test type | File | Scenarios covered |
|---|---|---|
| Cucumber | `features/startup/kpi_multi_file_upload.feature` | Q1, Q2, Q5, Q6 (new scenarios) |
| Cucumber | Existing scenarios 1-18 | Q3, Q9, Q11 (regression) |
| RSpec (optional) | `spec/services/kpi_workbook_reader_spec.rb` | Q8 (unit test for resilient find_or_create) |
