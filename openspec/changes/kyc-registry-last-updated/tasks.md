# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist
> (breadcrumbs, lazy tabs, Turbo streams, stats cards, filters, Actions dropdown, tooltips/help,
> full width); (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in
> this change's code; (c) run the phase's Cucumber features green. Do not start the next phase
> until all three pass — fix the phase you're on rather than coming back later.

> **Test runs:** a fresh `TEST_ENV_NUMBER` per run, one worker only. On a new number, load the schema first:
> `N=$RANDOM; RAILS_ENV=test TEST_ENV_NUMBER=$N bin/rails db:test:load_schema`, then cucumber with the same `N`.
> Redis up on 6379. Run only the scenarios being built (`feature:LINE`) while building; the whole feature at the gate.

## 1. Save the dates and show them on the KYC Data page

- [x] 1.1 Add the migration `db/migrate/<timestamp>_add_registry_dates_to_kyc_data.rb` (two nullable `date` columns, `change_table :kyc_data, bulk: true`) and hand-add the version bump and both columns to `db/schema.rb` and `db/schema_test.rb` (LLD › Schema Detail). Do not run `db:migrate` on the local dev DB. Verify: `git diff db/` shows only those lines in each file, and `RAILS_ENV=test TEST_ENV_NUMBER=$N bin/rails db:test:load_schema` succeeds.
- [x] 1.2 `KycData.registry_date(text)` (LLD › Method Contracts). Verify: in `RAILS_ENV=test bin/rails runner`, the inputs of design card ③'s table give the listed outputs.
- [x] 1.3 `KycData#registry_dates_from_log` and private `#latest_kra_inquiry`: success-only guard (D3), KRA newest `APP_PAN_INQ` (D4), CKYC 1.0 candidate by `external_identifier` or the only one (D5), CKYC 2.0 nothing (D10); ID comments `H1 H2 E1 E2 E7 E8 X1 X2 X3 X4` on the branches. Verify: scenarios H1, H2 and X1 of 1.6 pass when run alone.
- [x] 1.4 `before_save :copy_registry_dates, if: :registry_answer_changed?` (response changed, or a KRA row's call log changed) directly under `reset_fetched_data`, assigning both columns (D2). Verify: scenarios E4 and X2 of 1.6 pass when run alone.
- [x] 1.5 Two rows in `kyc_datas/_show.html.erb` after CKYC Number / KRA status: "Record last updated at CKYC|KRA", "Record created at CKYC|KRA", ⓘ tooltip "As CKYC|KRA reported it when this record was fetched", `l(date)` or "Not available", `data-testid` `registry-updated-on` / `registry-created-on` (design card ⑤). Verify: scenarios H1 and E1 of 1.6 pass when run alone.
- [x] 1.6 Add `inquiry_fields` to `features/support/cvl_kra_fake.rb`; write `features/kyc/kyc_registry_dates.feature` (header links to design.md#worked-examples; `# <ID> —` comment above each scenario) and `features/step_definitions/kyc/kyc_registry_dates_steps.rb` (LLD › Test Plumbing), covering H1, H2, E1, E2, E3, E4, E5, E6, E7, E8, E16, X1, X2, X3, X4.
- [x] 1.7 UI review: screenshot the KRA Data and CKYC Data pages beside the page's own existing rows (design *Screen standards*): same row style, ⓘ like the Phone row, dates in the locale format.
- [x] 1.8 N+1 check: truncate `log/prosopite.log`, run `PROSOPITE=1 TEST_ENV_NUMBER=$N bundle exec cucumber features/kyc/kyc_registry_dates.feature`, fix every N+1 in this change's code; list shared-code ones with call sites (never commit the log).
- [x] 1.9 Run `TEST_ENV_NUMBER=$N bundle exec cucumber features/kyc/kyc_registry_dates.feature` (wait on the run's PID) and confirm it is green before starting phase 2. Also run the existing KRA / CKYC lookup scenarios that save answers: `features/kyc/kra_direct_lookup.feature` and `features/kyc/ckyc_direct_lookup.feature`; offer the user the full run first with a time estimate.

## 2. Excel columns

- [x] 2.1 `InvestorKyc.registry_updated_on(kyc_scope, sources)` beside `last_aml_report_generated_at`: two plucks, newest row per KYC and source with the KYC's normalised PAN (D8, LLD › Queries and Indexes); ID comments `H3 E11 E12 E15`. Verify: scenario E12 of 2.3 passes when run alone.
- [x] 2.2 `investor_kycs/index.xlsx.axlsx`: `registry_sources` from `current_user.entity.permissions` (CKYC first), headers appended after `custom_headers` and cells after the custom-field values on both sheets, `dd-mmm-yyyy` column style (D8). Verify: scenarios H3 and E13 of 2.3 pass when run alone.
- [x] 2.3 Extend `features/kyc/investor_kyc_xlsx_export.feature` and its steps (LLD › Test Plumbing) covering H3, E9, E10, E11, E12, E13, E14, E15 (E15 asserts the query count is the same for 2 and 20 KYCs).
- [x] 2.4 UI review: no screens changed in this phase (download only); open the file and check the two columns are last, CKYC first, dates shown like `07-Jun-2022`.
- [x] 2.5 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$N bundle exec cucumber features/kyc/investor_kyc_xlsx_export.feature`; fix every N+1 in this change's code.
- [x] 2.6 Run `TEST_ENV_NUMBER=$N bundle exec cucumber features/kyc/investor_kyc_xlsx_export.feature` green before starting phase 3.

## 3. Backfill script for older lookups

- [x] 3.1 Write `docs/operations/kyc_registry_dates_backfill.md` following `docs/operations/kyc_registry_status_backfill.md`: what it does, dry run (counts `seen`, `would_change` per source), run with `EXECUTE=1` (`changed`, `failed`), one ```ruby block that `find_each`es `KycData.where.not(response: nil)` and `update_columns` the two dates from `registry_dates_from_log` when they differ; safe to run twice; spot check (D9, design card ⑦). Handed to Dev to run on production; nothing in this change writes to production. Verify: the dry run prints counts on the local dev DB without writing.
- [x] 3.2 Add H4 and E17 to `features/kyc/kyc_registry_dates.feature`, evaluating the doc's ruby block as `registry_status_filters_steps.rb#run_backfill` does.
- [x] 3.3 UI review: no screens changed in this phase.
- [x] 3.4 N+1 check: not applicable to a one-off script (batches of 1,000 by design); run H4 and E17 under `PROSOPITE=1` anyway and note any finding.
- [x] 3.5 Run `TEST_ENV_NUMBER=$N bundle exec cucumber features/kyc/kyc_registry_dates.feature` green.

## 4. Whole-change checks

- [x] 4.1 Coverage: every H/E/X ID in design.md (H1–H4, E1–E17, X1–X4) has exactly one `# <ID> —` scenario in features/, and every such comment has an ID row.
- [x] 4.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test is green (or its `N/A — <reason>` still holds); `bundle exec brakeman` and `bundle exec bundler-audit` clean for the change (docs/security/feature_security_checklist.md).
- [x] 4.3 `bundle exec rubocop` on every changed Ruby file, clean.
- [x] 4.4 Post-deploy steps: write `post_deploy_steps/kyc-registry-last-updated.md` from design.md's *Post-deploy steps* (`registry-dates-dry-run`, `registry-dates-run`, `registry-dates-spot-check` for `production`); run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$N bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [ ] 4.5 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.
