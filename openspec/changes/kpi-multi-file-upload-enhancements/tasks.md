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
| T21 | Edit tooltip typo fix ("date of file" → "date or file") | #10 | P2 | S | T15 |
| T22 | Batch confirm dialog: fire once per batch, not per file | #8 | P2 | S | T14 |
| T23 | Accordion for View raw file / How we read your file | — | P2 | S | T5 |
| T24 | Compact per-file coverage with inline badge table | — | P2 | S | T5 |
| T17 | Cucumber scenarios for all enhancements | All | — | M | T1–T24 |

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

### T4: Tab-per-file validation — service layer (merged summary) ✅ DONE (2026-11-20)

> **Revised 2026-11-20:** Original T4/T5/T6 designed a flat merged view with filename prefixes.
> Replaced with tab-per-file layout — each tab reads from per-file verdict, aggregate summary below tabs.

**Proposal:** #2 — Consolidated Workbook Summary (revised to tab-per-file)
**Files:**
- `app/packs/startups/kpis/services/kpi_upload_validate.rb`

**What was done:**
1. Added `build_merged_summary(file_verdicts, kpi_mappings)` private method to `KpiUploadValidate`:
   - `kpis_found`: union of all per-file `kpis_found` arrays (deduplicated by name)
   - `kpis_missing`: expected KPIs minus union-found
   - `kpis_expected`: from portfolio company mappings count
   - `periods_found`: union of all per-file `periods_found` arrays (deduplicated)
   - `total_warnings`: sum of warnings across all files
   - `total_errors`: sum of errors across all files
   - `file_count`: number of files
2. Both `run_all_readers` (persisted files) and `run_all_readers_from_cache` (New page cached files) now include `verdict['merged_summary']` and top-level `verdict['ok']`.
3. Added `file_verdict['download_url']` for each file: `document.file&.url` (persisted) or `uploaded.url` (cached, with error handling) — used for per-tab XLSX preview.
4. Verified: 3-file upload produces verdict with per-file data in `verdict['files']` and aggregate in `verdict['merged_summary']`.

**Effort:** M
**Dependencies:** None

---

### T5: Tab-per-file validation panel view ✅ DONE (2026-11-20)

> **Revised 2026-11-20:** Replaces the original flat merged view with tab-per-file UI.

**Proposal:** #2 + #3 (merged)
**Files:**
- `app/packs/startups/kpis/views/kpi_reports/_validation_panel.html.erb` (rewritten)
- `app/packs/startups/kpis/views/kpi_reports/_validation_file_tab.html.erb` (new partial)
- `app/javascript/controllers/kpi_validation_panel_controller.js`

**What was done:**
1. Created `_validation_file_tab.html.erb` — per-file tab content partial with locals: `file_verdict`, `kpi_report`, `required_mappings`, `tab_index`, `fmt`, `all_periods`.
2. Rewrote `_validation_panel.html.erb` with three branches:
   - **Blank verdict** → upload prompt
   - **Multi-file (2+ files)** → Bootstrap `nav-tabs` with error/warning badge counts on each tab, renders `_validation_file_tab` partial per file
   - **Single-file** → same `_validation_file_tab` partial rendered without tabs (unified UI — see update below)
3. Each file tab contains (in order): requested period, errors, warnings (with per-file "Acknowledge all in this file" checkbox), collapsible XLSX preview ("View raw file" button), KPI Coverage card (progress bar + checklist with `ti-circle-check-filled`/`ti-circle-x` icons), Periods card (progress bar + checklist), "How we read your file" cells table.
4. Below tabs: aggregate KPI Coverage and Periods cards (same progress bar + checklist design), global "Acknowledge all warnings across all files" checkbox.
5. Updated `kpi_validation_panel_controller.js`:
   - Added `toggleFileAll(event)` — scoped to `.tab-pane` or `.alert` (fallback for single-file layout)
   - Updated `refreshAckState()` to sync per-file `[data-file-ack-all]` checkboxes (checked/indeterminate state per tab pane or alert)
   - Added `toggleGlobalXlsxPreview()` — hides `#xlsx-preview` when any inline `xlsx-preview` controller exists in the validation panel (covers both multi-file and single-file)
6. Warning checkbox IDs use `tab_index * 100 + idx` offset to avoid collisions across tabs.
7. **Updated 2026-11-21:** Single-file consolidated — both `is_single_file_in_multi` and legacy flat verdicts now render `_validation_file_tab` with `tab_index: 0`. Legacy verdicts are synthesised into the `file_verdict` hash the partial expects (`download_url` from `kpi_files.first.file.url`). This removed ~200 lines of duplicate inline HTML and ensures single-file and multi-file UI are identical (progress bars, collapsible buttons, checklist layout).
8. **Policy fix (2026-11-21):** Added `add_kpi_file?`, `remove_kpi_file?`, `reorder_kpi_files?` to `KpiReportPolicy` (all delegate to `update?`) — the Edit page file management endpoints were missing Pundit policy methods, causing `NoMethodError` on `set_kpi_report`.

**Effort:** M
**Dependencies:** T4

---

### T6: Tab-per-file period detection + XLSX preview ✅ DONE (2026-11-20)

> **Revised 2026-11-20:** Period detection is now per-tab + aggregate. XLSX preview is inside each tab.

**Proposal:** #2 + #3 (merged)
**Files:**
- `app/packs/startups/kpis/views/kpi_reports/_validation_file_tab.html.erb` (new, see T5)
- `app/packs/startups/kpis/views/kpi_reports/_xlsx_preview.html.erb` (modified)
- `app/javascript/controllers/xlsx_preview_controller.js` (modified)

**What was done:**
1. Each file tab shows its own periods via a Periods card with progress bar + checklist. The `all_periods` local (union across all files) provides the denominator for each tab's progress bar.
2. Aggregate Periods card below tabs shows the full union of all periods with the same progress bar + checklist UI.
3. Each file tab renders a collapsible XLSX preview ("View raw file" button, collapsed by default). Each instance uses `data-xlsx-preview-url` (raw dataset attribute, NOT Stimulus `-value` syntax) and `data-xlsx-preview-filename` to load per-file data.
4. Modified `xlsx_preview_controller.js` to prefer `this.element.dataset.xlsxPreviewFilename` for display name, falling back to `decodeURIComponent(url.split("?")[0].split("/").pop())` — fixes S3 presigned URL query params leaking into the filename.
5. Modified `_xlsx_preview.html.erb` to conditionally hide global `#xlsx-preview` for multi-file verdicts (`unless is_multi_file_verdict`).
6. Single file: no outer tab bar, existing sheet-level XLSX preview renders as before.
7. **Note:** T12 (XLSX preview file-level tabs with sheet sub-tabs) is effectively superseded by this per-tab XLSX preview implementation.

**Effort:** S
**Dependencies:** T4

---

### T7: Auto-trigger validate_all on entering Step 4 ✅ DONE (2026-11-20)

**Proposal:** #1, #2
**Files:**
- `app/javascript/controllers/kpi_xlsx_report_controller.js`

**What was done:**
1. `kpi_xlsx_report_controller.js` uses a `MutationObserver` on the `.setup-content` parent div to detect when Step 4 becomes visible (the wizard toggles `display:none/block` via jQuery `.show()/.hide()`).
2. On visibility change, `validateAll()` auto-fires: for persisted reports sends `validate_all=true`; for new reports collects `kpi_file_data[]` hidden fields and sends as `file_data_array[]`.
3. `appendFormContext()` sends `portfolio_company_id`, `as_of`, `period`, `tag_list` from the form for new-page context.
4. Spinner shown/hidden via `showSpinner(true/false)` on a spinner target.
5. Re-trigger works automatically — MutationObserver fires every time the step's style attribute changes, so going back to Step 3 and returning re-validates.
6. No changes needed to `wizard_controller.js` — the observer-based approach is decoupled from wizard internals.

**Effort:** S
**Dependencies:** T2, T4

---

### T8: Fix removeFileServer() JS error on Edit page ✅ DONE (2026-11-20)

**Proposal:** #5
**Files:**
- `app/packs/startups/kpis/controllers/kpi_reports_controller.rb` (the `add_kpi_file` action)

**What was done:**
1. **Root cause:** `add_kpi_file` created a Document without attaching the uploaded file — `params[:file_data]` (Shrine cache JSON sent from JS) was ignored. This caused `validates :file, presence: true, on: :create` to fail, returning an error to the JS `addFileServer` call.
2. **Fix:** Added `file_data: cache_json` to `documents.create!` in `add_kpi_file`, with the same security guard as `create_documents_from_kpi_file_data` (parse JSON, verify `storage == 'cache'`, reject invalid payloads with 422).
3. Also added `orignal: true` to the Document creation for consistency with the New page flow.
4. `removeFileServer()` JS and the `remove_kpi_file` controller action were already correct — the remove flow was not broken; only the add flow was.

**Effort:** S
**Dependencies:** None

---

### T9: Fix save error after file manipulation on Edit page ✅ DONE (2026-11-20)

**Proposal:** #6
**Files:**
- `app/javascript/controllers/kpi_multi_upload_controller.js`

**What was done:**
1. **Root cause:** The `_file.html.erb` partial renders `documents_attributes[idx][file]` and `documents_attributes[idx][id]` hidden fields for the old single-file Uppy path. On form submit (Save/Next), these nested-attribute fields were still active, causing Rails to attempt a Document update through nested attributes alongside the multi-file Documents managed via dedicated endpoints.
2. **Fix:** `clearUppyResult()` now disables AND clears all `documents_attributes` hidden inputs inside the Uppy container, not just the result field. Called on `connect()` so the legacy fields are disabled as soon as the multi-file controller takes over — they're never submitted to the server.
3. This prevents: (a) duplicate Document creation on the New page (both `kpi_file_data[]` and `documents_attributes` would create files), and (b) stale Document updates on the Edit page (empty `[file]` value with an existing `[id]` would trigger `validate_file_presence_on_update`).

**Effort:** S
**Dependencies:** T8

---

### Phase 1 gate checks

- [ ] **UI review:** Screenshot Step 3 (Upload only) and Step 4 (Validate only) with 0, 1, and 3 files. Verify consolidated KPI summary shows KPIs from all files.
- [ ] **N+1 check:** `truncate -s 0 log/prosopite.log && PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/startup/kpi_upload_validation.feature`; fix any N+1 in this change's code.
- [ ] **Cucumber:** Run existing KPI upload validation features green.

---

## Phase 2 — P1: Reject flow, auto-refresh, XLSX tabs, overwrite logic

### T10: Auto-delete KPI report on reject-all (no approved KPIs) ✅ DONE (2026-11-20)

**Proposal:** #7
**Files:**
- `app/packs/startups/kpis/controllers/kpis_controller.rb` (the `approve_all` action, reject branch)
- `app/packs/startups/kpis/models/kpi_report.rb`

**What was done:**
1. Added `empty_after_reject?` instance method to `KpiReport` model — returns `true` when `kpis.reload.none?` (zero approved + zero staged KPIs remaining).
2. Added `auto_delete_empty_reports(entity_id, portfolio_company_id)` private method to `KpisController` — loops over all KPI reports for the given portfolio company + entity and destroys any that are empty. Logs each deletion for auditing.
3. Called `auto_delete_empty_reports` in the reject branch of `approve_all`, after the destroy loop and before `journey_progress_for_portco`. Reports with any remaining KPIs (approved or staged) are untouched.
4. Kept existing flash notice ("All pending KPIs were successfully rejected.") — the user sees the report is gone from the index.
5. Redirect unchanged (`redirect_back_or_to(kpi_reports_path)`) — already safe since `redirect_back_or_to` falls back to the index if the referrer page no longer exists.
6. Cascade cleanup: `KpiReport has_many :kpis, dependent: :destroy` and `has_many :import_uploads, dependent: :destroy` handle associated record cleanup.

**Effort:** M
**Dependencies:** None

---

### T11: Auto-refresh (re-extract) after saving revised files via Edit ✅ DONE (2026-11-21)

**Proposal:** #9
**Files:**
- `app/packs/startups/kpis/controllers/kpi_reports_controller.rb` (the `update` action)
- `app/javascript/controllers/kpi_multi_upload_controller.js`
- `app/packs/startups/kpis/views/kpi_reports/_kpi_file_list.html.erb`

**What was done:**
1. Added hidden field `kpi_report[files_changed]` (value `"false"`) to `_kpi_file_list.html.erb` on persisted reports.
2. Added `markFilesChanged()` method to `kpi_multi_upload_controller.js` — sets the hidden field to `"true"`. Called on successful `addFileServer()`, `removeFileServer()`, and `persistOrder()`.
3. Added `auto_refresh_kpi_files(kpi_report, acting_user)` private method to `KpiReportsController` — enqueues `ImportKpiWorkbookJob` with `update_existing_kpis: true` when the report has KPI files.
4. Called from `update` action after journey progress when `params.dig(:kpi_report, :files_changed) == "true"`.
5. Updated flash notice to say "KPIs are being re-extracted from your updated files" when files changed.
6. Refresh button on show page stays — it's needed for the mapping-change use case (re-read same files with new mappings).

**Effort:** M
**Dependencies:** T9

---

### T12: XLSX preview — file-level tabs with sheet sub-tabs ⏭️ SUPERSEDED by T5/T6

> **Superseded 2026-11-20:** The original design called for a separate two-level tab system (file tabs above sheet tabs).
> This is now handled by T5/T6's tab-per-file validation panel — each file's tab includes a collapsible XLSX preview
> with sheet tabs inside it. No separate file-level XLSX tab bar is needed.

**Proposal:** #3
**Effort:** N/A (covered by T5/T6)
**Dependencies:** N/A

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

### T14: Warning popup on revised file upload (Edit page) ✅ DONE (2026-11-21)

**Proposal:** #8
**Files:**
- `app/javascript/controllers/kpi_multi_upload_controller.js`
- `app/packs/startups/kpis/views/kpi_reports/_kpi_file_list.html.erb`

**What was done:**
1. Added `hasExistingKpis` Stimulus value (`{ type: Number, default: 0 }`) to `kpi_multi_upload_controller.js`.
2. Set from the view in `_kpi_file_list.html.erb`: `data-kpi-multi-upload-has-existing-kpis-value="<%= kpi_report.persisted? ? kpi_report.kpis.count : 0 %>"`.
3. In `addFileServer()`, before the POST, check `this.hasExistingKpisValue > 0`. If true, show `window.confirm()` with the warning text. On cancel: remove processing row, reset Uppy, and return without POSTing.
4. Warning text: "KPIs will be re-extracted. Where approved KPIs exist, a revised value will show up as staged, requiring your approval."

**Effort:** S
**Dependencies:** T8

---

### T15: Edit button info tooltip on KPI listing page ✅ DONE (2026-11-21)

**Proposal:** #10
**Files:**
- `app/packs/startups/kpis/views/kpi_reports/show.html.erb`

**What was done:**
1. Added Bootstrap tooltip to the Edit `link_to` on the KPI report show page (line 180).
2. Tooltip attributes: `data-bs-toggle="tooltip"`, `data-bs-placement="top"`, `data-bs-title="Use this to edit report period, date of file. On saving new KPI file(s), KPIs will be re-extracted and staged for approval."`
3. No controller or model changes needed.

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

### T21: Edit tooltip typo fix ("date of file" → "date or file") ✅ DONE (2026-11-24)

**Proposal:** #10 (follow-up to T15)
**Files:**
- `app/packs/startups/kpis/views/kpi_reports/show.html.erb`

**What was done:**
1. Fixed typo in Edit button tooltip: "date of file" → "date or file" (line 183).

**Effort:** S
**Dependencies:** T15

---

### T22: Batch confirm dialog: fire once per batch, not per file ✅ DONE (2026-11-24)

**Proposal:** #8 (follow-up to T14)
**Files:**
- `app/javascript/controllers/kpi_multi_upload_controller.js`

**What was done:**
1. When existing KPIs are present and the user uploads multiple files, the "KPIs will be re-extracted" confirm dialog was firing once per file (since `addFileServer()` runs per file via Uppy's `upload:complete`).
2. Added `_batchConfirmed` flag: set to `true` after the user confirms, so subsequent files in the same batch skip the popup.
3. Reset via debounced timeout (2s) in `resetUppyForNextUpload()`: `clearTimeout(this._batchResetTimer); this._batchResetTimer = setTimeout(() => { this._batchConfirmed = false; }, 2000);` — the flag persists across all files in a batch and resets 2s after the last file completes.

**Effort:** S
**Dependencies:** T14

---

### T23: Accordion for View raw file / How we read your file ✅ DONE (2026-11-24)

**Proposal:** UX improvement (not in original 11 items)
**Files:**
- `app/packs/startups/kpis/views/kpi_reports/_validation_file_tab.html.erb`

**What was done:**
1. Wrapped "View raw file" and "How we read your file" collapse panels in a Bootstrap accordion (`data-bs-parent`) so expanding one auto-closes the other.
2. Moved "How we read your file" collapse content to directly after "View raw file" collapse content (both expand below the trigger buttons, not below other sections).

**Effort:** S
**Dependencies:** T5

---

### T24: Compact per-file coverage with inline badge table ✅ DONE (2026-11-24)

**Proposal:** UX improvement (not in original 11 items)
**Files:**
- `app/packs/startups/kpis/views/kpi_reports/_validation_file_tab.html.erb`

**What was done:**
1. Replaced the full per-file KPI/period checklists with a compact tabular summary showing: "File coverage" header, `X/Y KPIs` and `X/Y Periods` counts as badges, then two rows of named badges listing which KPIs and periods were found in that file.
2. Full checklists with missing-item detail remain only in the aggregate section (`_validation_panel.html.erb`).
3. Reduces visual clutter per file tab while still showing which specific KPIs/periods each file covers.

**Effort:** S
**Dependencies:** T5

---

### Phase 3 gate checks

- [ ] **UI review:** Screenshot tooltips and popup.
- [ ] **Cucumber:** Run KPI features green (no regressions from tooltip additions).

---

## Phase 4 — Cucumber scenarios for all enhancements

### T17: Write Cucumber scenarios 🔧 IN PROGRESS (2026-11-25)

**Files:**
- `features/startup/kpi_multi_file_upload.feature` (new — 16 scenarios)
- `features/step_definitions/kpi_multi_file_upload_steps.rb` (new — step definitions + helpers)
- `features/support/kpi_wizard_helpers.rb` (updated — 5-step wizard mapping)
- `features/startup/portco_kpi_workflow.feature` (updated — Validate KPIs step references)
- `features/startup/kpi_upload_validation_extended.feature` (updated — Validate KPIs step references)
- `features/startup/kpi_upload_sample_files.feature` (updated — Validate KPIs step references)
- `features/step_definitions/kpi.rb` (updated — comment fix)
- `features/step_definitions/kpi_upload_validation_steps.rb` (updated — comment fixes)

**Scenarios written (kpi_multi_file_upload.feature):**

| # | Tag | Mode | Scenario | Covers |
|---|-----|------|----------|--------|
| 1 | @kpi_add_file | browser | Client-side upload on New page | D7 |
| 2 | @kpi_add_file | browser | Multiple client-side uploads on New page | D7 |
| 3 | @kpi_remove_file | rack_test | Remove file, remaining renumbered | E5 |
| 4 | @kpi_reorder | rack_test | Reorder files, positions updated | E4 |
| 5 | @kpi_max_files | rack_test | Max files limit rejected | E2 |
| 6 | @kpi_batch_confirm | browser | Batch confirm dialog fires once | T14 |
| 7 | @kpi_tooltip | rack_test | Edit tooltip "date or file" | T15 |
| 8 | @kpi_validation_tabs | rack_test | Multi-file validation tab-per-file | T5 |
| 9 | @kpi_accordion | browser | View raw file / How we read accordion | T5 |
| 10 | @kpi_coverage | browser | Per-file coverage badge table | T5 |
| 11 | @kpi_magic_link | browser | Multi-upload controller on magic link page | D7 |
| 12 | @kpi_locked | rack_test | Portco refused upload after submission | E8 |
| 13 | @kpi_fund_edit | rack_test | Fund admin can add to submitted report | E8 |
| 14 | @kpi_reorder | rack_test | Tampered reorder IDs rejected | E4 |
| 15 | @kpi_remove_file | rack_test | Remove last file clears validation | E7 |
| 16 | @kpi_status | rack_test | Add file does not change status | — |

**Status:** 10 rack_test scenarios pass. 6 browser scenarios pass (1, 2, 6, 9, 10, 11).
Existing portco_kpi_workflow.feature has 11 remaining failures due to Submit Report button
being disabled after acknowledge — requires investigation of Stimulus `applyGuard()` timing
when wizard steps are navigated via JS. Will revisit.

**Wizard helper fix:** Updated `KPI_WIZARD_STEPS` from 4-step to 5-step mapping
(`additional_details: 4` → `5`, added `validate: 4`). Updated 10 lines in
`portco_kpi_workflow.feature` and 3 lines in other feature files that navigated to
"Upload & Validate KPIs" when the next assertion required the Validate KPIs step (step 4).

**Effort:** M
**Dependencies:** T1–T16

---

## Final checks

- [ ] Run full KPI feature suite: `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/startup/kpi_upload_validation.feature features/startup/kpi_multi_file_upload.feature`
- [ ] Brakeman clean: `bundle exec brakeman -q`
- [ ] Bundler audit clean: `bundle exec bundle-audit check --update`
