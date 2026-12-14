# KPI import stages nothing when a report carries a large check result — Report

> **Audience:** The developer fixing this, and the reviewer checking the fix.
> **Companion documents:** [QA checklist](qa-checklist.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This document diagnoses the bug and plans the fix.
> Implementation happens later, in the tasks phase.

> **Evidence, not guesses.** Every claim in Root Cause carries a `file.rb:LINE` that was opened.
> Those line numbers are **as of `629059e317`** — read them with `git show 629059e317:<path>`.

---

## Summary

- A KPI workbook import stages **nothing** for a portfolio company once any of its reports holds a stored check result over ~256 KB: the importer loads the company's reports with `SELECT * … ORDER BY id`, and MySQL 8.0.20+ cannot sort a row wider than its 256 KB sort buffer, so every sheet fails with "Out of sort memory".
- The failure is invisible: the job counts as successful, and the report page shows "0 errors, N values staged" because a dry-run check overwrites the import's result and the count is of cells *read*, not *written*.

---

## The Feature — how it is meant to work

### The idea

- A fund user (or a portco, through a magic link) attaches a KPI workbook to a KPI report.
- **Before saving**, a dry run reads the workbook exactly as the import would and shows errors and warnings — nothing is written.
- **After saving**, a background job imports it: each value becomes an **unapproved** (staged) KPI on the report for its period, creating period reports as needed.
- Both runs store their outcome — the **verdict** — on the report, so the report page, the journey and emails can say what happened.
- The fund then reviews staged KPIs and approves or rejects them.

### Key concepts

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Verdict | The outcome of reading one workbook: errors, warnings, summary, every cell read | `{ok: false, errors: [1], summary: {cells_ok: 418}}` | `kpi_reports.validation_result` (JSON) |
| Dry run (check) | Reads the workbook, writes no KPIs, stores its verdict | edit page on load; Re-check button | verdict `source`: `document` / `cached` / `upload` |
| Import | Reads the workbook and saves staged KPIs, then stores its verdict | `ImportKpiWorkbookJob` | verdict `source`: `import` |
| `document_id` | Which attached workbook a verdict describes | `127304` | inside the verdict |
| Staged KPI | A KPI value waiting for fund approval | Revenue, Jun 2026, 9,017,500,000 | `kpis.status = 'unapproved'` |
| Period report | The report a value lands on, one per period and tag | Honasa · Quarter · 30 Jun 2026 · Actual | `kpi_reports` |
| Sort buffer | MySQL's per-sort memory; a sort spills to disk in chunks of whole rows | 262,144 bytes on prod | `@@sort_buffer_size` |

- **Verdict rules:**
  - A verdict is trusted only for the document it names (`document_id`); a new upload makes it stale.
  - The panel on the edit page renders the full verdict; the report page and emails read only counts and `ok`.
  - The journey's "Import workbook" step passes only when the current workbook *finished importing* without blocking errors (spec `startups/kpi-report-journey`, step 4).
- **Sort buffer rules:**
  - Many rows: sorted a buffer-full at a time, written to disk, merged — any row count works.
  - Since MySQL 8.0.20 the selected TEXT/JSON values travel *inside* each sort record.
  - One record wider than the buffer cannot be placed in it at all → `ER_OUT_OF_SORTMEMORY`.

### How it fits together

```mermaid
sequenceDiagram
    actor F as Fund user
    participant C as KpiReportsController
    participant V as KpiUploadValidate
    participant J as ImportKpiWorkbookJob
    participant R as KpiWorkbookReader
    participant DB as MySQL

    F->>C: save report + KPIs workbook
    C-)J: perform_later (after_commit)
    C-->>F: edit page
    F->>V: on-load check (validate_upload)
    V->>R: validate (dry run)
    V->>DB: store verdict (source document)
    J->>R: extract_kpis
    R->>DB: load the company's reports
    R->>DB: save staged KPIs
    J->>DB: store verdict (source import)
    F->>C: report page
    C-->>F: "N values staged"
```

| Part | Responsibility | Talks to |
|---|---|---|
| `KpiReport#import_kpis` | after_commit: enqueue the import when a workbook is uploaded | `ImportKpiWorkbookJob` |
| `KpiUploadValidate` | dry run; stores its verdict for display | `KpiWorkbookReader#validate` |
| `ImportKpiWorkbookJob` | runs the import; stores the import verdict | `KpiWorkbookReader#extract_kpis` |
| `KpiWorkbookReader` | parses cells; on import, finds/creates period reports and saves staged KPIs | `kpi_reports`, `kpis` |
| `kpi_reports/show` | "Workbook import" row: error/warning counts, values staged | the stored verdict |
| `WorkflowChecks::KpiReport::Import` | journey step 4 | the stored verdict + the report's KPIs |

### What it rests on

- Loading a portfolio company's reports works whatever is stored on them.
- The stored verdict describes the **latest import** of the attached document once one has run.
- "Values staged" means values actually written as unapproved KPIs.

---

## Symptom

| | |
|---|---|
| **What the user sees** | Report page: "0 errors · 1897 warnings · 418 values staged, 11 differ from approved". KPI grid "View Including Staged": 0 unapproved. |
| **Reproduce** | Portco with a report whose verdict is > 256 KB → upload any workbook → no staged KPIs. Locally: see Verification, and the local setup in tasks 1.2. |
| **Who is affected** | Any portfolio company with a stored verdict > ~256 KB. IN prod today: Inflexor / Bombay Autism Services (pc 8785, 627 KB and 682 KB) and entity 451 / pc 8774 (277 KB). |
| **How often** | Every import for an affected company — deterministic, not intermittent. |
| **Since when** | `c3481c507c` (5 Dec 2026, archived change `2026-12-06-bulk-path-query-optimisation`), deployed 9 Dec. |

- Prod evidence (IN, 10 Dec, report 1544): sidekiq on 35.154.185.236 logged `Failed to process sheet 'Summary' … Out of sort memory` for 4 sheets, then `Performed ImportKpiWorkbookJob … in 9332ms`.
- The same query re-run read-only: fails for pc 8785 (682 KB) and pc 8774 (277 KB); passes for pc 8783 (197 KB) and pc 8784 (30 KB) — the cut-off is the 256 KB buffer.
- Reproduced locally (MySQL 8.4.5, Demo Fund / Honasa, report 2662 padded to 1 MB): new report 5137 imported 0 KPIs; its verdict says 1 error and `cells_ok: 1`.

---

## Root Cause

- **The sort.** `existing_reports` loads every report of the company with `order(:id)` — `kpi_workbook_reader.rb:894-896`. MySQL plans it as an intersection of the `entity_id` and `portfolio_company_id` indexes plus a filesort (prod EXPLAIN). The sort carries `validation_result` in each record; a 682 KB record cannot fit a 256 KB buffer → `Out of sort memory`.
- **Called on the first saved cell of every sheet.** `find_or_create_kpi_report` reads `existing_reports` — `kpi_workbook_reader.rb:875`; it is memoized only on success, so each sheet retries and fails.
- **Each import enlarges the trigger.** The import stores a verdict holding every cell and warning on the report row — `import_kpi_workbook_job.rb:38`; a big workbook's verdict poisons the company's next import.
- **Regression.** `c3481c507c` replaced a per-period `first_or_create` with this single sorted query over all reports. The September sort-memory fix (`db/migrate/20260924160000_add_sort_memory_fix_indexes.rb`) had removed this class of filesort from the importer.

**Why it was hard to see:**

- **The dry run cannot hit it.** It stops before period reports are looked up — `next if @dry_run`, `kpi_workbook_reader.rb:838` — so the check shows 0 errors.
- **A sheet failure is swallowed into the verdict.** `rescue StandardError` records `sheet_failed` and moves on — `kpi_workbook_reader.rb:228-235`; the job ends "Performed".
- **The dry run overwrites the import's verdict.** The edit page re-checks on load when it has no verdict for the document — `kpi_xlsx_report_controller.js:29`; `KpiReportsController#update` re-checks after every upload — `kpi_reports_controller.rb:216`. Both store via `persist_verdict` — `kpi_upload_validate.rb:108-113` — unconditionally, so whichever finishes last wins. On prod the dry run won: `source: "document"`, 0 errors.
- **"Staged" counts cells read, not written.** `cells_ok` counts cells with status `ok` — `kpi_workbook_reader.rb:1379` — and a cell is recorded before it is saved — `kpi_workbook_reader.rb:837-841`. The page prints it as "values staged" for any verdict source — `kpi_reports/show.html.erb:101-102`.

---

## Blast Radius

| Also touches this code | Does this fix change it? | Needs checking |
|---|---|---|
| `KpiWorkbookReader#report_kpis` (uses `existing_reports.values`) | No — same reports, same order | `features/startups/bulk_query_kpi_import.feature` |
| `KpiWorkbookReader#report_statuses` (same WHERE, narrow `pluck`) | No | `features/startups/kpi_upload_validation.feature` |
| `KpiUploadValidate` callers: `validate_upload`, `update` (`:216`), submit gate `gate_verdict` (`:543`) | Yes — store goes through the new guard | `features/startups/kpi_upload_validation_extended.feature` |
| `ImportKpiWorkbookJob` verdict write | Yes — same guard method; also stores `cells_staged` | `kpi_upload_validation_extended.feature` |
| `WorkflowChecks::KpiReport::Import` | No code change — now sees the import verdict instead of a dry run | `features/startups/kpi_report_journey.feature` |
| `kpi_reports/show` "Workbook import" row | Yes — label and count | `kpi_upload_validation_extended.feature` ("fund's show page summarises…") |
| `kpi_reports_mailer/submitted_notification` ("Staged for your review: N") | Yes — reads `cells_staged` | `kpi_upload_validation_extended.feature` |
| `_validation_panel` (edit page, show page card) | No | `kpi_upload_validation.feature` |
| `KpiReport.journey_progress_for_portco` after every import (`find_each`: `ORDER BY id … LIMIT`) | No — MySQL sorts only `workflow_instances` ids and fetches each report by primary key (local MySQL EXPLAIN, runs with a 1 MB row present) | `features/startups/kpi_report_journey.feature` |
| Other `SELECT *` + `ORDER BY` on `kpi_reports` (`kpi_reports_controller.rb:81`, `:525`; `fund_llm_report_job.rb:28`; `agent_chart.rb:86`) | No — still exposed if MySQL filesorts them (see Risks) | Not checked here — follow-up change |

---

## Fix

### How it works today

```mermaid
sequenceDiagram
    actor F as Fund user
    participant V as KpiUploadValidate
    participant J as ImportKpiWorkbookJob
    participant R as KpiWorkbookReader
    participant DB as MySQL

    F->>V: on-load check
    J->>R: extract_kpis
    R->>DB: SELECT * reports ORDER BY id
    rect rgb(253,236,234)
        DB-->>R: Out of sort memory (682 KB row)
        R-->>J: sheet_failed, 0 KPIs saved
        J->>DB: store verdict (import, 1 error)
        V->>DB: store verdict (document, 0 errors)
        F->>DB: report page
        DB-->>F: "0 errors, 418 values staged"
    end
```

### How it works after the fix

```mermaid
sequenceDiagram
    actor F as Fund user
    participant V as KpiUploadValidate
    participant J as ImportKpiWorkbookJob
    participant R as KpiWorkbookReader
    participant DB as MySQL

    F->>V: on-load check
    J->>R: extract_kpis
    R->>DB: SELECT * reports (no ORDER BY)
    rect rgb(232,245,233)
        DB-->>R: rows, sorted by id in Ruby
        R-->>J: 6 KPIs saved
        J->>DB: store verdict (import, cells_staged 6)
        V->>DB: store verdict? import exists, skip
        F->>DB: report page
        DB-->>F: "0 errors, 6 values staged"
    end
```

### What changes

| # | Before | After | Where |
|---|---|---|---|
| A | `order(:id)` in SQL over full rows | no SQL order; `sort_by(&:id)` in Ruby — same "first by id per key" | `kpi_workbook_reader.rb` — `KpiWorkbookReader#existing_reports` |
| B1 | dry run and import both `update_columns` the verdict | one `KpiReport#store_verdict!` under a row lock; a dry-run verdict never replaces an `import` verdict for the **same** `document_id`, nor for a file that was never saved (no `document_id`: a file picked in the uploader and checked, then abandoned) | `kpi_report.rb`; `KpiUploadValidate#persist_verdict`; `ImportKpiWorkbookJob#run_import` |
| B2 | `cells_ok` = cells read | import verdict also carries `cells_staged` = KPI rows actually written | `KpiWorkbookReader#save_kpi_entry`, `#summary` |
| B3 | "N values staged" for any verdict | import: "N values staged" from `cells_staged`; import stored before this fix (no `cells_staged`): "N values read"; dry run: "N values checked — not imported yet" | `kpi_reports/show.html.erb`; `submitted_notification.html.erb` |

- **Considered and rejected: a composite index `(entity_id, portfolio_company_id)`.** It would let MySQL return the rows in `id` order without a filesort, but once A lands no query needs it: `existing_reports` no longer sorts and `report_statuses` plucks four narrow columns. Whether MySQL used it would be the planner's choice, and the September review already dropped the same index as write overhead on a table every import inserts into.
- **Not in this fix (own change):** moving `cells` and `warnings` off the `kpi_reports` row. Every `SELECT *` on an affected company still carries up to ~1 MB.

---

## Verification

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case

Feature for every row: `features/startups/kpi_import_wide_row_sort.feature` (new).

### Happy Path

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| H1 | Import stages values beside a large stored check result | another report of the company has a 1 MB verdict; workbook: 2 KPIs × 3 quarters | the workbook is imported | 6 unapproved KPIs; import verdict 0 errors | kpi_import_wide_row_sort |
| H2 | Report page counts what was written | H1's import | the fund views the report | "6 values staged" | kpi_import_wide_row_sort |

### Edge Cases

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| E1 | The import never sorts whole report rows in SQL | a company with 3 reports | the workbook is imported | no SQL during the import selects `kpi_reports.*` with `ORDER BY` | kpi_import_wide_row_sort |
| E2 | A later check of the same workbook keeps the import's result | import verdict stored for document D | D is checked again | stored verdict source "import", unchanged | kpi_import_wide_row_sort |
| E3 | A check of a new workbook replaces an old import result | import verdict stored for D1 | D2 is uploaded and checked | stored verdict source "document", document D2 | kpi_import_wide_row_sort |
| E4 | A check-only result is not called staged | only a dry-run verdict, 6 cells ok | the fund views the report | "6 values checked — not imported yet"; no "values staged" | kpi_import_wide_row_sort |
| E5 | A value equal to the approved one is not counted as staged | approved Revenue Jun 2026 = 120 | workbook Revenue May 105, Jun 120 imported | "1 value staged" | kpi_import_wide_row_sort |

### Error Cases

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| X1 | A database error on a sheet is shown, not hidden | loading the company's reports raises "Out of sort memory" | the workbook is imported | verdict 1 error naming the sheet and "Out of sort memory"; page "1 error", "0 values staged"; no unapproved KPIs | kpi_import_wide_row_sort |
| X2 | A later check does not hide the failure | X1's verdict | the same workbook is checked again | still 1 error, source "import" | kpi_import_wide_row_sort |
| X3 | The journey reports the failed import | X1 then a check of the same workbook | the journey is evaluated | "Import workbook" fails with "Import had blocking errors — fix the workbook and upload it again" | kpi_import_wide_row_sort |
| X4 | A check of a file that was never saved does not hide the failure | X1's verdict | a corrected file is picked in the uploader and checked, but not saved | still the import's error, source "import"; the journey still says "Import had blocking errors…" | kpi_import_wide_row_sort |

**Fails against current code:** E1, E2, E4, E5, X1, X2, X3, X4.

- H1 passes on sqlite before the fix — sqlite has no sort buffer. A is proven on MySQL by hand (tasks 1.2 / 2.2): the same setup fails before and stages 6 values after.

---

## Security

| # | Item | How the fix meets it | Test |
|---|---|---|---|
| 2 | Tenant isolation | `existing_reports` keeps both `entity_id` and `portfolio_company_id` in its WHERE — only the ORDER BY moves to Ruby; `store_verdict!` writes the report the caller already holds | H1, E1 |
| 6 | Background jobs | the job still takes ids; the guard never skips an `import` write, so a retried import stores the same verdict | X1, E2 |

- Same mistake elsewhere: grep of `SELECT *` + `.order` on `kpi_reports` lists four candidates (Blast Radius, last row) — not changed here; the follow-up change removes the cause for all of them.

---

## Risks and Rollout

- Ruby sort still loads every report's verdict into memory (≈1.3 MB for pc 8785) → same as today; removing that is the follow-up change.
- A future verdict writer that skips `store_verdict!` reopens the overwrite → E2 fails.
- Other `kpi_reports` queries that filesort full rows still fail for affected companies (a local `order(created_at: :desc)` failed while diagnosing) → the large-verdict-companies step lists who is exposed; the follow-up change removes the cause.

| | |
|---|---|
| **Safe to deploy alone?** | Yes |
| **Data backfill needed?** | No. Old import verdicts lack `cells_staged` and show "N values read" until the next import; old check verdicts show "checked — not imported yet" |
| **Both regions together?** | No — independent; code only, no migration |
| **Rollback** | Revert the code. Verdicts with `cells_staged` stay readable by old code (extra key ignored) |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Done when |
|---|---|---|---|
| large-verdict-companies | production | `bin/rails runner 'puts ActiveRecord::Base.connection.select_all("SELECT entity_id, portfolio_company_id, MAX(LENGTH(validation_result)) mx FROM kpi_reports WHERE LENGTH(validation_result) > 262144 GROUP BY entity_id, portfolio_company_id").to_a'` | list recorded; their funds' next uploads checked |
| reimport-inflexor | production_in | ask Inflexor's fund team to re-upload the workbook on report 1544 | portco 8785 has unapproved KPIs |

---

## Spec Impact

**None.** `startups/kpi-report-journey` already says step 4 passes only when the current workbook *finished importing* without blocking errors, and that imports stage values for approval; the code did not match. `skip_specs: true` is set in `.openspec.yaml`.
