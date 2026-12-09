# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review**: screenshot each new or changed screen next to its reference screen in design.md *Screen
> standards* and the [mocks](mocks/index.html), and apply the UI self-review checklist; (b) **N+1 check** under
> Prosopite; (c) the phase's Cucumber features run green. Don't start the next phase until all three pass.
>
> **Phase map:** task phases 1–2 = business-rules Phase 1 (NACHA end to end); task phase 3 = Phase 2 (bank template);
> task phase 4 = Phase 3 (cancel + complete). Rows tagged [P2]/[P3] land in those phases.
>
> **Test runs:** `pcuc -n 4 <features>`, only after checking that no other pcuc run is live. If one is, run plain
> `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber <features>`. Redis must be up on 6379. Launch runs in the background
> and wait on the PID (`cmd & p=$!; wait $p`). Never edit app code while a run is going.
>
> **Traceability:** every scenario has a `# <ID> — <Happy path|Edge case|Error case>: …` comment, and feature headers
> link to `openspec/changes/distribution-payout-files/business-rules.md`. Code comments name the IDs of the paths
> they implement, e.g. `# Worked examples E24, E36 — openspec/changes/distribution-payout-files/business-rules.md`.
>
> **Prerequisite approval:** task 1.6 extracts `InvestorKyc::DEFAULT_BANK_ACCOUNT_TYPES`, an existing-model change.
> Do it only once the user has approved it in the design review.

## 1. Payout file format (NACHA) and confirmation

- [x] 1.1 Migrations for `payout_file_formats`, `payout_batches`, `payout_batch_items` exactly as [lld › Schema Detail](lld.md#schema-detail); update `db/schema.rb` and `db/schema_test.rb` by hand, run `db:clean_schema`; remove stale `/dev/shm/test_[1-4].sqlite3*`. Verify: `bin/rails runner 'p PayoutFileFormat.column_names'` in test env lists every column.
- [x] 1.2 `AbaRouting` (`normalize`, `valid?`) with comments for X2, E2 ([lld › Method Contracts](lld.md#method-contracts)). Verify: `bin/rails runner 'p AbaRouting.valid?("021000021"), AbaRouting.valid?("021000022")'` → `true, false`.
- [x] 1.3 `PayoutFileFormat` model: NACHA validations, `for_fund`, `save_change(by:)`, `confirm!`, `pending_changes`, `account_type_code`, `routing_for`, `audited`, `encrypts :offset_account_number`, `attr_readonly :entity_id, :fund_id` (IDs H2, H4, E2–E10, X1–X8, E17–E21). Verify: runner saves a valid NACHA format → status `awaiting`.
- [x] 1.4 `PayoutFileFormatPolicy` (`edit?`, `update?`, `confirm?`, `only_approver_confirm?`, Scope) delegating to `FundPolicy` ([design card ②](design.md#②-second-person-confirmation)). Verify: runner shows `confirm?` false for the maker and true for Anil on seed data.
- [x] 1.5 `PayoutFileFormatsController#edit/update/confirm` + routes in `config/routes/fund.rb` + `fund_bread_crumbs`; params as [lld › Controllers](lld.md#controllers-params-and-responses). Verify: `bin/rails routes -g payout_file_format` lists edit, update, confirm, template_columns, template.
- [x] 1.6 (after approval) Extract `InvestorKyc::DEFAULT_BANK_ACCOUNT_TYPES` and read it in `investor_kycs/_form.html.erb`. Verify: the KYC form's Account Type select still lists the same 6 options.
- [x] 1.7 Views: `edit.html.erb` (FormCard), `_nacha_fields`, `_confirm_modal` (action-summary cards), `payout_files_helper` badges and tooltips, `payout_format_controller.js` (kind switch); Fund Actions menu item in `funds/_card_actions_menu.html.erb`. Copy [mocks/payout-format.html](mocks/payout-format.html). Verify: the page renders for Meera on the dev server at :3001.
- [x] 1.8 `PayoutFileNotifier`, `PayoutFileMailer#format_needs_confirmation` (bare `l(...)` dates), `PayoutNotifyJob` with the `approvers_notified_at` claim (H8, E22, E23). Verify: saving a change in dev opens one letter_opener email per other approver (read `tmp/letter_opener`).
- [x] 1.9 `filter_parameters += [:offset_account_number]`; `DevPiiScrubber` entry `payout_file_formats.offset_account_number => :empty`. Verify: a save request's log line shows `[FILTERED]`.
- [x] 1.10 Write `features/funds/payout_files/payout_file_format.feature` (F1: H1, H2, H3, H4, H7, H8, H9, E1–E10, E17–E23, E81, X1–X8, X17–X19) and start `features/security/payout_files_access.feature` (F6: X20, X32), with steps in `features/step_definitions/funds/payout_file_steps.rb`.
- [x] 1.11 UI review: screenshot Payout File Format (NACHA, awaiting and active) and the Confirm popup beside Fund Unit Settings / the Request Updates popup and `mocks/payout-format.html`; fix differences.
- [x] 1.12 N+1 check: truncate `log/prosopite.log`, run F1 + F6 with `PROSOPITE=1`, and fix every N+1 in this change's code. List shared-code ones with call sites.
- [x] 1.13 Run F1 + F6 green (`pcuc -n 4 features/funds/payout_files/payout_file_format.feature features/security/payout_files_access.feature`) before starting phase 2.

## 2. Ready-or-left-out, NACHA file, batches and screens

- [x] 2.1 `PayoutEligibility` with the 9 reasons in spec order, `ReadyRow`/`LeftOutRow`, 3 reads as [lld › Queries](lld.md#queries-and-indexes) (H11, E24–E42, X21). Verify: a runner on seed data prints 3 ready = 100000000 cents and the 3 left-out reasons.
- [x] 2.2 `NachaFileWriter` + `PayoutFileWriter.for` (pure; `now:` injected). Golden files `test/fixtures/payout_files/alpha-q3-batch-1.ach` and the E46–E53 variants written by hand from the NACHA spec, not from the writer (H13, H14, E43–E53). Verify: a runner writes H13's file and `diff` against the golden file is empty.
- [x] 2.3 `PayoutBatch` (`with_progress`, `held_payment_ids`, `closed?`, file attachment, `audited`) and `PayoutBatchItem` (D9, D10). Verify: the runner's `with_progress` on 2 seeded batches issues 1 query (log).
- [x] 2.4 `PayoutBatchCreate` operation: lock, re-check, write, `insert_all` items, attach, after-commit `SecurityEvents.record("data.exported", …)` + `PayoutNotifyJob("batch", id)` (H17–H19, E62, E63, E66, X22, X23, X25, X26). Verify: calling it twice in a runner creates one batch and the second returns the "just created" message.
- [x] 2.5 `PayoutBatchPolicy` (delegates to `CapitalDistributionPolicy`; `refusal_reason`) and `PayoutBatchesController#index/new/create/show/download` + routes. Verify: `bin/rails routes -g payout_batches` lists the actions; Lena's direct GET to `new` is refused on the dev server.
- [x] 2.6 Views: Actions item in `capital_distributions/show.html.erb` (enabled / greyed + tooltip / setup link), "Payout Files" pill + lazy `payout_batches_frame` in `_details.html.erb`, `payout_batches/new` popup (`date_field_tag`, lists, totals), `index`, `show`, `_items`; `payout_download_controller.js`; `PayoutFileMailer#batch_downloaded`. Copy [mocks/download-popup.html](mocks/download-popup.html) and [mocks/payout-files-tab.html](mocks/payout-files-tab.html). Verify: on the dev server, the download produces a file and the tab shows Batch #1 without a reload.
- [x] 2.7 Write `features/funds/payout_files/payout_file_download.feature` (F2: H11, H17–H20, H22–H24, E24–E42, E62–E68, E71–E74, E76, E78–E80, E82, X21–X23, X25, X26) and `features/funds/payout_files/payout_nacha_file.feature` (F3: H13, H14, E43–E53); add F6 rows E77, X30, X31, X33, X34.
- [x] 2.8 UI review: screenshot the Actions menu states, the download popup, the Payout Files tab and the batch view beside `capital_calls/_index`, `capital_distributions/_details` and the mocks; fix differences.
- [x] 2.9 N+1 check: F2 + F3 + F6 under `PROSOPITE=1`; the query budgets in E78–E80 pass.
- [x] 2.10 Run F1 + F2 + F3 + F6 green before starting phase 3.

## 3. Bank template format

- [x] 3.1 `PayoutSources` catalogue + `value` + `escape_formula` (D2; X14, E58). Verify: a runner `PayoutSources.value` on H15's mapping returns the H15 row values.
- [x] 3.2 `TemplateColumnReader` (xlsx via rubyXL, csv via CSV, ≤ 20 rows; X9–X11, E11–E14, E16). Fixtures `bulk_ach_upload.xlsx`, `bulk_neft_upload.csv`, `with_preamble.xlsx` in `test/fixtures/payout_files/`. Verify: a runner prints the 9 column names of `bulk_ach_upload.xlsx`.
- [x] 3.3 `PayoutFileFormat` template validations (`column_mappings`, header row, required Net payable + Account number, fixed value length; X12–X16) and the `template` attachment. Verify: a runner save without a Net payable mapping returns the X12 message.
- [x] 3.4 `BankTemplateWriter` (xlsx keeps the header block; csv copies the lines; H15, H16, E54–E61, X24) and `PayoutFileWriter.for` branch. Verify: a runner writes H15's file and reads row 2 back.
- [x] 3.5 Views: `_template_fields`, `_mapping_table` with example row, `template_columns.turbo_stream.erb`, `#template_columns` and `#template` actions; red action-summary card for fixed values in the Confirm popup (H10). Copy [mocks/payout-format.html](mocks/payout-format.html) (template tab). Verify: on the dev server, uploading the template lists its columns without a reload.
- [x] 3.6 Eligibility: template branch skips the routing, account-type and amount-limit reasons (H12). Verify: a runner on a template format returns 5 ready.
- [x] 3.7 Write `features/funds/payout_files/payout_bank_template.feature` (F4: H5, H6, H10, H12, H15, H16, E11–E16, E54–E61, X9–X16, X24).
- [x] 3.8 UI review: the template mapping page and the Confirm popup with a fixed value, beside the mocks; fix differences.
- [x] 3.9 N+1 check: F4 under `PROSOPITE=1`.
- [x] 3.10 Run F1–F4 + F6 green before starting phase 4.

## 4. Cancel and mark completed

- [x] 4.1 `PayoutBatch#cancel!` with `with_lock`, reason 10–500, open-only (H21, E69, E70, X27–X29); `PayoutBatchesController#cancel` + `cancel.turbo_stream.erb` + `_cancel_modal`. Verify: on the dev server, cancelling updates only the batch row.
- [x] 4.2 `PayoutBatchCompleteJob` (re-authorizes; `find_each` with the `payments_completed` includes; `payment_date = effective_date`; `CapitalDistributionPaymentUpdate`; `journey_progress!`; bell) (H25, H26, E83–E87, X35, X36). Verify: running the job twice in a runner completes each payment once.
- [x] 4.3 `PayoutBatchesController#complete` + `complete.turbo_stream.erb` + `_complete_modal` (all ticked, payment-date card). Copy [mocks/payout-files-tab.html](mocks/payout-files-tab.html). Verify: on the dev server, the flash shows "Marking 2 payments completed…" and the batch shows "2 of 3 completed" after refresh.
- [x] 4.4 Write `features/funds/payout_files/payout_batches.feature` (F5: H21, H25, H26, E69, E70, E75, E83–E87, X27–X29, X35); add F6 row X36.
- [x] 4.5 UI review: the Cancel and Mark Completed popups and the updated row beside the mocks.
- [x] 4.6 N+1 check: F5 under `PROSOPITE=1`.
- [x] 4.7 Run F1–F6 green before phase 5.

## 5. Whole-change checks

- [x] 5.1 Coverage: every H/E/X ID in business-rules.md (H1–H26, E1–E101, X1–X40) has exactly one `# <ID> —` scenario in features/, and every such comment has a row. Script the diff and paste the result in the PR.
- [x] 5.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test is green (or its `N/A — <reason>` still holds); `bundle exec brakeman -q` and `bundle exec bundler-audit` are clean for the change (docs/security/feature_security_checklist.md).
- [x] 5.3 Run `bundle exec rubocop` on changed files (including `IRM/RelationBlankPresent`) and run the new DISTINCT/GROUP queries once against dev MySQL (port 33066 copy).
- [x] 5.4 Docs: user guide `docs/user_guides/…/payout_files.md` with FAQ (per the user-guide-faqs skill), mermaid diagrams, mapped in `USER_GUIDE_MAPPING`. Verify: `UserGuideLint` passes.
- [x] 5.5 Post-deploy steps: write `post_deploy_steps/distribution-payout-files.md` from design.md *Post-deploy steps* (migrate, announce-us, first-file-check); run `bin/rails post_deploy:lint` and `features/core/post_deploy_steps.feature` green.
- [ ] 5.6 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.
