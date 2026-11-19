# KPI Multi-File Upload — Enhancements & Bug Fixes

> **Status:** Proposed
> **Parent feature:** `openspec/changes/kpi-multi-file-upload/`
> **Branch:** `feature/kpi-multi-file-upload`
> **Date:** 2026-11-19

## Context

The KPI multi-file upload feature was deployed to staging on the `staging-kpi-combined` branch. During local testing and a product review call, several UX issues, bugs, and new requirements were identified. This document captures those findings and the agreed-upon solutions.

The original multi-file upload openspec docs (`proposal.md`, `design.md`, `lld.md`) describe what was built. This enhancement proposal covers what needs to change.

---

## 1. Wizard Step Split — Upload vs Validate

### Problem
Step 3 ("Upload & Validate") combines file management and validation in a single step. When multiple files are uploaded, the validation panel is hard to read — the user sees file rows, the upload widget, the workbook check, the XLSX preview, and the KPI summary all in one long scrollable area. It's not clear what belongs to which file.

### Decision
Split Step 3 into two separate steps, making the wizard 5 steps total:

| Step | Name | Purpose |
|------|------|---------|
| 1 | What to Expect | Orientation (unchanged) |
| 2 | Report Details | Portfolio company, period, date (unchanged) |
| 3 | **Upload KPIs** | File management only — upload, remove, reorder files |
| 4 | **Validate KPIs** | Consolidated workbook check, KPI summary, XLSX preview |
| 5 | Additional Details | Custom fields, notes, submit (was Step 4) |

### Behavior
- **Step 3 (Upload):** Shows the file list, Uppy upload widget, file count indicator, reorder arrows, remove buttons. No validation panel, no XLSX preview. User can upload all files at once or one by one from different folders.
- **Step 4 (Validate):** On entering this step, the system auto-triggers consolidated validation across all uploaded files. Shows the workbook check results, KPI found/missing summary, period detection, "How we read your file" table, and XLSX preview with file tabs. User must acknowledge warnings before proceeding.
- Moving from Step 3 → Step 4 triggers validation. Moving back from Step 4 → Step 3 to add/remove files is allowed; returning to Step 4 re-triggers validation.

---

## 2. Consolidated Workbook Summary Across All Files

### Problem
The validation panel currently shows KPIs from only the first uploaded file. If a user uploads income statement + balance sheet + cash flow, the summary shows only balance sheet KPIs (or whichever file is first). Income statement and cash flow KPIs appear as missing (✗) even though they were uploaded.

### Decision
The validation panel must consolidate data from ALL uploaded files into a single unified view:

- **KPI found/missing badges:** Merged across all files. If Revenue is in the income statement file and Cash is in the balance sheet file, both show as found (✓).
- **Period detection:** Consolidated across all files. If income statement has quarterly periods and balance sheet has yearly periods, both are shown in the "periods found" section.
- **"How we read your file" table:** Shows all KPIs from all files in one table. Add a "Source file" column so the user knows which file each KPI was read from.
- **Errors and warnings:** Merged across all files. Each error/warning prefixed with the source filename for clarity.

### Why
The current per-file display is misleading — it shows ✗ for KPIs that exist in other files, making the user think their upload is incomplete when it's actually correct.

---

## 3. XLSX Preview — File Tabs + Sheet Sub-tabs

### Problem
The raw XLSX preview at the bottom of the validation step shows only the last uploaded file. Previous files are overwritten in the preview.

### Decision
Show a two-level tab structure:
- **Outer tabs:** One per uploaded file (e.g., "income_statement.xlsx", "balance_sheet.xlsx", "cashflow.xlsx")
- **Inner tabs:** One per sheet within the selected file (e.g., "Sheet1", "Summary", "Details")

The first file is selected by default. Switching outer tabs shows that file's sheets.

---

## 4. Arrow Reorder Tooltip

### Problem
The up/down arrows for file reordering are present but users don't understand their purpose — specifically, that reordering affects which file's value wins when duplicate KPIs are found across files.

### Decision
Add a help text / tooltip to the reorder area: *"In case of duplicate KPIs across files, the first file's value will be used."*

This can be an info icon (ℹ️) next to the "KPI Workbook Files" heading, or a hover tooltip on the arrow buttons themselves.

---

## 5. Edit Page — Cannot Remove Files (Bug)

### Problem
On the Edit page (persisted report), clicking the ✗ button to remove a file doesn't work. A JavaScript error prevents the removal.

### Root Cause
To be investigated — likely a Turbo Stream response issue in `removeFileServer()` within `kpi_multi_upload_controller.js`, or a missing CSRF token in the DELETE request to `remove_kpi_file`.

### Fix
Debug the JS error, fix the Turbo Stream response or request configuration. Ensure the file row is removed from the DOM and the file count indicator updates.

---

## 6. Edit Page — Save Error After File Manipulation (Bug)

### Problem
After attempting to add or remove files on the Edit page, clicking Save/Next produces an error. The error goes away only after a full page refresh.

### Root Cause
To be investigated — likely stale form state after Turbo Stream updates (hidden fields out of sync with DOM), or the old single-file `documents_attributes` path conflicting with the new multi-file path.

### Fix
Debug the error, ensure form state is consistent after add/remove/reorder operations. The `clearUppyResult()` method in the Stimulus controller may need to be called more aggressively after server-side operations.

---

## 7. Auto-Delete KPI Report on "Reject All Staged" (No Approved KPIs)

### Problem
When a reviewer rejects all staged KPIs and no approved KPIs exist on the report, the KPI report shell stays. The user then tries to create a new report for the same period but is blocked by "a KPI report for this period already exists." They're forced through the Edit route, which is confusing.

### Decision
When "Reject all staged" is triggered and the resulting state is:
- **Zero approved KPIs** AND **zero staged KPIs** remaining on the report → **auto-delete the KPI report** (and its associated documents/files)
- The user can then create a fresh report via the New route

### Why
If nothing of value exists on the report (no approved, no staged), keeping the empty shell just blocks the user. Deleting it gives them a clean slate.

### Edge Cases
- If some approved KPIs exist (even from a previous upload cycle), the report must NOT be deleted — only the staged ones are removed.
- The auto-delete should happen synchronously after the reject action, not in a background job.

---

## 8. Edit Page — Warning Popup on Revised File Upload

### Problem
When a user uploads a revised file on the Edit page (replacing a file that was previously processed), there's no indication of what will happen to existing KPIs.

### Decision
When a file is uploaded or replaced on the Edit page, show a confirmation popup:

> **"KPIs will be re-extracted. Where approved KPIs exist, a revised value will show up as staged, requiring your approval."**

The user must confirm to proceed. This sets expectations that:
- The import will re-run
- Existing approved values won't be silently overwritten — revised values appear as staged

---

## 9. Auto-Refresh After Saving Revised Files via Edit

### Problem
Currently, after editing a report and saving new/revised files, the user must navigate back to the KPI listing page and manually click "Refresh" to trigger re-extraction. This is 3-4 extra clicks with no guidance.

### Decision
When the KPI report is saved via the Edit route and **the uploaded files have changed** (files added, removed, or replaced):
- Automatically trigger `ImportKpiWorkbookJob` (the same job that "Refresh" triggers)
- No manual Refresh click needed

### The Refresh Button Stays
The manual "Refresh" button on the KPI listing page should remain. It's needed when:
- KPI mappings change (admin adds a new mapping that should be pulled from the same file)
- The user wants to force a re-extraction without re-uploading

---

## 10. Edit Button Info Tooltip on KPI Listing Page

### Problem
The Edit button on the KPI listing page doesn't explain what editing a KPI report does, especially in the context of re-uploading files.

### Decision
Add a hover tooltip on the Edit button (similar to what Refresh currently has):

> **"Use this to edit report period, date of file. On saving new KPI file(s), KPIs will be re-extracted and staged for approval."**

---

## 11. Overwrite Logic for Duplicate Period Reports

### Problem
When a user tries to create a new KPI report for a period that already has a report, the system blocks with "a KPI report for this period already exists" — regardless of whether the existing report has approved KPIs or not.

### Decision
The behavior should depend on the state of existing KPIs:

| Existing Report State | Action |
|----------------------|--------|
| No approved KPIs (all rejected or empty) | Silent overwrite — delete old report, create new one |
| Has approved KPIs | Show warning: *"Approved KPIs exist for this period. Creating a new report will stage revised values alongside existing approved values."* User must confirm to proceed. |

### Why
An empty/rejected report shouldn't block a fresh upload. But when approved data exists, the user needs to know their action will affect live data.

---

## Implementation Priority

| Priority | Item | Type | Effort |
|----------|------|------|--------|
| P0 | #2 Consolidated workbook summary | UX fix | Medium |
| P0 | #1 Wizard step split (Upload vs Validate) | UX restructure | Medium |
| P0 | #5 Edit page: can't remove files | Bug fix | Small |
| P0 | #6 Edit page: save error | Bug fix | Small |
| P1 | #7 Auto-delete report on reject-all | New behavior | Medium |
| P1 | #9 Auto-refresh after edit save | New behavior | Medium |
| P1 | #3 XLSX preview file tabs | UX improvement | Medium |
| P1 | #11 Overwrite logic for duplicate periods | New behavior | Medium |
| P2 | #8 Warning popup on revised file upload | UX improvement | Small |
| P2 | #10 Edit button info tooltip | UX improvement | Small |
| P2 | #4 Arrow reorder tooltip | UX improvement | Small |

---

## Open Questions

1. **Incremental vs batch validation on New page:** Should validation run after each file is added (cumulative), or only when the user moves to Step 4 (Validate)? Current recommendation: batch (on entering Step 4).
2. **Exact overwrite confirmation UX:** When approved KPIs exist and the user creates a new report for the same period — should it be a modal confirmation, an inline warning, or a separate acknowledgement step?
