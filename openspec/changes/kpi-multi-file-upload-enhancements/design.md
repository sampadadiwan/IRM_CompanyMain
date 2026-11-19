# KPI Multi-File Upload Enhancements — Technical Design

> **Audience:** Engineering team
> **Parent design:** `openspec/changes/kpi-multi-file-upload/design.md`
> **Companion:** [Proposal](proposal.md)

> This document describes HOW the 11 enhancement items from the proposal will be built on top
> of the existing multi-file upload implementation. It references the original design's box
> numbering (①–⑥) where changes touch existing components.

---

## Contents

- [1. Architecture Overview](#1-architecture-overview)
- [2. Change Map](#2-change-map)
- [3. Detailed Design per Item](#3-detailed-design-per-item)
  - [Item 1: Wizard Step Split](#item-1-wizard-step-split)
  - [Item 2: Consolidated Workbook Summary](#item-2-consolidated-workbook-summary)
  - [Item 3: XLSX Preview File Tabs](#item-3-xlsx-preview-file-tabs)
  - [Item 4: Arrow Reorder Tooltip](#item-4-arrow-reorder-tooltip)
  - [Items 5–6: Edit Page Bugs](#items-5-6-edit-page-bugs)
  - [Item 7: Auto-Delete Report on Reject-All](#item-7-auto-delete-report-on-reject-all)
  - [Item 8: Warning Popup on Revised File Upload](#item-8-warning-popup-on-revised-file-upload)
  - [Item 9: Auto-Refresh After Edit Save](#item-9-auto-refresh-after-edit-save)
  - [Item 10: Edit Button Info Tooltip](#item-10-edit-button-info-tooltip)
  - [Item 11: Overwrite Logic for Duplicate Periods](#item-11-overwrite-logic-for-duplicate-periods)
- [4. Design Decisions](#4-design-decisions)
- [5. Cross-Cutting Concerns](#5-cross-cutting-concerns)

---

## 1. Architecture Overview

The existing multi-file upload feature follows this flow (from the original design):

```mermaid
flowchart LR
    W["① Upload widget"] --> FL["② File list"]
    FL --> PV["③ Per-file validation"]
    PV --> DD["④ Cross-file dedup"]
    DD --> AP["⑤ Aggregate panel"]
    FL --> IJ["⑥ Import job"]
```

The enhancements modify or extend these boxes as follows:

```mermaid
flowchart LR
    W["① Upload widget<br/>(Step 3 — Upload)"]
    FL["② File list<br/>(Step 3 — Upload)"]
    CV["③' Consolidated validation<br/>(Step 4 — Validate)<br/>CHANGED: merged across files"]
    AP["⑤' Consolidated panel<br/>(Step 4 — Validate)<br/>CHANGED: single unified view"]
    FT["NEW: XLSX file tabs<br/>(Step 4 — Validate)"]
    IJ["⑥ Import job<br/>(unchanged)"]
    AR["NEW: Auto-refresh<br/>on edit save"]
    AD["NEW: Auto-delete<br/>on reject-all"]

    W --> FL
    FL -- "Step 3→4 transition" --> CV
    CV --> AP
    AP --> FT
    FL -- "form submit" --> IJ
    IJ -. "edit save with file changes" .-> AR
    AD -. "reject all staged, 0 approved" .-> FL
```

Key architectural change: **③ Per-file validation** and **④ Cross-file dedup** are merged into a single **③' Consolidated validation** step. The `KpiUploadValidate#run_all_readers` method already loops over files and builds per-file verdicts — the change is in how the verdict is **presented** (one consolidated view instead of per-file accordion cards) and **when it runs** (on Step 3→4 transition, not after each upload).

---

## 2. Change Map

| Item | Layer | Files to Modify |
|------|-------|-----------------|
| #1 Wizard step split | View | `app/packs/startups/kpis/views/kpi_reports/_form.html.erb` |
| #2 Consolidated summary | Service + View | `app/packs/startups/kpis/services/kpi_upload_validate.rb`, `app/packs/startups/kpis/views/kpi_reports/_validation_panel.html.erb` |
| #3 XLSX preview tabs | View + JS | `app/packs/startups/kpis/views/kpi_reports/_xlsx_preview.html.erb`, `app/javascript/controllers/xlsx_preview_controller.js` |
| #4 Reorder tooltip | View | `app/packs/startups/kpis/views/kpi_reports/_kpi_file_list.html.erb` |
| #5 Edit remove bug | JS | `app/javascript/controllers/kpi_multi_upload_controller.js` (investigate `removeFileServer`) |
| #6 Edit save error | JS + Controller | `app/javascript/controllers/kpi_multi_upload_controller.js`, `app/packs/startups/kpis/controllers/kpi_reports_controller.rb` (investigate form state) |
| #7 Auto-delete on reject | Controller | `app/packs/startups/kpis/controllers/kpis_controller.rb` (`approve_all` with `reject: true`), `app/packs/startups/kpis/models/kpi_report.rb` |
| #8 Warning popup | JS | `app/javascript/controllers/kpi_multi_upload_controller.js` (`addFileServer`) |
| #9 Auto-refresh on edit | Controller | `app/packs/startups/kpis/controllers/kpi_reports_controller.rb` (`update` action) |
| #10 Edit button tooltip | View | `app/packs/startups/kpis/views/kpi_reports/` (listing page partial with Edit button) |
| #11 Overwrite logic | Controller + Model | `app/packs/startups/kpis/controllers/kpi_reports_controller.rb` (`create`), `app/packs/startups/kpis/models/kpi_report.rb` |

---

## 3. Detailed Design per Item

### Item 1: Wizard Step Split

**Current state:** `_form.html.erb` has 4 steps (`#step-1` through `#step-4`). Step 3 (`#step-3`) contains both the file list partial (`_kpi_file_list`) and the validation/preview partial (`_xlsx_preview`).

**Change:** Split `#step-3` into two div sections and add a new `#step-5`:

| New Step | div id | Card header | Content |
|----------|--------|-------------|---------|
| 3 | `#step-3` | "3. Upload KPIs" | `_kpi_file_list` partial, `upload_new_kpis` checkbox, file format hint |
| 4 | `#step-4` | "4. Validate KPIs" | `_xlsx_preview` partial (which renders `_validation_panel` inside it) |
| 5 | `#step-5` | "5. Additional Details" | Custom fields, notes, save/submit buttons (currently in `#step-4`) |

**Wizard step header changes** in the `.stepwizard-row`:
- Step 3 label: "Upload" (was "Upload & Validate")
- Step 4 label: "Validate" (new)
- Step 5 label: "Additional Details" (was Step 4)

The Step 1 "How this works" orientation cards also need updating from 4 steps to 5 steps.

**Validation trigger on Step 3→4 transition:** The `wizard` Stimulus controller fires `nextBtn` clicks. When the user moves from Step 3 to Step 4, the system should auto-trigger consolidated validation. Two approaches:

- **Option A (recommended):** Add a `data-action="wizard:step-change->kpi-xlsx-report#onStepEnter"` event. When the target step is `#step-4`, the `kpi-xlsx-report` controller calls `recheck()` with `validate_all=true`.
- **Option B:** Intercept the Next button click on Step 3 specifically and trigger validation before showing Step 4.

Option A is cleaner because it also handles the case where the user navigates back to Step 3 and then forward again.

**New page (unpersisted report):** On the New page, files are collected client-side in hidden fields. When transitioning to Step 4, all cached Shrine JSONs need to be sent for validation. The `kpi-xlsx-report` controller's `appendFormContext()` already appends form context for the New page — extend it to also append all `kpi_file_data[]` hidden field values so the server can validate multiple files from cache.

The `KpiUploadValidate` service needs a new mode: accept an array of `file_data` Shrine JSONs (not just one), loop over them, and return a consolidated verdict. This parallels `validate_all` but uses cached files instead of persisted Documents.

**Edit page (persisted report):** On the Edit page, files are already persisted as Documents. The Step 3→4 transition triggers `validate_all=true` which loops over `kpi_report.kpi_files` as it does today.

---

### Item 2: Consolidated Workbook Summary

**Current state:** `KpiUploadValidate#run_all_readers` already loops over files and builds per-file verdicts keyed by document id in `verdict['files']`. But `_validation_panel.html.erb` reads from the top-level verdict keys (`verdict['errors']`, `verdict['summary']`, `verdict['cells']`) — the single-file format.

**Change — Service layer:** `run_all_readers` currently returns:
```
{ 'files' => { doc_id => per_file_verdict }, 'aggregate' => { 'ok', 'file_count', ... } }
```

Enhance it to also merge per-file verdicts into top-level consolidated keys that `_validation_panel.html.erb` already reads:

- **`verdict['errors']`** — concatenate all per-file errors, prefixing each message with the source filename: `"[balance_sheet.xlsx] No header row found"`
- **`verdict['warnings']`** — concatenate all per-file warnings, prefixed with source filename
- **`verdict['summary']`** — merge across files:
  - `kpis_found`: union of all per-file `kpis_found` arrays (deduplicated by name)
  - `kpis_missing`: intersection — only KPIs missing from ALL files
  - `kpis_expected`: unchanged (from portfolio company mappings)
  - `periods_found`: union of all per-file `periods_found` arrays (deduplicated)
  - `requested_period`: merge `present` = true if ANY file has the requested period; `kpis_filled` = sum across files
  - `file_name`: show "3 files" (count) instead of a single filename
- **`verdict['cells']`** — concatenate all per-file cells arrays, adding a `source_file` key to each cell hash with the filename
- **`verdict['ok']`** — true only if ALL files are ok

**Change — View layer:** `_validation_panel.html.erb` reads the top-level keys and needs minimal changes:

- The "How we read your file" table: add a **"Source"** column header after "KPI", showing `c['source_file']` (the filename of the file this cell came from). For single-file backward compat, show nothing if `source_file` is absent.
- The file name display line: show `verdict['summary']['file_name']` as-is (service sets "3 files" for multi, filename for single).
- Everything else (errors, warnings, KPI found/missing badges, periods) already reads from the same top-level keys and works without change.

**Backward compatibility:** Single-file validation (not `validate_all`) continues to return the existing flat verdict format — `_validation_panel.html.erb` handles both.

---

### Item 3: XLSX Preview File Tabs

**Current state:** `_xlsx_preview.html.erb` renders a single `xlsx-preview` Stimulus controller that displays one file's sheets. The `xlsx_preview_controller.js` listens for `upload:complete` and reads the file client-side using SheetJS (or similar) to display sheet tabs.

**Change — View:** Wrap the existing `xlsx-preview` div in an outer container. When multiple files exist, render file-level tabs (Bootstrap nav-tabs) above, one per file. Each tab's click loads that file's sheets into the existing preview area.

**Change — JS (`xlsx_preview_controller.js`):** 

- On consolidated validation (Step 4), the server response should include file metadata (filename + download URL for each document). The controller renders outer tabs from this metadata.
- When an outer tab is clicked, the controller fetches or displays that file's sheets in the existing inner preview area.
- For the New page, the client already has the files in memory (from Uppy upload) — the controller can read sheets directly from each cached file.
- First file is selected by default.

**Outer tab rendering:**
```
[income_statement.xlsx] [balance_sheet.xlsx] [cashflow.xlsx]   ← file tabs
  [Sheet1] [Summary]                                           ← sheet tabs (for selected file)
  ┌─────────────────────────────────────────────────┐
  │  A        B           C          D              │
  │  Revenue  1,234,567   1,345,678  1,456,789      │
  │  ...                                            │
  └─────────────────────────────────────────────────┘
```

---

### Item 4: Arrow Reorder Tooltip

**Current state:** `_kpi_file_list.html.erb` shows "KPI Workbook Files" heading with a file count indicator. No tooltip explains what reordering does.

**Change:** Add an info icon with a Bootstrap tooltip next to the heading:

In `_kpi_file_list.html.erb`, modify the heading line to include:
```
<span class="fw-bold">KPI Workbook Files</span>
<i class="ti ti-info-circle text-muted ms-1" data-bs-toggle="tooltip"
   title="In case of duplicate KPIs across files, the first file's value will be used."></i>
```

---

### Items 5–6: Edit Page Bugs

These are bugs that need investigation on the running application. The design describes what to look for.

**Bug #5 — Cannot remove files on Edit page:**

The `removeFileServer()` method in `kpi_multi_upload_controller.js` (line 175) sends a DELETE to `remove_kpi_file` with `document_id` as a query parameter. The controller action (`kpi_reports_controller.rb` line 322) looks up the document and destroys it, returning a Turbo Stream response.

**Investigation checklist:**
1. Check browser console for JS errors when clicking ✗ — is `removeFileServer` called at all?
2. Verify the `data-document-id` attribute is set on the remove button in `_kpi_file_row.html.erb` for persisted documents
3. Check if the DELETE request reaches the server (network tab) — look for 422/500 errors
4. Verify CSRF token is included in the DELETE request (the `fetchWithCSRF` method handles this)
5. Check if Turbo Stream response `turbo_stream.remove("kpi_file_row_#{document_id}")` matches the actual DOM id of the row

**Bug #6 — Save error after file manipulation on Edit page:**

After adding/removing files via Turbo Stream, the main form's hidden fields may be out of sync. The old single-file path (`documents_attributes`) may still be populated.

**Investigation checklist:**
1. After adding a file via Turbo Stream, inspect the form's hidden fields — is `kpi_report[documents_attributes]` still populated with stale data?
2. Check if `clearUppyResult()` is called after `addFileServer()` succeeds — it is (line 120 triggers `validateAll()` but `clearUppyResult()` only runs in `addFileClient`)
3. **Likely root cause:** `addFileServer()` does NOT call `clearUppyResult()`. The Uppy widget's hidden result field still contains the last uploaded file's Shrine JSON, so when the form submits, it tries to create a document via `documents_attributes` AND the file was already created server-side by `add_kpi_file` — resulting in a duplicate or conflict.
4. **Fix:** Call `this.clearUppyResult()` at the end of `addFileServer()` after the Turbo Stream renders.

---

### Item 7: Auto-Delete Report on Reject-All

**Current state:** The "Reject all staged" action lives in `KpisController#approve_all` (`app/packs/startups/kpis/controllers/kpis_controller.rb`). When `params[:reject] == 'true'`, it loops over all unapproved KPIs for the portfolio company + entity and destroys them (line 186–191).

This is a bulk action scoped to portfolio_company + entity, not to a specific KPI report. After rejection, the KPI report remains with zero KPIs.

**Change:** After the reject loop completes, check if any KPI reports for the same portfolio company + entity are now empty (zero approved + zero unapproved KPIs). If so, auto-delete those reports.

```
# In KpisController#approve_all, after the reject loop:
if params[:reject] == 'true'
  # ... existing reject loop ...
  
  # Auto-delete empty KPI reports (no approved, no staged KPIs remaining)
  KpiReport.where(portfolio_company_id:, entity_id:)
           .left_joins(:kpis)
           .group(:id)
           .having('COUNT(kpis.id) = 0')
           .find_each(&:destroy!)
end
```

**Safety:** The query only deletes reports with truly zero KPIs (not just zero unapproved). Reports with any approved KPIs are untouched.

**Associated cleanup:** `KpiReport` has `has_many :kpis, dependent: :destroy` and `has_many :import_uploads, dependent: :destroy`, so destroying the report cascades to documents and KPIs.

---

### Item 8: Warning Popup on Revised File Upload

**Current state:** `kpi_multi_upload_controller.js` `addFileServer()` immediately POSTs the file without any confirmation.

**Change:** In `addFileServer()`, before the POST, check if the report has existing KPIs (approved or staged). If so, show a `confirm()` dialog:

```js
async addFileServer(uploadedData) {
  // Check if report has existing KPIs that may be affected
  if (this.hasExistingKpisValue) {
    const confirmed = confirm(
      "KPIs will be re-extracted. Where approved KPIs exist, " +
      "a revised value will show up as staged, requiring your approval."
    );
    if (!confirmed) return;
  }
  // ... existing POST logic ...
}
```

Add a new Stimulus value `hasExistingKpis` (Boolean) set from the view based on whether the report has any KPIs. The view can check `kpi_report.kpis.exists?` and pass it as `data-kpi-multi-upload-has-existing-kpis-value`.

---

### Item 9: Auto-Refresh After Edit Save

**Current state:** `KpiReportsController#update` saves the report. The `after_commit :import_kpis` callback on `KpiReport` checks `upload_new_kpis` to decide whether to enqueue `ImportKpiWorkbookJob`. On the Edit page, this is controlled by the "Upload new KPIs" checkbox.

For multi-file uploads, files are managed via `add_kpi_file`/`remove_kpi_file` endpoints BEFORE the form submit. So by the time `update` is called, the files have already changed but `upload_new_kpis` may not be set.

**Change:** In the `update` action, detect whether KPI files changed since the last import and auto-trigger re-extraction:

1. **Track file changes:** Before updating, snapshot the current file fingerprint (document ids + file checksums or updated_at timestamps). After update, compare. If different, the files changed.

2. **Simpler approach (recommended):** When the update includes file changes via `add_kpi_file`/`remove_kpi_file` (which happen as separate requests before update), those endpoints can set a flag on the report — e.g., `kpi_report.update_column(:files_changed_since_import, true)`. The `update` action checks this flag and auto-enqueues `ImportKpiWorkbookJob` if set, then clears it.

3. **Simplest approach:** Always set `upload_new_kpis = true` in the `update` action when multi-file mode is active (report has `kpi_files.any?`). The `after_commit :import_kpis` callback will then always re-import. This is safe because the import is idempotent (unapproved KPIs are overwritten).

**Recommended: Approach 3** — it's the simplest and aligns with the existing `refresh_import` action behavior. The `update` action in `kpi_reports_controller.rb` would add:

```ruby
# Auto-refresh KPIs when multi-file report is saved via Edit
# (files may have been added/removed/reordered via add_kpi_file/remove_kpi_file)
merged[:upload_new_kpis] = 'true' if @kpi_report.kpi_files.any?
```

---

### Item 10: Edit Button Info Tooltip

**Current state:** The KPI listing page renders action buttons (Analyze, Edit, Refresh, Delete, Close report) for each KPI report.

**Change:** Add a `title` attribute (Bootstrap tooltip) to the Edit button:

```
title="Use this to edit report period, date of file. On saving new KPI file(s), KPIs will be re-extracted and staged for approval."
```

The exact partial that renders this button needs to be identified — likely in the KPI report show page or the AG Grid actions column. The tooltip should be added with `data-bs-toggle="tooltip"` for Bootstrap initialization.

---

### Item 11: Overwrite Logic for Duplicate Period Reports

**Current state:** `KpiReport` has a uniqueness validation on `[portfolio_company_id, as_of, period, tag_list, entity_id]` (or similar). The `create` action in `kpi_reports_controller.rb` saves the new report, and if validation fails, the user sees "has already been taken."

**Change:** Before creating, check for an existing report with the same period:

```ruby
# In KpiReportsController#create, before @kpi_report.save:
existing = KpiReport.where(
  portfolio_company_id: @kpi_report.portfolio_company_id,
  as_of: @kpi_report.as_of,
  period: @kpi_report.period,
  entity_id: @kpi_report.entity_id
).first

if existing
  has_approved = existing.kpis.approved.exists?
  if has_approved
    # Block with confirmation (handled via JS confirm on form submit — see below)
    # If user has not confirmed, show warning and return
  else
    # Silent overwrite: destroy old report, proceed with new one
    existing.destroy!
  end
end
```

**Confirmation flow for approved KPIs:** The confirmation needs to happen before the form submits. Add a hidden field `overwrite_confirmed` and a JS check:

1. The `create` action checks for existing reports with approved KPIs
2. If found and `params[:overwrite_confirmed]` is not set, respond with a Turbo Stream or redirect that shows a warning: "Approved KPIs exist for this period..."
3. The user confirms, the form resubmits with `overwrite_confirmed=true`
4. On second pass, the existing report is destroyed and the new one is created

---

## 4. Design Decisions

| ID | Decision | Rationale |
|----|----------|-----------|
| D8 | Batch validation on Step 3→4 (not incremental per upload) | Simpler — no partial consolidated views mid-upload. User adds all files, then validates once. Aligns with the step split UX. |
| D9 | Merge per-file verdicts into top-level keys in the service | `_validation_panel.html.erb` already reads top-level keys — merging in the service avoids view changes. Single-file format is preserved for backward compat. |
| D10 | Auto-delete empty reports on reject-all (not on individual reject) | Individual reject may leave other staged KPIs. Only the bulk "reject all" action can leave a report truly empty. The check runs after the loop. |
| D11 | Auto-refresh via `upload_new_kpis = true` on update | Simplest approach — reuses existing `after_commit :import_kpis` callback. Import is idempotent (overwrites unapproved). No new flags or columns needed. |
| D12 | `confirm()` dialog for warning popup (not a modal) | A native `confirm()` is simpler and blocks execution. A Bootstrap modal would require more wiring for a one-time confirmation. |
| D13 | Silent overwrite for empty reports; block+confirm for reports with approved KPIs | An empty report is just a shell — no data loss. But approved KPIs represent reviewed data, so the user must acknowledge the impact. |
| D14 | "Source" column in the "How we read your file" table | Knowing which file a KPI came from is essential for debugging multi-file uploads. It's a new column, not a replacement. |
| D15 | XLSX preview: file-level tabs above sheet-level tabs | Two-level tabs are more scannable than a flat list of "file: sheet" combinations. The first file is selected by default. |

---

## 5. Cross-Cutting Concerns

### Backward Compatibility

- **Single-file reports:** All changes must be backward compatible with existing single-file KPI reports. The `_validation_panel.html.erb` reads top-level verdict keys — single-file validation continues to set those directly. The "Source" column shows nothing when `source_file` is absent. XLSX preview shows no file tabs when only one file exists.
- **Legacy verdict format:** `_xlsx_preview.html.erb` already handles both `verdict['document_id']` (single-file) and `verdict['files']` (multi-file) formats. The view must continue to handle stored verdicts in the old format until all reports have been re-validated.

### Performance

- **Consolidated validation:** `run_all_readers` processes each file sequentially with its own `KpiWorkbookReader` instance. For 10 files, this could take 10x the single-file time. Files are typically small (a few sheets, dozens of KPIs), so this should remain under 10 seconds for most cases. If performance becomes an issue, files could be validated in parallel using `Parallel.map` or by enqueuing validation as a background job and polling for completion.
- **Step 3→4 transition:** Validation runs synchronously on the step transition. The existing spinner ("Checking your workbook…") already provides loading feedback.

### Security

- **File count limit:** `MAX_KPI_FILES` (10) is enforced server-side in `add_kpi_file` and client-side in the Stimulus controller. No change needed.
- **Document scoping:** `remove_kpi_file` and `reorder_kpi_files` scope lookups to `@kpi_report.documents.where(name: "KPIs")` — a user cannot reference another report's documents. No change needed.
- **Auto-delete safety:** The auto-delete on reject-all only destroys reports with zero KPIs. The `LEFT JOIN ... HAVING COUNT = 0` query guarantees no data loss.
- **Overwrite confirmation:** The overwrite logic checks for approved KPIs before destroying. The `overwrite_confirmed` parameter is a one-time flag, not a persistent setting.

### Testing

- Existing RSpec and Cucumber tests for single-file upload remain untouched and must pass.
- New tests needed for each item — see the QA checklist document.
