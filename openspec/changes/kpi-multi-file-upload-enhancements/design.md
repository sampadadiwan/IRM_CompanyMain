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

### Items 2 + 3: Tab-Per-File Validation Panel ✅ DONE (2026-11-20)

> **Supersedes** the original Item 2 (Consolidated Workbook Summary) and Item 3 (XLSX Preview File Tabs).
> The original design merged all files into one flat view with filename prefixes. After reviewing the actual UI,
> we decided a **tab-per-file** layout is cleaner — each file gets its own tab with its own warnings, KPIs,
> periods, and cells table. No filename prefixes needed; the tab tells you which file you're looking at.

> **⚠️ Dedup precedence correction (2026-11-20):** The import job (`ImportKpiWorkbookJob`) uses `find_or_initialize_by` and processes files in position order, so the **last file's value wins** for duplicate KPIs — not the first. All UI text, tooltips, and design references have been updated to reflect "last file wins" behavior.

**Implemented layout (2026-11-20):**

```
┌──────────────────────────────────────────────────────┐
│  Workbook check              0 errors  6 warnings    │
│  checked less than a minute ago                      │
│                                                      │
│  ┌────────────────────┬──────────────────────────┐   │
│  │ Balance_Sheet ⚠3   │ Cash_Flow_Statement ⚠2   │   │
│  ├────────────────────┴──────────────────────────┤   │
│  │                                               │   │
│  │  This report is for Mar 2026 (Quarter)        │   │
│  │  ✓ column present    KPIs filled: 4 of 12    │   │
│  │                                               │   │
│  │  ⚠ Please review and acknowledge:             │   │
│  │  ☑ Single period column — accepted...         │   │
│  │  ☑ Monthly columns instead of quarterly...    │   │
│  │  ☑ Also updates 1 other period...             │   │
│  │  [✓ Acknowledge all in this file]  (per-file) │   │
│  │                                               │   │
│  │  [▶ View raw file]  (collapsed by default)    │   │
│  │  ┌────── XLSX Preview (when expanded) ──────┐ │   │
│  │  │ [Sheet1] [Summary]                       │ │   │
│  │  │ ┌────────────────────────────────────┐   │ │   │
│  │  │ │ A       B          C               │   │ │   │
│  │  │ │ Revenue 1,234,567  ...             │   │ │   │
│  │  │ └────────────────────────────────────┘   │ │   │
│  │  └──────────────────────────────────────────┘ │   │
│  │                                               │   │
│  │  ┌─ KPI Coverage ────┐ ┌─ Periods ──────────┐│   │
│  │  │ ████████░░  8/12  │ │ ██████████░  5/6   ││   │
│  │  │ ✓ Revenue         │ │ ✓ Jun 2025 (Q)     ││   │
│  │  │ ✓ Cash & Cash Eq  │ │ ✓ Sep 2025 (Q)     ││   │
│  │  │ ✗ Net Profit      │ │ ✗ Dec 2025 (Q)     ││   │
│  │  └───────────────────┘ └────────────────────┘│   │
│  │                                               │   │
│  │  How we read your file                        │   │
│  │  ┌─────┬────────┬──────┬────────┐             │   │
│  │  │ KPI │ Period │ Cell │ Value  │             │   │
│  │  └─────┴────────┴──────┴────────┘             │   │
│  └───────────────────────────────────────────────┘   │
│                                                      │
│  ┌─ KPI Coverage (all files) ─┐ ┌─ Periods (all) ─┐ │
│  │ ██████████████████  12/12  │ │ ████████████ 6/6 │ │
│  │ ✓ Revenue  ✓ EBITDA  ...   │ │ ✓ Jun 2025 (Q)  │ │
│  └────────────────────────────┘ └──────────────────┘ │
│                                                      │
│  ☑ Acknowledge all warnings across all files (6/6)   │
└──────────────────────────────────────────────────────┘
```

**Key principles (implemented):**

1. **Each tab = one file.** Warnings, KPI coverage, periods, cells table, and XLSX preview are all scoped to that file. No filename prefixes anywhere inside a tab.
2. **Warnings live inside tabs with per-file acknowledge.** Each tab has per-warning checkboxes + an "Acknowledge all in this file" checkbox (shown when 2+ warnings).
3. **XLSX preview is collapsible inside each tab.** A "View raw file" button (Bootstrap collapse) keeps it compact by default. Each tab instantiates its own `xlsx-preview` controller using `data-xlsx-preview-url` (raw dataset attribute) and `data-xlsx-preview-filename`.
4. **KPI Coverage and Periods use progress bar + checklist cards.** Each file tab shows its own coverage (green progress bar at 100%, warning color otherwise). Checklist items use `ti-circle-check-filled` (found, green) and `ti-circle-x` (missing, red). Same design for aggregate cards below tabs.
5. **Summary section below tabs.** Aggregate KPI Coverage card, aggregate Periods card, and global "Acknowledge all warnings across all files" checkbox.
6. **Tab badges.** Each tab label shows error (red) and warning (yellow) count badges.
7. **Single file = no tabs.** When only one file, render the existing flat view (no tab bar). Backward compatible.
8. **First tab selected by default.**

**Implemented — Service layer (`kpi_upload_validate.rb`):**
- Added `build_merged_summary(file_verdicts, kpi_mappings)` private method
- Both `run_all_readers` and `run_all_readers_from_cache` produce `verdict['merged_summary']` and `verdict['ok']`
- Each file verdict includes `download_url` for per-tab XLSX preview (S3 presigned URL)

**Implemented — View layer:**
- `_validation_panel.html.erb` rewritten with three-branch rendering (blank / multi-file / single-file)
- `_validation_file_tab.html.erb` new partial for per-file tab content (locals: `file_verdict`, `kpi_report`, `required_mappings`, `tab_index`, `fmt`, `all_periods`)
- `_xlsx_preview.html.erb` conditionally hides global `#xlsx-preview` for multi-file verdicts
- `xlsx_preview_controller.js` prefers `dataset.xlsxPreviewFilename` for display name (fixes S3 presigned URL query params in filename)

**Implemented — Stimulus (`kpi_validation_panel_controller.js`):**
- `toggleFileAll(event)` — scoped to `.tab-pane` via `closest()`
- `refreshAckState()` — syncs per-file `[data-file-ack-all]` checkboxes (checked/indeterminate)
- `toggleGlobalXlsxPreview()` — hides `#xlsx-preview` when multi-file tabs exist

**Backward compatibility:** Single-file validation returns the existing flat verdict. The view checks `verdict['files']&.size.to_i > 1` to decide between tabbed and flat rendering.

---

### Item 4: Arrow Reorder Tooltip ✅ DONE

**Current state:** `_kpi_file_list.html.erb` shows "KPI Workbook Files" heading with a file count indicator. No tooltip explains what reordering does.

**Implemented (2026-11-20):** Instead of a separate info icon, Bootstrap tooltips were added directly to the move-up/move-down arrow buttons — both in server-rendered rows (`_kpi_file_row.html.erb`) and client-rendered rows (`kpi_multi_upload_controller.js`).

Tooltip text: "Move up/down — files lower in the list take precedence for duplicate KPIs"

Additionally, the dedup hint text in `_kpi_file_list.html.erb` was corrected to say "the last file's value takes precedence" (the original text said "first file" which was wrong — `ImportKpiWorkbookJob` uses `find_or_initialize_by`, so the last-processed file overwrites earlier values).

**Also implemented — Upload dropzone fixes (not in original items):**
- **Click fix:** `triggerUpload()` now clicks Uppy's `.uppy-FileInput-input` instead of the native hidden input
- **Drag-and-drop:** Added dragover/dragenter/dragleave/drop handlers to the dropzone div; dropped files are fed into Uppy via `addFile()`

**Also implemented — Voice date input prototype (not in original items):**
- New `voice_date_controller.js` Stimulus controller: mic button next to any `locale-date` field, Web Speech API (Chrome/Edge), parses spoken dates, integrates with `locale-date` controller's `commit()` + `formatIso()`
- Wired to the KPI report "As of" field (Step 2). If product approves, can be rolled out to all date fields codebase-wide by wrapping with `data-controller="voice-date"`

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
| D9 | ~~Merge per-file verdicts into top-level keys~~ → **Tab-per-file** validation panel (revised 2026-11-20) | Original plan merged all files into one flat view with filename prefixes. Revised to tab-per-file: each tab shows one file's warnings, KPIs, periods, cells, and XLSX preview without any prefix scanning. Aggregate summary sits below tabs. Cleaner UX — user reads one file at a time. |
| D10 | Auto-delete empty reports on reject-all (not on individual reject) | Individual reject may leave other staged KPIs. Only the bulk "reject all" action can leave a report truly empty. The check runs after the loop. |
| D11 | Auto-refresh via `upload_new_kpis = true` on update | Simplest approach — reuses existing `after_commit :import_kpis` callback. Import is idempotent (overwrites unapproved). No new flags or columns needed. |
| D12 | `confirm()` dialog for warning popup (not a modal) | A native `confirm()` is simpler and blocks execution. A Bootstrap modal would require more wiring for a one-time confirmation. |
| D13 | Silent overwrite for empty reports; block+confirm for reports with approved KPIs | An empty report is just a shell — no data loss. But approved KPIs represent reviewed data, so the user must acknowledge the impact. |
| D14 | ~~"Source" column in cells table~~ → **No "Source" column needed** (revised 2026-11-20) | With tab-per-file, each tab's cells table is already scoped to one file. No need for a Source column — the tab label is the context. |
| D15 | ~~XLSX preview file tabs above sheet tabs~~ → **XLSX preview inside each file tab** (revised 2026-11-20) | Originally proposed as a separate two-level tab system. Now XLSX preview sits inside each file's validation tab, so sheet tabs are naturally scoped to one file. Simpler — one level of file tabs, not two. |
| D16 | Warnings inside tabs, global acknowledge below (2026-11-20) | Warnings live per-file inside each tab so users don't scan for filename prefixes. A global "Acknowledge all (N of N)" checkbox below the tabs gates submission and reflects/controls all per-tab checkboxes. |

---

## 5. Cross-Cutting Concerns

### Backward Compatibility

- **Single-file reports:** All changes must be backward compatible with existing single-file KPI reports. When `verdict['files']` has only one entry (or is absent), the validation panel renders the existing flat view — no tab bar, no aggregate summary section. The XLSX preview renders its existing sheet-only tabs.
- **Legacy verdict format:** `_xlsx_preview.html.erb` already handles both `verdict['document_id']` (single-file) and `verdict['files']` (multi-file) formats. The view must continue to handle stored verdicts in the old format until all reports have been re-validated.
- **Tab-per-file view:** Only renders when `verdict['files']&.size.to_i > 1`. Each tab reads directly from its per-file verdict (already present in `verdict['files'][doc_id]`). The aggregate summary below tabs is built from the merged data.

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
