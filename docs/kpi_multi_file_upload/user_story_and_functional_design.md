# KPI Multi-File Upload — User Story & Functional Design

## The Problem

Portfolio companies typically maintain their KPIs across multiple financial statements:

- **Income Statement (IS)** — Revenue, Expenses, EBITDA, Net Profit
- **Balance Sheet (BS)** — Total Assets, Total Liabilities, Net Worth
- **Cash Flow Statement (CF)** — Operating Cash Flow, CapEx, Free Cash Flow

Previously, the system accepted **one file per KPI report**. This forced portcos to manually consolidate all financial statements into a single workbook before uploading — an error-prone and tedious step that caused:

- Portcos delaying submissions because "my file isn't ready yet"
- Copy-paste errors when merging sheets from different source systems
- Confusion when a portco's ERP exports separate files per statement
- Fund teams getting pushback: "just take my files as they are"

**Multi-file upload lets portcos submit their data as-is** — separate files for separate statements, up to 10 files per report.

---

## User Stories

### US-1: Portco uploads multiple files for a single KPI report

> **As a** portfolio company finance user,
> **I want to** upload multiple Excel files (one per financial statement) against a single KPI report,
> **So that** I don't have to consolidate everything into one workbook before submitting.

**Acceptance criteria:**
- Upload up to 10 `.xlsx` / `.xls` / `.csv` files per report
- Each file is validated independently (per-file verdict panel)
- An aggregate verdict shows the combined coverage across all files
- Files can be added, removed, and reordered before submission
- The order of files determines precedence: last file wins for duplicate KPIs

### US-2: Fund manager uploads multiple files on behalf of a portco

> **As a** fund manager,
> **I want to** upload multiple Excel files when creating or editing a KPI report for a portfolio company,
> **So that** I can import data from different source files without manually merging them.

**Acceptance criteria:**
- Same multi-file widget available on both New Report and Edit Report pages
- Files on New Report page are collected client-side (Stimulus controller) and created as Documents on save
- Files on Edit Report page are managed server-side with Turbo Stream add/remove/reorder

### US-3: Cross-file intelligence

> **As a** user uploading multiple files,
> **I want** the system to understand that different files cover different KPIs and periods,
> **So that** I don't get false errors when File A is missing something that File B provides.

**Acceptance criteria:**
- If File A lacks the requested period but File B has it → period-missing error downgraded to a warning on File A
- If a KPI is missing from File A (Balance Sheet) but found in File B (Income Statement) → missing-KPI warning removed from File A
- Cross-file intelligence applies to both validation (dry-run) and import (real run)

---

## Two Workflows, Same Multi-File Support

### Workflow 1: Portco Self-Reporting (the main flow)

The fund creates a report shell, sends a magic link, and the portco fills it in.

```
Fund creates shell → Fund sends magic link → Portco uploads files →
Portco saves draft → Portco submits → Background import → Fund reviews → Fund closes
```

| Step | Actor | Action | Report Status | Import Status |
|------|-------|--------|:-------------:|:-------------:|
| 1 | Fund | Creates shell report (entity, portco, as_of, period, tag=Actual) | `shell_created` | — |
| 2 | Fund | Clicks "Send upload request" — portco gets magic link email (valid 15 days) | `link_sent` | — |
| 3 | Portco | Opens magic link (no login needed), uploads Excel file(s), clicks **Save Draft** | `draft_saved` | — |
| 4 | Portco | Reviews validation panel, acknowledges warnings, clicks **Submit Report** | `submitted` | `pending` |
| 5 | System | `ImportKpiWorkbookJob` runs: parses each file in position order, creates/updates KPI rows as unapproved | `submitted` | `imported` |
| 5a | System | *(if import fails)* Report reopened for portco to fix | `draft_saved` | `failed` |
| 6 | System | On success: emails fund employees tagged "Kpi" that the portco submitted | `submitted` | `imported` |
| 7 | Fund | Reviews extracted KPIs on grid view (staged values in orange), approves/rejects | `submitted` | `imported` |
| 8 | Fund | Clicks **Close Report** — approves ALL remaining unapproved KPIs across all periods | `reviewed` | `imported` |

### Workflow 2: Fund Uploads Directly (no portco involvement)

The fund handles everything. No magic link, no submit gate.

| Step | Actor | Action | Report Status | Import Status |
|------|-------|--------|:-------------:|:-------------:|
| 1 | Fund | Creates new KPI report on New page | `shell_created` | — |
| 2 | Fund | Uploads Excel file(s), fills metadata, clicks **Save** | `draft_saved` | — |
| 3 | System | `ImportKpiWorkbookJob` runs (triggered after Documents are created) | — | — |
| 4 | Fund | Reviews extracted KPIs, approves, clicks **Close Report** | `reviewed` | — |

**Key difference:** No `link_sent`, no `submitted` status, no submit gate, no `import_status` tracking. The fund is never locked out.

---

## Report Status Lifecycle

### KpiReport.status (5 values, enum)

```
shell_created → link_sent → draft_saved → submitted → reviewed
```

| Status | Badge | Set When | Portco Can Edit? | Fund Can Edit? |
|--------|:-----:|----------|:---:|:---:|
| `shell_created` | Grey | Report first created | Yes | Yes |
| `link_sent` | Blue | "Send upload request" runs — magic link emailed to portco | Yes | Yes |
| `draft_saved` | Yellow | First form Save (from shell_created or link_sent), or reopened after failed import | Yes | Yes |
| `submitted` | Green | Portco clicks "Submit Report" and passes the validation gate | **No** | Yes |
| `reviewed` | Blue/Primary | Fund clicks "Close Report" | **No** | Yes |

**The only real permission gate is `submitted`** — that's when the portco loses editing access. The first three statuses are functionally identical for permissions.

### KpiReport.import_status (3 values, string column)

Populated only in the portco-upload flow:

| Value | Meaning |
|-------|---------|
| `nil` | No import attempted yet (or fund-upload flow) |
| `pending` | Portco submitted; `ImportKpiWorkbookJob` enqueued but not finished |
| `imported` | Import succeeded; KPIs staged as unapproved; fund notified |
| `failed` | Import hit blocking errors; report reopened to `draft_saved` |

### Kpi.status (individual data points)

| Value | Meaning |
|-------|---------|
| `unapproved` | Staged by import; visible to fund but not yet confirmed |
| `approved` | Fund approved the value (individual approve or Close Report) |

### Fund-side actions that change status

| Action | From → To | What Happens |
|--------|-----------|-------------|
| **Reopen** (`reopen_for_portco!`) | submitted/reviewed → `draft_saved` | Clears submitted_at, import_status, fund_notified_at; re-sends magic link (→ `link_sent`) |
| **Close Report** (`mark_reviewed`) | any → `reviewed` | Approves ALL unapproved KPIs for the portco across all periods |
| **Reject All Staged** | stays same | Destroys unapproved KPIs; auto-deletes empty reports (protects `link_sent` portco reports from deletion) |

---

## Multi-File Upload: How It Works

### Storage

Files are `Document` records with `name: "KPIs"`, attached polymorphically to the `KpiReport`. Each document has a `position` column (1-based) that determines processing order.

```ruby
kpi_report.kpi_files  # → documents.where(name: "KPIs").order(position IS NULL, position, created_at)
```

**Limit:** `MAX_KPI_FILES = 10` per report.

### Two UI Modes

| Context | Storage | How Files Are Managed |
|---------|---------|----------------------|
| **Edit page** (persisted report) | Server-side Documents | Turbo Stream endpoints: `add_kpi_file`, `remove_kpi_file`, `reorder_kpi_files` |
| **New page** (unpersisted report) | Client-side collection via Stimulus | Files uploaded to Shrine cache → JSON refs in `kpi_file_data[]` hidden fields → Documents created on form Save |

### Validation Pipeline (dry-run, synchronous)

```
Upload file → Shrine cache → POST validate_upload
  → KpiUploadValidate.call(...)
    → For each file: KpiWorkbookReader.new(dry_run: true).validate
      → Process all visible sheets
      → Header detection, KPI matching, value parsing, plausibility checks
    → Cross-file downgrades:
      1. Period missing in File A but present in File B → downgrade error to warning
      2. KPI missing in File A but found in File B → remove warning
    → Build merged verdict (aggregate across all files)
    → Persist verdict on report
  → Turbo Stream updates validation panel
```

### Import Pipeline (background, Sidekiq)

```
ImportKpiWorkbookJob.perform_later(report_id, user_id)
  → Load shared state: report_cache = {}
  → For each file in position order:
      → KpiWorkbookReader.new(report_cache: report_cache).extract_kpis
        → Process all visible sheets
        → For each data row: find_or_create Kpi as unapproved
        → KpiCumulateJob (per file)
  → Cross-file downgrades (same as validation)
  → KpiPercentageChangeJob
  → If portco flow:
      Success → import_status = 'imported', notify fund
      Failure → reopen_after_failed_import! (back to draft_saved)
```

### File Order = Precedence (Last File Wins)

Files are processed in `position` order. If the same KPI + period + tag appears in multiple files, **the later file's value overwrites the earlier one**. This is intentional:

- File 1 (position 1): IS with Revenue = 500
- File 2 (position 2): Updated IS with Revenue = 550
- **Result:** Revenue = 550 (File 2 wins)

**Reordering files via drag-and-drop changes which value is kept** for duplicates.

### The Shared Report Cache

A critical piece of the multi-file design: a single `report_cache` hash is shared across all `KpiWorkbookReader` instances during import. This ensures:

- `find_or_create_kpi_report` reuses reports created by earlier files (e.g., if File 1 creates a report for "Jun 2026 Actual", File 2 reuses it instead of creating a duplicate)
- Resilient to race conditions with `rescue RecordInvalid` / `RecordNotUnique` fallback to find

---

## Multi-File vs Same File with Multiple Sheets

### Same File, Multiple Sheets (single .xlsx with IS, BS, CF tabs)

The `KpiWorkbookReader` processes **all visible sheets** in a workbook:

```ruby
workbook.sheets.each do |sheet|
  # Skip hidden sheets (with a warning)
  # Detect header row (best-distinct-period-count in first 10 rows)
  # Detect tag row (Actual / Budget / IC labels)
  # Parse date columns per sheet's own header
  # Process data rows → save KPI entries
end
```

**Key behaviors:**
- Each sheet has its own independent header detection
- Hidden sheets are skipped with a warning
- **Same KPI in two sheets, different values** → blocking error (`duplicate_kpi_row`)
- **Same KPI in two sheets, same value** → warning, imported once (`duplicate_kpi_row_identical`)
- Tag rows (ACT/BUDGET/IC) below headers split data into separate KpiReports per tag

### Multiple Files (separate .xlsx for IS, BS, CF)

Handled by `ImportKpiWorkbookJob`'s file loop with the shared `report_cache`.

**Key behaviors:**
- Each file is a complete workbook processed independently
- Cross-file intelligence (period + KPI downgrades) prevents false errors
- Last-file-wins deduplication for overlapping KPIs

### Comparison

| Aspect | Multi-Sheet (one file) | Multi-File (separate files) |
|--------|----------------------|----------------------------|
| Processing | One reader, sheet loop | Multiple readers, file loop with shared cache |
| Cross-data intelligence | Free (reader sees all sheets) | Explicit cross-file downgrade passes |
| Duplicate KPI (different values) | Blocking error | Last file wins (position order) |
| Duplicate KPI (same value) | Warning, imported once | Silently overwrites (same value) |
| User experience | One upload, one validation | Multiple uploads, per-file + aggregate validation |
| Portco preference | When they maintain a single workbook | When ERP/accounting systems export separate files |

**Both produce the same end result** — KPI values staged as unapproved on the right report(s), ready for fund review.

---

## Deduplication Rules Summary

| Scenario | Resolution |
|----------|-----------|
| Same KPI, same sheet, same period, **different values** | **Blocking error** — portco must fix |
| Same KPI, same sheet, same period, **same value** | **Warning** — imported once |
| Same KPI, different sheets in one file | Last sheet wins (reader overwrites) |
| Same KPI, different files | **Last file wins** (position order; file order is user-controllable) |
| Requested period missing in File A, present in File B | Cross-file downgrade: error → warning on File A |
| KPI missing in File A, found in File B | Cross-file downgrade: warning removed from File A |

---

## Recent Fixes (feature/kpi-multi-file-import-fix branch)

These fixes addressed real issues found during staging testing of the multi-file feature:

| Issue | Root Cause | Fix |
|-------|-----------|-----|
| **Files creating duplicate KpiReports** | Each file's reader created its own reports independently | Shared `report_cache` across all readers; `find_or_create_kpi_report` with `RecordInvalid`/`RecordNotUnique` rescue |
| **False "period missing" errors** | Per-file validation didn't know other files had the period | Cross-file `downgrade_cross_file_period_errors` pass in both validation and import |
| **Double-enqueue of import job** | `after_commit` fired before Documents existed on New page; then explicit `perform_later` fired again after Documents were created | Conditional enqueue: skip `after_commit` on create action, explicit enqueue only after Documents exist |
| **Misleading "KPIs filled: X of Y" on file tabs** | Per-file count confused users when files only cover a subset of KPIs | Removed per-file fill count from the file tab partial |
| **Reject All deleting reopened portco reports** | `empty_after_reject?` auto-deleted reports even when status was `link_sent` | Protected `link_sent` reports from auto-delete (portco's magic link must stay valid) |

---

## Appendix: Validation Verdict Structure

Each file produces a verdict, and the system builds an aggregate:

```
Per-file verdict:
  ok: true/false (any blocking errors?)
  errors: [{ type, sheet, cell, kpi, period, message }]
  warnings: [{ type, sheet, cell, kpi, period, message }]
  summary: { kpis_found, kpis_missing, periods, requested_period_status }
  cells: [{ kpi, period, raw_value, stored_value, conversion_note, status }]

Aggregate verdict (across all files):
  ok: true if no file has blocking errors after cross-file downgrades
  errors: merged from all files (after downgrades)
  warnings: merged from all files (after downgrades)
  summary: union of KPIs found, union of periods covered
```

The aggregate verdict determines:
- Whether **Submit Report** is enabled (portco flow)
- Whether **Save** is enabled (fund flow, blocking errors only)
- What the fund sees on the report's "Workbook import" row after submission
