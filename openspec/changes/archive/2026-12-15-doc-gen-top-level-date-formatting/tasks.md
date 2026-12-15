# Tasks

> **Phase gate:** each numbered group below is a phase. A phase's last task is always to run its
> Cucumber feature and get it green. Do not start the next phase until that happens — if it fails,
> fix the phase you're on rather than moving forward and coming back later.

> **Scope:** phases 1–2 shipped `PortfolioReportDocGenerator` (commit `7b44b9c79e`). Phase 3 adds
> the six other generators in design.md's Overview. The seven left out (EOI, evergreen, interest,
> offer SPA, allocation SPA, secondary sale, the AI draft export) are listed in proposal.md and are
> not touched.

## 1. Shared building blocks and the portfolio report wiring

- [x] 1.1 Create a fresh branch off `main` in the main checkout (no worktree).
- [x] 1.2 In `app/packs/core/documents/helpers/doc_generator_helper.rb`, add the `TopLevelDates`
      struct (`start_date`, `end_date`, `today`; `keyword_init: true`, alongside the existing
      `AccountEntryBreakdown` struct) and `top_level_dates_context(end_date:, start_date: nil,
      today: Time.zone.today)`, per lld.md's [Method Contracts](lld.md#method-contracts). Use
      commit `6231df4a1f` on `doc-gen-date-format` as the reference.
- [x] 1.3 In `app/packs/core/base/decorators/template_decorator.rb`, re-apply (by hand, against
      `main`'s current file) the `date_as_` work from `6231df4a1f`: add `"date_as_"` to
      `METHODS_START_WITH`, the trailing-attribute split, the DSL token table (`d m b B y Y`), the
      named-format table (`us global iso short banking period ordinal legal`; `us` and `global`
      change from the branch's `%d` to `%-d` so the day has no leading zero — design.md
      Decision #8 — with
      `ordinal`/`legal` built from `ApplicationController.helpers.ordinal` + full month + year so they differ only by the
      comma), and the `date_as_` branch in `method_missing` — see lld.md's
      [Method Contracts](lld.md#method-contracts). Leave the existing `date_format_` branch
      untouched.
- [x] 1.4 In `app/packs/funds/portfolios/services/portfolio_report_doc_generator.rb`, add
      `include DocGeneratorHelper` and, in `generate`, merge
      `top_level_dates_context(end_date: end_date.to_date, start_date: start_date&.to_date)` into
      `context` next to the existing `current_date` key (which stays untouched). Do not touch
      `PortfolioReportConsolidatedDocGenerator` or any other generator.
- [x] 1.5 Run `bundle exec rubocop app/packs/core/documents/helpers/doc_generator_helper.rb
      app/packs/core/base/decorators/template_decorator.rb
      app/packs/funds/portfolios/services/portfolio_report_doc_generator.rb` and confirm no
      offenses.

## 2. Automated coverage

- [x] 2.1 Provide a test template that references `current_date` and the `dates.*` fields used by
      design.md's Worked Examples H1–H11 and E1–E4. **(Changed during build)** No binary fixture is
      added: the step file builds the template per scenario from the existing
      `portfolio_report_template.docx`, with one `<field>: «field»` line per field the scenario
      lists, so the fields under test are readable in the feature file.
- [x] 2.2 Write `features/funds/reports/portfolio_report_date_formatting.feature` and
      `features/step_definitions/funds/portfolio_report_date_formatting_steps.rb` (both paths
      confirmed new). One data-table scenario covers H1–H11, E2 and E4 in a single report run
      (period 2026-07-01 to 2026-09-30, time frozen at 2026-09-30, dates passed as text as the form
      sends them); E1 runs on 2026-12-14 so today differs from the period end; E3 runs two
      companies and checks both reports and the combined document; a Scenario Outline covers
      X1–X2 (no report for the company, error completion message naming the field/style).
      Rendered text is asserted with the existing `docx_text(path)` helper; setup and completion
      message steps are reused from `portfolio_report_combined_packet_steps.rb`.
- [x] 2.3 While building, run individual scenarios with
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/funds/reports/portfolio_report_date_formatting.feature:<line>`;
      when done, run the whole new feature once and confirm it is green. (All 5 scenarios pass:
      line 13 alone, then lines 36/42/50 together. The first run failed with `undefined method
      'ordinal'` through the decorator's `h` proxy — fixed by calling
      `ApplicationController.helpers.ordinal`; design.md Decision #6 and lld.md updated. A
      fail-without-fix check — the generator's `dates` line removed — fails line 13 as expected.)
- [x] 2.4 Run `bundle exec rubocop` on the new step file and confirm no offenses. (Run with the
      three app files: 4 files, no offenses.)
- [x] 2.5 Offer a regression run of the existing portfolio report features that generate reports
      (e.g. `portfolio_report_combined_packet.feature`, `bulk_portfolio_report.feature`), with a
      time estimate, single worker only. Run it only if the user agrees. (Offered and run by the user:
      714 scenarios, 698 passed; the 16 failures were e-signature scenarios that pass on rerun.)

## 3. The other six generators

- [x] 3.1 In `doc_generator_helper.rb`, make `top_level_dates_context` a `module_function` so it
      can be called as `DocGeneratorHelper.top_level_dates_context(...)` (design.md Decision #10).
      Confirm the portfolio scenario at `portfolio_report_date_formatting.feature:16` still passes.
      (The portfolio generator still calls it unqualified through `include`.)
- [x] 3.2 Merge the dates into each generator's context, per lld.md's File Map, each with an ID
      comment: `PortfolioReportConsolidatedDocGenerator#call` (E5); `CapitalCommitmentDocGenerator.context_for`
      (E6, E13); `CapitalDistributionPaymentDocGenerator#base_context` (E7);
      `CapitalRemittanceDocGenerator#base_context` (E8); `SoaGenerator` `@context` (E9);
      `KycDocGenerator#prepare_context` (E10); `FundDocGenerator#prepare_context` (E11, E12).
- [x] 3.3 Add E5 to `portfolio_report_date_formatting.feature`. (Builds the consolidated pages directly for
      both companies, as `consolidated_portfolio_report.feature` does.)
- [x] 3.4 Write `features/documents/doc_gen_date_fields.feature` and
      `features/step_definitions/documents/doc_gen_date_fields_steps.rb` (confirm both paths are
      new): one content check each for E6–E12, and E13 through `TemplateRecordCheck`. Reuse the
      template builder from the portfolio steps and the existing fund/commitment/KYC setup steps.
      (Each step calls the generator as its job does, on 2026-09-30, after dating the commitment,
      payment or remittance 2026-09-30. Fund and investor documents come out as PDFs, read with
      `PDF::Reader`. Steps say "from the template" because `the fund document is generated from
      ... for ... to ...` already exists in `generated_document_name_steps.rb`.)
- [x] 3.5 Run each new scenario by line and get it green; do one fail-without-fix check (remove one
      generator's merge, see its scenario fail, restore). (E5 + E6: 2 passed; E7–E13: 7 passed.
      With the commitment generator's merge removed, E6 and E13 both failed; file restored.)
- [x] 3.6 `bundle exec rubocop` on the helper, the seven generators and both new step files: no
      offenses. (8 app files, then the 2 step files: no offenses.)

## 4. QA sign-off

- [x] 4.1 Write `post_deploy_steps/doc-gen-top-level-date-formatting.md` from design.md's
      Post-deploy Steps section (one step: `qa-checklist` on `staging_in`), run
      `bin/rails post_deploy:lint` ("all files well-formed") and
      `features/core/post_deploy_steps.feature` PD1 and PD2 (2 scenarios, passed).
- [x] 4.2 Coverage: design.md's IDs (H1–H11, E1–E4, X1–X2) equal the ID comments in
      `portfolio_report_date_formatting.feature` — no ID without a scenario, no scenario without an ID.
      H1–H11, E2 and E4 share one report run; each is a row of its data table with an `id` column, and
      the comments above every scenario use the "ID — what it covers" form. The new app code names the
      IDs its branches serve.
- [x] 4.3 Security checklist: design.md's Security table covers all 24 items of
      `docs/security/feature_security_checklist.md` (items 4 and 13 apply, proven by X1–X2; the rest
      `N/A — <reason>`). Run `bundle exec brakeman` and `bundle exec bundler-audit check` and record
      that neither reports anything new for this change. (Brakeman: 73 warnings, none from
      this change — the two in `template_decorator.rb` are the existing `add_filter_clause` and `where_`
      queries, already guarded by `safe_filter_column` (M10), moved down 25 lines; fingerprints don't
      include line numbers. bundler-audit: no vulnerabilities; Gemfile.lock unchanged.)
- [x] 4.4 Coverage again for the widened scope: design.md's IDs (H1–H11, E1–E13, X1–X2) equal the
      ID comments across `portfolio_report_date_formatting.feature` and `doc_gen_date_fields.feature`. (26 IDs, matched.)
- [x] 4.5 Re-run `bundle exec brakeman` and confirm no new warnings from the six generators;
      re-run `bin/rails post_deploy:lint`. (Brakeman: still 73 warnings, none in the changed files;
      post-deploy lint: all files well-formed.)
- [x] 4.6 Deploy the change to a build testers can reach, then run `qa-checklist.md` end to end
      and record the sign-off (tester, build/commit, environment, date, result, open defects).
      This task is for QA, not the implementing engineer. (Signed off by the user on staging, build
      `4a8afba552`, 2026-12-15, as reported to the agent; the checklist's rows were not recorded one by one.)

## 5. Review fix (PR #2040, Copilot)

- [x] 5.1 A blank style (`date_as__end_date`) rendered the plain date, and a stray underscore after
      a code (`date_as_Y__end_date`) was dropped. `split_date_as` now returns no style (`nil`) only
      when nothing precedes the date's name; custom codes split with `split("_", -1)` and need at
      least one code; a blank style is reported as `(blank)`. Documented the style form with no
      style (H12) and a single code (H13); X3 covers the two malformed forms.
- [x] 5.2 Add H12 and H13 rows to the data-table scenario and two X3 rows to the error Scenario
      Outline in `portfolio_report_date_formatting.feature`; update spec, design, lld and the QA
      checklist. Coverage: H1–H13, E1–E13, X1–X3 (29 IDs, matched). Line 17 and the four error
      rows (73–76): 5 scenarios passed.

## 6. A record's own date fields (branch `date-as-any-date-field`)

- [x] 6.1 In `template_decorator.rb`, make the date in `date_as_<style>_<date>` a date or
      date-and-time column of the decorated record (`columns_hash`, longest name first), keeping
      `start_date` / `end_date` / `today` for `dates`; see lld.md's attribute/style resolution.
      Rubocop clean.
- [x] 6.2 In `doc_gen_date_fields.feature`, add H14, E14, X4 and X5 for the commitment document
      (a date, a date-and-time, no style, an empty date, a field that is not a date, a name the
      record does not have), with their steps. Design IDs match the feature's `# ID —` comments.
- [x] 6.3 Run only the new scenarios, then `doc_gen_date_fields.feature` and
      `portfolio_report_date_formatting.feature` (X1–X3 must still pass: `dates` stays at three).
      Result: the 4 new scenarios passed (41 steps); both features: 20 scenarios, 185 steps passed.
      Without the decorator change, H14 and E14 fail with "Unrecognized date field".
- [x] 6.4 Add the new styles-on-records checks to `qa-checklist.md`.
