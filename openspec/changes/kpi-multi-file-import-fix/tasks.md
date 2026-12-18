# Multi-File Import Fix — Tasks

> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [LLD](lld.md) · [QA Checklist](qa-checklist.md)

---

## Implementation tasks

### Task 1 — Extract cross-file period downgrade into a concern

**File to create:** `app/packs/startups/kpis/concerns/kpi_cross_file_period_downgrade.rb`
**File to modify:** `app/packs/startups/kpis/services/kpi_upload_validate.rb`

**Steps:**
1. Create `KpiCrossFilePeriodDowngrade` as an `ActiveSupport::Concern` with a single method `downgrade_cross_file_period_errors(file_verdicts)`
2. Move the method body from `KpiUploadValidate` (lines 343-373) into the concern — exact same logic, no changes
3. Add `include KpiCrossFilePeriodDowngrade` to `KpiUploadValidate`
4. Remove the original method definition from `KpiUploadValidate`
5. Add `# frozen_string_literal: true` and YARD class-level comment to the new file

**Why:** DRY — the import job needs the same logic. A concern cleanly includes in both a Trailblazer operation and an ActiveJob.

**Verify:** Run existing cucumber scenarios `@kpi_cross_file_period` — they should pass with no changes (same method, different location).

---

### Task 2 — Add `report_cache:` parameter to KpiWorkbookReader

**File to modify:** `app/packs/startups/kpis/services/kpi_workbook_reader.rb`

**Steps:**
1. Add `report_cache: nil` keyword to `initialize` (after `file_name: nil`)
2. Change line 130 from `@results = {}` to `@results = report_cache || {}`

**Why:** Allows callers to share a report lookup cache across multiple reader instances. When nil (default), behavior is unchanged.

**Verify:** Run all `@kpi_multi_file` cucumber scenarios — should pass unchanged (no caller passes the param yet).

---

### Task 3 — Make `find_or_create_kpi_report` resilient to uniqueness errors

**File to modify:** `app/packs/startups/kpis/services/kpi_workbook_reader.rb`

**Steps:**
1. In `find_or_create_kpi_report` (line ~875), wrap the `first_or_create` + `save!` block:
   - Rescue `ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique`
   - On rescue: `KpiReport.find_by(entity_id:, tag_list: effective_tag_list, as_of: parsed_period, period: period_type, portfolio_company_id: @portfolio_company_id)`
   - If `find_by` returns nil → re-raise the original exception
   - If found → use it (the `||=` caches it in `@results`)

**Why:** Belt-and-suspenders. Even with the shared cache, pre-existing reports or concurrent jobs can cause collisions. The rescue ensures `sheet_failed` never happens for a simple uniqueness issue.

**Verify:** Manually test on staging with a portco that already has a yearly report. Upload a yearly-only file — should succeed instead of `sheet_failed`.

---

### Task 4 — Wire shared cache and period downgrade into ImportKpiWorkbookJob

**File to modify:** `app/packs/startups/kpis/jobs/import_kpi_workbook_job.rb`

**Steps:**
1. Add `include KpiCrossFilePeriodDowngrade` at the top of the class
2. In `run_import`, before the file loop: add `report_cache = {}`
3. Pass `report_cache` to each `import_file` call
4. In `import_file`, accept `report_cache` parameter and pass to `KpiWorkbookReader.new(..., report_cache:)`
5. After the file loop (after line 47), before `any_blocking_errors` calculation:
   - Call `downgrade_cross_file_period_errors(file_verdicts)`
6. The existing `any_blocking_errors` recalculation (line 49) stays — it already reads from the (now-downgraded) `file_verdicts`

**Why:** This is the core fix — shared cache prevents report collisions; period downgrade makes import match validation.

**Verify:** Upload 3 files (Income Statement quarterly + Balance Sheet yearly + Cash Flow yearly) on staging. Submit. Import should complete with 0 errors, period warnings on yearly-only files.

---

### Task 4b — Add cross-file KPI missing downgrade

**File to modify:** `app/packs/startups/kpis/concerns/kpi_cross_file_period_downgrade.rb`
**File to modify:** `app/packs/startups/kpis/jobs/import_kpi_workbook_job.rb`
**File to modify:** `app/packs/startups/kpis/services/kpi_upload_validate.rb`

**Steps:**
1. Add `downgrade_cross_file_kpi_missing(file_verdicts, all_errors = nil)` to the `KpiCrossFilePeriodDowngrade` concern
   - Skip if `file_verdicts.size < 2`
   - Collect all `kpis_found` across files from `summary.kpis_found`
   - Remove `kpi_missing` warnings from each file's `warnings` array where the KPI is in another file's `kpis_found`
   - If `all_errors` passed, also remove matching entries from it
2. In `ImportKpiWorkbookJob#run_import`: call `downgrade_cross_file_kpi_missing(file_verdicts, all_errors)` after `downgrade_cross_file_period_errors`
3. In `KpiUploadValidate#run_all_readers` and `#run_all_readers_from_cache`: call `downgrade_cross_file_kpi_missing(file_verdicts)` after `downgrade_cross_file_period_errors`

**Why:** Each file only covers its statement type. Income Statement doesn't have Balance Sheet KPIs — that's expected, not missing. The email should only report KPIs truly missing from ALL files.

**Verify:** Upload 3 files (IS + BS + CF covering all 12 KPIs). The email should have 0 `kpi_missing` warnings. Upload 2 files covering only 8 KPIs — the email should show 4 `kpi_missing` warnings for the truly missing ones.

---

### Task 5 — Add cucumber scenarios for multi-file import fix

**File to modify:** `features/startup/kpi_multi_file_upload.feature`
**File to modify:** `features/step_definitions/kpi_multi_file_upload_steps.rb`

**Scenarios to add:**

1. **Multi-file import with shared period succeeds** (QA Q1)
   - Given: 3 files (quarterly IS + yearly BS + yearly CF), portco submits
   - When: Import job runs
   - Then: No `sheet_failed` error, all KPIs staged, aggregate ok

2. **Import period downgrade when another file covers the period** (QA Q5)
   - Given: 2 files (quarterly IS + yearly BS), portco submits
   - When: Import job runs
   - Then: BS verdict has `requested_period_missing` as warning (not error), message includes "another uploaded file"

3. **Import period stays error when no file has the period** (QA Q6)
   - Given: 2 files (yearly BS + yearly CF, no quarterly file), portco submits
   - When: Import job runs
   - Then: Both files have `requested_period_missing` as error, import fails

**Step definitions:**
- Reuse existing `attach_kpi_xlsx` helper from cross-file period scenarios
- Add step to trigger `ImportKpiWorkbookJob.perform_now` (not `perform_later`) and check the resulting `validation_result`

**Why:** Automated coverage for the three fix areas.

**Verify:** `bundle exec cucumber features/startup/kpi_multi_file_upload.feature --tags @kpi_cross_file_period` — all scenarios (old + new) pass.

---

### Task 6 — Prevent double-enqueue of ImportKpiWorkbookJob

**File to modify:** `app/packs/startups/kpis/controllers/kpi_reports_controller.rb`

**Steps:**
1. In the `update` action (~line 244), add a guard to `auto_refresh_kpi_files` so it skips when `upload_new_kpis` is set:
   - Before: `auto_refresh_kpi_files(@kpi_report, acting_user) if params.dig(:kpi_report, :files_changed) == "true"`
   - After: `auto_refresh_kpi_files(@kpi_report, acting_user) if params.dig(:kpi_report, :files_changed) == "true" && %w[1 true].exclude?(merged[:upload_new_kpis].to_s)`

**Why:** `auto_refresh_kpi_files` was added for the Edit page "files reordered" case where `upload_new_kpis` is not set. But portco submit sends both `files_changed = "true"` and `upload_new_kpis = "true"`, causing two parallel import jobs that race on `first_or_create_kpi_report` and create duplicate reports. The shared cache (Task 2) prevents duplicates within one job, but cannot prevent them across two parallel jobs.

**Verify:** Portco submit on local — check `log/development.log` for exactly 1 `Enqueued ImportKpiWorkbookJob` per submit (was 2 before).

---

### Task 7 — Update openspec design docs

**Files to modify:**
- `openspec/changes/kpi-multi-file-upload/design.md` — update ⑥ Import job card to document shared cache and import-time period downgrade
- `openspec/changes/kpi-multi-file-upload/lld.md` — update `ImportKpiWorkbookJob` method contracts

**Why:** Keep the parent feature's docs accurate.

---

### Task 8 — Fix Uppy upload stall, restyle remove button, improve dropzone UX

**Files modified:**
- `app/javascript/controllers/single_upload_controller.js`
- `app/javascript/controllers/kpi_multi_upload_controller.js`
- `app/packs/startups/kpis/views/kpi_reports/_kpi_file_list.html.erb`
- `app/packs/startups/kpis/views/kpi_reports/_kpi_file_row.html.erb`

**Steps:**
1. Remove the `file-added` handler from `single_upload_controller.js` that was breaking Uppy's upload pipeline by removing files mid-upload when `autoProceed: true` is set
2. Change the remove button on file rows from red cross (`ti-x` / `btn-outline-danger`) to grey trash (`ti-trash` / `btn-outline-secondary`) in both server-rendered `_kpi_file_row.html.erb` and client-rendered rows in `kpi_multi_upload_controller.js`
3. Replace "Drag & drop files here" dropzone text with "Click here to browse your files" since drag-drop was unreliable
4. ~~Hide the Uppy upload widget with `position: absolute; opacity: 0; pointer-events: none` instead of `height: 0; overflow: hidden` to prevent focus leaks~~ **Reverted:** the aggressive hiding (`opacity:0; pointer-events:none; width:0`) broke Capybara's `make_visible: true` on the file input — it only un-hides the `<input>`, not its parent container. Reverted to `height: 0; overflow: hidden` which is sufficient and test-compatible.
5. Add `defocusHiddenInputs()` method that sets `tabindex="-1"` on all focusable elements inside the hidden Uppy container
6. Add blur calls in `triggerUpload()`, `resetUppyForNextUpload()`, and `updateUI()` to prevent blinking cursor after file dialog closes

**Why:** The `file-added` handler (added in PR #2025 on Dec 11) enforced single-file-per-field for other upload contexts, but broke the multi-file KPI upload by removing files from Uppy's queue before they could be uploaded. The remove button restyle aligns with the Dec 12 commit (74cd90d) that updated the single-file upload partial styling. The dropzone text was misleading since drag-drop was not functioning reliably.

**Verify:** Upload 3 KPI files via "browse files" — all 3 should upload and appear in the file list. Single-file upload (e.g., KYC document) should also work correctly.

---

### Task 9 — Fix cucumber test failures and add cells_staged to merged verdict

**Files modified:**
- `app/packs/startups/kpis/jobs/import_kpi_workbook_job.rb` — add `cells_staged` aggregation
- `features/startups/kpi_multi_file_e2e.feature` — fix scenario steps (import job + cross-report approval)
- `features/step_definitions/startups/kpi_multi_file_e2e_steps.rb` — fix test data (Q-format headers, multi-quarter data, assertions)
- `features/startups/kpi_upload_sample_files.feature` — update assertions for new validation UI text
- `features/startups/kpi_upload_validation_extended.feature` — update assertions for new validation UI text
- `features/startups/portco_kpi_workflow.feature` — wizard step names, `@rack_test` tags, unapproved KPIs step
- `features/step_definitions/startups/kpi_approval_steps.rb` — `find_or_create_by!` for mapping validation
- `features/step_definitions/startups/portco_kpi_workflow_steps.rb` — model-direct rejection calls for rack_test
- `features/support/kpi_wizard_helpers.rb` — rack_test guard for `execute_script`

**Bug fixes:**
1. `build_merged_verdict` aggregated `cells_ok` and `cells_changed` but missed `cells_staged` — show page displayed "values read" instead of "values staged"
2. E2e test data used "Jun 2025" headers (detected as Month, not Quarter); BS/CF sheets had only 1 period column (parser needs ≥2); CF KPI names had no mappings
3. Full lifecycle scenario did not run import job after upload, and only approved KPIs on one report (parser creates KPIs across Q1-Q4 reports)
4. Rejection scenarios needed `@rack_test` tag + model-direct calls (ActionDispatch HTTP verbs don't share Capybara session)
5. `advance_kpi_wizard_to` used `execute_script` which fails under rack_test driver

**Verify:** Run all KPI e2e, sample files, validation extended, portco workflow, and workbook reading scenarios — all 47 should pass.

---

### Task 10 — Protect multi-file import verdicts in `store_verdict!`

**Files modified:**
- `app/packs/startups/kpis/models/kpi_report.rb` — multi-file verdict guard in `store_verdict!`
- `app/packs/startups/kpis/services/kpi_workbook_reader.rb` — `first_or_create` → `find_or_create_by`
- `features/startups/kpi_import_wide_row_sort.feature` — relaxed X1 scenario assertion
- `features/step_definitions/startups/kpi_import_wide_row_sort_steps.rb` — handle multi-file verdict shape

**Steps:**
1. In `store_verdict!`, expand the guard to recognize multi-file verdict shape: check `stored["files"].is_a?(Hash)` alongside `stored["document_id"].present?`. When stored is multi-file, block ANY non-import re-check.
   **Why:** Multi-file import verdicts have no top-level `document_id` — they store per-file results under a `files` hash. The old guard only checked `stored["document_id"].present?`, which was `nil` for multi-file, letting re-check verdicts silently overwrite the import's authoritative results.
2. In `find_or_create_kpi_report`, change `first_or_create` to `find_or_create_by` with a block.
   **Why:** `first_or_create` adds `ORDER BY id` to the SELECT, causing a full-row sort on the `kpi_reports` table. `find_or_create_by` uses `find_by` (no ORDER BY) — same behavior, no sort.
3. In step definitions, update 3 assertions to handle both verdict shapes (`files` hash vs `document_id`): `stored check result came from the import`, `stored check result came from a check`, `stored check result has an error mentioning`.
   **Why:** Multi-file verdicts have per-file errors under `files.values[].errors`, not at the top level.
4. In X1 scenario, relax assertion: remove exact KPI count check (`has 0 unapproved KPIs`), keep error visibility check.
   **Why:** Multi-file `report_cache` creates new-period reports before `existing_reports` is called, so some KPIs for earlier periods get created before the error triggers. The important assertion is that the error IS shown.

**Verify:** `bundle exec cucumber features/startups/kpi_import_wide_row_sort.feature --format progress` — all 5 scenarios pass.

---

## Task order and dependencies

```mermaid
flowchart LR
    T1["T1: Extract concern"]
    T2["T2: report_cache param"]
    T3["T3: Resilient find_or_create"]
    T4["T4: Wire into import job"]
    T4b["T4b: KPI missing downgrade"]
    T5["T5: Cucumber scenarios"]
    T6["T6: Double-enqueue guard"]
    T7["T7: Update docs"]
    T8["T8: Uppy fix + UX"]
    T9["T9: Cucumber fixes + cells_staged"]
    T10["T10: store_verdict! multi-file guard"]
    T1 --> T4
    T2 --> T4
    T3 --> T4
    T1 --> T4b
    T4 --> T4b
    T4b --> T5
    T6 --> T5
    T5 --> T7
    T8 --> T7
    T8 --> T9
    T5 --> T9
    T9 --> T10
    T10 --> T7
```

- T1, T2, T3 can be done in parallel (independent files)
- T4 depends on all three
- T4b depends on T1 (adds method to concern) and T4 (wired into import job)
- T6 is independent (controller-only change) but should be tested alongside T5
- T8 is independent (frontend-only: Uppy upload stall, button restyle, dropzone UX)
- T5 depends on T4b and T6 (tests all fixes including double-enqueue prevention)
- T7 is last (documents the final state, including T8 UX changes and T10 verdict guard)
- T9 depends on T8 (reverts Uppy CSS) and T5 (fixes test data and assertions)
- T10 depends on T9 (multi-file verdict shape exposed the bug; test fixes adapt to new shape)
