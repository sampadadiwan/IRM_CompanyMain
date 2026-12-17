# KPI Multi-File Upload & Import Fix — Technical Design

> **Audience:** Engineering team
> **Branches:** `feature/kpi-multi-file-import-fix` (main fix), `feature/kpi-report-status-fix` (status/rejection)
> **Staging branch:** `staging-kpi-combined` (merges both)
> **Date:** 2026-12-17

---

## Table of Contents

- [1. What changed and why](#1-what-changed-and-why)
- [2. Core files touched](#2-core-files-touched)
  - [2a. Multi-file import fix branch](#2a-multi-file-import-fix-branch)
  - [2b. Report status fix branch](#2b-report-status-fix-branch)
- [3. Bug fixes](#3-bug-fixes)
- [4. New files introduced](#4-new-files-introduced)
- [5. Verdict shapes reference](#5-verdict-shapes-reference)
- [6. Test coverage map](#6-test-coverage-map)
- [7. Deployment checklist](#7-deployment-checklist)

---

## 1. What changed and why

### The feature

Fund managers can now upload **multiple Excel files** per KPI report (e.g., Income Statement + Balance Sheet + Cash Flow as separate files). Previously, only a single workbook per report was supported.

### Key changes at a high level

| Area | What changed | Why |
|------|-------------|-----|
| **Upload UI** | New multi-file Uppy controller, file list partial, drag-and-drop | Support multiple file selection and display |
| **Validation** | Per-file validation tabs, cross-file period/KPI dedup | Each file is validated independently; cross-file conflicts (same period in multiple files, KPIs split across files) are resolved post-validation |
| **Import job** | Shared report cache, cross-file downgrades, merged verdict | Multiple readers must share reports (not create duplicates); period/KPI warnings must be resolved across files |
| **Verdict storage** | `store_verdict!` guard expanded for multi-file shape | Multi-file verdicts have no top-level `document_id` — the old guard didn't protect them from re-check overwrite |
| **Wizard flow** | 5-step wizard (was 4) | "Upload & Validate KPIs" split into "Upload KPIs" + "Validate KPIs" |
| **Report status** | Status set on create, rejection notifications, approve-all | Reports created with files get `draft_saved` immediately; fund can reject with notification; bulk approval job |

---

## 2. Core files touched

### 2a. Multi-file import fix branch

#### `app/packs/startups/kpis/models/kpi_report.rb`

**`store_verdict!(verdict)`** — The concurrency guard that prevents background re-checks from overwriting import verdicts.

- **Old behavior:** Checked `stored["document_id"].present?` — worked for single-file verdicts only
- **New behavior:** Also checks `stored["files"].is_a?(Hash)` for multi-file verdicts. When stored is multi-file, blocks re-checks for files already in the `files` hash. Allows checks of NEW workbooks (user replaced the file) to overwrite the old import.
- **Why it matters:** Without this fix, any user opening the KPI report edit page after a multi-file import would trigger an auto re-check that silently replaces the import's authoritative results with a dry-run check result. The import verdict contains actual save outcomes (cells_staged, cells_changed); the re-check cannot see these.

```
Guard logic:
  stored is import? AND new is NOT import? AND stored has doc reference?
    → If stored is multi-file: block only if new doc_id is IN stored['files'] hash
    → If stored is single-file: block only if doc_ids match
    → If new has no doc_id: always block (abandoned file, never saved)
```

**`notify_fund_of_submission!`** / **`reopen_after_failed_import!`** — Changed recipient lookup to use `employees.with_tag('Kpi')` with fallback to all employees.

---

#### `app/packs/startups/kpis/services/kpi_workbook_reader.rb`

**`initialize`** — New optional `report_cache: nil` keyword. When provided, `@results` uses the shared hash instead of a fresh `{}`.

- **Why:** In multi-file imports, each file gets its own `KpiWorkbookReader` instance. Without a shared cache, two files with data for the same period would each try to `find_or_create` the same `KpiReport`, causing uniqueness collisions.

**`find_or_create_kpi_report`** — Two changes:
1. `first_or_create` → `find_or_create_by` — Avoids `ORDER BY id` full-row sort on `kpi_reports` table
2. `rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique` — Belt-and-suspenders fallback to `find_by` if the cache doesn't prevent a collision (concurrent jobs, pre-existing reports)

---

#### `app/packs/startups/kpis/jobs/import_kpi_workbook_job.rb`

**`run_import`** — Major changes:
1. Creates `report_cache = {}` before the file loop, passes to each reader
2. Calls `downgrade_cross_file_period_errors(file_verdicts)` after all files processed
3. Calls `downgrade_cross_file_kpi_missing(file_verdicts, all_errors)` after period downgrade
4. Recalculates `any_blocking_errors` from downgraded verdicts

**`build_merged_verdict(kpi_files, file_verdicts)`** — New method that produces the multi-file verdict shape:
```json
{
  "files": { "<doc_id>": { "ok": true, "errors": [], "warnings": [], "summary": {...} }, ... },
  "aggregate": { "ok": true, "total_errors": 0, "total_warnings": 0 },
  "summary": { "cells_ok": N, "cells_changed": N, "cells_staged": N, "kpis_found": [...] },
  "source": "import",
  "generated_at": "..."
}
```

---

#### `app/packs/startups/kpis/concerns/kpi_cross_file_period_downgrade.rb` (NEW)

Extracted from `KpiUploadValidate`. Two stateless methods included in both `KpiUploadValidate` and `ImportKpiWorkbookJob`:

1. **`downgrade_cross_file_period_errors(file_verdicts)`** — When one file has a period that another file lacks, the missing file's `requested_period_missing` error becomes a warning (not blocking)
2. **`downgrade_cross_file_kpi_missing(file_verdicts, all_errors = nil)`** — When a KPI is found in one file but missing in another, removes the `kpi_missing` warning from the file that doesn't have it (each file only covers its statement type)

Both skip when `file_verdicts.size < 2` (single-file — no cross-file dedup needed).

---

#### `app/packs/startups/kpis/services/kpi_upload_validate.rb`

- Extracted `downgrade_cross_file_period_errors` to concern (behavior unchanged)
- Added `downgrade_cross_file_kpi_missing` call in `run_all_readers` and `run_all_readers_from_cache`
- New `run_all_readers` / `run_all_readers_from_cache` methods for multi-file validation (iterate over all attached KPI documents)
- `resolve_source` updated to detect multiple files and route to multi-file validation path

---

#### `app/packs/startups/kpis/controllers/kpi_reports_controller.rb`

- **Double-enqueue guard:** `auto_refresh_kpi_files` skips when `upload_new_kpis` is set (the `after_commit :import_kpis` callback already enqueues the import job)
- New actions for multi-file: file list management, file ordering, per-file validation
- `validate_upload` updated to handle multi-file validation responses

---

#### `app/packs/startups/kpis/workflow_checks/kpi_report/import.rb`

- Updated to handle both verdict shapes: checks `verdict["files"]` for multi-file OR `verdict["document_id"]` for single-file
- Reads `verdict.dig("aggregate", "ok")` for multi-file aggregate status

---

#### Frontend (JavaScript + ERB)

| File | Change |
|------|--------|
| `kpi_multi_upload_controller.js` (NEW) | Stimulus controller for multi-file upload: file queue, Uppy integration, file ordering, per-file validation |
| `kpi_xlsx_report_controller.js` | Updated for multi-file: validates all files, handles per-file upload events |
| `single_upload_controller.js` | Removed `file-added` handler that broke multi-file upload pipeline |
| `_kpi_file_list.html.erb` (NEW) | Server-rendered file list with sortable rows, remove buttons |
| `_kpi_file_row.html.erb` (NEW) | Individual file row partial |
| `_validation_file_tab.html.erb` (NEW) | Per-file validation tab showing errors/warnings for each uploaded file |
| `_validation_panel.html.erb` | Refactored to show per-file tabs for multi-file, aggregate summary |
| `_form.html.erb` | Wizard step changes: 5-step flow, multi-file upload area |

---

### 2b. Report status fix branch

#### `app/packs/startups/kpis/models/kpi_report.rb`

- **`draft_saved` on create:** Reports created with files attached get `status: 'draft_saved'` immediately (not `nil`)
- **`reopen_for_portco!`** — Changed from `link_sent` to `draft_saved` status on reopen

#### `app/packs/startups/kpis/mailers/kpi_report_rejection_notifier.rb` (NEW)

- Notifies portco contacts when fund admin rejects a KPI submission
- Delivers via Noticed gem

#### `app/packs/startups/kpis/jobs/kpi_approve_all_job.rb`

- Bulk approval job for approving all KPIs on a report at once

#### `app/packs/startups/kpis/controllers/kpi_reports_controller.rb`

- Rejection action with notification dispatch
- Grid view enhancements for status display

---

## 3. Bug fixes

### Bug 1: `store_verdict!` multi-file guard (CRITICAL)

- **Symptom:** Multi-file import verdict silently replaced by re-check when user opens edit page
- **Root cause:** Guard checked `stored["document_id"].present?` — nil for multi-file verdicts
- **Fix:** Check `stored["files"].is_a?(Hash)` as alternate shape detection
- **Edge case handled:** New workbook (different document) SHOULD replace old import (E3 scenario)
- **File:** `kpi_report.rb` → `store_verdict!`

### Bug 2: `first_or_create` full-row sort

- **Symptom:** Slow queries during import — `ORDER BY id` on `kpi_reports` table
- **Root cause:** `first_or_create` adds `ORDER BY` to SELECT; unnecessary since we want any matching record
- **Fix:** `find_or_create_by` uses `find_by` (no ORDER BY)
- **File:** `kpi_workbook_reader.rb` → `find_or_create_kpi_report`

### Bug 3: Double import job enqueue

- **Symptom:** Duplicate KPI reports created during portco submit
- **Root cause:** Both `after_commit :import_kpis` and `auto_refresh_kpi_files` fired, enqueuing two parallel import jobs
- **Fix:** Guard `auto_refresh_kpi_files` to skip when `upload_new_kpis` is set
- **File:** `kpi_reports_controller.rb` → `update` action

### Bug 4: Uppy upload stall

- **Symptom:** Multi-file upload silently fails — files selected but never uploaded
- **Root cause:** `single_upload_controller.js` `file-added` handler removed files from Uppy queue before upload with `autoProceed: true`
- **Fix:** Removed the handler (added in PR #2025, Dec 11)
- **File:** `single_upload_controller.js`

### Bug 5: Cross-file period/KPI warnings in import

- **Symptom:** Import shows `requested_period_missing` errors that validation cleared; email shows all KPIs as missing even when found across files
- **Root cause:** Import job didn't run cross-file downgrades (only validation did)
- **Fix:** Extracted downgrades to concern, included in both
- **Files:** `kpi_cross_file_period_downgrade.rb`, `import_kpi_workbook_job.rb`

---

## 4. New files introduced

| File | Purpose |
|------|---------|
| `app/packs/startups/kpis/concerns/kpi_cross_file_period_downgrade.rb` | Cross-file period + KPI missing downgrade logic |
| `app/javascript/controllers/kpi_multi_upload_controller.js` | Stimulus controller for multi-file upload |
| `app/packs/startups/kpis/views/kpi_reports/_kpi_file_list.html.erb` | Multi-file list partial |
| `app/packs/startups/kpis/views/kpi_reports/_kpi_file_row.html.erb` | File row partial |
| `app/packs/startups/kpis/views/kpi_reports/_validation_file_tab.html.erb` | Per-file validation tab |
| `app/packs/startups/kpis/mailers/kpi_report_rejection_notifier.rb` | Rejection notification mailer |
| `app/javascript/controllers/kpi_rejection_tracker_controller.js` | Rejection tracking UI |
| `db/migrate/20261117120000_add_position_to_documents.rb` | Document ordering support (position column) |
| `features/startups/kpi_multi_file_e2e.feature` | End-to-end cucumber scenarios |
| `features/startups/kpi_multi_file_upload.feature` | Multi-file upload cucumber scenarios |

---

## 5. Verdict shapes reference

### Single-file verdict (unchanged)

```json
{
  "source": "import",
  "document_id": 123,
  "ok": true,
  "errors": [],
  "warnings": [],
  "summary": {
    "cells_ok": 12,
    "cells_changed": 3,
    "cells_staged": 15,
    "kpis_found": ["Revenue", "EBITDA"]
  },
  "generated_at": "2026-12-17T10:00:00Z"
}
```

### Multi-file verdict (new)

```json
{
  "source": "import",
  "files": {
    "123": {
      "ok": true,
      "errors": [],
      "warnings": [],
      "summary": { "cells_ok": 6, "cells_changed": 2, "cells_staged": 8, "kpis_found": ["Revenue", "EBITDA"] }
    },
    "456": {
      "ok": true,
      "errors": [],
      "warnings": [],
      "summary": { "cells_ok": 4, "cells_changed": 1, "cells_staged": 5, "kpis_found": ["Cash", "Assets"] }
    }
  },
  "aggregate": {
    "ok": true,
    "total_errors": 0,
    "total_warnings": 0
  },
  "summary": {
    "cells_ok": 10,
    "cells_changed": 3,
    "cells_staged": 13,
    "kpis_found": ["Revenue", "EBITDA", "Cash", "Assets"]
  },
  "generated_at": "2026-12-17T10:00:00Z"
}
```

### How to detect which shape

```ruby
if verdict["files"].is_a?(Hash)
  # Multi-file: iterate verdict["files"].each { |doc_id, file_verdict| ... }
  # Aggregate: verdict["aggregate"]["ok"]
else
  # Single-file: verdict["document_id"], verdict["ok"], verdict["errors"]
end
```

---

## 6. Test coverage map

### Feature files directly testing multi-file changes

| Feature file | Scenarios | Tests |
|-------------|-----------|-------|
| `kpi_multi_file_upload.feature` | 18 | Multi-file upload, validation, cross-file period/KPI dedup |
| `kpi_multi_file_e2e.feature` | 23 | Full lifecycle: upload → validate → import → approve → reject |
| `kpi_import_wide_row_sort.feature` | 11 | `store_verdict!` guard, large verdict handling, re-check protection |

### Feature files indirectly impacted (share changed code paths)

| Feature file | Scenarios | Why impacted |
|-------------|-----------|-------------|
| `portco_kpi_workflow.feature` | 51 | Wizard steps, rejection flow, import job |
| `kpi_upload_validation_extended.feature` | 33 | Validation UI text changes |
| `kpi_upload_validation.feature` | 20 | `KpiUploadValidate` service |
| `kpi_upload_sample_files.feature` | 15 | Validation UI text changes |
| `kpi_workbook_reading.feature` | 10 | `KpiWorkbookReader` changes |
| `kpi_workbook_onboarding_gaps.feature` | 24 | `KpiWorkbookReader` changes |
| `portco_kpi_upload.feature` | 3 | Upload flow |
| `kpi_report_journey*.feature` | 35 | Journey checks read verdict |

### Feature files unlikely to break (use KPI models, not changed paths)

All remaining `kpi_*.feature` files (~155 scenarios): approval, cumulation, currency, charts, mappings, reminders, budget views, parse period.

---

## 7. Deployment checklist

- [ ] Run all 44 KPI feature files on CI (staging-kpi-combined branch)
- [ ] Verify on staging: single-file upload still works (no regression)
- [ ] Verify on staging: multi-file upload (3 files: IS + BS + CF)
- [ ] Verify on staging: open edit page after import — verdict survives re-check
- [ ] Verify on staging: replace workbook with new file — verdict updates
- [ ] Verify on staging: portco submit → import → approve → reject cycle
- [ ] Check Sidekiq logs: exactly 1 ImportKpiWorkbookJob per submit (not 2)
- [ ] Migration: `add_position_to_documents` runs cleanly
- [ ] No schema_test.rb conflicts on merge to main
