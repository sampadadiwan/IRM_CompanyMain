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
| T4 | Consolidated validation — merge verdicts across all files | #2 | P0 | M | — |
| T5 | Consolidated validation panel view — unified KPI summary | #2 | P0 | M | T4 |
| T6 | Consolidated period detection across files | #2 | P0 | S | T4 |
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

### T4: Consolidated validation — merge verdicts across all files

**Proposal:** #2 — Consolidated Workbook Summary
**Files:**
- `app/packs/startups/kpis/services/kpi_upload_validate.rb`

**What to do:**
1. The `run_all_readers` method in `KpiUploadValidate` already loops over `kpi_report.kpi_files` and builds per-file verdicts. Modify it to also produce a **consolidated** section in the verdict.
2. After the per-file loop, build `verdict['consolidated']` containing:
   - `kpis_found`: merged hash of all KPIs found across all files (union, not per-file). Key = standard KPI name, value = `{ found: true/false, source_file: filename, source_document_id: id }`.
   - `periods`: union of all periods found across all files (deduplicated).
   - `errors`: merged array of all errors, each prefixed with source filename.
   - `warnings`: merged array of all warnings, each prefixed with source filename.
   - `cells`: merged array of all cell readings from all files, each with a `source_file` field added.
3. For the consolidated `kpis_found`, if the same KPI is found in multiple files, mark it as found and note all source files. Use the first file's value (by position order) as the primary.
4. Verify: calling `KpiUploadValidate.call(kpi_report:, user:, validate_all: true)` with 3 files produces a verdict with `verdict['consolidated']['kpis_found']` merging KPIs from all files.

**Effort:** M
**Dependencies:** None

---

### T5: Consolidated validation panel view — unified KPI summary

**Proposal:** #2
**Files:**
- `app/packs/startups/kpis/views/kpi_reports/_validation_panel.html.erb`

**What to do:**
1. When the verdict contains a `consolidated` key (multi-file), render the KPI found/missing badges from `verdict['consolidated']['kpis_found']` instead of from a single file's verdict.
2. The KPI summary tiles ("X of Y expected KPIs found") should use the consolidated counts.
3. The found/missing badge list should show ✓ if the KPI is found in ANY file, ✗ only if truly missing from all files.
4. The "How we read your file" table should render from `verdict['consolidated']['cells']` and include a **"Source file"** column showing which file each KPI/cell was read from.
5. Errors and warnings sections should show the merged lists with filename prefixes (e.g., "balance_sheet.xlsx: Denomination suspect — Revenue is 1000x larger than expected").
6. Backward compat: when verdict has no `consolidated` key (single-file or legacy), render as before.
7. Verify: upload 3 files (income statement, balance sheet, cash flow), validate all — the panel shows KPIs from all 3 files as found, with source file attribution.

**Effort:** M
**Dependencies:** T4

---

### T6: Consolidated period detection across files

**Proposal:** #2
**Files:**
- `app/packs/startups/kpis/services/kpi_upload_validate.rb`
- `app/packs/startups/kpis/views/kpi_reports/_validation_panel.html.erb`

**What to do:**
1. In the consolidated verdict (T4), `periods` should be the union of periods from all files. E.g., if income statement has `["Q1 FY26", "Q2 FY26"]` and balance sheet has `["FY26"]`, consolidated periods = `["Q1 FY26", "Q2 FY26", "FY26"]`.
2. The "Please review and acknowledge" period ribbon in `_validation_panel.html.erb` should show ALL found periods from the consolidated list, not just from the first file.
3. The "N periods in the file" stat tile should say "N periods across N files" when multi-file.
4. Verify: upload files with different periods — the panel shows all periods from all files.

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

### T16: Arrow reorder tooltip text

**Proposal:** #4
**Files:**
- `app/packs/startups/kpis/views/kpi_reports/_kpi_file_list.html.erb`

**What to do:**
1. Add an info icon (Bootstrap `ti-info-circle`) next to the "KPI Workbook Files" heading in `_kpi_file_list.html.erb`.
2. Add a Bootstrap tooltip on the icon: `data: { bs_toggle: "tooltip", bs_title: "In case of duplicate KPIs across files, the first file's value will be used. Use the arrows to change file priority." }`
3. Alternatively, add `title` attributes to the up/down arrow buttons in `_kpi_file_row.html.erb`: "Move up (higher priority)" / "Move down (lower priority)".
4. Verify: hover over info icon or arrows → tooltip appears with explanation.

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
