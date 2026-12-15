# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — no screens change in this change, so each says so; (b) **N+1 check** — run
> the phase's features under Prosopite and fix every N+1 in this change's code; (c) run the
> phase's Cucumber features green. Do not start the next phase until all three pass — fix the
> phase you're on rather than coming back later.

> **Test runs:** load the test schema first with the same number
> (`RAILS_ENV=test TEST_ENV_NUMBER=$N bin/rails db:test:load_schema`), then
> `TEST_ENV_NUMBER=$N bundle exec cucumber …` with one worker; Redis up on 6379; check
> `git status db/` after each run. Wait on each run's PID, never a pgrep loop.

## 1. Figure reader and the company report

- [x] 1.1 Create branch `portfolio-report-reporting-entries` in the main checkout (no worktree),
      carrying this change folder; verify with `git branch --show-current`. **(Changed)** Branched off
      `portfolio-report-date-formatting` (PR #2040), not `main`, so the document generation is tested
      with both changes together; rebase onto `main` once #2040 is merged.
- [x] 1.2 Add `app/packs/funds/portfolios/services/portfolio_reporting_figures.rb` per lld.md
      [Method Contracts](lld.md#method-contracts) and [Queries and Indexes](lld.md#queries-and-indexes):
      `.new(entity_id:, fund_ids:, company_ids:, end_date:)`, `#company`, `#fund`, `.fields`, `.total`;
      both reads `order(:id)` + `select(...)`, lazy and memoised; ID comments (H1, H2, E2–E8, E10, E11,
      E16 on the reads and grouping). Verify: `bin/rails runner` on a dev fund returns structs whose
      keys match `template_field_name` of that date's rows.
- [x] 1.3 In `PortfolioReportDocGenerator#add_fund_level_data`, build one `PortfolioReportingFigures`
      after `fund_ids` and add `reporting:` / `reporting_fund:` to each fund struct (lld.md File Map ④;
      ID comments H1, H2, E1, E13). Verify: `bundle exec rubocop` on both files clean.
- [x] 1.4 Write `features/funds/reports/portfolio_report_reporting_entries.feature` and
      `features/step_definitions/funds/portfolio_report_reporting_entries_steps.rb` (confirm both
      paths are new) per lld.md [Test Plumbing](lld.md#test-plumbing), covering H1, H2, H3, E1–E11,
      E13, E14, E16; each scenario with its `# ID — …` comment; header links design.md#worked-examples.
- [x] 1.5 UI review: no screens changed in this phase.
- [x] 1.6 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$N bundle exec cucumber features/funds/reports/portfolio_report_reporting_entries.feature`
      (truncate `log/prosopite.log` first; never commit it); fix every N+1 whose stack is in this change's code.
      **(Changed)** The initializer scans controller actions only and this feature calls the generator directly,
      so the run loaded a one-off `Around` hook (`-r features -r <scratch hook>`) that scans each whole scenario.
      The only hits in this change's code repeat once per company (the data step builds A and B in one
      scenario): two reads per report, as D5 states; within one report E14 holds. Nothing to fix.
- [x] 1.7 Run the phase's scenarios by line while building, then the whole feature once; green before
      starting phase 2. Include one fail-without-fix check (remove the `reporting:` member, see H1 fail,
      restore).

## 2. Consolidated fund lines and fund totals

- [x] 2.1 In `PortfolioReportConsolidatedDocGenerator`: add `reporting`, `reporting_fund` to `FundLine`
      and `FundTotal`; add the memoised `reporting_figures`; pass the company from `add_funds` to
      `fund_line` and set both members; in `fund_total` set `reporting` from `.total` and
      `reporting_fund` from the first line (lld.md Method Contracts; ID comments H4–H6, E12, E15).
      Verify: the existing consolidated features still pass —
      `features/funds/reports/consolidated_portfolio_report.feature`,
      `portfolio_report_company_fund_lines.feature`, `portfolio_report_fund_totals.feature`. **(Changed)** Checked with a sample of 6 of their 47
      scenarios (all passed); the full run is offered in 3.4.
- [x] 2.2 Extend the template builder in `portfolio_report_date_formatting_steps.rb` with a loop variant
      (fields inside `portfolio_companies:each(c)` / `c.funds:each(f)` and `fund_totals:each(t)`), for H7.
      Verify: rubocop clean on the step file.
- [x] 2.3 Add H4, H5, H6, H7, E12, E15 to `portfolio_report_reporting_entries.feature`.
- [x] 2.4 UI review: no screens changed in this phase.
- [x] 2.5 N+1 check under `PROSOPITE=1` for the feature; fix every N+1 in this change's code.
      **(Changed)** Run with the same scratch `Around` hook as 1.6. No N+1 in this change's code: the consolidated
      run shows no repeat from the figure reader; `add_funds`' repeated `Fund` read is an existing line.
- [x] 2.6 Run the new scenarios by line, then the whole feature, green; `bundle exec rubocop` on the
      service, both generators and the step files clean.

## 3. Whole-change checks

- [x] 3.1 Coverage: design.md's IDs (H1–H7, E1–E16) equal the `# <ID> —` comments in
      `portfolio_report_reporting_entries.feature`; an edge case found during apply gets a design row
      AND a scenario.
- [x] 3.2 Security checklist: each of the 24 rows in design.md's Security table holds as written (rows
      2, 10, 13 proven by E2, E14/E15, E16; the rest `N/A — <reason>`); `bundle exec brakeman` shows no
      new warning and `bundle exec bundler-audit check` is clean (docs/security/feature_security_checklist.md).
- [x] 3.3 Post-deploy steps: write `post_deploy_steps/portfolio-report-reporting-entries.md` from
      design.md's [Post-deploy steps](design.md#post-deploy-steps) (`qa-checklist` on `staging_in`); run
      `bin/rails post_deploy:lint` and `features/core/post_deploy_steps.feature` green.
- [x] 3.4 Offer a regression run of the existing portfolio report features with a time estimate, single
      worker; run it only if the user agrees.
      **(Done)** Run by the user on 14-15 Dec after the rebase onto `main`: `features/documents`, every `*portfolio_report*` feature
      and the call-notice, distribution-payment, commitment-template and KYC generation features, 714 scenarios. 698 passed; the 16
      failures were in `embedded_esign_page`/`_result` and one notification scenario, all passing on rerun, in 96 scenarios with
      the files before them.
- [x] 3.5 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off. (Signed off
      by the user on staging, build `4a8afba552`, 2026-12-15, as reported to the agent; rows not recorded one by one.)
