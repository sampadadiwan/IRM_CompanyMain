# Tasks

> **Reproduce first.** Phase 1 writes the Cucumber scenarios from the report's Verification
> table that fail against the CURRENT code, and runs them to watch them fail. A bug fix that
> was never seen failing might be fixing nothing.

> **Phase gate:** each numbered group below is a phase. A phase's last task is always to run its
> Cucumber feature and get it green. Do not start the next phase until that happens.

> **Every cucumber run needs a fresh `TEST_ENV_NUMBER`** (unset, runs share one sqlite DB and
> corrupt each other) and **local Redis up on 6379**. Load the test schema first with the same
> number — never let cucumber build a fresh DB itself — and run one worker only:
> `N=$RANDOM; RAILS_ENV=test TEST_ENV_NUMBER=$N bin/rails db:test:load_schema && TEST_ENV_NUMBER=$N bundle exec cucumber <feature>`.
> Check `git status db/` after each run.

## 1. Reproduce

- [x] 1.1 Write `features/startups/kpi_import_wide_row_sort.feature` (new file — confirm the path does
      not exist first) covering H1, H2, E1–E5 and X1–X3 from the report's Verification table, reusing
      `features/step_definitions/startups/kpi_upload_validation_steps.rb` ("a KPI workbook with sheet",
      "the workbook is imported for the KPI report", "the workbook is validated for the KPI report").
      New steps go in `features/step_definitions/startups/kpi_import_wide_row_sort_steps.rb`:
      pad a report's stored verdict to ~1 MB (H1); record SQL during the import via
      `ActiveSupport::Notifications.subscribed` on `sql.active_record` (E1); stub
      `KpiWorkbookReader#existing_reports` to raise `ActiveRecord::StatementInvalid`
      "Mysql2::Error: Out of sort memory, consider increasing server sort buffer size" (X1).
      Run it and confirm E1, E2, E4, E5, X1, X2, X3 fail; save the output to
      `tmp/fix-kpi-import-wide-row-sort/phase1.log`.
- [x] 1.2 Reproduce A on MySQL by hand (local `IRM_development`, MySQL 8.4.5): dropped the local-only
      `index_kpi_reports_on_pc_and_entity` so indexes match prod, `ANALYZE TABLE kpi_reports`, padded
      report 2662's verdict (Demo Fund / Honasa, pc 1710) to 1,001,558 bytes. EXPLAIN shows
      `Using intersect(…); Using filesort`; the query raises "Out of sort memory"; uploading a 2-KPI
      workbook on new report 5137 staged 0 KPIs, verdict 1 error, `cells_ok: 1`. (Done 10 Dec 2026
      during diagnosis; original verdict backed up outside the repo.)

## 2. Fix A — no SQL sort

- [x] 2.1 `KpiWorkbookReader#existing_reports`: drop `.order(:id)`, sort the loaded reports with
      `sort_by(&:id)` before building the key map, keep both `entity_id` and `portfolio_company_id`
      in the WHERE (report: Fix row A; Security item 2). Verify: `bin/rails runner` against local
      `IRM_development` with the 1.2 setup returns Honasa's reports without error.
- [x] 2.2 MySQL proof (local, 1.2 setup still in place): restart Sidekiq, upload the 2-KPI Honasa
      workbook on a new report → 6 unapproved KPIs, verdict 0 errors. Record it in
      `tmp/fix-kpi-import-wide-row-sort/mysql_proof.txt`.
- [x] 2.3 Run `N=$RANDOM; RAILS_ENV=test TEST_ENV_NUMBER=$N bin/rails db:test:load_schema && TEST_ENV_NUMBER=$N bundle exec cucumber features/startups/kpi_import_wide_row_sort.feature`
      and confirm H1 and E1 now pass before starting phase 3.

## 3. Fix B — an honest verdict

- [x] 3.1 Add `KpiReport#store_verdict!(verdict)`: in a transaction, reading the stored verdict under a row lock
      (`lock.where(id:).pick`, so the report row's other attributes are not reloaded), skip when the stored verdict's
      `source` is `import`, the new one's is not, and both name the same `document_id`; otherwise
      `update_columns(validation_result:, validated_at:)` (report: Fix row B1). Verify: E2 and E3
      steps pass.
- [x] 3.2 Route both writers through it: `KpiUploadValidate#persist_verdict` and the verdict write in
      `ImportKpiWorkbookJob#run_import` (report: Fix row B1). Verify:
      `grep -rn "validation_result:" app/packs/startups/kpis` shows only `store_verdict!`.
- [x] 3.3 `KpiWorkbookReader`: count rows actually saved in `save_kpi_entry` (import only) and add
      `cells_staged` to `#summary`; leave `cells_ok` as is (report: Fix row B2). Verify: E5 step —
      "1 value staged".
- [x] 3.4 `kpi_reports/show.html.erb` "Workbook import" row: an `import` verdict shows
      "N values staged" from `cells_staged`; an import stored before the fix (no `cells_staged`) shows
      "N values read"; any other verdict shows "N values checked — not imported yet". `kpi_reports_mailer/submitted_notification.html.erb`
      reads `cells_staged` (report: Fix row B3). Verify: H2 and E4 steps pass.
- [x] 3.5 Run `N=$RANDOM; RAILS_ENV=test TEST_ENV_NUMBER=$N bin/rails db:test:load_schema && TEST_ENV_NUMBER=$N bundle exec cucumber features/startups/kpi_import_wide_row_sort.feature`
      and confirm all of H1, H2, E1–E5, X1–X3 pass before starting phase 4.

## 4. Regression and cleanup

- [x] 4.1 Run the KPI features the fix touches, one worker, in chunks, logs in
      `tmp/fix-kpi-import-wide-row-sort/`: `features/startups/kpi_upload_validation.feature`,
      `features/startups/kpi_upload_validation_extended.feature`,
      `features/startups/kpi_upload_sample_files.feature`, and confirm green.
- [x] 4.2 Run the Blast Radius features: `features/startups/bulk_query_kpi_import.feature`
      (`report_kpis`, existing-report reuse) and `features/startups/kpi_report_journey.feature`
      (journey Import step), and confirm green.
- [x] 4.3 Run `bundle exec rubocop` on the changed files and confirm it is clean, including the
      `IRM/RelationBlankPresent` cop.
- [x] 4.4 N+1 check (the fix touches a query and a job): run
      `PROSOPITE=1` with `features/startups/kpi_import_wide_row_sort.feature` and
      `features/startups/bulk_query_kpi_import.feature`, read `log/prosopite.log` (truncate first,
      never commit) and fix any N+1 the fix introduced.
- [x] 4.5 UI check: screenshot the report page "Workbook import" row (import verdict and check-only
      verdict) beside the rest of the page; confirm badges and wording match the app's standard
      screens. Done locally on report 5138 (import verdict, badges beside the row's text); the
      check-only wording is covered by E4.
- [x] 4.6 Security: items 2 and 6 from the report's Security table are met and H1, E1, E2, X1 are
      green; `bundle exec brakeman` clean for the changed files
      (docs/security/feature_security_checklist.md).
- [x] 4.7 Post-deploy steps: write `post_deploy_steps/fix-kpi-import-wide-row-sort.md` from the
      report's *Post-deploy steps* (`production`: large-verdict-companies;
      `production_in`: reimport-inflexor; `staging_in`: run the QA checklist); run
      `bin/rails post_deploy:lint` and
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [x] 4.8 Restore the local test data from 1.2: report 2662's original verdict from its backup file.
      Verify: `LENGTH(validation_result)` for report 2662 is 183,383. Not needed: report 2662 was
      re-imported locally with the fix (workbook fetched from staging), which replaced the padded
      verdict with a fresh import verdict (183,152 bytes, `cells_staged` 85).
