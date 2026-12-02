# Multi-File Import Fix — Low-Level Design

> **Audience:** Reviewing developer.
> **Additive to:** [Design](design.md) — go one level deeper; do not restate.
> **Parent LLD:** [kpi-multi-file-upload/lld.md](../kpi-multi-file-upload/lld.md)

> **Planning phase — no code changes.**

---

## Method contracts

### KpiWorkbookReader#initialize — new parameter

| Parameter | Type | Default | Purpose |
|---|---|---|---|
| `report_cache:` | `Hash, nil` | `nil` | When non-nil, used as `@results` instead of a fresh `{}`. Allows multiple reader instances to share the same report lookup cache. |

- When `report_cache: nil` → `@results = {}` (existing behavior)
- When `report_cache: {}` (or any Hash) → `@results = report_cache`
- The caller owns the Hash lifetime — the reader reads and writes keys but never replaces the object

### KpiWorkbookReader#find_or_create_kpi_report — rescue block

**Current flow:**
```
@results[key] ||= KpiReport.where(...).first_or_create.tap { |r| r.save! unless r.persisted? }
```

**New flow:**
```
@results[key] ||= begin
  KpiReport.where(...).first_or_create.tap { |r| r.save! unless r.persisted? }
rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique => e
  found = KpiReport.find_by(entity_id:, tag_list:, as_of:, period:, portfolio_company_id:)
  raise e unless found
  found
end
```

- Only `RecordInvalid` and `RecordNotUnique` are rescued — other errors propagate
- `find_by` uses the same 5-column scope as the `where` clause
- If `find_by` returns `nil`, the original exception is re-raised (should never happen, but safety)
- The found report is cached in `@results[key]` via the `||=`

### ImportKpiWorkbookJob#run_import — changes

| Line area | Current | New |
|---|---|---|
| Before file loop | `file_verdicts = {}` | `report_cache = {}` added before `file_verdicts = {}` |
| Inside file loop | `import_file(kpi_report, document, kpi_mappings, user, portfolio_company, update_existing_kpis, all_errors, file_verdicts)` | Add `report_cache` parameter |
| After file loop, before `build_merged_verdict` | `any_blocking_errors = file_verdicts.values.any? { ... }` | Insert `downgrade_cross_file_period_errors(file_verdicts)` then recalculate `any_blocking_errors` |

### ImportKpiWorkbookJob#import_file — changes

| Parameter | Change |
|---|---|
| New: `report_cache` | Passed through to `KpiWorkbookReader.new(..., report_cache:)` |

### KpiCrossFilePeriodDowngrade concern

**File:** `app/packs/startups/kpis/concerns/kpi_cross_file_period_downgrade.rb`

- `ActiveSupport::Concern` module
- Two methods:
  1. `downgrade_cross_file_period_errors(file_verdicts)` — extracted from `KpiUploadValidate`
  2. `downgrade_cross_file_kpi_missing(file_verdicts, all_errors = nil)` — new
- Included by both `KpiUploadValidate` and `ImportKpiWorkbookJob`

### downgrade_cross_file_kpi_missing — method contract

| Parameter | Type | Purpose |
|---|---|---|
| `file_verdicts` | `Hash` | Per-file verdicts keyed by doc_id/client_index (mutated in place) |
| `all_errors` | `Array, nil` | Optional — the import job's `all_errors` accumulator for the email; entries removed in place |

**Algorithm:**
1. Return early if `file_verdicts.size < 2`
2. Collect `all_found_kpis` — union of `summary.kpis_found` from all files (normalized)
3. For each file verdict:
   - Find `kpi_missing` warnings where the KPI name is in `all_found_kpis`
   - Remove those warnings from the file's `warnings` array
4. If `all_errors` is provided:
   - Remove entries where `msg` matches a `kpi_missing` message for a KPI in `all_found_kpis`

### KpiUploadValidate — changes

| Change | Detail |
|---|---|
| Remove `downgrade_cross_file_period_errors` method definition | Replaced by concern include |
| Add `include KpiCrossFilePeriodDowngrade` | At top of class |
| Calls to `downgrade_cross_file_period_errors` | Unchanged — same method name, now from concern |

---

## Error mapping

| Error code | Current (import) | After fix (import) |
|---|---|---|
| `sheet_failed` with "already exists" message | `:error` — blocks import, reopens report | Should not occur — shared cache prevents collision; rescue catches edge cases |
| `requested_period_missing` (file has only yearly in quarterly report, another file has quarterly) | `:error` — blocks import | `:warning` — downgraded by cross-file check, with "(another uploaded file covers this period)" suffix |
| `requested_period_missing` (no file has the requested period) | `:error` | `:error` — unchanged, stays blocking |
| `kpi_missing` (KPI not in this file, but IS in another file) | `:warning` — appears in per-file verdict + email | Removed from per-file verdict + filtered from `all_errors` email list |
| `kpi_missing` (KPI not in ANY file) | `:warning` | `:warning` — unchanged, stays in per-file verdict + email |

---

## Data flow: shared report cache

```mermaid
sequenceDiagram
    participant J as run_import
    participant R1 as Reader (Cash Flow)
    participant R2 as Reader (Balance Sheet)
    participant R3 as Reader (Income Stmt)
    participant C as report_cache {}

    J->>C: report_cache = {}
    J->>R1: new(..., report_cache: C)
    Note right of R1: @results = C (shared ref)
    R1->>C: write "2026-03-31:Year:Actual" → KpiReport#X
    R1-->>J: file_verdicts["14320"] = verdict

    J->>R2: new(..., report_cache: C)
    Note right of R2: @results = C (shared ref)
    R2->>C: read "2026-03-31:Year:Actual" → HIT, KpiReport#X
    Note right of R2: No DB call, no collision
    R2-->>J: file_verdicts["14321"] = verdict

    J->>R3: new(..., report_cache: C)
    R3->>C: write "2026-03-31:Quarter:Actual" → KpiReport#Y (this report)
    R3-->>J: file_verdicts["14322"] = verdict

    J->>J: downgrade_cross_file_period_errors(file_verdicts)
    J->>J: downgrade_cross_file_kpi_missing(file_verdicts, all_errors)
    J->>J: build_merged_verdict(kpi_files, file_verdicts)
```

---

## Edge cases

| Edge case | Handling |
|---|---|
| Single-file import | `report_cache` has one writer; period downgrade skips (`size < 2`); no behavioral change |
| Pre-existing yearly report from a previous import (before this fix) | Shared cache doesn't help (report wasn't created by this job run). The rescue in `find_or_create_kpi_report` catches the collision and falls back to `find_by`. |
| Same file has both quarterly and yearly data | Single reader handles this internally — `@results` cache is per `(period, type, tag)` key. No cross-reader issue. |
| `report_cache` passed to dry_run validation | Harmless — `validate` calls `process_workbook` which calls `process_sheet` → `process_kpi_row`, but `save_kpi_data` is skipped in dry_run. `find_or_create_kpi_report` is only called from `save_kpi_data`. |
| Concurrent Sidekiq jobs for same portco+period | The rescue block handles this — if another job creates the report between our SELECT and INSERT, we find it. |
| `tag_list` mismatch between files | Different tags = different cache keys. No cross-contamination. |

---

## Concern file structure

```
app/packs/startups/kpis/
├── concerns/
│   └── kpi_cross_file_period_downgrade.rb    # NEW — extracted from KpiUploadValidate
├── jobs/
│   └── import_kpi_workbook_job.rb            # MODIFIED — shared cache + period downgrade
├── services/
│   ├── kpi_upload_validate.rb                # MODIFIED — include concern, remove method
│   └── kpi_workbook_reader.rb                # MODIFIED — report_cache param + rescue
```

---

## Query impact

| Query | Before | After | N+1 risk |
|---|---|---|---|
| `KpiReport.where(...).first_or_create` in `find_or_create_kpi_report` | Runs per file per period | Cache hit for 2nd+ file with same period — 0 queries | Reduced |
| `KpiReport.find_by(...)` in rescue | N/A | Only on collision (rare) — 1 query | None |
| All other queries | Unchanged | Unchanged | — |
