# Multi-File Import Fix — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Parent design](../kpi-multi-file-upload/design.md)

> **Planning phase — no code changes.** This document explains HOW the fix will be built.

> **Design, not code.** Explains the design with mermaid diagrams and tables. Does NOT paste
> Ruby/JS class bodies. Real class, method, table and path names inside diagrams and tables.

---

## Contents

- [1. The idea](#1-the-idea)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
- [3. One card per fix](#3-one-card-per-fix)
  - [① Shared report cache](#①-shared-report-cache)
  - [② Cross-file period downgrade in import](#②-cross-file-period-downgrade-in-import)
  - [③ Resilient find_or_create](#③-resilient-find_or_create)
  - [④ Cross-file KPI missing downgrade](#④-cross-file-kpi-missing-downgrade)
- [⑤ Prevent double-enqueue of ImportKpiWorkbookJob](#⑤-prevent-double-enqueue-of-importkpiworkbookjob)
- [⑥ Fix Uppy upload stall, restyle remove button, improve dropzone UX](#⑥-fix-uppy-upload-stall-restyle-remove-button-improve-dropzone-ux)
- [⑦ Protect multi-file import verdicts in store_verdict!](#⑦-protect-multi-file-import-verdicts-in-store_verdict)
- [4. Reference](#4-reference)

---

## 1. The idea

### What this fixes

- Multi-file import creates a **new `KpiWorkbookReader` per file** — each has an isolated `@results` hash (the report cache)
- When two files carry data for the same non-requested period (e.g., both have FY 2026 in a quarterly report), the second reader's `find_or_create_kpi_report` can collide with the first reader's already-created report
- The cross-file period downgrade (which turns `requested_period_missing` errors into warnings when another file covers the period) only runs in `KpiUploadValidate` during validation — the import job re-runs readers from scratch and **doesn't apply the downgrade**, so errors that validation cleared reappear at import time

### The fix in one picture

```mermaid
flowchart LR
    subgraph JOB["ImportKpiWorkbookJob"]
        SC["Shared<br/>report cache"]
        R1["Reader 1<br/>(Cash Flow)"]
        R2["Reader 2<br/>(Balance Sheet)"]
        R3["Reader 3<br/>(Income Statement)"]
        PD["Cross-file<br/>period downgrade"]
        KD["Cross-file<br/>KPI missing downgrade"]
        MV["Build merged<br/>verdict"]
    end
    R1 -- "reads/writes" --> SC
    R2 -- "reads/writes" --> SC
    R3 -- "reads/writes" --> SC
    R1 --> PD
    R2 --> PD
    R3 --> PD
    PD --> KD
    KD --> MV
    classDef fix fill:#d4edda,stroke:#2e7d32,color:#000
    class SC,PD,KD fix
```

- **Green = new:** Shared report cache passed to all readers; cross-file period downgrade and KPI missing downgrade run after all files
- Readers are still independent instances — only the `@results` hash is shared
- Single-file imports are unaffected (cache with one reader is a no-op; downgrades skip when `file_verdicts.size < 2`)

### Key ideas

| # | Idea | Why |
|---|---|---|
| 1 | Pass a shared `@results` hash into `KpiWorkbookReader` | Readers for different files reuse reports created by earlier readers — no uniqueness collision |
| 2 | Run `downgrade_cross_file_period_errors` in the import job after all files | Import and validation produce the same period warnings — no "cleared in validation, error in import" |
| 3 | Rescue `RecordInvalid`/`RecordNotUnique` in `find_or_create_kpi_report` | Belt-and-suspenders: catches edge cases the cache doesn't prevent (pre-existing reports, concurrent jobs) |
| 4 | Run `downgrade_cross_file_kpi_missing` after all files | Removes per-file `kpi_missing` warnings when the KPI is found in another file; also filters the email `all_errors` list |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart TD
    subgraph JOB["ImportKpiWorkbookJob#run_import"]
        CACHE["report_cache = {}"]
        subgraph LOOP["kpi_files.each"]
            IF["import_file(document, report_cache:)"]
            RDR["KpiWorkbookReader.new(..., report_cache:)"]
            EXT["reader.extract_kpis"]
            IF --> RDR --> EXT
        end
        DG["downgrade_cross_file_period_errors(file_verdicts)"]
        KDG["downgrade_cross_file_kpi_missing(file_verdicts, all_errors)"]
        BM["build_merged_verdict(kpi_files, file_verdicts)"]
    end
    CACHE --> IF
    EXT --> DG
    DG --> KDG
    KDG --> BM
    classDef fix fill:#d4edda,stroke:#2e7d32,color:#000
    class CACHE,DG fix
```

### What each box does

| Box | Class / Method | What changes | Why |
|---|---|---|---|
| `report_cache` | `ImportKpiWorkbookJob#run_import` | New local `{}` created before the file loop, passed to each `import_file` call | Shared state across files |
| `import_file` | `ImportKpiWorkbookJob#import_file` | Accepts `report_cache:` keyword, passes it to `KpiWorkbookReader.new` | Plumbing |
| `KpiWorkbookReader.new` | `KpiWorkbookReader#initialize` | New optional `report_cache:` keyword; sets `@results = report_cache` when provided, else `@results = {}` as today | Reader uses shared cache when given one |
| `find_or_create_kpi_report` | `KpiWorkbookReader#find_or_create_kpi_report` | Adds `rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique` with `find` retry | Resilient to collisions the cache doesn't catch |
| `downgrade_cross_file_period_errors` | Extracted to a shared module `KpiCrossFilePeriodDowngrade` | Called in `ImportKpiWorkbookJob#run_import` after the file loop, before `build_merged_verdict` | Import applies same period rules as validation |
| `downgrade_cross_file_kpi_missing` | In the same `KpiCrossFilePeriodDowngrade` concern | Called after period downgrade; removes per-file `kpi_missing` warnings when the KPI is found in another file; also filters `all_errors` for the email | Multi-file: each file only covers its statement; KPI is not "missing" if another file has it |
| `build_merged_verdict` | `ImportKpiWorkbookJob#build_merged_verdict` | Recalculates `all_ok` / `total_errors` / `total_warnings` after downgrades; aggregates `cells_staged` alongside `cells_ok` and `cells_changed` | Aggregate reflects downgraded state; `cells_staged` needed for show page "values staged" display |

### Design decisions

| # | Decision | Resolution | Why |
|---|---|---|---|
| 1 | Share `@results` vs. merge files into one reader | Share `@results` | Minimal change; preserves per-file verdicts; no refactor of reader internals |
| 2 | Where to put `downgrade_cross_file_period_errors` | Extract from `KpiUploadValidate` into a concern/module; include in both `KpiUploadValidate` and `ImportKpiWorkbookJob` | DRY — single implementation, two call sites |
| 3 | Should the shared cache also apply during validation? | Yes — pass it in `run_all_readers` and `run_all_readers_from_cache` too | Validation doesn't hit `find_or_create_kpi_report` (it's dry_run), but consistency is good; no harm since dry_run never writes |
| 4 | Where to rescue in `find_or_create_kpi_report` | Wrap the `first_or_create` + `save!` block; rescue → `KpiReport.find_by(...)` | Simple, targeted, doesn't change the happy path |
| 5 | How to handle per-file `kpi_missing` in multi-file imports | Post-process: collect all `kpis_found` across files, remove `kpi_missing` warnings where the KPI exists in another file | Same pattern as period downgrade; keeps reader logic untouched; also filters `all_errors` for the email |

---

## 3. One card per fix

### ① Shared report cache

**File:** `app/packs/startups/kpis/services/kpi_workbook_reader.rb`

| Owns | Reads / receives | Produces |
|---|---|---|
| `@results` hash (report cache) | Optional `report_cache:` from caller | Cached `KpiReport` lookups shared across reader instances |

**What changes in `initialize`:**
- New optional keyword `report_cache: nil`
- `@results = report_cache || {}`

**What changes in `ImportKpiWorkbookJob#run_import`:**
- Create `report_cache = {}` before the file loop
- Pass to each `import_file` call

**What changes in `ImportKpiWorkbookJob#import_file`:**
- Accept `report_cache:` keyword
- Pass to `KpiWorkbookReader.new(..., report_cache:)`

**What stays the same:**
- `validate` (dry_run) never calls `find_or_create_kpi_report` — the cache is irrelevant but harmless
- Single-file imports pass no `report_cache:`, so `@results = {}` as before
- `find_or_create_kpi_report` logic unchanged (it already checks `@results[key]` first)

```mermaid
sequenceDiagram
    participant J as ImportKpiWorkbookJob
    participant R1 as Reader (File 1)
    participant R2 as Reader (File 2)
    participant DB as Database

    J->>J: report_cache = {}
    J->>R1: new(..., report_cache:)
    R1->>R1: @results = report_cache
    R1->>DB: first_or_create (FY2026 Year)
    DB-->>R1: KpiReport#999 (created)
    R1->>R1: @results["2026-03-31:Year:Actual"] = #999

    J->>R2: new(..., report_cache:)
    R2->>R2: @results = report_cache (same object)
    R2->>R2: @results["2026-03-31:Year:Actual"] hit!
    Note right of R2: Reuses #999, no DB call
```

**Edge cases:**
- Empty `report_cache` → behaves like today (fresh `{}`)
- `nil` report_cache → `@results = {}` (backward compatible)

---

### ② Cross-file period downgrade in import

**Files:**
- New: `app/packs/startups/kpis/concerns/kpi_cross_file_period_downgrade.rb`
- Modified: `app/packs/startups/kpis/services/kpi_upload_validate.rb`
- Modified: `app/packs/startups/kpis/jobs/import_kpi_workbook_job.rb`

| Owns | Reads / receives | Produces |
|---|---|---|
| Period downgrade logic | Per-file verdicts hash | Mutated verdicts: `requested_period_missing` errors → warnings where another file covers the period |

**What changes:**

- Extract `downgrade_cross_file_period_errors` from `KpiUploadValidate` into `KpiCrossFilePeriodDowngrade` concern
- `KpiUploadValidate` includes the concern (method calls unchanged)
- `ImportKpiWorkbookJob` includes the concern
- In `run_import`, after the file loop and before `build_merged_verdict`:
  - Call `downgrade_cross_file_period_errors(file_verdicts)`
  - Recalculate `any_blocking_errors` from the downgraded verdicts

**Where in the import flow:**

```mermaid
flowchart TD
    A["kpi_files.each — import_file()"]
    B["file_verdicts populated"]
    C["downgrade_cross_file_period_errors(file_verdicts)"]
    D["any_blocking_errors = recalculate from downgraded verdicts"]
    E["build_merged_verdict(kpi_files, file_verdicts)"]
    F["update_columns(validation_result: merged_verdict)"]
    A --> B --> C --> D --> E --> F
    classDef fix fill:#d4edda,stroke:#2e7d32,color:#000
    class C,D fix
```

**Why a concern, not a class method:**
- Both `KpiUploadValidate` (a Trailblazer operation) and `ImportKpiWorkbookJob` (an ActiveJob) need the method
- A Ruby concern cleanly includes in both without inheritance gymnastics
- The method is stateless — takes a hash, mutates it, returns nothing

---

### ③ Resilient find_or_create

**File:** `app/packs/startups/kpis/services/kpi_workbook_reader.rb`

| Owns | Reads / receives | Produces |
|---|---|---|
| `find_or_create_kpi_report` | Period, tag, report attributes | A `KpiReport` — found or created, never crashing on uniqueness |

**What changes in `find_or_create_kpi_report`:**
- Wrap the `first_or_create` + `save!` block in a `rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique`
- On rescue: fall back to `KpiReport.find_by(...)` with the same attributes
- If `find_by` returns nil (shouldn't happen, but safety): re-raise the original exception

**Why this is needed even with the shared cache:**
- Pre-existing reports from earlier uploads (before the cache existed) can still collide
- Concurrent Sidekiq jobs importing for the same portco+period (rare but possible)
- The `first_or_create` has a TOCTOU window: SELECT finds nothing, another thread INSERTs, our INSERT collides

```mermaid
flowchart TD
    A["@results[key] hit?"]
    A -- "yes" --> B["Return cached report"]
    A -- "no" --> C["first_or_create"]
    C -- "success" --> D["Cache in @results, return"]
    C -- "RecordInvalid /<br/>RecordNotUnique" --> E["find_by(same attrs)"]
    E -- "found" --> F["Cache in @results, return"]
    E -- "nil" --> G["Re-raise original error"]
    classDef fix fill:#d4edda,stroke:#2e7d32,color:#000
    class E,F fix
```

**What stays the same:**
- Happy path is unchanged (cache hit or successful `first_or_create`)
- The rescue only fires on uniqueness collision — no other errors are caught
- `dry_run` mode never calls this method, so validation is unaffected

---

### ④ Cross-file KPI missing downgrade

**Files:**
- Modified: `app/packs/startups/kpis/concerns/kpi_cross_file_period_downgrade.rb` (add new method)
- Modified: `app/packs/startups/kpis/jobs/import_kpi_workbook_job.rb` (call new method + filter `all_errors`)
- Modified: `app/packs/startups/kpis/services/kpi_upload_validate.rb` (call new method)

| Owns | Reads / receives | Produces |
|---|---|---|
| Cross-file KPI coverage logic | Per-file verdicts hash, optional `all_errors` array | Mutated verdicts: `kpi_missing` warnings removed where the KPI is found in another file; filtered `all_errors` for email |

**The problem:**

Each `KpiWorkbookReader` independently runs `log_missing_target_kpis` in `post_checks`, comparing its own `@found_kpis` against the full list of expected KPIs. In multi-file uploads, each file only covers its statement type (e.g., Income Statement has Revenue but not Cash). So every file reports the other statements' KPIs as "missing":

| File | Finds | Reports missing |
|---|---|---|
| Income Statement | Revenue, OpEx, Tax, Net Income | Cash, Assets, Liabilities, Equity, 4× Cash Flow |
| Balance Sheet | Cash, Assets, Liabilities, Equity | Revenue, OpEx, Tax, Net Income, 4× Cash Flow |
| Cash Flow | 4× Net Cash KPIs | Revenue, OpEx, Tax, Net Income, Cash, Assets, Liabilities, Equity |

All 12 KPIs are found collectively, but 24 `kpi_missing` warnings appear in the email.

**What changes:**

New method `downgrade_cross_file_kpi_missing(file_verdicts, all_errors = nil)` in `KpiCrossFilePeriodDowngrade`:
1. Skip if `file_verdicts.size < 2` (single file — no cross-file dedup)
2. Collect `all_found_kpis` from each file's `summary.kpis_found`
3. For each file's warnings array, remove `kpi_missing` entries where the `kpi` name is in `all_found_kpis` (from another file)
4. If `all_errors` is passed, also remove matching entries from it (for the import job's email)

**Where in the flow:**

```mermaid
flowchart TD
    A["All files processed"]
    B["downgrade_cross_file_period_errors(file_verdicts)"]
    C["downgrade_cross_file_kpi_missing(file_verdicts, all_errors)"]
    D["Recalculate any_blocking_errors"]
    E["build_merged_verdict / send email"]
    A --> B --> C --> D --> E
    classDef fix fill:#d4edda,stroke:#2e7d32,color:#000
    class C fix
```

**What stays the same:**
- Single-file imports are unaffected (skipped when `size < 2`)
- KPIs truly missing from ALL files remain as warnings
- The merged summary in validation already handles this (`all_missing -= all_found`), but per-file warnings and the email were not filtered — this fixes both

---

### ⑤ Prevent double-enqueue of ImportKpiWorkbookJob

**File:** `app/packs/startups/kpis/controllers/kpi_reports_controller.rb`

| Owns | Reads / receives | Produces |
|---|---|---|
| `auto_refresh_kpi_files` guard | `merged[:upload_new_kpis]` | Single import job per submit, not two |

**The problem:**

Every portco submit and fund upload enqueues `ImportKpiWorkbookJob` **twice**:

1. `after_commit :import_kpis` (model) — fires because `upload_new_kpis = 'true'` is in the merged params
2. `auto_refresh_kpi_files` (controller, line 244) — fires because the form sends `files_changed = "true"`

Both sources enqueue the same job with the same arguments. Two parallel import jobs race against each other on `first_or_create_kpi_report` — when file processing overlaps, each job creates its own reports for the same period, producing duplicates that the shared cache (card ①) cannot prevent (the cache is per-process, not cross-process).

**Root cause:**

`auto_refresh_kpi_files` was added for the Edit page "files reordered/added" case, where no new file is uploaded (so `upload_new_kpis` is not set and `after_commit :import_kpis` doesn't enqueue). But the portco submit form also sends `files_changed = "true"`, causing both enqueue paths to fire.

```mermaid
flowchart TD
    A["Portco submits KPI report"]
    B["update(merged) with upload_new_kpis='true'"]
    C["after_commit :import_kpis"]
    D["auto_refresh_kpi_files"]
    E["ImportKpiWorkbookJob #1"]
    F["ImportKpiWorkbookJob #2"]
    G["Race condition → duplicate reports"]
    A --> B
    B --> C --> E
    B --> D --> F
    E --> G
    F --> G
    classDef fix fill:#d4edda,stroke:#2e7d32,color:#000
    classDef bad fill:#f8d7da,stroke:#842029,color:#000
    class G bad
```

**The fix:**

Guard `auto_refresh_kpi_files` so it only runs when `upload_new_kpis` is NOT set — i.e., the Edit page "files changed" case where `after_commit` won't enqueue the job:

```ruby
# Before (always fires when files_changed):
auto_refresh_kpi_files(@kpi_report, acting_user) if params.dig(:kpi_report, :files_changed) == "true"

# After (skips when after_commit already handles it):
auto_refresh_kpi_files(@kpi_report, acting_user) if params.dig(:kpi_report, :files_changed) == "true" && %w[1 true].exclude?(merged[:upload_new_kpis].to_s)
```

**After the fix:**

```mermaid
flowchart TD
    A["Portco submits (upload_new_kpis='true')"]
    B["after_commit :import_kpis → Job #1"]
    C["auto_refresh_kpi_files → SKIPPED"]

    D["FM reorders files on Edit (no upload_new_kpis)"]
    E["after_commit :import_kpis → skipped (flag not set)"]
    F["auto_refresh_kpi_files → Job #1"]

    A --> B
    A --> C
    D --> E
    D --> F
    classDef fix fill:#d4edda,stroke:#2e7d32,color:#000
    class C,E fix
```

**What stays the same:**
- Edit page file reorder/add/remove still triggers re-extraction via `auto_refresh_kpi_files`
- Portco submit still triggers import via `after_commit :import_kpis`
- Single-file uploads unaffected (same `after_commit` path, `auto_refresh_kpi_files` was not relevant before multi-file)

---

### ⑥ Fix Uppy upload stall, restyle remove button, improve dropzone UX

**Files:**
- Modified: `app/javascript/controllers/single_upload_controller.js`
- Modified: `app/javascript/controllers/kpi_multi_upload_controller.js`
- Modified: `app/packs/startups/kpis/views/kpi_reports/_kpi_file_list.html.erb`
- Modified: `app/packs/startups/kpis/views/kpi_reports/_kpi_file_row.html.erb`

| Owns | Reads / receives | Produces |
|---|---|---|
| Uppy upload pipeline fix, file row styling, dropzone text, focus management | File selections from Uppy, upload:complete events | Working multi-file upload, consistent remove button styling, no blinking cursor |

**The problem:**

PR #2025 (Dec 11) added a `file-added` handler to `single_upload_controller.js` to enforce one-file-per-field for single-file upload contexts (KYC documents, etc.):

```
uppy.on('file-added', (file) => {
  const existing = uppy.getFiles().filter(f => f.id !== file.id);
  existing.forEach(f => uppy.removeFile(f.id));
})
```

With `autoProceed: true`, this handler removed files from Uppy's queue before they could be uploaded. When a user selected 3 files, all 3 were added, but the handler immediately removed the first 2 — Uppy's internal state became inconsistent and no upload requests reached the server.

**The fix:**

1. **Remove `file-added` handler** — the multi-file KPI upload relies on Uppy accepting all selected files and uploading them all. Single-file contexts don't need this handler either — the `upload-success` handler already overwrites the result field on each success, so the last uploaded file wins naturally
2. **Restyle remove button** — change from red cross (`ti-x` / `btn-outline-danger`) to grey trash (`ti-trash` / `btn-outline-secondary`) for consistency with the Dec 12 styling update on the single-file upload partial
3. **Replace dropzone text** — "Drag & drop files here" → "Click here to browse your files" since the HTML5 drag-drop integration with the hidden Uppy widget was unreliable
4. **Focus management** — hide Uppy container with `position: absolute; opacity: 0; pointer-events: none` instead of `height: 0; overflow: hidden`; set `tabindex="-1"` on all focusable elements inside; aggressive blur in `triggerUpload()`, `resetUppyForNextUpload()`, and `updateUI()` to prevent blinking cursor after file dialog closes

---

### ⑦ Protect multi-file import verdicts in `store_verdict!`

**File:** `app/packs/startups/kpis/models/kpi_report.rb`

| Owns | Reads / receives | Produces |
|---|---|---|
| `store_verdict!` guard logic | Incoming verdict, stored verdict (row-locked) | Decision: overwrite or preserve the stored verdict |

**The problem:**

`store_verdict!` prevents a background re-check (`source: "document"`) from overwriting an import's verdict (`source: "import"`). The guard checked `stored["document_id"].present?` to confirm the import covered a specific workbook.

Multi-file imports produce a **different verdict shape**: instead of a top-level `document_id`, they store per-file results under a `files` hash:

```json
// Single-file (old shape) — guard worked
{ "source": "import", "document_id": 123, "errors": [...] }

// Multi-file (new shape) — guard failed: no top-level document_id
{ "source": "import", "files": { "123": {...}, "456": {...} }, "aggregate": {...} }
```

Because `stored["document_id"]` was `nil` for multi-file verdicts, the guard let re-check verdicts through — silently replacing the import's authoritative results.

**When the re-check runs:**

Three triggers, all from user actions:
1. **Edit page load** — Stimulus controller auto-checks when no stored verdict exists
2. **"Re-check file" button** — manual re-check on the edit page
3. **After saving with new attachments** — controller runs validation after update

The dangerous sequence: import finishes → user opens edit page → auto re-check fires → overwrites import verdict with `source: "document"`.

**The fix:**

Teach the guard to recognize both verdict shapes:

```ruby
stored_multi = stored["files"].is_a?(Hash)
has_doc_ref = stored["document_id"].present? || stored_multi
same_or_subset = stored_multi ||
                 verdict["document_id"].blank? ||
                 stored["document_id"].to_s == verdict["document_id"].to_s
next if has_import && verdict["source"] != "import" && has_doc_ref && same_or_subset
```

- `stored_multi` — detects the multi-file shape
- `has_doc_ref` — true for either shape (single-file `document_id` OR multi-file `files` hash)
- `same_or_subset` — when stored is multi-file, **any** non-import re-check is blocked (the import's per-file results are authoritative for all attached workbooks)

```mermaid
flowchart TD
    A["store_verdict!(new_verdict)"]
    B{"stored.source == 'import'?"}
    C{"new.source != 'import'?"}
    D{"stored has doc_id<br/>OR stored has files hash?"}
    E{"Multi: new doc in files hash?<br/>Single: doc IDs match?"}
    F["SKIP — preserve import verdict"]
    G["OVERWRITE — save new verdict"]

    A --> B
    B -- "no" --> G
    B -- "yes" --> C
    C -- "no (also import)" --> G
    C -- "yes (re-check)" --> D
    D -- "no" --> G
    D -- "yes" --> E
    E -- "yes" --> F
    E -- "no" --> G

    classDef fix fill:#d4edda,stroke:#2e7d32,color:#000
    classDef bad fill:#f8d7da,stroke:#842029,color:#000
    class F fix
    class G bad
```

**What stays the same:**
- Single-file imports are unaffected (still checks `stored["document_id"].present?`)
- Import-to-import overwrites work (new import replaces old import)
- Reports with no verdict allow any verdict to be stored
- A check of a **new** workbook (different document, not in the import's `files` hash) replaces the old import verdict — the user swapped the file, so the old import is stale (E3 scenario)

**Also in this fix:** `find_or_create_kpi_report` changed from `first_or_create` (which uses ORDER BY) to `find_or_create_by` (which uses `find_by` with no ORDER BY) — avoids full-row sort on the `kpi_reports` table.

---

## 4. Reference

### Files changed

| File | Change | Risk |
|---|---|---|
| `app/packs/startups/kpis/models/kpi_report.rb` | `store_verdict!` guard: recognize multi-file verdict shape (`files` hash) alongside single-file (`document_id`) | Medium — protects import verdicts from re-check overwrite; without this, multi-file verdicts are silently replaced |
| `app/packs/startups/kpis/services/kpi_workbook_reader.rb` | Add `report_cache:` param to `initialize`; rescue in `find_or_create_kpi_report`; `first_or_create` → `find_or_create_by` to avoid ORDER BY | Low — optional param, rescue only on specific errors |
| `app/packs/startups/kpis/jobs/import_kpi_workbook_job.rb` | Create shared cache; pass to readers; call period downgrade + KPI missing downgrade after loop; filter `all_errors` before email | Medium — changes import flow; must test with multi-file and single-file |
| `app/packs/startups/kpis/services/kpi_upload_validate.rb` | Extract `downgrade_cross_file_period_errors` to concern; include concern; call KPI missing downgrade | Low — behavior unchanged for period, new KPI dedup |
| `app/packs/startups/kpis/concerns/kpi_cross_file_period_downgrade.rb` | New file — extracted period method + new KPI missing method | Low — stateless methods |
| `app/packs/startups/kpis/controllers/kpi_reports_controller.rb` | Guard `auto_refresh_kpi_files` to skip when `upload_new_kpis` already enqueued the import job | Low — additive guard, no behavior change for Edit page flow |
| `app/javascript/controllers/single_upload_controller.js` | Remove `file-added` handler that broke multi-file upload pipeline | Low — restores pre-Dec 11 behavior; single-file contexts unaffected |
| `app/javascript/controllers/kpi_multi_upload_controller.js` | Restyle remove button to grey trash; add focus management (`defocusHiddenInputs`, blur calls) | Low — visual + UX only |
| `app/packs/startups/kpis/views/kpi_reports/_kpi_file_list.html.erb` | Dropzone text change; hidden Uppy container CSS; `caret-color: transparent` on button | Low — visual + UX only |
| `app/packs/startups/kpis/views/kpi_reports/_kpi_file_row.html.erb` | Remove button: red cross → grey trash | Low — visual only |

### Backward compatibility

| Concern | Assessment |
|---|---|
| Single-file uploads | No change — `report_cache:` defaults to `nil`, downgrade skips `size < 2` |
| Existing validation results | No change — `KpiUploadValidate` behavior identical (concern extraction) |
| Old-format `validation_result` JSON | No change — the structure is unchanged; only the values inside change (errors → warnings) |
| `KpiWorkbookReader` callers outside import/validate | No change — `report_cache:` is optional with `nil` default |

### Test coverage

| Scenario | What to test | Where |
|---|---|---|
| Multi-file import with shared period (FY data in 2 files) | No `sheet_failed` error; both files' KPIs imported | New cucumber scenario |
| Multi-file import period downgrade | `requested_period_missing` downgraded to warning in import verdict | New cucumber scenario |
| Single-file import unchanged | Same behavior as before — no regressions | Existing cucumber scenarios |
| `find_or_create_kpi_report` resilience | Uniqueness collision rescued and retried | RSpec unit test |
| Cross-file period downgrade concern | Same behavior as current `KpiUploadValidate` method | Existing cucumber scenarios pass after extraction |
| Double-enqueue prevention | Portco submit enqueues exactly 1 import job; Edit page file reorder still enqueues 1 job | Rails log check — verify single `Enqueued ImportKpiWorkbookJob` per action |
| Multi-file `store_verdict!` guard | Import verdict with `files` hash survives re-check; re-check verdict has `source: "document"` | `kpi_import_wide_row_sort.feature` scenarios E2, X2, X3 |
| Multi-file verdict shape in step definitions | Step definitions handle both `document_id` and `files` verdict shapes | `kpi_import_wide_row_sort_steps.rb` — 3 updated steps |

### FAQ

| Question | Answer |
|---|---|
| Does sharing the cache leak state between files? | Only `@results` (the report lookup cache) is shared. All other state (`@issues`, `@cells`, `@found_kpis`, etc.) remains per-reader. The cache only maps `"period:type:tag" → KpiReport` — no KPI data leaks. |
| Could the shared cache cause incorrect overwrites? | No — the cache is keyed by `(parsed_period, period_type, tag_list)`. Two files for the same period+tag correctly share one KpiReport. The last-file-wins dedup still works at the Kpi row level (find_or_initialize_by on mapping+report+period). |
| Why not merge files into one reader? | Too complex. The reader assumes one Roo workbook; merging would require changes to sheet iteration, header detection, error attribution. The shared cache achieves the same result with one optional parameter. |
| Should `run_all_readers` / `run_all_readers_from_cache` also share the cache? | Optional. These are dry_run calls that never hit `find_or_create_kpi_report`. Sharing is harmless and consistent, but not strictly needed. We'll include it for parity. |
