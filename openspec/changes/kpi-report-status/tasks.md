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

## 3. Verify no regressions

- [ ] 3.1 Run existing KPI-related Cucumber features to verify no regressions:
  - `features/startups/kpi_report_journey.feature` (if exists)
  - `features/startups/portco_kpi_workflow.feature` (if exists)
  - Any other `features/startups/kpi*.feature` files
  - **Why:** Both workflows must remain correct — fund-workflow status fix shouldn't break portco flow, and reopen fix shouldn't break the journey.

- [ ] 3.2 Run `bundle exec rubocop app/packs/startups/kpis/controllers/kpi_reports_controller.rb app/packs/startups/kpis/models/kpi_report.rb` and confirm no offences.
  - **Why:** Ensure modified files follow project code style.

## 4. Whole-change checks

- [ ] 4.1 Coverage: every H/E/X ID in design.md has exactly one scenario in the feature file.
- [ ] 4.2 Rubocop and Brakeman clean for the change.
- [ ] 4.3 Manual smoke test (fund flow): login as fm1, create a KPI report, upload an Excel file, save — verify status shows "Submitted" on the show page.
- [ ] 4.4 Manual smoke test (portco flow): set up a portco user, send notification, submit as portco, then reopen as FM — verify status shows "Link Sent" after reopen.
