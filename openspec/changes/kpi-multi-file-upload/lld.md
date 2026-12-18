# Multi-File KPI Upload — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This document records the implementation-level decisions
> a reviewing developer must check. It adds to [design.md](design.md): link to its diagrams and
> worked examples rather than repeating them.

> **Scale to the change.** This is a medium change: one migration, one new Stimulus controller,
> three new controller actions, modified service + job, and new view partials.

---

## Contents

- [Review Summary](#review-summary)
- [File Map](#file-map)
- [Schema Detail](#schema-detail)
- [Method Contracts](#method-contracts)
- [Controllers, Params and Responses](#controllers-params-and-responses)
- [Queries and Indexes](#queries-and-indexes)
- [Transactions, Locking and Concurrency](#transactions-locking-and-concurrency)
- [Background Jobs](#background-jobs)
- [External Integrations](#external-integrations)
- [Error Mapping and Logging](#error-mapping-and-logging)
- [Security Review](#security-review)
- [Configuration and Rollout](#configuration-and-rollout)
- [Test Plumbing](#test-plumbing)
- [Project Rules Checklist](#project-rules-checklist)
- [Sign-off](#sign-off)

---

## Review Summary

- The `position` column on `documents` is nullable integer with no default — existing documents get `nil` and sort first via `ORDER BY position, created_at` — see [Schema Detail](#schema-detail)
- `validation_result` JSON shape changes from flat Hash to `{ files: { doc_id => verdict }, aggregate: { ok:, ... }, summary: { cells_ok:, kpis_found:, ... } }` — all existing readers must handle both shapes — see [Method Contracts: KpiUploadValidate](#kpiuploadvalidate-service)
- `ImportKpiWorkbookJob#build_merged_verdict` must include a top-level `summary` aggregated from per-file summaries (cells_ok, cells_changed, kpis_found, kpis_missing) — the `submitted_notification` mailer and the fund show page read `validation_result.dig('summary', 'cells_ok')` to show "Staged for your review"
- `WorkflowChecks::KpiReport::Import#call` must handle both verdict shapes: multi-file verdicts have no top-level `document_id` (check `verdict["files"].key?(workbook_id)` instead) and no top-level `ok` (read `verdict.dig("aggregate", "ok")` with fallback) — without this the journey "Import workbook" step never passes after a multi-file import
- `ImportKpiWorkbookJob#run_import` changes from `.first` to a loop — the existing KPI overwrite behavior (find_or_initialize_by on mapping+report+period+tag) provides last-file-wins without new code — see [Background Jobs](#background-jobs)
- Three new controller actions (`add_kpi_file`, `remove_kpi_file`, `reorder_kpi_files`) all call `authorize @kpi_report` using existing `KpiReportPolicy` — no new policy methods needed — see [Controllers](#controllers-params-and-responses)
- Cross-file dedup runs entirely client-side in Stimulus — no server endpoint — see design.md [card ④](design.md#④-cross-file-dedup)
- Max 10 files enforced at controller level (server-side), not just in JS — see [Security Review](#security-review)
- **New page (unpersisted report):** the Stimulus controller collects Shrine cache JSON references client-side in hidden fields (`kpi_report[kpi_file_data][]`); the `create` action creates Documents from these on save — no server-side Document creation before the report exists. On the Edit page (persisted report), the existing `add_kpi_file` / `remove_kpi_file` / `reorder_kpi_files` member routes work as before. See [Controllers: create action](#controllers-params-and-responses)

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① Widget | `app/javascript/controllers/kpi_multi_upload_controller.js` | New | Multi-file Uppy, drag-to-reorder (SortableJS), remove, dedup computation |
| ② File list | `db/migrate/YYYYMMDDHHMMSS_add_position_to_documents.rb` | New | Adds `position` integer column (nullable) |
| ② File list | `app/packs/core/documents/models/document.rb` | Modified | Add `scope :kpi_files` |
| ② File list | `app/packs/startups/kpis/models/kpi_report.rb` | Modified | Add `def kpi_files` convenience method |
| ③ Validation | `app/packs/startups/kpis/services/kpi_upload_validate.rb` | Modified | Accept `document_id:` param; loop-per-file in validate_all mode |
| ③ Validation | `app/packs/startups/kpis/controllers/kpi_reports_controller.rb` | Modified | Add `add_kpi_file`, `remove_kpi_file`, `reorder_kpi_files`; modify `validate_upload` for multi-file |
| ④ Dedup | `app/javascript/controllers/kpi_multi_upload_controller.js` | (same as ①) | `computeDedup()` method in the same controller |
| ⑤ Panel | `app/packs/startups/kpis/views/kpi_reports/_multi_validation_panel.html.erb` | New | Accordion per file + cross-file summary |
| ⑤ Panel | `app/packs/startups/kpis/views/kpi_reports/_file_verdict.html.erb` | New | Single-file verdict card (extracted from existing `_validation_panel`) |
| ⑤ Panel | `app/packs/startups/kpis/views/kpi_reports/_kpi_file_list.html.erb` | New | File list with drag handles, remove buttons, "Add another file" |
| ⑤ Panel | `app/packs/startups/kpis/views/kpi_reports/_form.html.erb` | Modified | Step 3: replace `file_fields("KPIs", ...)` with `_kpi_file_list` partial |
| ⑥ Import | `app/packs/startups/kpis/jobs/import_kpi_workbook_job.rb` | Modified | Loop over `kpi_report.kpi_files` instead of `.first` |
| Routes | `config/routes/kpi_reports.rb` | Modified | Add member routes for `add_kpi_file`, `remove_kpi_file`, `reorder_kpi_files` |
| Tests | `features/kpi/kpi_multi_file_upload.feature` | New | All H/E/X scenarios |
| Tests | `features/step_definitions/kpi_multi_file_upload_steps.rb` | New | Step definitions |
| Tests | `features/security/kpi_multi_file_security.feature` | New | X4 unauthorized upload |
| Tests | `features/support/fixtures/kpi_multi_file/` | New | 3-4 xlsx fixture files (IS, BS, CF with known KPIs) |

**Reviewer checks**
- [ ] Every class in design.md's class diagram has a file here, and nothing here is missing from it
- [ ] Files follow the pack layout (`app/packs/<domain>/<sub_domain>/...`) and Packwerk boundaries
- [ ] No files outside the `startups/kpis` pack are modified (except `document.rb` scope in `core/documents` and the migration)
- [ ] The new Stimulus controller is in `app/javascript/controllers/` (importmap, not pack-scoped)

---

## Schema Detail

**`documents`** (existing): adds an ordering column for KPI multi-file upload.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `position` | Added | `integer` | 4 bytes | yes | `nil` | None new | Determines file order and dedup precedence. Nullable so existing documents (non-KPI and legacy single-file KPI) are unaffected. No index: queries always filter by `owner_type` + `owner_id` first (existing composite index), then sort by position in-memory on ≤10 rows. |

**Migration safety:**
- `documents` table: ~50K rows on staging, ~200K on production
- `ADD COLUMN ... integer NULL` is a metadata-only operation on MySQL 8 (instant DDL) — no table lock, no rewrite
- No backfill needed — `nil` position sorts correctly via `ORDER BY position, created_at` (NULL first in MySQL ascending)
- Reversible: `remove_column :documents, :position`
- `schema.rb` updated automatically

**Reviewer checks**
- [ ] Migration uses `add_column :documents, :position, :integer, null: true` — no default, no index
- [ ] No backfill migration (confirmed: nil sorts correctly for existing documents)
- [ ] Column limit matches the max value (10 files → position 1-10, well within integer range)

---

## Method Contracts

### `Document` (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.kpi_files` (scope) | — | `ActiveRecord::Relation` | — | None | Yes |

- Scope definition: `scope :kpi_files, -> { where(name: "KPIs").order(Arel.sql("position IS NULL, position, created_at")) }`
- MySQL NULL sort: `position IS NULL` = 0 for non-null (sorts first numerically), 1 for null (sorts after). This puts positioned files first in order, then legacy nil-position files by created_at

### `KpiReport` (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#kpi_files` | — | `ActiveRecord::Relation` of Documents | — | None | Yes |

- Convenience: `def kpi_files; documents.kpi_files; end`
- Replaces all `documents.where(name: "KPIs")` calls in the codebase

### `KpiReportsController#create` (Action, modified)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#create` | `kpi_report_params` + `params[:kpi_file_data]` | Redirect or render | — | Creates KpiReport + Documents | No |

- Modified to handle `params[:kpi_file_data]` — an array of Shrine cache JSON strings from the multi-file upload hidden fields (New page only; Edit page uses `add_kpi_file` member route)
- After creating the KpiReport, loops over the array: creates a Document per entry with `name: "KPIs"`, `position: index + 1`
- Each Document's file is promoted from Shrine cache to store on save (existing Shrine behavior)
- Backward compat: if `kpi_file_data` is absent, the existing single-file flow via `documents_attributes` works as before

### `KpiUploadValidate` (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call` | `kpi_report:, user:, file_data: nil, file: nil, document_id: nil, validate_all: false` | `Trailblazer::Result` with `[:verdict]` | — | Writes `kpi_report.validation_result` via `update_columns` | Yes |

- New params: `document_id:` (Integer, optional) — validate a specific existing document; `validate_all:` (Boolean) — loop over all KPI documents
- When `validate_all: true`:
  - Iterates `kpi_report.kpi_files`, calling `run_reader` per file
  - **Cross-file period downgrade**: after all per-file validations, `downgrade_cross_file_period_errors` checks whether the requested period was found in at least one file. If yes, `requested_period_missing` errors in other files are downgraded to acknowledgeable warnings (message appended: "another uploaded file covers this period"). This matches single multi-tab file behavior where the reader finds the period across all sheets. If NO file has the requested period, all errors remain.
  - Recalculates aggregate `ok`, `errors_count`, `warnings_count` after the downgrade
  - Builds merged verdict: `{ 'files' => { doc_id.to_s => verdict }, 'aggregate' => { 'ok' => all_ok, 'errors_count' => total_errors, ... } }`
  - Stores merged verdict on `kpi_report.validation_result`
- When `document_id:` is provided:
  - Loads that specific Document, validates it, stores per-file verdict within the existing merged structure
- Backward compat: calling without `validate_all` or `document_id` behaves exactly as today (single file)

### `ImportKpiWorkbookJob` (Job)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#perform` | `kpi_report_id, user_id, update_existing_kpis: true` | — | `StandardError` (re-raised after reopen) | Writes KPIs, sends notifications, runs cumulation | Yes (overwrite-safe) |

- `run_import` changes: replace `kpi_report.documents.where(name: "KPIs").first` with `kpi_report.kpi_files`
- Loop: `kpi_report.kpi_files.each { |doc| import_file(kpi_report, doc, kpi_mappings, user, portfolio_company) }`
- New private method `import_file(kpi_report, document, kpi_mappings, user, portfolio_company)` — extracts the per-file logic from current `run_import`
- Errors from each file accumulated into `all_errors` array
- Verdict stored as merged structure keyed by document id
- Post-import processing (cumulation, percentage change, journey) runs ONCE after the loop

**Reviewer checks**
- [ ] Every raised error is handled by a caller or listed in Error Mapping
- [ ] `KpiUploadValidate` handles both old (flat) and new (multi-file) verdict formats gracefully
- [ ] `ImportKpiWorkbookJob` loads mappings once outside the file loop — not per-file
- [ ] `import_file` creates a new `KpiWorkbookReader` instance per file — no shared state across files

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `KpiReportsController#add_kpi_file` (POST) | `file_data: {}` (Shrine cache JSON) | `update?` on `@kpi_report` | Turbo Stream: append file row + trigger validation | 422 JSON error |
| `KpiReportsController#remove_kpi_file` (DELETE) | `document_id:` (Integer) | `update?` on `@kpi_report` | Turbo Stream: remove file row, replace panel | 404 if document not found |
| `KpiReportsController#reorder_kpi_files` (PATCH) | `document_ids: []` (Array of Integers) | `update?` on `@kpi_report` | Turbo Stream: replace file list | 422 if ids don't match |
| `KpiReportsController#validate_upload` (existing, modified) | `file_data:, document_id:, validate_all:` | `update?` on `@kpi_report` | Turbo Stream: replace `kpi_validation_panel` | 422 + verdict with errors; rescues `Shrine::FileNotFound` with a friendly "file expired" verdict instead of 500 |
| `KpiReportsController#create` (existing, modified) | `kpi_report_params` + `kpi_file_data: []` (Array of Shrine cache JSON strings) | — | Redirect to edit | 422 render new |

**`add_kpi_file` detail:**
- Validates file count ≤ 10 (server-side) — returns 422 "Maximum 10 files per report" if exceeded
- Creates Document: `@kpi_report.documents.create!(name: "KPIs", entity_id: @kpi_report.entity_id, user: acting_user, position: next_position)`
- `next_position = (@kpi_report.kpi_files.maximum(:position) || 0) + 1`
- After creating document, returns a Turbo Stream appending the file row. Validation is triggered separately by `kpi_xlsx_report_controller.js` (the validation controller) which calls `validateAll()` after a short delay — this avoids coupling file-add to validation and prevents race conditions with fake cache references in tests
- Magic-link users (portco) pass `signed_id` as a query param in the URL; the `removeFileServer` JS method uses `&` (not `?`) when appending `document_id` to avoid corrupting the existing `signed_id` query param

**`remove_kpi_file` detail:**
- Finds document: `@kpi_report.documents.where(name: "KPIs").find(params[:document_id])`
- Destroys document (Shrine deletes S3 file)
- Renumbers remaining: `@kpi_report.kpi_files.reload.each_with_index { |d, i| d.update_column(:position, i + 1) }`
- Removes document_id key from `validation_result` JSON

**`reorder_kpi_files` detail:**
- Validates all submitted ids match the report's KPI document ids (guards against id injection)
- Updates positions in transaction: `Document.transaction { ids.each_with_index { |id, i| Document.where(id: id).update_all(position: i + 1) } }`

**`create` action modification (New page multi-file support):**
- After `@kpi_report = KpiReport.new(kpi_report_params)` and `@kpi_report.save`, process `params[:kpi_file_data]`:
- Guard: skip if `kpi_file_data` blank or report not persisted
- Loop: `params[:kpi_file_data].each_with_index` — parse each JSON, create Document with `name: "KPIs"`, `entity_id: @kpi_report.entity_id`, `user: current_user`, `position: index + 1`, `file` from Shrine cache JSON
- Max 10 enforcement: `kpi_file_data.first(KpiReport::MAX_KPI_FILES)`
- Validation: each cache JSON must have `storage: "cache"` (same check as KpiUploadValidate#resolve_source)
- On the New page, the Stimulus controller collects files client-side and stores each Shrine cache JSON as a hidden `<input name="kpi_file_data[]">` — the create action reads these after save

**`after_commit` timing fix (D7-import race):**

The `KpiReport` model has `after_commit :import_kpis` which checks the virtual `upload_new_kpis` flag and enqueues `ImportKpiWorkbookJob` if `kpi_files.any?`. On the New page flow, `@kpi_report.save` triggers this callback, but at that point the Documents from `kpi_file_data[]` have not been created yet (they are created by `create_documents_from_kpi_file_data` immediately after save). The callback finds zero `kpi_files` and skips the job. The flag is consumed (set to `false`) on the first callback invocation.

Fix: the `create` action explicitly enqueues `ImportKpiWorkbookJob.perform_later(@kpi_report.id, current_user.id, update_existing_kpis: @kpi_report.update_existing_kpis)` after `create_documents_from_kpi_file_data`, guarded by `@kpi_report.kpi_files.reload.any?`. This is safe from double-enqueue because the `after_commit` callback already consumed the flag and found no files. On the Edit page (where Documents already exist via `add_kpi_file`), the `after_commit` callback handles import as before — no explicit enqueue needed.

**Reviewer checks**
- [ ] All three new actions call `authorize @kpi_report`
- [ ] Permitted params cannot set `entity_id`, `user_id`, `position` directly
- [ ] `add_kpi_file` enforces max 10 server-side, not just in JS
- [ ] `remove_kpi_file` scopes the document to the report (not a global `Document.find`)
- [ ] `reorder_kpi_files` validates id set matches report's documents (no arbitrary document ids)
- [ ] All turbo_stream responses have an HTML redirect fallback
- [ ] `create` action processes `kpi_file_data` only after the report is saved (needs an id for owner)
- [ ] `create` action validates each cache JSON has `storage: "cache"` before creating a Document
- [ ] `create` action caps at MAX_KPI_FILES

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| File list (②) | `SELECT * FROM documents WHERE owner_type='KpiReport' AND owner_id=? AND name='KPIs' ORDER BY position, created_at` | `index_documents_on_owner_type_and_owner_id` (existing) | 1-10 | None needed |
| Reorder (②) | `UPDATE documents SET position=? WHERE id=?` × N | Primary key | 1-10 updates | In transaction |
| Import loop (⑥) | Same as file list query | Same | 1-10 | Mappings loaded once: `portfolio_company.investor_kpi_mappings.not_compute` |
| Validate all (③) | Same as file list query, then per-file reader | Same | 1-10 | Each file opens its own Roo instance |

**Reviewer checks**
- [ ] The existing composite index `(owner_type, owner_id)` covers the file list query — no new index needed
- [ ] The import job loads `kpi_mappings` once before the file loop, not inside it
- [ ] No N+1 risk: file list is ≤10 rows; validation/import are sequential per file (not lazy-loaded)

---

## Transactions, Locking and Concurrency

| Operation | Transaction boundary | Lock type | Concurrent risk | Mitigation |
|---|---|---|---|---|
| Reorder files | `Document.transaction { ... }` around all position updates | Row-level (UPDATE) | Two concurrent reorders could interleave | Unlikely (single user editing one report); last-write-wins is acceptable |
| Add file (position assignment) | Implicit per-create | None | Two concurrent uploads could get same position | Server assigns position inside transaction-safe `maximum(:position) + 1`; worst case = two files at same position, resolved by `created_at` tiebreaker |
| Import job (per-file) | Each `extract_kpis` writes within its own implicit transaction | None | No concurrency — job is single-threaded | — |
| Remove + renumber | Delete + N updates not wrapped in one transaction | None | Concurrent remove could mis-number | Unlikely (single user); acceptable |

**Reviewer checks**
- [ ] Reorder wraps all position updates in a single `Document.transaction`
- [ ] Import job does NOT wrap all files in one transaction (partial import is intentional)
- [ ] No advisory locks or `FOR UPDATE` needed — single-user editing pattern

---

## Background Jobs

**`ImportKpiWorkbookJob`** (modified)

| Attribute | Current value | New value |
|---|---|---|
| Queue | `low` | `low` (unchanged) |
| File source | `kpi_report.documents.where(name: "KPIs").first` | `kpi_report.kpi_files` (loop) |
| Reader instances | 1 | 1 per file (1-10) |
| Post-import runs | 1× cumulation + 1× percentage change | Same — after all files |
| Error handling | Rescue StandardError → reopen | Same — but accumulates per-file errors |
| Idempotent? | Yes (overwrite existing unapproved KPIs) | Yes (same mechanism, just more files) |

**Job duration estimate:**
- Current: 1 file × 2-5s = 2-5s
- After: 10 files × 2-5s = 20-50s worst case
- Well within Sidekiq's default timeout (25 minutes)

**Reviewer checks**
- [ ] The job creates a new `KpiWorkbookReader` per file — no shared mutable state across iterations
- [ ] Errors from file N do not prevent file N+1 from processing
- [ ] Cumulation and percentage change run ONCE after the loop, not per file
- [ ] The aggregate verdict stored on the report includes per-file verdicts keyed by document id

---

## External Integrations

N/A — no external APIs, webhooks, or third-party services. S3 interactions use existing Shrine upload/download (unchanged).

---

## Error Mapping and Logging

| Error condition | Source | User message | Log level | Recovery |
|---|---|---|---|---|
| File type rejected (not xlsx/xls/csv) | Uppy (client) + controller (server) | "File type not supported — upload .xlsx, .xls, or .csv" | info | User uploads correct file |
| File count exceeded (>10) | Controller | "Maximum 10 files per report" | info | User removes a file first |
| Shrine cache JSON invalid | `KpiUploadValidate#resolve_source` | "The uploaded file reference is not valid." | warn | User re-uploads |
| Roo can't open file (corrupt) | `KpiWorkbookReader` → verdict error | "Could not read workbook: [Roo error]" per-file | warn | User re-uploads that file |
| Requested period missing in one file but present in another | `KpiUploadValidate#downgrade_cross_file_period_errors` | Downgraded to warning: "… (another uploaded file covers this period)" | info | User acknowledges warning and submits |
| Requested period missing in ALL files | `KpiWorkbookReader#check_requested_period` | Error (portco) / Warning (FM): "You were asked for X, but no column…" | warn | Portco must upload a file with the correct period |
| Parser error in one file during import | `ImportKpiWorkbookJob` | Error accumulated in verdict; email sent with per-file details | error | Other files still import; report shows warnings |
| Job crash (unhandled exception) | `ImportKpiWorkbookJob#perform` rescue | Report reopened; user gets error notification | error | Portco can resubmit |
| Reorder with mismatched ids | Controller | 422 "File list has changed — please refresh" | warn | User refreshes page |
| Remove document not found | Controller | 404 | warn | File already removed |

**Reviewer checks**
- [ ] Every error condition has a user-visible message (no silent failures)
- [ ] Import job accumulates errors — does not stop on first file error
- [ ] Corrupt-file errors are per-file, not report-level

---

## Security Review

| # | Design security item | Implementation detail | Test |
|---|---|---|---|
| 1 | Authorization (Pundit) | `add_kpi_file`, `remove_kpi_file`, `reorder_kpi_files` all call `authorize @kpi_report` with existing `KpiReportPolicy#update?`. Signed-id magic-link users use `@signed_id_user` — same as `validate_upload` today | X4 scenario in `kpi_multi_file_security.feature` |
| 2 | Tenant isolation | Document created with `entity_id: @kpi_report.entity_id` (readonly on Document). `remove_kpi_file` scopes: `@kpi_report.documents.where(name: "KPIs").find(params[:document_id])` — cannot reference another entity's document | X4 scenario |
| 3 | Mass assignment | `add_kpi_file`: only `file_data` permitted. `reorder_kpi_files`: only `document_ids` (Array of integers). No `entity_id`, `user_id`, `position` in params | Implicit — no `permit` for those fields |
| 3b | Cache JSON validation on create | `kpi_file_data` array entries validated for `storage: "cache"` — cannot reference another storage or another user's files | KpiReportsController#create | — |
| 7 | Files and documents | File type: Uppy `allowedFileTypes` (client) + Roo open check (server). Max 10 files: `@kpi_report.kpi_files.count < 10` check in `add_kpi_file` before create. Served via existing authorized Shrine URLs | E2 scenario |
| 10 | Rate limiting | Existing rack-attack on upload endpoint. 10-file cap prevents bulk abuse | E2 scenario |
| 14 | File names from data | Filenames from Shrine metadata used only for display (panel labels via `textContent`); never used as filesystem paths or executed | — |
| 16 | Enforce at endpoint | 10-file cap checked server-side in controller; file type checked by Roo (not just Uppy) | E2 scenario |
| 23 | Front end | Filenames rendered via `textContent`, never `innerHTML`. SortableJS already in app (no new CDN). No user-controlled HTML in verdict display | — |

Items 4-6, 8-9, 11-13, 15, 17-22, 24: N/A — no code injection, raw SQL, new AI calls, tokens, webhooks, PII columns, emails with links, inbound switch-on, or feature flags.

**Reviewer checks**
- [ ] All three new actions call `authorize @kpi_report` before any data access
- [ ] `remove_kpi_file` scopes document lookup to the report (not `Document.find`)
- [ ] `reorder_kpi_files` validates submitted document_ids match the report's actual KPI document ids
- [ ] File count cap (10) is enforced server-side
- [ ] Filenames displayed via `textContent` (Stimulus), not `innerHTML`

---

## Configuration and Rollout

- No feature flags — multi-file upload is universally available after deploy
- No environment variables or credentials changes
- No per-entity configuration
- The `MAX_KPI_FILES = 10` constant lives on `KpiReportsController` (or `KpiReport`)
- Existing single-file reports continue to work without migration (position nil → sorted by created_at)

**Reviewer checks**
- [ ] No feature flag or entity-level toggle needed
- [ ] Constant `MAX_KPI_FILES` is defined once and referenced by both controller and Stimulus controller

---

## Test Plumbing

**Feature files:**

| File | Scenarios | Coverage |
|---|---|---|
| `features/kpi/kpi_multi_file_upload.feature` | H1-H6, E1-E9, X1-X3 | Upload, validation, dedup, reorder, remove, import, backward compat |
| `features/security/kpi_multi_file_security.feature` | X4 | Unauthorized upload attempt |

**Fixture files:**
- `features/support/fixtures/kpi_multi_file/income_statement.xlsx` — 12 KPIs (Revenue, EBITDA, Net Profit × 4 months)
- `features/support/fixtures/kpi_multi_file/balance_sheet.xlsx` — 8 KPIs (Total Assets, Total Liabilities × 4 months)
- `features/support/fixtures/kpi_multi_file/cash_flow.xlsx` — 5 KPIs (Cash from Ops × 4 months + Revenue Apr duplicate)
- `features/support/fixtures/kpi_multi_file/corrupt_file.xlsx` — intentionally corrupt file for X2

**Step definitions:**
- `features/step_definitions/kpi_multi_file_upload_steps.rb` — file upload, reorder, remove, dedup assertion steps
- Reuse existing `kpi_onboarding_agent_steps.rb` for validation panel assertions where possible

**Test database:**
- `TEST_ENV_NUMBER=$RANDOM` on every run (isolates test DB)
- Redis must be up on 6379

**Reviewer checks**
- [ ] Every H/E/X ID from design.md has exactly one Cucumber scenario
- [ ] Fixture xlsx files do not contain real client data
- [ ] No RSpec files created (Cucumber-only project convention)
- [ ] Steps use Capybara + Playwright (not Selenium)

---

## Project Rules Checklist

| # | Rule | Applies | Notes |
|---|---|---|---|
| 1 | `# frozen_string_literal: true` on every new Ruby file | Applies | New step definitions file, any new service files |
| 2 | YARD-style class-level comment on every new class | Applies | New partials get ERB header comments; Stimulus controller gets JSDoc |
| 3 | Pack boundaries (Packwerk) | Applies | New code in `startups/kpis` pack; Document scope in `core/documents` — cross-pack reference is explicit |
| 4 | No teammate/client names in docs | Applies | All worked examples use "Evergreen Capital", "Healthify" (fictional) |
| 5 | `modernize` layout | N/A | No new pages, only partials within existing form |
| 6 | Pagy pagination | N/A | No paginated lists (file list is ≤10) |
| 7 | Stimulus controller naming: `*_controller.js` | Applies | `kpi_multi_upload_controller.js` |
| 8 | Routes in modular route files | Applies | Routes go in `config/routes/kpi_reports.rb` |
| 9 | ApplicationRecord base | N/A | No new models |
| 10 | AG Grid columns | N/A | No new grid views |

**Reviewer checks**
- [ ] Every new Ruby file has `# frozen_string_literal: true` and YARD comment
- [ ] New JS file has JSDoc header comment
- [ ] New ERB partials have HTML comment explaining purpose
- [ ] New routes are in `config/routes/kpi_reports.rb`, not `config/routes.rb`

---

## Sign-off

| Reviewer | Date | Decision |
|---|---|---|
| | | |
