# KPI Multi-File Upload Enhancements — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Parent QA checklist](../kpi-multi-file-upload/qa-checklist.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Each row references the proposal item it validates (#1–#11).

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey
· **R** = Regression · **C** = Cross-cutting check

---

## Contents

- [Test Setup](#test-setup)
- [1 — Wizard Step Split](#1--wizard-step-split)
- [2 — Consolidated Workbook Summary](#2--consolidated-workbook-summary)
- [3 — XLSX Preview File Tabs](#3--xlsx-preview-file-tabs)
- [4 — Arrow Reorder Tooltip](#4--arrow-reorder-tooltip)
- [5 — Edit Page: Remove Files Bug](#5--edit-page-remove-files-bug)
- [6 — Edit Page: Save Error Bug](#6--edit-page-save-error-bug)
- [7 — Auto-Delete Report on Reject All](#7--auto-delete-report-on-reject-all)
- [8 — Warning Popup on Revised File Upload](#8--warning-popup-on-revised-file-upload)
- [9 — Auto-Refresh After Edit Save](#9--auto-refresh-after-edit-save)
- [10 — Edit Button Info Tooltip](#10--edit-button-info-tooltip)
- [11 — Overwrite Logic for Duplicate Periods](#11--overwrite-logic-for-duplicate-periods)
- [UI Journeys](#ui-journeys)
- [Regression Scenarios](#regression-scenarios)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | Staging URL |
| Fund admin account | A fund user with KPI access on an entity that has at least one portco with 10+ KPI mappings |
| Portco user account | A portco user (or magic-link URL) for the same portco, with an open KPI report (status: link_sent) |
| Seed data — portco | A portco (e.g. "Aura MA") with KPI mappings for Revenue, EBITDA, Net Profit, Cost of Goods Sold, Gross Profit, Operating Expenses, Total Assets, Total Liabilities, Cash & Cash Equivalents, Cash from Operations |
| Test files | 3 Excel files: (1) **Income_Statement.xlsx** — Revenue, EBITDA, Net Profit, Cost of Goods Sold, Gross Profit, Operating Expenses for Q1 FY27 (quarterly periods), (2) **Balance_Sheet.xlsx** — Total Assets, Total Liabilities, Cash & Cash Equivalents for FY 2026 (yearly period), (3) **Cash_Flow.xlsx** — Cash from Operations for Q1 FY27 (quarterly) PLUS a duplicate Revenue for the same period+tag as file 1 |
| Existing reports | (A) A KPI report for Q1 FY27 with ALL KPIs staged (none approved) — for reject-all testing. (B) A KPI report for Q2 FY27 with SOME approved KPIs and SOME staged KPIs — for partial reject testing |
| Browser | Chrome latest, dev tools open (Console tab) to catch JS errors |

---

## 1 — Wizard Step Split

> Validates proposal item **#1**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1.1 | Wizard shows 5 steps | None | 1. Open KPI report New page | Step indicators show 5 steps: (1) What to Expect, (2) Report Details, (3) Upload KPIs, (4) Validate KPIs, (5) Additional Details | | |
| ☐ | H1.2 | Step 3 shows upload only | Navigate to Step 3 | 1. Fill in Report Details (Step 2) 2. Click Next to reach Step 3 | Step 3 heading reads "Upload KPIs". Shows file list, Uppy upload widget, file count indicator, reorder arrows. NO validation panel, NO XLSX preview, NO "How we read your file" table | | |
| ☐ | H1.3 | Step 4 shows validation only | At least 1 file uploaded on Step 3 | 1. Upload Income_Statement.xlsx on Step 3 2. Click Next to Step 4 | Step 4 heading reads "Validate KPIs". Validation auto-triggers (spinner shown). After completion: workbook check results, KPI found/missing summary, period detection, "How we read your file" table, XLSX preview. NO file upload widget | | |
| ☐ | H1.4 | Step 4 auto-triggers validation on entry | 2 files uploaded on Step 3 | 1. Navigate to Step 4 | Spinner appears briefly. Validation runs against all uploaded files. Results appear automatically without user clicking anything | | |
| ☐ | H1.5 | Back from Step 4 → Step 3 → Step 4 re-validates | On Step 4 with validation results showing | 1. Click Back to return to Step 3 2. Upload a third file 3. Click Next to return to Step 4 | Step 4 re-triggers validation for all 3 files. Previous results replaced with new consolidated results | | |
| ☐ | H1.6 | Step 5 is Additional Details | On Step 4 with validation passed | 1. Acknowledge any warnings 2. Click Next to Step 5 | Step 5 shows custom fields, notes textarea, Save Draft / Submit Report buttons — same content as old Step 4 | | |
| ☐ | E1.1 | Step 3 → Step 4 blocked with no files | On Step 3 with no files uploaded | 1. Click Next | Navigation to Step 4 is blocked. Message: "Upload at least one file before validating" or Next button disabled | | |
| ☐ | E1.2 | Edit page also shows 5 steps | Existing report with files | 1. Open the report's Edit page | Same 5-step wizard layout as New page. Files shown on Step 3, validation on Step 4 | | |

---

## 2 — Consolidated Workbook Summary

> Validates proposal item **#2**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H2.1 | All files' KPIs shown in one summary | 3 files uploaded (IS, BS, CF) | 1. Navigate to Step 4 (Validate) 2. Wait for validation to complete | KPI found/missing badges show ALL mapped KPIs: Revenue ✓, EBITDA ✓, Net Profit ✓, Total Assets ✓, Total Liabilities ✓, Cash from Ops ✓, etc. No KPI marked ✗ if it exists in any file | | |
| ☐ | H2.2 | Periods consolidated across files | IS has quarterly periods (Apr/May/Jun), BS has yearly (FY2026) | 1. Check the "periods found" section on Step 4 | Shows BOTH quarterly (Apr-26, May-26, Jun-26) AND yearly (FY2026) periods. Period acknowledgement lists all periods from all files | | |
| ☐ | H2.3 | "How we read your file" shows source file | 3 files uploaded | 1. Check the "How we read your file" table on Step 4 | Table has a "Source file" column. Revenue row shows "Income_Statement.xlsx", Total Assets row shows "Balance_Sheet.xlsx", Cash from Ops row shows "Cash_Flow.xlsx" | | |
| ☐ | H2.4 | Errors prefixed with filename | File 2 has a warning (e.g. denomination suspect) | 1. Upload 3 files, one with a warning 2. Check errors/warnings on Step 4 | Warning text is prefixed with the filename: e.g. "Balance_Sheet.xlsx: Denomination suspect — Total Assets appears to be in thousands" | | |
| ☐ | E2.1 | Single file shows no "Source file" column | Only 1 file uploaded | 1. Upload only Income_Statement.xlsx 2. Navigate to Step 4 | "How we read your file" table does NOT show a "Source file" column (not needed for single file). No clutter | | |
| ☐ | E2.2 | Dedup KPIs shown with winner | IS has Revenue=12.5Cr, CF also has Revenue for same period+tag | 1. Upload both files 2. Navigate to Step 4 | Revenue shown once in the summary (not duplicated). Cross-file dedup warning: "Revenue (Q1 FY27, Actual): found in Income_Statement.xlsx and Cash_Flow.xlsx — last file's value will be used" | | |

---

## 3 — XLSX Preview File Tabs

> Validates proposal item **#3**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H3.1 | Outer tabs show each file | 3 files uploaded, on Step 4 | 1. Scroll to XLSX preview section | Outer tab bar shows 3 tabs: "Income_Statement.xlsx", "Balance_Sheet.xlsx", "Cash_Flow.xlsx". First file selected by default | | |
| ☐ | H3.2 | Inner tabs show sheets within selected file | First file selected in outer tabs | 1. Check inner tab bar | Inner tabs show sheets from Income_Statement.xlsx (e.g. "Sheet1", "Summary" if multi-sheet). Sheet data displayed below | | |
| ☐ | H3.3 | Switch outer tab | Viewing file 1's preview | 1. Click "Balance_Sheet.xlsx" outer tab | Preview switches to Balance Sheet's data. Inner tabs update to show Balance Sheet's sheets | | |
| ☐ | H3.4 | Switch inner tab | Viewing file with multiple sheets | 1. Click a different sheet tab | Sheet data updates to the selected sheet. Outer tab selection unchanged | | |
| ☐ | E3.1 | Single file — no outer tabs | Only 1 file uploaded | 1. Navigate to Step 4, scroll to XLSX preview | No outer file tab bar (or single tab auto-selected). Just the inner sheet tabs, same as before | | |
| ☐ | E3.2 | File with many sheets | A file with 5+ sheets | 1. Upload the multi-sheet file 2. Check inner tabs on Step 4 | All sheets shown as tabs. Tabs scroll horizontally if needed. No truncation | | |

---

## 4 — Arrow Reorder Tooltip

> Validates proposal item **#4**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H4.1 | Tooltip visible on hover | 2+ files uploaded, on Step 3 | 1. Hover over the info icon near "KPI Workbook Files" heading OR hover over an up/down arrow button | Tooltip appears: "In case of duplicate KPIs across files, the first file's value will be used." | | |
| ☐ | E4.1 | No tooltip with single file | 1 file uploaded | 1. Check Step 3 | No reorder arrows visible (only 1 file). Tooltip area not shown or not relevant | | |

---

## 5 — Edit Page: Remove Files Bug

> Validates proposal item **#5**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H5.1 | Remove file on Edit page | Existing report with 3 files | 1. Open report Edit page 2. Navigate to Step 3 3. Click ✕ on the second file | File is removed from the list. File count updates (e.g. "2 files attached"). No JS errors in browser console | | |
| ☐ | H5.2 | Remove file — DOM update correct | After removing file (H5.1) | 1. Check remaining files' positions | Remaining files renumber: position badges show 1, 2 (not 1, 3). Arrow buttons update correctly (first file has no up arrow, last has no down arrow) | | |
| ☐ | H5.3 | Remove last remaining file on Edit | Report with 1 file | 1. Click ✕ on the only file | File removed. Empty state appears: "Upload your KPI workbooks..." prompt. Upload widget ready for new file | | |
| ☐ | X5.1 | No JS console errors during removal | Any removal scenario | 1. Open browser console (F12 → Console) 2. Perform any file removal | Zero JavaScript errors in console related to Turbo Stream, CSRF, or kpi_multi_upload_controller | | |

---

## 6 — Edit Page: Save Error Bug

> Validates proposal item **#6**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H6.1 | Save after adding file on Edit | Existing report | 1. Open Edit page 2. Upload a new file on Step 3 3. Navigate through to Step 5 4. Click Save | Report saves successfully. No error. Redirect to report show page or success notification | | |
| ☐ | H6.2 | Save after removing file on Edit | Existing report with 3 files | 1. Open Edit page 2. Remove 1 file on Step 3 3. Navigate through to Step 5 4. Click Save | Report saves successfully with 2 files. No error | | |
| ☐ | H6.3 | Save after reorder on Edit | Existing report with 3 files | 1. Open Edit page 2. Reorder files (move file 3 to position 1) 3. Navigate through to Step 5 4. Click Save | Report saves successfully with new file order preserved. No error | | |
| ☐ | H6.4 | Save after add + remove + reorder on Edit | Existing report with 2 files | 1. Open Edit page 2. Upload a 3rd file 3. Remove the 1st file 4. Reorder remaining 2 files 5. Navigate through to Step 5 6. Click Save | Report saves successfully. 2 files remain in the new order. No error | | |
| ☐ | X6.1 | No page refresh needed | Any edit scenario above | 1. Perform file manipulation 2. Immediately save (do NOT refresh page) | Save works on first attempt without a page refresh | | |

---

## 7 — Auto-Delete Report on Reject All

> Validates proposal item **#7**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H7.1 | Reject all, no approved KPIs → report deleted | Report with staged KPIs only (no approved) | 1. Go to KPI data grid 2. Select Actions → "Reject all staged" 3. Confirm | All staged KPIs removed. The KPI report itself is deleted. Report no longer appears in the KPI reports listing | | |
| ☐ | H7.2 | After auto-delete, can create new report | Report deleted (H7.1 done) | 1. Go to KPI → New 2. Select same portco and same period (Q1 FY27) | No "report already exists" error. New report form opens normally. User can upload files and submit | | |
| ☐ | E7.1 | Reject all, some approved KPIs exist → report stays | Report with 10 approved + 5 staged KPIs | 1. Select Actions → "Reject all staged" 2. Confirm | 5 staged KPIs removed. 10 approved KPIs remain. KPI report is NOT deleted — still visible in listing | | |
| ☐ | E7.2 | Reject some (not all) staged, no approved → report stays | Report with 5 staged KPIs only | 1. Select 3 of the 5 staged KPIs 2. Reject selected | 3 KPIs rejected. 2 staged KPIs remain. Report is NOT deleted (still has staged KPIs) | | |
| ☐ | E7.3 | Reject all staged one-by-one → auto-delete triggers | Report with 3 staged KPIs, no approved | 1. Reject KPI #1 (2 remain → report stays) 2. Reject KPI #2 (1 remains → report stays) 3. Reject KPI #3 (0 remain → auto-delete) | Report auto-deleted after the last staged KPI is rejected, not just via the bulk "Reject all" action | | |

---

## 8 — Warning Popup on Revised File Upload

> Validates proposal item **#8**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H8.1 | Warning shown on file upload (Edit page) | Existing report with approved KPIs and files | 1. Open Edit page 2. Upload a new/revised file on Step 3 | Confirmation popup appears: "KPIs will be re-extracted. Where approved KPIs exist, a revised value will show up as staged, requiring your approval." | | |
| ☐ | H8.2 | Confirm popup → file added | Popup showing (H8.1) | 1. Click Confirm/OK | File is added to the list. Upload proceeds normally | | |
| ☐ | H8.3 | Cancel popup → file not added | Popup showing (H8.1) | 1. Click Cancel | File is NOT added. File list unchanged. User can try again | | |
| ☐ | E8.1 | No popup on New page | Creating a new report (no existing KPIs) | 1. Upload a file on Step 3 of a New report | No popup — file is added directly. Popup is only needed on Edit when approved KPIs exist | | |
| ☐ | E8.2 | No popup on Edit with no approved KPIs | Existing report with only staged KPIs | 1. Open Edit page 2. Upload a file | No popup — no approved KPIs to warn about | | |

---

## 9 — Auto-Refresh After Edit Save

> Validates proposal item **#9**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H9.1 | Auto-refresh triggers on save with changed files | Existing report with 2 files, some KPIs imported | 1. Open Edit page 2. Upload a 3rd file 3. Save | After save, `ImportKpiWorkbookJob` triggers automatically. KPIs are re-extracted. No need to go to listing and click Refresh | | |
| ☐ | H9.2 | Staged KPIs updated after auto-refresh | Report with approved + staged KPIs | 1. Upload a revised file on Edit 2. Save | Previously staged KPIs updated with new values from revised file. New KPIs (if any) appear as staged. Approved KPIs: if value changed, revised value appears as staged alongside existing approved value | | |
| ☐ | H9.3 | Manual Refresh button still works | Report on KPI listing page | 1. Go to KPI listing 2. Click Refresh on a report | Refresh works as before — re-extracts KPIs from the same files. Useful when mappings change | | |
| ☐ | E9.1 | No auto-refresh if files unchanged | Existing report | 1. Open Edit page 2. Change only the notes field (no file changes) 3. Save | Report saves normally. ImportKpiWorkbookJob does NOT trigger (files didn't change) | | |
| ☐ | E9.2 | Auto-refresh after file removal | Report with 3 files | 1. Open Edit page 2. Remove 1 file 3. Save | Auto-refresh triggers. KPIs re-extracted from remaining 2 files. KPIs that were only in the removed file are no longer staged | | |

---

## 10 — Edit Button Info Tooltip

> Validates proposal item **#10**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H10.1 | Edit button tooltip on listing page | KPI report exists for a portco | 1. Go to KPI listing page 2. Hover over the Edit button for a report | Tooltip appears: "Use this to edit report period, date of file. On saving new KPI file(s), KPIs will be re-extracted and staged for approval." | | |
| ☐ | H10.2 | Refresh button tooltip unchanged | Same listing page | 1. Hover over the Refresh button | Existing Refresh tooltip still shows (unchanged from current behavior) | | |

---

## 11 — Overwrite Logic for Duplicate Periods

> Validates proposal item **#11**

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H11.1 | Silent overwrite — empty report | Existing report for Q1 FY27 with zero KPIs (all rejected, report shell exists) | 1. Go to KPI → New 2. Select same portco and Q1 FY27 | No blocking error. Old empty report silently deleted. New report form opens normally | | |
| ☐ | H11.2 | Warning — approved KPIs exist | Existing report for Q2 FY27 with approved KPIs | 1. Go to KPI → New 2. Select same portco and Q2 FY27 | Warning shown: "Approved KPIs exist for this period. Creating a new report will stage revised values alongside existing approved values." User must confirm to proceed | | |
| ☐ | H11.3 | Confirm overwrite with approved KPIs | Warning showing (H11.2) | 1. Click Confirm | Old report's approved KPIs retained. New upload proceeds. New values staged alongside existing approved values | | |
| ☐ | H11.4 | Cancel overwrite | Warning showing (H11.2) | 1. Click Cancel | No new report created. User stays on the New page. Existing report and approved KPIs untouched | | |
| ☐ | E11.1 | Only staged KPIs (no approved) → silent overwrite | Existing report with staged KPIs only (no approved) | 1. Go to KPI → New 2. Select same portco and period | Silent overwrite — old report deleted (or its staged KPIs cleared). New report created without warning | | |

---

## UI Journeys

### Journey 1 — New report with 3 files (happy path end-to-end)

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Step 1 | Open KPI → New, read orientation | 5-step stepper at top. Step 1 highlighted. Orientation content unchanged | | |
| ☐ | J1.2 | Step 2 | Fill in portco = "Aura MA", period = Quarter, as_of = Jun 2026. Click Next | Step 2 → Step 3 transition. Step 3 highlighted | | |
| ☐ | J1.3 | Step 3 (empty) | Arrive on Step 3 | "Upload KPIs" heading. Upload area with "Drop file here or click to browse". No validation content. File count shows "0 files" | | |
| ☐ | J1.4 | Step 3 (1st file) | Upload Income_Statement.xlsx | File row appears: position 1, filename, remove button. File count: "1 file attached". No reorder arrows (only 1 file) | | |
| ☐ | J1.5 | Step 3 (2nd file) | Upload Balance_Sheet.xlsx | Second file row: position 2. Reorder arrows now visible on both files. File count: "2 files attached" | | |
| ☐ | J1.6 | Step 3 (3rd file) | Upload Cash_Flow.xlsx | Three file rows. Reorder arrows. File count: "3 files attached". Tooltip visible on hover near heading | | |
| ☐ | J1.7 | Step 3 → Step 4 | Click Next | Transition to Step 4. Spinner appears: "Validating your workbooks..." | | |
| ☐ | J1.8 | Step 4 (results) | Wait for validation | Consolidated results: all KPIs from 3 files shown. Periods from all files listed. Dedup warning for Revenue (found in IS and CF). "How we read your file" table with Source file column. XLSX preview with 3 file tabs | | |
| ☐ | J1.9 | Step 4 (acknowledge) | Acknowledge any warnings | All warnings checked. Next button enabled | | |
| ☐ | J1.10 | Step 5 | Click Next to Step 5 | Additional Details: custom fields, notes. Save Draft and Submit Report buttons visible | | |
| ☐ | J1.11 | Submit | Click Submit Report | Success. KPIs imported. Redirect to report show page or listing | | |

### Journey 2 — Re-upload after full rejection (Situation 1 from proposal)

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J2.1 | KPI data grid | View staged KPIs for a report with no approved KPIs | All KPIs shown as staged (unapproved) | | |
| ☐ | J2.2 | Reject all | Actions → Reject all staged → Confirm | All staged KPIs removed. Report auto-deleted. Report disappears from listing | | |
| ☐ | J2.3 | New report | KPI → New, same portco + period | No "already exists" error. New form opens cleanly | | |
| ☐ | J2.4 | Upload correct files | Upload the correct files, validate, submit | Report created successfully with correct KPIs | | |

### Journey 3 — Re-upload after partial rejection (Situation 2 from proposal)

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J3.1 | KPI data grid | Approve 5 KPIs, reject 3 KPIs | 5 approved, 3 rejected. Report stays (approved KPIs linked) | | |
| ☐ | J3.2 | Edit report | Click Edit on the report (hover shows tooltip) | 5-step wizard opens with existing files on Step 3 | | |
| ☐ | J3.3 | Upload revised file | Upload corrected file on Step 3 | Warning popup appears: "KPIs will be re-extracted..." Confirm → file added | | |
| ☐ | J3.4 | Save | Navigate to Step 5, Save | Report saved. Auto-refresh triggers. KPIs re-extracted. Revised values appear as staged for approval | | |
| ☐ | J3.5 | Verify | Check KPI data grid | 5 previously approved KPIs still approved (if values unchanged). New/revised values shown as staged | | |

---

## Regression Scenarios

| ☐ | ID | What to check | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | R1 | Single-file reports display correctly | 1. Open an existing single-file KPI report's edit page | File shown in list. 5-step wizard works. Validation on Step 4 shows single-file results. No multi-file UI clutter (no outer file tabs, no Source file column) | | |
| ☐ | R2 | Single-file validation panel | 1. Create new report 2. Upload 1 file 3. Navigate to Step 4 | Validation panel matches pre-enhancement behavior for single files. No "Source file" column in "How we read your file" table | | |
| ☐ | R3 | Import job — single file | 1. Submit a single-file report | Import completes normally. KPIs staged as expected. No errors in Sidekiq logs | | |
| ☐ | R4 | Existing approved KPIs untouched | 1. Check a portco with approved KPIs from a previous period 2. Create a new report for a different period | Existing approved KPIs for other periods are completely unaffected | | |
| ☐ | R5 | Reject individual KPIs (not bulk) | 1. Stage KPIs via upload 2. Reject 2 out of 10 individually | Only the 2 selected are rejected. Other 8 unchanged. Report not deleted (8 staged remain) | | |
| ☐ | R6 | File reorder on New page | 1. Create new report 2. Upload 3 files 3. Reorder to 3-1-2 4. Submit | Files processed in order 3-1-2. Last-file-wins dedup respects the new order | | |
| ☐ | R7 | File reorder on Edit page | 1. Open existing report Edit 2. Reorder files 3. Save | New order persisted. No errors | | |
| ☐ | R8 | Draft save and resume | 1. Upload 3 files 2. Save as Draft 3. Close browser 4. Reopen report | All 3 files present in saved order. Can resume from Step 3 | | |

---

## Cross-cutting Checks

| ☐ | ID | Category | What to check | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | C1 | Navigation | Browser back button on Step 4 | 1. Navigate to Step 4 2. Press browser Back | Returns to Step 3 (not to a different page). Files still visible | | |
| ☐ | C2 | Navigation | Direct URL to Step 4 | 1. Copy URL while on Step 4 2. Open in new tab | Page loads. If files exist, validation triggers. If no files, redirected to Step 3 | | |
| ☐ | C3 | Performance | Validation with 10 files | 1. Upload 10 files 2. Navigate to Step 4 | Validation completes within reasonable time (< 30 seconds). No timeout. Results display correctly | | |
| ☐ | C4 | Responsive | Mobile width — Step 3 | 1. Open Step 3 on 375px width | File list usable. Upload widget works. Reorder arrows accessible. Remove buttons reachable | | |
| ☐ | C5 | Responsive | Mobile width — Step 4 | 1. Open Step 4 on 375px width | Validation panel readable. File tabs scroll horizontally. "How we read your file" table scrolls horizontally | | |
| ☐ | C6 | Email | Import notification after multi-file submit | 1. Submit 3-file report 2. Check email | Email received with correct KPI counts. Mentions all files processed | | |
| ☐ | C7 | Tenant isolation | Other entity cannot trigger reject-delete | 1. As Entity B user, try to reject KPIs on Entity A's report | 403 Forbidden. No KPIs affected. No reports deleted | | |
| ☐ | C8 | Concurrency | Two users editing same report | 1. User A and User B both open Edit for same report 2. User A removes a file and saves 3. User B adds a file and saves | No crash. Second save reflects correct state (both changes applied, or last-write-wins with no data corruption) | | |
| ☐ | C9 | Audit trail | Auto-delete logged | 1. Trigger auto-delete via reject-all (H7.1) 2. Check audit log / activity feed | Report deletion is logged with reason "auto-deleted after all staged KPIs rejected" or similar | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
