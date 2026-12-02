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

### Task 6 — Update openspec design docs

**Files to modify:**
- `openspec/changes/kpi-multi-file-upload/design.md` — update ⑥ Import job card to document shared cache and import-time period downgrade
- `openspec/changes/kpi-multi-file-upload/lld.md` — update `ImportKpiWorkbookJob` method contracts

**Why:** Keep the parent feature's docs accurate.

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
    T6["T6: Update docs"]
    T1 --> T4
    T2 --> T4
    T3 --> T4
    T1 --> T4b
    T4 --> T4b
    T4b --> T5
    T5 --> T6
```

- T1, T2, T3 can be done in parallel (independent files)
- T4 depends on all three
- T4b depends on T1 (adds method to concern) and T4 (wired into import job)
- T5 depends on T4b (tests all fixes including KPI missing downgrade)
- T6 is last (documents the final state)
