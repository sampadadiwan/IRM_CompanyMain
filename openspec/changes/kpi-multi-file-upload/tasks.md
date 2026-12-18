# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist
> (breadcrumbs, lazy tabs, Turbo streams, stats cards, filters, Actions dropdown, tooltips/help,
> full width); (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in
> this change's code; (c) run the phase's Cucumber features green. Do not start the next phase
> until all three pass — fix the phase you're on rather than coming back later.

## 1. Schema and model foundation

- [ ] 1.1 Create migration `AddPositionToDocuments`: `add_column :documents, :position, :integer, null: true` — no default, no index. Verify: `rails db:migrate` succeeds; `Document.column_names.include?("position")` is true; existing documents have `position: nil`. (LLD: Schema Detail)
  `# H1–H6 all depend on file ordering via position; E1 backward compat — nil position sorts correctly`

- [ ] 1.2 Add `scope :kpi_files` to `Document` model: `scope :kpi_files, -> { where(name: "KPIs").order(Arel.sql("position IS NULL, position, created_at")) }`. Verify: `KpiReport.last.documents.kpi_files` returns documents in position order (or by created_at for nil-position legacy documents). (LLD: Method Contracts — Document)
  `# H1–H6 ordered file list; E1 backward compat — nil sorts to natural created_at order`

- [ ] 1.3 Add convenience method `kpi_files` to `KpiReport` model: `def kpi_files; documents.kpi_files; end`. Verify: `KpiReport.last.kpi_files` returns the same as `KpiReport.last.documents.kpi_files`. (LLD: Method Contracts — KpiReport)

- [ ] 1.4 UI review: no screens changed in this phase.

- [ ] 1.5 N+1 check: `truncate -s 0 log/prosopite.log && PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kpi/kpi_multi_file_upload.feature`,
      then read `log/prosopite.log`; fix every N+1 whose stack is in this change's code (truncate the
      log first; never commit it).

- [ ] 1.6 Write a skeleton `features/kpi/kpi_multi_file_upload.feature` with one placeholder scenario tagged `@kpi_multi_file @wip` that creates a KPI report with one document and verifies `kpi_files` returns it. Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kpi/kpi_multi_file_upload.feature` (wait on the run's PID: `cmd & p=$!; wait $p`) and confirm it passes before starting phase 2.

## 2. Controller actions — add, remove, reorder

- [ ] 2.1 Add member routes to `config/routes/kpi_reports.rb`: `post :add_kpi_file`, `delete :remove_kpi_file`, `patch :reorder_kpi_files`. Verify: `rails routes | grep kpi_file` shows the three new routes. (LLD: Controllers, Params and Responses)
  `# H1–H2 upload; E3 remove; H4 reorder`

- [ ] 2.2 Implement `KpiReportsController#add_kpi_file`:
  - `authorize @kpi_report`
  - Check `@kpi_report.kpi_files.count < KpiReport::MAX_KPI_FILES` (define `MAX_KPI_FILES = 10` on KpiReport) — return 422 "Maximum 10 files per report" if exceeded
  - Create Document: `@kpi_report.documents.create!(name: "KPIs", entity_id: @kpi_report.entity_id, user: acting_user, position: next_position)` where `next_position = (@kpi_report.kpi_files.maximum(:position) || 0) + 1`
  - Respond with Turbo Stream: append file row to list
  - Verify: POST to the route creates a Document with correct position and entity_id.
  (LLD: Controllers; design.md card ①)
  `# H1 single upload; H2 add second file; E2 max 10 enforced; E9 fund admin uploads`

- [ ] 2.3 Implement `KpiReportsController#remove_kpi_file`:
  - `authorize @kpi_report`
  - Find document scoped to report: `@kpi_report.documents.where(name: "KPIs").find(params[:document_id])`
  - Destroy document (Shrine deletes S3 file)
  - Renumber remaining: `@kpi_report.kpi_files.reload.each_with_index { |d, i| d.update_column(:position, i + 1) }`
  - Remove document_id key from `validation_result` JSON if present
  - Respond with Turbo Stream: remove file row, replace validation panel
  - Verify: DELETE to the route destroys the document, renumbers remaining, and updates panel.
  (LLD: Controllers; design.md card ②)
  `# E3 remove middle file; E7 remove last remaining file`

- [ ] 2.4 Implement `KpiReportsController#reorder_kpi_files`:
  - `authorize @kpi_report`
  - Validate: submitted `document_ids` (Array of Integers) match `@kpi_report.kpi_files.pluck(:id).sort` — return 422 "File list has changed — please refresh" if mismatch
  - Update positions in transaction: `Document.transaction { params[:document_ids].each_with_index { |id, i| Document.where(id: id).update_all(position: i + 1) } }`
  - Respond with Turbo Stream: replace file list
  - Verify: PATCH with reordered ids updates positions correctly.
  (LLD: Controllers, Transactions; design.md card ② D2)
  `# H4 reorder changes precedence`

- [ ] 2.5 Write Cucumber scenarios for H1 (single upload), H2 (add second file), E2 (max 10), E3 (remove middle), E7 (remove last), H4 (reorder), E9 (fund admin uploads) in `features/kpi/kpi_multi_file_upload.feature`. Each scenario has a `# <ID> —` comment above it.

- [ ] 2.6 UI review: no screens changed yet (controller actions return Turbo Streams but no view partials exist yet — test via curl/Capybara assertions on response status).

- [ ] 2.7 N+1 check: `truncate -s 0 log/prosopite.log && PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kpi/kpi_multi_file_upload.feature`,
      then read `log/prosopite.log`; fix every N+1 whose stack is in this change's code.

- [ ] 2.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kpi/kpi_multi_file_upload.feature`
      and confirm all scenarios from this phase pass before starting phase 2b.

## 2b. New page — client-side file collection

- [ ] 2b.1 Modify `kpi_multi_upload_controller.js` to support New page (unpersisted report):
  - When `addUrlValue` is empty (New page): collect Shrine cache JSON in a client-side array
  - After each Uppy upload: add cache JSON to hidden field (`kpi_report[kpi_file_data][]`), render file row client-side
  - Remove: remove hidden field + file row from DOM
  - Reorder: reorder hidden fields to match new DOM order
  - When `addUrlValue` is present (edit page): existing server-side flow unchanged
  - Verify: on the New page, upload 2 files — both appear in the file list; hidden fields contain cache JSON.
  (LLD: Controllers; design.md D7)
  `# H1 single upload on New; H2 add second file on New`

- [ ] 2b.2 Modify `KpiReportsController#create` to create Documents from `kpi_file_data` array:
  - After `@kpi_report.save`, process `params[:kpi_file_data]` (Array of Shrine cache JSON strings)
  - For each entry: validate `storage: "cache"`, create Document with `name: "KPIs"`, `entity_id`, `user`, `position: index + 1`
  - Cap at `KpiReport::MAX_KPI_FILES`
  - Backward compat: if `kpi_file_data` absent, existing single-file flow via `documents_attributes` works
  - Verify: create a new KPI report with 3 files on the New page; after save, `kpi_report.kpi_files.count == 3` with positions 1, 2, 3.
  (LLD: Controllers; design.md D7)
  `# H1–H2 upload on New; E2 max 10 enforced`

- [x] 2b.2b Fix `after_commit :import_kpis` timing on New page:
  - The `after_commit` callback fires on `@kpi_report.save` but Documents from `kpi_file_data[]` don't exist yet — callback finds zero `kpi_files` and skips the job
  - Fix: explicitly enqueue `ImportKpiWorkbookJob.perform_later` after `create_documents_from_kpi_file_data`, guarded by `@kpi_report.kpi_files.reload.any?`
  - Safe from double-enqueue: `after_commit` already consumed the `upload_new_kpis` flag
  - Edit page unaffected (Documents exist before save via `add_kpi_file`)
  (LLD: `after_commit` timing fix section)

- [ ] 2b.3 Modify `_kpi_file_list.html.erb` to handle unpersisted reports:
  - When `kpi_report.new_record?`: don't wire up add/remove/reorder server URLs (they need an id)
  - File rows on New are rendered client-side by the Stimulus controller after each upload
  - The upload widget still posts `validate_upload` to the collection route for validation
  - Verify: on the New page, the file list container renders without errors; upload adds file rows.
  `# H1 progressive disclosure on New page`

- [ ] 2b.4 UI review: screenshot the New page Step 3 with 0, 1, and 3 files.

- [ ] 2b.5 N+1 check: not applicable (New page has no persisted documents).

- [ ] 2b.6 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kpi/kpi_multi_file_upload.feature`
      and confirm scenarios from phases 1-2b pass.

## 3. Validation — per-file and validate-all

- [ ] 3.1 Modify `KpiUploadValidate` to accept `document_id:` and `validate_all:` optional parameters:
  - When `document_id:` is provided: load that specific Document, validate it, store per-file verdict within the merged structure
  - When `validate_all: true`: loop over `kpi_report.kpi_files`, call `run_reader` per file, build merged verdict: `{ 'files' => { doc_id.to_s => verdict, ... }, 'aggregate' => { 'ok' => all_ok, 'errors_count' => total_errors } }`
  - Store merged verdict on `kpi_report.validation_result`
  - Without either param: behave exactly as today (single-file, backward compat)
  - Verify: `KpiUploadValidate.call(kpi_report:, user:, validate_all: true)` returns a merged verdict with per-file results.
  (LLD: Method Contracts — KpiUploadValidate; design.md card ③)
  `# H1–H5 per-file validation; E1 backward compat (old format); X1 one file has errors; X2 corrupt file`

- [ ] 3.2 Modify `KpiReportsController#validate_upload` to support multi-file:
  - Accept `document_id:` param — validate a specific file (triggered after each upload)
  - Accept `validate_all:` param — re-check all files (triggered by "Re-check all" button and submit gate)
  - Respond with Turbo Stream replacing `kpi_validation_panel` (using the new multi-file panel partial when multiple files exist)
  - Verify: POST validate_upload with `validate_all: true` returns the merged panel.
  (LLD: Controllers; design.md card ③⑤)
  `# H1–H5 validation triggers; E1 backward compat`

- [ ] 3.3 Write Cucumber scenarios for H5 (submit gate re-validates all), X1 (one file has errors blocks submit), X2 (corrupt file handled per-file), E1 (single file backward compat — old validation_result format handled).

- [ ] 3.4 UI review: no view partials yet — validation responses are tested via assertions on response body content.

- [ ] 3.5 N+1 check: `truncate -s 0 log/prosopite.log && PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kpi/kpi_multi_file_upload.feature`,
      then read `log/prosopite.log`; fix every N+1.

- [ ] 3.6 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kpi/kpi_multi_file_upload.feature`
      and confirm all scenarios from phases 1-3 pass before starting phase 4.

## 4. Import job — multi-file loop

- [ ] 4.1 Modify `ImportKpiWorkbookJob#run_import`:
  - Replace `kpi_report.documents.where(name: "KPIs").first` with `kpi_report.kpi_files`
  - Extract per-file logic into private method `import_file(kpi_report, document, kpi_mappings, user, portfolio_company)`
  - Load `kpi_mappings` ONCE before the file loop (not per-file)
  - Accumulate errors/warnings across all files into `all_errors` array
  - Store aggregate verdict keyed by document id: `kpi_report.update_columns(validation_result: merged_verdict)`
  - Run cumulation + percentage change + journey progress ONCE after the loop
  - Existing rescue block still applies — a crash reopens the report
  - Verify: submit a report with 3 files; all KPIs from all files appear in the grid; dedup overwrite works (last-file-wins).
  (LLD: Background Jobs; design.md card ⑥ D5)
  `# H5 submit imports all files; H6 last-file-wins dedup; X3 partial import on crash`

- [ ] 4.1b Fix `ImportKpiWorkbookJob#build_merged_verdict` to include a top-level `summary` key:
  - Aggregate `cells_ok` (sum), `cells_changed` (sum), `kpis_found` (union), `kpis_missing` (union minus found) across all per-file `summary` hashes
  - This restores backward compatibility for `submitted_notification.html.erb` (reads `summary['cells_ok']`) and `kpi_reports/show.html.erb` (reads `summary['cells_ok']`, `summary['cells_changed']`)
  - Without this, the fund admin's submission email loses the "Staged for your review: N values across M KPIs" line
  `# H5 mailer compat; existing test: kpi_upload_validation_extended.feature:300`

- [ ] 4.1c Fix `WorkflowChecks::KpiReport::Import#call` for multi-file verdict shape:
  - The `checked` guard (`verdict["document_id"].to_i == workbook.id`) fails because multi-file verdicts have no top-level `document_id` — per-file results live under `verdict["files"][doc_id]`
  - Check `verdict["files"].key?(workbook.id.to_s)` when `verdict["files"]` is a Hash; fall back to legacy `document_id` check otherwise
  - Similarly, `verdict["ok"]` doesn't exist on multi-file verdicts — read `verdict.dig("aggregate", "ok")` with fallback to `verdict["ok"]`
  - Without this, the journey "Import workbook" step never passes after a multi-file import
  `# H16/H17 journey compat; existing test: kpi_report_journey_end_to_end.feature`

- [ ] 4.2 Write Cucumber scenarios for H6 (later file overwrites earlier file's KPI value) and X3 (import crash after partial import — developer-assisted scenario with error injection).

- [ ] 4.3 UI review: no screens changed in this phase (import job runs in background).

- [ ] 4.4 N+1 check: `truncate -s 0 log/prosopite.log && PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kpi/kpi_multi_file_upload.feature`,
      then read `log/prosopite.log`; fix every N+1.

- [ ] 4.5 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kpi/kpi_multi_file_upload.feature`
      and confirm all scenarios from phases 1-4 pass before starting phase 5.

## 5. UI — file list and validation panel

- [ ] 5.1 Create `kpi_multi_upload_controller.js` Stimulus controller:
  - Multi-file Uppy: each file gets its own Uppy instance (same S3 cache config as `single_upload_controller.js`)
  - File list DOM: each file is a row with drag handle (≡), filename, size, validation badge, remove button (✕)
  - Drag-to-reorder via SortableJS (already in app for mapping reorder): on sort end, POST reorder_kpi_files with new id order
  - On file upload complete: POST add_kpi_file, then POST validate_upload for the new document
  - On remove click: DELETE remove_kpi_file
  - `computeDedup()`: after all per-file verdicts received, group verdict `cells` arrays by `(standard_kpi, parsed_period, tag)` — groups with 2+ files produce dedup warnings; inject into panel DOM
  - "Add another file" hidden when file count >= 10
  - Progressive disclosure: when zero files, show original single-file upload prompt
  - Register in importmap `pin "controllers/kpi_multi_upload_controller"`
  - Verify: upload a file in browser — file appears in list; drag to reorder — positions update; remove — file gone.
  (LLD: File Map ①④; design.md cards ①④)
  `# H1–H4 upload/reorder/remove UI; E2 max files; E7 remove last resets; H3 dedup display`

- [ ] 5.2 Create `_kpi_file_list.html.erb` partial:
  - Renders the file list with `data-controller="kpi-multi-upload"` on the container
  - Each file row: `data-kpi-multi-upload-target="fileRow"` with `data-document-id`
  - "Add another file" link at the bottom
  - Uppy dashboard mount point
  - Verify: partial renders without error in a view spec or manual page load.
  (Design.md card ①②)

- [ ] 5.3 Create `_multi_validation_panel.html.erb` partial:
  - Accordion: one collapsible card per file (Bootstrap collapse)
  - Each card uses `_file_verdict.html.erb` (extracted from existing `_validation_panel.html.erb`)
  - Cross-file summary section at the bottom: total KPIs, dedup warnings
  - Submit button disabled when any file has errors, with message naming the blocking file(s)
  - Turbo frame target: `kpi_validation_panel` (same as existing, for seamless replacement)
  - Verify: render partial with mock verdict data — accordion expands/collapses, dedup warnings display.
  (Design.md card ⑤)
  `# H3 dedup display; X1 error badge; H5 submit gate`

- [ ] 5.4 Create `_file_verdict.html.erb` partial:
  - Extracted from existing `_validation_panel.html.erb`: cell table, errors list, warnings list, KPI counts
  - Used by both `_multi_validation_panel` (per-file card) and potentially by the existing single-file panel
  - Verify: existing single-file validation still renders correctly.
  (Design.md card ⑤)

- [ ] 5.5 Modify `_form.html.erb` Step 3:
  - Replace `file_fields("KPIs", @kpi_report, form, ...)` with `render "kpi_reports/kpi_file_list", kpi_report: @kpi_report, form: form`
  - Existing single-file reports: when `kpi_report.kpi_files.count <= 1` and `kpi_report.validation_result` is in old format, render the original `_validation_panel`
  - Multi-file: when >1 file or new-format validation_result, render `_multi_validation_panel`
  - Verify: open Step 3 with 0 files (shows upload prompt), 1 file (shows single-file panel), 3 files (shows accordion).
  (Design.md "What users see"; LLD File Map)
  `# E1 backward compat; H1 progressive disclosure; H3 multi-file panel`

- [ ] 5.6 Write remaining Cucumber scenarios: E4 (different tags not duplicates), E5 (different periods not duplicates), E6 (all files same KPI), E8 (draft save preserves files).

- [ ] 5.7 UI review: screenshot each screen state against design.md's wireframes:
  - Step 3 with 0 files (empty upload prompt)
  - Step 3 with 1 file (single-file look, "Add another file" link)
  - Step 3 with 3 files (file list with drag handles, accordion panel, cross-file summary)
  - Step 3 with error file (red badge, disabled submit)
  Apply the UI self-review checklist: breadcrumbs (same as today), Turbo streams (validation panel replaces by dom_id), tooltips (tooltip on "Add another file": "Upload separate Excel files for each financial statement"), full width (same as today).

- [ ] 5.8 N+1 check: `truncate -s 0 log/prosopite.log && PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kpi/kpi_multi_file_upload.feature`,
      then read `log/prosopite.log`; fix every N+1 in this change's code.

- [ ] 5.9 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kpi/kpi_multi_file_upload.feature`
      and confirm ALL scenarios (H1–H6, E1–E9, X1–X3) pass before starting phase 6.

## 6. Security and whole-change checks

- [ ] 6.1 Write `features/security/kpi_multi_file_security.feature` with scenario X4 (unauthorized file upload refused — user from different entity POSTs to add_kpi_file):
  `# X4 — Error case: unauthorized user from different entity cannot attach files to another entity's report`
  Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/security/kpi_multi_file_security.feature` green.

- [ ] 6.2 Coverage: every H/E/X ID in [design.md](design.md#worked-examples) has exactly one `# <ID> —` scenario comment in features/:
  - H1 — Single file upload and validation
  - H2 — Add second file
  - H3 — Cross-file dedup warning
  - H4 — Reorder files changes precedence
  - H5 — Submit with multiple files
  - H6 — Later file overwrites earlier file's KPI
  - E1 — Single file backward compatibility
  - E2 — Max 10 file limit enforced
  - E3 — Remove middle file renumbers positions
  - E4 — Different tags are not duplicates
  - E5 — Different periods are not duplicates
  - E6 — Multi-way dedup resolution (all files same KPI)
  - E7 — Remove last remaining file resets UI
  - E8 — Draft save preserves files and order
  - E9 — Fund admin multi-file upload
  - X1 — Blocking error in one file
  - X2 — Corrupt file handled per-file
  - X3 — Import crash after partial import
  - X4 — Unauthorized file upload refused

- [ ] 6.3 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test is green (or its `N/A — <reason>` still holds). Specifically:
  - Item 1 (Authorization): all 3 new actions call `authorize @kpi_report` — verify in code
  - Item 2 (Tenant isolation): `remove_kpi_file` scopes document to report — verify in code
  - Item 7 (Files): 10-file cap enforced server-side — verify via E2 scenario
  - Item 16 (Enforce at endpoint): same as Item 7
  - Item 23 (Front end): filenames rendered via `textContent` — verify in Stimulus controller
  Brakeman and bundler-audit clean: `bundle exec brakeman -q && bundle exec bundle-audit check --update`

- [ ] 6.4 Post-deploy steps: write `post_deploy_steps/kpi-multi-file-upload.md` from [design.md's Post-deploy steps](design.md#post-deploy-steps):
  - Content: `None — no env flags, rake tasks, or per-entity switches. Multi-file upload is universally available after deploy. Existing single-file reports continue to work without migration.`
  - Run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.

- [ ] 6.5 Code traceability: verify that key code locations carry ID comments:
  - `add_kpi_file` action: `# H1–H2 upload; E2 max files; E9 fund admin`
  - `remove_kpi_file` action: `# E3 remove middle; E7 remove last`
  - `reorder_kpi_files` action: `# H4 reorder changes precedence`
  - `KpiUploadValidate` validate_all loop: `# H5 submit gate; X1 one file error blocks; X2 corrupt file`
  - `ImportKpiWorkbookJob` file loop: `# H5 import all; H6 last-file-wins; X3 partial import on crash`
  - `computeDedup()` in Stimulus: `# H3 dedup detection; E4 different tags not dup; E5 different periods not dup; E6 multi-way`

- [ ] 6.6 (QA, not the apply agent) Run [qa-checklist.md](qa-checklist.md) on a deployed staging build and record the sign-off.
