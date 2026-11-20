# Tasks — KPI Multi-File Upload Enhancements

> **Parent:** `openspec/changes/kpi-multi-file-upload-enhancements/proposal.md`
> **Branch:** `feature/kpi-multi-file-upload`
> **Date:** 2026-11-19

> **Phase gate:** each numbered group below is a phase. A phase ends with:
> (a) **UI review** — screenshot changed screens and verify against proposal;
> (b) **N+1 check** — run under Prosopite and fix every N+1 in this change's code;
> (c) run the phase's Cucumber features green.
> Do not start the next phase until all three pass.

---

## Summary Table

| ID | Title | Proposal | Priority | Effort | Depends On |
|----|-------|----------|----------|--------|------------|
| T1 | Split wizard from 4 steps to 5 (view restructure) | #1 | P0 | M | — |
| T2 | Move validation panel to new Step 4 | #1 | P0 | M | T1 |
| T3 | Update wizard Stimulus controller for 5 steps | #1 | P0 | S | T1 |
| T4 | Tab-per-file validation — service layer (merged summary) | #2 | P0 | M | — |
| T5 | Tab-per-file validation panel view | #2+#3 | P0 | M | T4 |
| T6 | Tab-per-file period detection + XLSX preview | #2+#3 | P0 | S | T4 |
| T7 | Auto-trigger validate_all on entering Step 4 | #1, #2 | P0 | S | T2, T4 |
| T8 | Fix: removeFileServer() JS error on Edit page | #5 | P0 | S | — |
| T9 | Fix: save error after file manipulation on Edit page | #6 | P0 | S | T8 |
| T10 | Auto-delete KPI report on reject-all (no approved KPIs) | #7 | P1 | M | — |
| T11 | Auto-refresh (re-extract) after saving revised files via Edit | #9 | P1 | M | T9 |
| T12 | XLSX preview — file-level tabs with sheet sub-tabs | #3 | P1 | M | T2 |
| T13 | Overwrite logic for duplicate period reports | #11 | P1 | M | T10 |
| T14 | Warning popup on revised file upload (Edit page) | #8 | P2 | S | T8 |
| T15 | Edit button info tooltip on KPI listing page | #10 | P2 | S | — |
| T16 | Arrow reorder tooltip text | #4 | P2 | S | — |
| T18 | Upload dropzone: click fix + drag-and-drop | — | P0 | S | — |
| T19 | Dedup precedence text correction (last-file-wins) | #4 | P0 | S | — |
| T20 | Voice date input prototype (Speech API) | — | P2 | S | — |
| T17 | Cucumber scenarios for all enhancements | All | — | M | T1–T16 |

---

## Phase 1 — P0: Wizard step split + consolidated validation

### T1: Split wizard from 4 steps to 5 (view restructure)

**Proposal:** #1 — Wizard Step Split
**Files:**
- `app/packs/startups/kpis/views/kpi_reports/_form.html.erb`

**What to do:**
1. In `_form.html.erb`, the wizard currently has `#step-1` through `#step-4`. Add a new `#step-4` between the current Step 3 and Step 4.
2. Rename current `#step-4` (Additional Details) to `#step-5`.
3. New `#step-3` ("Upload KPIs") keeps: the `_kpi_file_list.html.erb` partial render, the Uppy upload widget, file count indicator. Remove from it: the validation panel (`_validation_panel.html.erb`), the XLSX preview (`_xlsx_preview.html.erb`), and the "KPI workbook check" section.
4. New `#step-4` ("Validate KPIs") contains: the validation panel, the XLSX preview, and the "How we read your file" table — everything that was removed from Step 3.
5. Update the wizard step labels in the step indicator bar: Step 3 = "Upload KPIs", Step 4 = "Validate KPIs", Step 5 = "Additional Details".

**Effort:** M
**Dependencies:** None

---

### T2: Move validation panel to new Step 4

**Proposal:** #1
**Files:**
- `app/packs/startups/kpis/views/kpi_reports/_form.html.erb`
- `app/packs/startups/kpis/views/kpi_reports/_xlsx_preview.html.erb`
- `app/packs/startups/kpis/views/kpi_reports/_validation_panel.html.erb`

**What to do:**
1. Move the `render "kpi_reports/xlsx_preview"` call from `#step-3` into `#step-4`.
2. Move the `render "kpi_reports/validation_panel"` call (currently inside the xlsx_preview wrapper or directly in step-3) into `#step-4`.
3. Ensure the Turbo frame target `kpi_validation_panel` is inside `#step-4` so server-side validation responses still land correctly.
4. The "Upload new KPIs" checkbox and "Download KPI template" link stay in Step 3 (upload context).
5. Verify: opening the form, Steps 3 and 4 each show their intended content. Step 3 has only file management; Step 4 has only validation.

**Effort:** M
**Dependencies:** T1

---

### T3: Update wizard Stimulus controller for 5 steps

**Proposal:** #1
**Files:**
- `app/javascript/controllers/wizard_controller.js`
- `app/packs/startups/kpis/views/kpi_reports/_form.html.erb` (data attributes)

**What to do:**
1. The `wizard_controller.js` navigates between steps using `data-wizard-step` indices. Verify it handles 5 steps dynamically (likely already does if it reads step count from DOM).
2. Update any hardcoded step count references (e.g., `totalSteps = 4` → `5`, or max step index from `3` → `4`).
3. Update the step indicator dots/pills in the form header to show 5 steps with correct labels.
4. The "Next" button on Step 3 should advance to Step 4 (Validate), not skip to Additional Details.
5. The "Back" button on Step 5 should go to Step 4, and "Back" on Step 4 should go to Step 3.
6. Verify: wizard navigation works forward and backward across all 5 steps.

**Effort:** S
**Dependencies:** T1

---

### T4: Tab-per-file validation — service layer (merged summary)

> **Revised 2026-11-20:** Original T4/T5/T6 designed a flat merged view with filename prefixes.
> Replaced with tab-per-file layout — each tab reads from per-file verdict, aggregate summary below tabs.

**Proposal:** #2 — Consolidated Workbook Summary (revised to tab-per-file)
**Files:**
- `app/packs/startups/kpis/services/kpi_upload_validate.rb`

**What to do:**
1. The `run_all_readers` method already builds per-file verdicts in `verdict['files']`. Each per-file verdict already contains `errors`, `warnings`, `summary`, `cells` — the view will read these directly for each tab. **No filename-prefix merging needed.**
2. After the per-file loop, build `verdict['merged_summary']` for the aggregate section below tabs:
   - `kpis_found`: union of all per-file `kpis_found` arrays (deduplicated by name)
   - `kpis_missing`: only KPIs missing from ALL files (expected minus union-found)
   - `kpis_expected`: unchanged (from portfolio company mappings)
   - `periods_found`: union of all per-file `periods_found` arrays (deduplicated)
   - `total_warnings`: sum of warnings across all files
   - `total_errors`: sum of errors across all files
   - `file_count`: number of files
3. `verdict['ok']` = true only if ALL files are ok (top-level for backward compat).
4. Verify: calling `KpiUploadValidate.call(kpi_report:, user:, validate_all: true)` with 3 files produces a verdict with `verdict['files']` (per-file) and `verdict['merged_summary']` (aggregate).

**Effort:** M
**Dependencies:** None

---

### T5: Tab-per-file validation panel view

> **Revised 2026-11-20:** Replaces the original flat merged view with tab-per-file UI.

**Proposal:** #2 + #3 (merged)
**Files:**
- `app/packs/startups/kpis/views/kpi_reports/_validation_panel.html.erb`
- `app/javascript/controllers/kpi_validation_panel_controller.js`
- `app/javascript/controllers/xlsx_preview_controller.js`

**What to do:**
1. When `verdict['files']` has multiple entries, render Bootstrap `nav-tabs` — one tab per file, labeled by filename. First tab active by default.
2. Each tab-pane contains (all scoped to that file's verdict from `verdict['files'][doc_id]`):
   - **Warnings** with per-warning checkboxes (no filename prefix — the tab is the context)
   - **KPIs found/missing** badges from `file_verdict['summary']`
   - **Periods** from `file_verdict['summary']['periods_found']`
   - **"How we read your file" cells table** from `file_verdict['cells']` (no "Source file" column needed)
   - **XLSX preview** (sheet tabs) — each tab instantiates its own `xlsx-preview` controller
3. **Below the tabs** — aggregate summary section:
   - "N of M expected KPIs found" (from `verdict['merged_summary']`)
   - Aggregate KPI found/missing badges
   - "N periods across N files"
   - Global "Acknowledge all warnings (N of N acknowledged)" checkbox that reflects/controls all per-tab checkboxes
4. Update `kpi_validation_panel_controller.js` with `acknowledgeAll()` and `updateAcknowledge()` methods to sync the global checkbox with per-tab checkboxes.
5. Backward compat: when single file (or legacy verdict), render existing flat view — no tab bar.
6. Verify: upload 3 files, validate all — see 3 tabs, each with its own warnings/KPIs/cells. Below tabs: aggregate summary showing all KPIs found across files.

**Effort:** M
**Dependencies:** T4

---

### T6: Tab-per-file period detection + XLSX preview

> **Revised 2026-11-20:** Period detection is now per-tab + aggregate. XLSX preview is inside each tab.

**Proposal:** #2 + #3 (merged)
**Files:**
- `app/packs/startups/kpis/views/kpi_reports/_validation_panel.html.erb`
- `app/packs/startups/kpis/views/kpi_reports/_xlsx_preview.html.erb`
- `app/javascript/controllers/xlsx_preview_controller.js`

**What to do:**
1. Each file tab shows that file's periods from `file_verdict['summary']['periods_found']`. No "across files" text inside a tab.
2. The aggregate summary below tabs shows "N periods across N files" from `verdict['merged_summary']['periods_found']`.
3. Each file tab renders its own XLSX preview — `_xlsx_preview.html.erb` with that file's sheet data. `xlsx_preview_controller.js` accepts a `file-url` value to load per-file XLSX data. For New page, reads from client-side cached file data.
4. No separate two-level file/sheet tab system — file tabs are the validation panel tabs, sheet tabs sit inside each.
5. Single file: no outer tab bar, existing sheet-level XLSX preview renders as before.
6. Verify: upload 3 files with different periods — each tab shows its own periods. Aggregate shows union. Each tab has its own XLSX sheet preview.

**Effort:** S
**Dependencies:** T4

---

### T7: Auto-trigger validate_all on entering Step 4

**Proposal:** #1, #2
**Files:**
- `app/javascript/controllers/kpi_xlsx_report_controller.js`
- `app/javascript/controllers/wizard_controller.js`

**What to do:**
1. When the wizard advances from Step 3 → Step 4, dispatch a custom event (e.g., `wizard:step-enter`) that the `kpi_xlsx_report_controller` listens for.
2. On receiving this event (and step = 4), the xlsx report controller should auto-POST to `validate_upload` with `validate_all=true` to trigger consolidated validation.
3. On the **New page**: the POST should include all client-side cached Shrine file data (from hidden fields) so the server can validate all files even though they aren't persisted yet. This may require sending the `kpi_file_data[]` array alongside the validation request.
4. On the **Edit page**: the POST just sends `validate_all=true` since files are already persisted as Documents.
5. Show the spinner ("Checking your workbooks...") while validation runs.
6. If the user goes back to Step 3 (add/remove files) and returns to Step 4, re-trigger validation.
7. Verify: advance to Step 4 — validation auto-runs and panel shows consolidated results.

**Effort:** S
**Dependencies:** T2, T4

---

### T8: Fix removeFileServer() JS error on Edit page

**Proposal:** #5
**Files:**
- `app/javascript/controllers/kpi_multi_upload_controller.js`
- `app/packs/startups/kpis/controllers/kpi_reports_controller.rb` (the `remove_kpi_file` action)

**What to do:**
1. Reproduce the bug: on the Edit page, upload 2+ files, then click the ✗ button on one file.
2. Open browser console to capture the exact JS error.
3. Likely causes:
   - Missing CSRF token in the DELETE fetch request — ensure `X-CSRF-Token` header is included (from `document.querySelector('meta[name="csrf-token"]').content`)
   - Turbo Stream response not matching expected format — ensure the `remove_kpi_file` controller action responds with `turbo_stream` format and removes the correct DOM element
   - Wrong URL construction — ensure `removeUrlValue` is correctly interpolated with the document_id
4. Fix the JS and/or controller, verify: click ✗ → file row disappears, file count updates, no console error.

**Effort:** S
**Dependencies:** None

---

### T9: Fix save error after file manipulation on Edit page

**Proposal:** #6
**Files:**
- `app/javascript/controllers/kpi_multi_upload_controller.js`
- `app/packs/startups/kpis/controllers/kpi_reports_controller.rb` (the `update` action)

**What to do:**
1. Reproduce: on Edit page, add or remove a file, then click Save/Next.
2. Capture the error (server-side Rails error or client-side JS error).
3. Likely causes:
   - Stale `documents_attributes` hidden fields in the form — after Turbo Stream add/remove, the original form's `documents_attributes[0][file]` hidden field may still be present, causing the update action to try to process it alongside the new multi-file Documents
   - The `clearUppyResult()` method in `kpi_multi_upload_controller.js` may not be clearing the old single-file hidden field after a server-side add
4. Fix: ensure `clearUppyResult()` is called after every server-side add/remove operation to clear any stale Uppy hidden field. Consider removing the old `documents_attributes` hidden fields entirely from the form when in multi-file mode.
5. Verify: add a file on Edit, then Save — no error. Remove a file on Edit, then Save — no error.

**Effort:** S
**Dependencies:** T8

---

### Phase 1 gate checks

- [ ] **UI review:** Screenshot Step 3 (Upload only) and Step 4 (Validate only) with 0, 1, and 3 files. Verify consolidated KPI summary shows KPIs from all files.
- [ ] **N+1 check:** `truncate -s 0 log/prosopite.log && PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/startup/kpi_upload_validation.feature`; fix any N+1 in this change's code.
- [ ] **Cucumber:** Run existing KPI upload validation features green.

---

## Phase 2 — P1: Reject flow, auto-refresh, XLSX tabs, overwrite logic

### T10: Auto-delete KPI report on reject-all (no approved KPIs)

**Proposal:** #7
**Files:**
- `app/packs/startups/kpis/controllers/kpis_controller.rb` (the `approve_all` action, reject branch)

**What to do:**
1. In `KpisController#approve_all`, after the reject branch (`params[:reject] == 'true'`), add a check:
   ```
   After destroying all unapproved KPIs, check if the portfolio company still has
   any KPIs (approved or unapproved) linked to KPI reports for this entity.
   For each KPI report that now has ZERO kpis (approved + unapproved):
     - Destroy the KPI report (cascades to Documents via dependent: :destroy)
   ```
2. The check should be scoped to the specific `portfolio_company_id` and `entity_id` from the params.
3. Only auto-delete reports where `kpi_report.kpis.count == 0` after the reject. Do NOT delete reports that still have approved KPIs from a different upload cycle.
4. Add a flash notice: "All pending KPIs rejected. KPI report(s) with no remaining data were removed."
5. Redirect to the KPI reports index (not back, since the report may no longer exist).
6. Verify: reject all staged on a report with zero approved KPIs → report is deleted, user can create a new report for the same period.

**Effort:** M
**Dependencies:** None

---

### T11: Auto-refresh (re-extract) after saving revised files via Edit

**Proposal:** #9
**Files:**
- `app/packs/startups/kpis/controllers/kpi_reports_controller.rb` (the `update` action)
- `app/packs/startups/kpis/models/kpi_report.rb`

**What to do:**
1. In `KpiReportsController#update`, after a successful save, detect if KPI files changed during this edit. Track this by comparing `kpi_report.kpi_files.pluck(:id, :updated_at)` before and after the save, or by checking if `add_kpi_file`/`remove_kpi_file` was called during this edit session (simplest: check a flag or compare document count/checksums).
2. Simpler approach: add a `files_changed` parameter. When files are added/removed/replaced via the Stimulus controller during the edit session, the controller sets a hidden field `kpi_report[files_changed]=true`. On update, if `files_changed` is truthy, enqueue `ImportKpiWorkbookJob.perform_later(kpi_report.id)`.
3. Guard: only enqueue if `kpi_report.kpi_files.any?` (don't import with zero files).
4. Set `kpi_report.import_status = :pending` before enqueueing so the UI reflects the re-extraction is in progress.
5. The Refresh button on the show page should remain functional for the mapping-change use case.
6. Verify: edit a report, add a new file, save → `ImportKpiWorkbookJob` is enqueued automatically without needing to click Refresh.

**Effort:** M
**Dependencies:** T9

---

### T12: XLSX preview — file-level tabs with sheet sub-tabs

**Proposal:** #3
**Files:**
- `app/packs/startups/kpis/views/kpi_reports/_xlsx_preview.html.erb`
- `app/javascript/controllers/xlsx_preview_controller.js`

**What to do:**
1. Currently `_xlsx_preview.html.erb` renders a single file's sheets as tabs. For multi-file, add an **outer tab bar** above the sheet tabs.
2. Outer tabs: one per uploaded file, labeled by original filename (e.g., "income_statement.xlsx"). Use Bootstrap nav-tabs or pills.
3. Inner tabs: the existing sheet tabs, now scoped to the selected file.
4. The first file is selected by default. Clicking an outer tab loads that file's sheet data into the preview area.
5. In `xlsx_preview_controller.js`, modify to:
   - Accept multiple file sources (either multiple data attributes or fetch sheet data per-file on tab click)
   - On outer tab click, render that file's sheets and select its first sheet
6. For the **New page** (unpersisted files): the XLSX preview may need to read from client-side cached data or make a server call to parse each cached file.
7. Backward compat: when only 1 file, don't show outer file tabs — render as before.
8. Verify: upload 3 files, go to Step 4 — see 3 outer file tabs, click each to see its sheets.

**Effort:** M
**Dependencies:** T2

---

### T13: Overwrite logic for duplicate period reports

**Proposal:** #11
**Files:**
- `app/packs/startups/kpis/controllers/kpi_reports_controller.rb` (the `create` action)
- `app/packs/startups/kpis/models/kpi_report.rb` (validation)
- `app/packs/startups/kpis/views/kpi_reports/_form.html.erb` (or a JS confirmation)

**What to do:**
1. Find the existing uniqueness validation on KPI reports that blocks creation when a report exists for the same period. It may be a model validation or a controller-level check.
2. Modify the logic:
   - Query for existing reports: `existing = KpiReport.where(portfolio_company_id:, as_of:, entity_id:).where.not(id: @kpi_report.id)`
   - If `existing` has **zero approved KPIs** (check `existing.flat_map { |r| r.kpis.approved }.empty?`): silently delete the existing report(s) and proceed with creation.
   - If `existing` has **any approved KPIs**: return a warning to the client. The client shows a confirmation modal: "Approved KPIs exist for this period. Creating a new report will stage revised values alongside existing approved values. Proceed?" On confirm, re-submit with `confirmed_overwrite=true` parameter, and the controller proceeds.
3. Add a `confirmed_overwrite` param check in the create action to skip the warning on re-submit.
4. Verify: reject all KPIs on a report → create new report for same period → succeeds silently. Create report when approved KPIs exist for the period → shows warning → confirm → succeeds.

**Effort:** M
**Dependencies:** T10

---

### Phase 2 gate checks

- [ ] **UI review:** Screenshot the reject-all flow (report auto-deleted), the Edit save auto-refresh, the XLSX file tabs, and the overwrite confirmation.
- [ ] **N+1 check:** Run under Prosopite, fix N+1s.
- [ ] **Cucumber:** Run KPI features green.

---

## Phase 3 — P2: UX polish (tooltips, popups)

### T14: Warning popup on revised file upload (Edit page)

**Proposal:** #8
**Files:**
- `app/javascript/controllers/kpi_multi_upload_controller.js`

**What to do:**
1. In `kpi_multi_upload_controller.js`, when in server mode (Edit page) and a file is uploaded via `addFileServer()`, show a browser `confirm()` dialog before proceeding:
   - Text: "KPIs will be re-extracted. Where approved KPIs exist, a revised value will show up as staged, requiring your approval."
2. Only show the popup when the report already has KPIs (i.e., `this.hasExistingKpisValue` is true — add a Stimulus value `existing-kpis` set from the view based on `kpi_report.kpis.any?`).
3. If user cancels the confirm, abort the file addition (don't POST to `add_kpi_file`).
4. Verify: on Edit page with existing KPIs, upload a new file → popup appears → confirm proceeds, cancel aborts.

**Effort:** S
**Dependencies:** T8

---

### T15: Edit button info tooltip on KPI listing page

**Proposal:** #10
**Files:**
- `app/packs/startups/kpis/views/kpi_reports/show.html.erb`

**What to do:**
1. Find the Edit link (line ~180): `<%= link_to t_common(:edit), edit_kpi_report_path(...) %>`.
2. Add a Bootstrap tooltip: `data: { bs_toggle: "tooltip", bs_title: "Use this to edit report period, date of file. On saving new KPI file(s), KPIs will be re-extracted and staged for approval." }`
3. Verify: hover over Edit button on the KPI report show page → tooltip appears.

**Effort:** S
**Dependencies:** None

---

### T16: Arrow reorder tooltip text ✅ DONE (2026-11-20)

**Proposal:** #4
**Files:**
- `app/packs/startups/kpis/views/kpi_reports/_kpi_file_row.html.erb`
- `app/javascript/controllers/kpi_multi_upload_controller.js`

**What was done:**
1. Added Bootstrap tooltips (`data-bs-toggle="tooltip" data-bs-placement="top"`) to the move-up and move-down arrow buttons in both server-rendered rows (`_kpi_file_row.html.erb`) and client-rendered rows (`kpi_multi_upload_controller.js`).
2. Tooltip text: "Move up — files lower in the list take precedence for duplicate KPIs" / "Move down — files lower in the list take precedence for duplicate KPIs".
3. **Note:** Implemented on arrow buttons directly (not as a separate info icon) — this is more discoverable since users interact with the arrows.
4. Also corrected the dedup precedence text in `_kpi_file_list.html.erb` hint to say "last file's value takes precedence" (see T19).

**Effort:** S
**Dependencies:** None

---

### T18: Upload dropzone: click fix + drag-and-drop ✅ DONE (2026-11-20)

**Proposal:** Bugfix + UX improvement (not in original 11 items)
**Files:**
- `app/javascript/controllers/kpi_multi_upload_controller.js`
- `app/packs/startups/kpis/views/kpi_reports/_kpi_file_list.html.erb`

**What was done:**
1. **Click fix:** The `triggerUpload()` method was clicking the native `<input type="file">` which had `d-none` from `single_upload_controller.js`. Fixed to click the Uppy-created `.uppy-FileInput-input` element instead, with a fallback that temporarily removes `d-none` from the native input.
2. **Drag-and-drop:** Added `dragOver`, `dragEnter`, `dragLeave`, `drop` event handlers to the dropzone div. `drop` feeds files into Uppy via `uppyController.uppy.addFile()`. Added visual feedback (border highlight) during drag.
3. **View:** Added drag event Stimulus actions to the dropzone div in `_kpi_file_list.html.erb`. Changed Uppy wrapper style from `position: absolute; left: -9999px` to `height: 0; overflow: hidden` so Uppy's input element remains accessible to JS.

**Effort:** S
**Dependencies:** None

---

### T19: Dedup precedence text correction (last-file-wins) ✅ DONE (2026-11-20)

**Proposal:** Correction to #4 — the original proposal/design docs said "first file's value will be used" but the actual import job behavior is **last-file-wins** (via `find_or_initialize_by` in `ImportKpiWorkbookJob`).
**Files:**
- `app/packs/startups/kpis/views/kpi_reports/_kpi_file_list.html.erb`

**What was done:**
1. Corrected the dedup hint text from "the first file's value takes precedence" to "the last file's value takes precedence. Use arrows to reorder."
2. **Root cause:** `ImportKpiWorkbookJob` processes files in position order and uses `find_or_initialize_by` on each KPI. When a duplicate KPI is found in a later file, it overwrites the earlier file's value. So the **last** file wins, not the first.

**Effort:** S
**Dependencies:** None

---

### T20: Voice date input prototype (Speech API) ✅ DONE (2026-11-20)

**Proposal:** New feature — not in the original 11 items. Prototype for codebase-wide rollout if product approves.
**Files:**
- `app/javascript/controllers/voice_date_controller.js` (new)
- `app/packs/startups/kpis/views/kpi_reports/_form.html.erb`

**What was done:**
1. Created `voice_date_controller.js` — a Stimulus controller that adds a mic button next to any `locale-date` date field. Uses Web Speech API (`webkitSpeechRecognition`) for Chrome/Edge.
2. Parses spoken dates: "November 19 2026", "30th August 26", "November 2026" (defaults to 1st), "2026" (defaults to Jan 1). 2-digit year expansion (26 → 2026).
3. Integrates with the `locale-date` controller via `commit()` + `formatIso()` to set both the visible display and hidden ISO field.
4. Visual feedback: mic button turns red while listening (with spinner), shows "Heard: ..." or "Could not parse: ..." below the input.
5. Wired to the KPI report "As of" date field (Step 2) via `data-controller="voice-date"` wrapper.
6. **Rollout plan:** If product approves, enable on all date fields codebase-wide by wrapping any `locale-date` div with `data-controller="voice-date"`. No backend changes needed.

**Effort:** S
**Dependencies:** None

---

### Phase 3 gate checks

- [ ] **UI review:** Screenshot tooltips and popup.
- [ ] **Cucumber:** Run KPI features green (no regressions from tooltip additions).

---

## Phase 4 — Cucumber scenarios for all enhancements

### T17: Write Cucumber scenarios

**Files:**
- `features/startup/kpi_multi_file_enhancements.feature` (new file)

**Scenarios to cover:**

| ID | Scenario | Proposal Item |
|----|----------|---------------|
| EN-1 | Wizard shows 5 steps with correct labels | #1 |
| EN-2 | Step 3 shows only file upload, no validation panel | #1 |
| EN-3 | Step 4 shows consolidated validation panel | #1, #2 |
| EN-4 | Consolidated KPI summary merges KPIs from all files | #2 |
| EN-5 | Consolidated period detection across files | #2 |
| EN-6 | "How we read your file" table shows source file column | #2 |
| EN-7 | XLSX preview shows file tabs for multi-file upload | #3 |
| EN-8 | Arrow reorder tooltip visible | #4 |
| EN-9 | Edit page: remove file works without JS error | #5 |
| EN-10 | Edit page: save after file manipulation succeeds | #6 |
| EN-11 | Reject-all with no approved KPIs auto-deletes report | #7 |
| EN-12 | Reject-all with approved KPIs keeps report | #7 |
| EN-13 | Warning popup on revised file upload (Edit page) | #8 |
| EN-14 | Auto-refresh after saving revised files via Edit | #9 |
| EN-15 | Edit button tooltip visible on show page | #10 |
| EN-16 | Overwrite: silent when no approved KPIs exist | #11 |
| EN-17 | Overwrite: warning when approved KPIs exist | #11 |
| EN-18 | Validation auto-triggers on entering Step 4 | #1, #2 |
| EN-19 | Back from Step 4 to Step 3 and return re-triggers validation | #1 |

**Effort:** M
**Dependencies:** T1–T16

---

## Final checks

- [ ] Run full KPI feature suite: `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/startup/kpi_upload_validation.feature features/startup/kpi_multi_file_enhancements.feature`
- [ ] Brakeman clean: `bundle exec brakeman -q`
- [ ] Bundler audit clean: `bundle exec bundle-audit check --update`
