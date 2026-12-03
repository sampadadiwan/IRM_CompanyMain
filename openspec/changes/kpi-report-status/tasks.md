# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with the Cucumber features
> green. Do not start the next phase until the current one passes.

## 1. Fix resolve_status_transition

- [ ] 1.1 Modify `resolve_status_transition` in `app/packs/startups/kpis/controllers/kpi_reports_controller.rb` (lines ~800-808):
  - Add fund-workflow branch: when `!@kpi_report.enable_portco_upload` and `@kpi_report.kpi_files.any?` → return `{ status: 'submitted' }`
  - Add fund-workflow no-files branch: when `!@kpi_report.enable_portco_upload` and no kpi_files → return `{}` (no status change)
  - Keep existing portco-workflow branch: when `shell_created` or `link_sent` → `{ status: 'draft_saved' }`
  - Add forward-only ordinal guard: compare `KpiReport.statuses.keys.index(proposed)` vs `KpiReport.statuses.keys.index(@kpi_report.status)` — return `{}` if proposed < current
  - `submit_action == 'final'` branch remains first and unchanged (bypasses guard)
  - **Why:** This is the core fix — fund uploads with files should land at "submitted", not "draft_saved". The ordinal guard prevents status regression on re-saves.

- [ ] 1.2 Write `features/startups/kpi_report_status.feature` covering:
  - H1: Fund upload with files → status becomes "submitted"
  - H2: Fund save without files → status stays "shell_created"
  - H3: Close report → status becomes "reviewed"
  - E1: Re-save submitted report → status stays "submitted" (no regression)
  - E2: Re-save shell_created with no files → status stays "shell_created"
  - E3: Portco submit still works → status becomes "submitted" via submit_action=final
  - X1: Blocking workbook errors → save rejected, status stays "shell_created"
  - **Why:** These scenarios validate both the new fund-workflow logic and that the portco workflow is unaffected.

- [ ] 1.3 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/startups/kpi_report_status.feature` and confirm it passes.

## 2. Fix reopen_for_portco! (Phase 2 — portco flow)

- [ ] 2.1 Modify `reopen_for_portco!` in `app/packs/startups/kpis/models/kpi_report.rb` (line ~148):
  - Change `status: 'draft_saved'` to `status: 'link_sent'` in the `update_columns` call
  - **Why:** When FM reopens/rejects a portco submission, the portco is re-notified with a fresh magic link. The status should reflect this — "Link Sent" not "Draft Saved". Currently `SendPortcoNotification` overwrites `draft_saved` to `link_sent` anyway, so the end state is the same — we just make the intermediate state correct.

- [ ] 2.2 Add Cucumber scenarios to `features/startups/kpi_report_status.feature`:
  - H4: Reopen submitted portco report → status becomes "link_sent"
  - E4: Reopen reviewed portco report → status becomes "link_sent"
  - **Why:** Validates the reopen target status is correct for both submitted and reviewed states.

- [ ] 2.3 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/startups/kpi_report_status.feature` and confirm it passes.

## 3. Fix notification investor_id for portco-targeted notifiers

- [x] 3.1 Add `investor_id: @kpi_report.portfolio_company_id` to `KpiReportRejectionNotifier.with(...)` in `kpi_reports_controller.rb` (reject action, ~line 294)
  - **Why:** Without investor_id, `NotificationExtensions#notification_investor` returns nil for KpiReport (no `.investor` method), and `email_enabled` falls to a broad any-folio check instead of the correct portfolio company's folio.

- [x] 3.2 Add `investor_id: portco_report.portfolio_company_id` to `KpiReportRejectionNotifier.with(...)` in `kpis_controller.rb` (reject-all, ~line 215)
  - **Why:** Same fix for the Reject All code path.

- [x] 3.3 Add `investor_id: model.portfolio_company_id` to `KpiReportNotifier.with(...)` in `send_portco_notification.rb` (~line 24)
  - **Why:** Reminder emails to portco users have the same cross-entity resolution gap.

- [x] 3.4 Add `investor_id: model.portfolio_company_id` to `KpiReportNotifier.with(...)` in `kpi_report_create_shell.rb` (~line 54)
  - **Why:** Shell creation notification to portco users has the same gap.

- [x] 3.5 Add `investor_id: report.portfolio_company_id` to `KpiReportNotifier.with(...)` in `generate_periodic_kpi_reports_job.rb` (~line 70)
  - **Why:** Periodic auto-generated report notifications to portco users have the same gap.

- [ ] 3.6 Manual test on staging: reject KPIs for a portco user and verify the email arrives.
  - **Why:** Validates the rejection notification fix end-to-end.

- [ ] 3.7 Manual test on staging: send upload request and verify the reminder email arrives.
  - **Why:** Validates the KpiReportNotifier fix end-to-end.

## 4. Fix fund-side managed_by recipient cascade

- [x] 4.1 Add `fund_kpi_recipients` method to `KpiReport` model (~after `workflow_default_owners`)
  - **Why:** Shared cascade: managed_by → Kpi-tagged → all employees. Same priority order as the journey system's `WorkflowAutoReminderJob.owners_for`, but usable outside the workflow context.

- [x] 4.2 Update `notify_fund_of_submission!` in `kpi_report.rb` to use `fund_kpi_recipients`
  - **Why:** "Portco submitted" email currently goes to all Kpi-tagged employees, ignoring managed_by.

- [x] 4.3 Update `reopen_after_failed_import!` in `kpi_report.rb` to use `fund_kpi_recipients`
  - **Why:** "Import failed" email currently goes to all Kpi-tagged employees, ignoring managed_by.

- [x] 4.4 Update `notify_fund_on_submission` in `kpi_reports_controller.rb` to use `fund_kpi_recipients`
  - **Why:** "Fund-side upload submitted" email currently goes to all Kpi-tagged employees, ignoring managed_by.

- [ ] 4.5 Manual test on staging: set managed_by on a portco, submit KPIs, verify only the manager gets the email.
  - **Why:** Validates the managed_by cascade end-to-end.

- [ ] 4.6 Manual test on staging: clear managed_by, submit KPIs, verify Kpi-tagged employees get the email.
  - **Why:** Validates the fallback still works when no manager is set.

## 5. Disable "View Including Staged" when no staged KPIs exist

- [x] 5.1 Update `show.html.erb` (~line 228): check `Kpi.unapproved.where(portfolio_company_id:, entity_id:).exists?` and render a disabled grey button when false.
  - **Why:** The button currently shows as active even when all KPIs are approved, leading the user to an empty grid view. Greying it out signals there's nothing to review.

- [ ] 5.2 Manual test on staging: approve all KPIs for a report, verify button is greyed out with tooltip "No staged KPIs to review".
  - **Why:** Validates the guard end-to-end.

## 6. Verify no regressions

- [ ] 6.1 Run existing KPI-related Cucumber features to verify no regressions:
  - `features/startups/kpi_report_journey.feature` (if exists)
  - `features/startups/portco_kpi_workflow.feature` (if exists)
  - Any other `features/startups/kpi*.feature` files
  - **Why:** Both workflows must remain correct — fund-workflow status fix shouldn't break portco flow, and reopen fix shouldn't break the journey.

- [ ] 6.2 Run `bundle exec rubocop app/packs/startups/kpis/controllers/kpi_reports_controller.rb app/packs/startups/kpis/models/kpi_report.rb` and confirm no offences.
  - **Why:** Ensure modified files follow project code style.

## 7. Whole-change checks

- [ ] 7.1 Coverage: every H/E/X ID in design.md has exactly one scenario in the feature file.
- [ ] 7.2 Rubocop and Brakeman clean for the change.
- [ ] 7.3 Manual smoke test (fund flow): login as fm1, create a KPI report, upload an Excel file, save — verify status shows "Submitted" on the show page.
- [ ] 7.4 Manual smoke test (portco flow): set up a portco user, send notification, submit as portco, then reopen as FM — verify status shows "Link Sent" after reopen.
- [ ] 7.5 Manual smoke test (notification): reject KPIs, verify rejection email arrives to portco user with correct folio resolution.
- [ ] 7.6 Manual smoke test (managed_by): set managed_by on a portco, have portco submit, verify only the manager gets "submitted" email.
- [ ] 7.7 Manual smoke test (view staged): approve all KPIs, verify "View Including Staged" button is greyed out.
